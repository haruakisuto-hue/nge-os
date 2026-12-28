#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/lib/ngeos/panel/update.py
"""NgeOS アップデート — rpm-ostree 統合・進捗・履歴"""
import os
import re
import shutil
import threading
import subprocess
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, GLib

from panel.common import (
    BasePage, IS_JA, run, run_async, pkexec_run,
    get_version_info,
)


def get_auto_update_policy():
    """現在の自動更新ポリシー"""
    try:
        with open("/etc/rpm-ostreed.conf") as f:
            for line in f:
                if line.startswith("AutomaticUpdatePolicy="):
                    return line.strip().split("=", 1)[1]
    except Exception:
        pass
    return "none"


def get_auto_update_timer():
    return run("systemctl is-enabled rpm-ostreed-automatic.timer 2>/dev/null",
               "disabled") == "enabled"


def get_update_status():
    """rpm-ostree status のパース結果"""
    if shutil.which("rpm-ostree"):
        out = run("rpm-ostree status 2>/dev/null", "")
    else:
        out = run("bootc status 2>/dev/null", "")
    return out


def get_current_version():
    try:
        with open("/etc/ngeos-version") as f:
            return f.readline().strip()
    except Exception:
        return "unknown"


def list_deployments():
    """デプロイ履歴"""
    out = run("rpm-ostree status --json 2>/dev/null", "")
    if not out:
        return []
    try:
        import json
        data = json.loads(out)
        deployments = []
        for d in data.get("deployments", []):
            deployments.append({
                "version": d.get("version", "?"),
                "timestamp": d.get("timestamp", "?"),
                "booted": d.get("booted", False),
                "staged": d.get("staged", False),
                "origin": d.get("origin", ""),
            })
        return deployments
    except Exception:
        return []


class UpdatePage(BasePage):
    TITLE = "NgeOS Update"
    TITLE_JA = "NgeOS アップデート"

    def __init__(self, window, **kwargs):
        self._updating = False
        super().__init__(window, **kwargs)

    def build(self):
        self._build_manual_update()
        self._build_available_update_contents()
        self._build_past_update_contents()
        self._build_auto_update()
        self._build_current()

    # ==================================================================
    # 現在のバージョン
    # ==================================================================
    def _build_current(self):
        self.heading("現在のバージョン" if IS_JA else "Current version")
        grp = self.group()

        v = get_version_info()
        self.info_row(grp, "NgeOS バージョン" if IS_JA else "NgeOS Version",
                      f"{v['version']} ({v['codename']})")
        self.info_row(grp, "ベース" if IS_JA else "Base", v["base"])
        self.info_row(grp, "カーネル" if IS_JA else "Kernel", v["kernel"])

        # ステータス
        status_out = get_update_status()
        if status_out:
            # "State: idle" など
            state_line = ""
            for line in status_out.splitlines():
                if line.strip().startswith("State:"):
                    state_line = line.strip()
                    break
            self.info_row(grp, "状態" if IS_JA else "State",
                          state_line.replace("State:", "").strip() or "idle")

    # ==================================================================
    # 手動更新
    # ==================================================================
    def _build_manual_update(self):
        self.heading("アップデート" if IS_JA else "Update")

        grp = self.group()

        # 更新確認ボタン
        row = Adw.ActionRow()
        row.set_title("更新を確認" if IS_JA else "Check for updates")
        row.set_subtitle("新しい NgeOS イメージを確認" if IS_JA
                         else "Look for new NgeOS image")

        self.update_spinner = Gtk.Spinner()
        self.update_spinner.set_valign(Gtk.Align.CENTER)
        row.add_suffix(self.update_spinner)

        self.update_btn = Gtk.Button(label="確認" if IS_JA else "Check")
        self.update_btn.set_valign(Gtk.Align.CENTER)
        self.update_btn.add_css_class("suggested-action")
        self.update_btn.connect("clicked", lambda b: self._check_update())
        row.add_suffix(self.update_btn)
        grp.add(row)

        # ステータス表示
        self.status_row = Adw.ActionRow()
        self.status_row.set_title("待機中" if IS_JA else "Ready")
        self.status_row.set_subtitle("アップデートを確認してください" if IS_JA
                                      else "Check for updates")
        self.status_row.add_prefix(
            Gtk.Image.new_from_icon_name("software-update-available-symbolic"))
        grp.add(self.status_row)

        # プログレスバー
        prog_grp = self.group()
        self.progress = Gtk.ProgressBar()
        self.progress.set_fraction(0.0)
        self.progress.set_show_text(True)
        self.progress.set_text("0%")
        self.progress.set_margin_top(8)
        self.progress.set_margin_bottom(8)
        self.progress.set_margin_start(18)
        self.progress.set_margin_end(18)
        prog_grp.add(self.progress)

        # 再起動ボタン
        reboot_grp = self.group()
        reboot_row = Adw.ActionRow()
        reboot_row.set_title("再起動して更新を適用" if IS_JA
                             else "Reboot to apply update")
        reboot_row.set_subtitle("新しいイメージを起動" if IS_JA
                                else "Boot the new image")

        self.reboot_btn = Gtk.Button(label="再起動" if IS_JA else "Reboot")
        self.reboot_btn.set_valign(Gtk.Align.CENTER)
        self.reboot_btn.set_sensitive(False)
        self.reboot_btn.add_css_class("destructive-action")
        self.reboot_btn.connect("clicked", lambda b: self._confirm_reboot())
        reboot_row.add_suffix(self.reboot_btn)
        reboot_grp.add(reboot_row)

    def _check_update(self):
        if self._updating:
            return
        self._updating = True
        self.update_btn.set_sensitive(False)
        self.update_spinner.start()
        self.status_row.set_title("確認中…" if IS_JA else "Checking…")
        self.status_row.set_subtitle("新しいイメージを確認しています" if IS_JA
                                      else "Looking for updates")
        self.progress.set_fraction(0.0)
        self.progress.set_text("0%")

        def worker():
            try:
                cmd = ["rpm-ostree", "upgrade", "--check"] if shutil.which("rpm-ostree") else ["bootc", "upgrade", "--check"]
                r = subprocess.run(
                    cmd,
                    capture_output=True, text=True, timeout=120,
                )
                GLib.idle_add(self._finish_check, r.returncode,
                              r.stdout, r.stderr)
            except subprocess.TimeoutExpired:
                GLib.idle_add(self._finish_check, 124, "", "timeout")
            except Exception as e:
                GLib.idle_add(self._finish_check, 1, "", str(e))

        threading.Thread(target=worker, daemon=True).start()

    def _finish_check(self, returncode, stdout, stderr):
        self._updating = False
        self.update_spinner.stop()
        self.update_btn.set_sensitive(True)

        if returncode == 0:
            self.status_row.set_title("アップデートあり" if IS_JA
                                      else "Update available")
            self.status_row.set_subtitle("「アップデート実行」を押してください"
                                          if IS_JA else
                                          "Click 'Apply update' to proceed")
            self.reboot_btn.set_sensitive(False)
            # 適用ボタンに切り替え
            self.update_btn.set_label("適用" if IS_JA else "Apply")
            try:
                self.update_btn.disconnect_by_func(self._check_update)
            except Exception:
                pass
            try:
                self.update_btn.connect("clicked",
                                        lambda b: self._apply_update())
            except Exception:
                pass
        elif returncode == 77:
            self.status_row.set_title("最新です" if IS_JA
                                      else "Up to date")
            self.status_row.set_subtitle("新しいアップデートはありません"
                                          if IS_JA else "No updates available")
        else:
            err = (stderr or stdout or "").strip()[:100]
            self.status_row.set_title("エラー" if IS_JA else "Error")
            self.status_row.set_subtitle(err or "unknown error")

    def _apply_update(self):
        if self._updating:
            return
        self._updating = True
        self.update_btn.set_sensitive(False)
        self.update_spinner.start()
        self.status_row.set_title("ダウンロード中…" if IS_JA
                                   else "Downloading…")
        self.status_row.set_subtitle("新しいイメージを取得しています"
                                      if IS_JA else "Fetching new image")
        self.progress.set_fraction(0.1)
        self.progress.set_text("10%")

        def worker():
            try:
                env = os.environ.copy()
                env["LC_ALL"] = "C"
                _upgrade_bin = "rpm-ostree" if shutil.which("rpm-ostree") else "bootc"
                proc = subprocess.Popen(
                    ["pkexec", _upgrade_bin, "upgrade"],
                    stdout=subprocess.PIPE,
                    stderr=subprocess.STDOUT,
                    text=True, env=env,
                )
                # 進捗を簡易パース
                for line in proc.stdout:
                    line = line.strip()
                    # "Writing objects: 45%" みたいなパターン
                    m = re.search(r"(\d+)%", line)
                    if m:
                        pct = int(m.group(1))
                        GLib.idle_add(self._update_progress, pct,
                                      line[:80])
                rc = proc.wait()
                GLib.idle_add(self._finish_apply, rc)
            except Exception as e:
                GLib.idle_add(self._finish_apply, 1, str(e))

        threading.Thread(target=worker, daemon=True).start()

    def _update_progress(self, pct, msg):
        self.progress.set_fraction(pct / 100.0)
        self.progress.set_text(f"{pct}%")
        self.status_row.set_subtitle(msg)

    def _finish_apply(self, returncode, error=""):
        self._updating = False
        self.update_spinner.stop()
        self.update_btn.set_sensitive(True)

        if returncode == 0:
            self.progress.set_fraction(1.0)
            self.progress.set_text("100%")
            self.status_row.set_title("適用準備完了" if IS_JA
                                      else "Ready to reboot")
            self.status_row.set_subtitle("再起動すると新イメージが起動します"
                                          if IS_JA else
                                          "Reboot to boot the new image")
            self.reboot_btn.set_sensitive(True)
            self.update_btn.set_label("確認" if IS_JA else "Check")
        else:
            self.status_row.set_title("エラー" if IS_JA else "Error")
            self.status_row.set_subtitle(error or "Update failed")

    def _confirm_reboot(self):
        dlg = Adw.MessageDialog(
            transient_for=self.window,
            heading="再起動" if IS_JA else "Reboot",
            body="新しいイメージを起動するため再起動します。よろしいですか？"
            if IS_JA else
            "Reboot to boot the new image. Proceed?",
        )
        dlg.add_response("cancel", "キャンセル" if IS_JA else "Cancel")
        dlg.add_response("reboot", "再起動" if IS_JA else "Reboot")
        dlg.set_response_appearance("reboot",
                                     Adw.ResponseAppearance.DESTRUCTIVE)
        dlg.connect("response", self._do_reboot)
        dlg.present()

    def _do_reboot(self, dlg, response):
        if response != "reboot":
            return
        try:
            subprocess.Popen(["systemctl", "reboot"])
        except Exception as e:
            self.toast(f"エラー: {e}")

    # ==================================================================
    # 利用可能な更新内容（更新がある場合）
    # ==================================================================
    def _build_available_update_contents(self):
        self.heading("利用可能な更新内容" if IS_JA else "Available update contents")
        grp = self.group()
        releases = self._load_release_notes()
        if not releases:
            row = Adw.ActionRow()
            row.set_title("更新内容を取得できません" if IS_JA
                          else "Update contents unavailable")
            grp.add(row)
            return
        latest = releases[0]
        title = latest.get("title", {}).get("ja" if IS_JA else "en", latest.get("version", ""))
        summary = latest.get("summary", {}).get("ja" if IS_JA else "en", "")
        row = Adw.ActionRow()
        row.set_title(title)
        row.set_subtitle(summary)
        grp.add(row)
        for change in latest.get("changes", []):
            text = change.get("ja" if IS_JA else "en", "")
            if not text:
                continue
            r = Adw.ActionRow()
            r.set_title("• " + text)
            grp.add(r)

    # ==================================================================
    # 過去のバージョンの更新内容
    # ==================================================================
    def _build_past_update_contents(self):
        self.heading("過去のバージョン" if IS_JA else "Previous versions")
        grp = self.group()
        row = Adw.ActionRow()
        row.set_title("過去のバージョンの更新内容を見る" if IS_JA
                      else "View previous version update contents")
        row.set_subtitle("リリースノートを開きます" if IS_JA
                         else "Open release notes")
        row.set_activatable(True)
        row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
        row.connect("activated", lambda r: self._show_past_release_notes())
        grp.add(row)

    def _load_release_notes(self):
        try:
            import json
            with open("/usr/share/ngeos/release-notes.json", encoding="utf-8") as f:
                data = json.load(f)
            return data.get("releases", [])
        except Exception:
            return []

    def _show_past_release_notes(self):
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title("過去の更新内容" if IS_JA else "Previous update contents")
        dlg.set_default_size(620, 700)
        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())
        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        page = Adw.PreferencesPage()
        scrolled.set_child(page)
        root.append(scrolled)
        for rel in self._load_release_notes():
            grp = Adw.PreferencesGroup()
            grp.set_title(rel.get("title", {}).get("ja" if IS_JA else "en", rel.get("version", "")))
            grp.set_description(rel.get("date", ""))
            page.add(grp)
            for change in rel.get("changes", []):
                text = change.get("ja" if IS_JA else "en", "")
                if not text:
                    continue
                r = Adw.ActionRow()
                r.set_title("• " + text)
                grp.add(r)
        dlg.present()

    # ==================================================================
    # 自動更新
    # ==================================================================
    def _build_auto_update(self):
        self.heading("自動更新" if IS_JA else "Automatic updates")
        grp = self.group()

        policy = get_auto_update_policy()
        timer_enabled = get_auto_update_timer()

        self.switch_row(
            grp,
            "自動で更新を取得" if IS_JA
            else "Auto-fetch updates",
            "バックグラウンドで新イメージを取得（再起動で適用）" if IS_JA
            else "Fetch new image in background (applied on reboot)",
            policy == "stage" and timer_enabled,
            self._toggle_auto_update,
        )

    def _toggle_auto_update(self, sw, _pspec):
        if sw.get_active():
            script = r"""
if grep -q '^\[Daemon\]' /etc/rpm-ostreed.conf 2>/dev/null; then
    if grep -q '^AutomaticUpdatePolicy=' /etc/rpm-ostreed.conf; then
        sed -i 's/^AutomaticUpdatePolicy=.*/AutomaticUpdatePolicy=stage/' /etc/rpm-ostreed.conf
    else
        sed -i '/^\[Daemon\]/a AutomaticUpdatePolicy=stage' /etc/rpm-ostreed.conf
    fi
else
    printf '\n[Daemon]\nAutomaticUpdatePolicy=stage\n' >> /etc/rpm-ostreed.conf
fi
rpm-ostree reload 2>/dev/null || true
systemctl enable --now rpm-ostreed-automatic.timer 2>/dev/null || true
"""
        else:
            script = r"""
sed -i 's/^AutomaticUpdatePolicy=.*/AutomaticUpdatePolicy=none/' /etc/rpm-ostreed.conf 2>/dev/null || true
rpm-ostree reload 2>/dev/null || true
systemctl disable --now rpm-ostreed-automatic.timer 2>/dev/null || true
"""
        pkexec_run(["bash", "-c", script])
        self.toast("自動更新を変更しました" if IS_JA
                   else "Automatic update setting changed")

    # ==================================================================
    # 履歴
    # ==================================================================
    def _build_history(self):
        self.heading("デプロイ履歴" if IS_JA else "Deployment history")
        grp = self.group()

        deployments = list_deployments()
        if not deployments:
            row = Adw.ActionRow()
            row.set_title("履歴なし" if IS_JA else "No history")
            grp.add(row)
            return

        for d in deployments:
            row = Adw.ActionRow()
            version = d.get("version", "?")
            timestamp = d.get("timestamp", "")

            # timestamp は Unix epoch の場合がある
            try:
                ts_int = int(timestamp)
                import datetime
                dt = datetime.datetime.fromtimestamp(ts_int)
                timestamp = dt.strftime("%Y-%m-%d %H:%M")
            except (ValueError, TypeError):
                pass

            title = f"v{version}"
            if d.get("booted"):
                title = "✓ " + title + (" (起動中)" if IS_JA else " (booted)")
            elif d.get("staged"):
                title = "⏳ " + title + (" (適用待ち)" if IS_JA else " (staged)")

            row.set_title(title)
            row.set_subtitle(timestamp)

            if not d.get("booted"):
                btn = Gtk.Button(label="ロールバック" if IS_JA
                                  else "Rollback")
                btn.set_valign(Gtk.Align.CENTER)
                btn.add_css_class("flat")
                btn.connect("clicked",
                            lambda b: self._confirm_rollback())
                row.add_suffix(btn)

            grp.add(row)

        # ロールバック
        self.action_row(
            grp,
            "前のデプロイに戻す（ロールバック）" if IS_JA
            else "Rollback to previous deployment",
            "直前のバージョンに戻す" if IS_JA
            else "Return to previous version",
            self._confirm_rollback,
        )

    def _confirm_rollback(self):
        dlg = Adw.MessageDialog(
            transient_for=self.window,
            heading="ロールバック" if IS_JA else "Rollback",
            body="前のデプロイに戻します。再起動が必要です。"
            if IS_JA else
            "Rollback to previous deployment. Reboot required.",
        )
        dlg.add_response("cancel", "キャンセル" if IS_JA else "Cancel")
        dlg.add_response("rollback", "ロールバック" if IS_JA else "Rollback")
        dlg.set_response_appearance("rollback",
                                     Adw.ResponseAppearance.DESTRUCTIVE)
        dlg.connect("response", self._do_rollback)
        dlg.present()

    def _do_rollback(self, dlg, response):
        if response != "rollback":
            return
        try:
            subprocess.Popen(["pkexec", "rpm-ostree", "rollback"])
            self.toast("ロールバックを実行しました（再起動で反映）"
                       if IS_JA else "Rollback performed (reboot to apply)")
        except Exception as e:
            self.toast(f"エラー: {e}")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/update.py || \
    echo "[WARN] update.py の構文エラー"

echo "=== 32m-control-panel-update.sh done ==="
