#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Release & Updates
#  * バージョン・更新履歴・リリースノートを 1 つのモジュールに統合
#  * 設定アプリの「NgeOS アップデート」を bootc 対応 + 新着情報表示に刷新
#  * 初回セットアップウィザードの更新内容をローカルのリリースノートから表示
#    （GitHub などのネットワークには一切依存しない）
# ============================================================================

# ----------------------------------------------------------------------------
# 1. 共有モジュール: /usr/lib/ngeos/ngeos_release.py
# ----------------------------------------------------------------------------
cat << 'PYEOF' > /usr/lib/ngeos/ngeos_release.py
"""NgeOS のバージョン・更新履歴・リリースノート（オフライン）。

GitHub やネットワークには接続しない。
リリースノートはイメージ同梱の /usr/share/ngeos/release-notes.json を読む。
"""
import json
import os
import platform
import shutil
import subprocess

VERSION_FILE = "/usr/share/ngeos/version"
NOTES_FILE = "/usr/share/ngeos/release-notes.json"


def _run(cmd, default="", timeout=5):
    try:
        r = subprocess.run(cmd, shell=isinstance(cmd, str),
                           capture_output=True, text=True, timeout=timeout)
        return r.stdout.strip() or default
    except Exception:
        return default


def read_kv(path):
    out = {}
    try:
        with open(path, "r", encoding="utf-8") as f:
            for line in f:
                line = line.strip()
                if "=" in line and not line.startswith("#"):
                    k, v = line.split("=", 1)
                    out[k.strip()] = v.strip().strip('"')
    except Exception:
        pass
    return out


def get_version_info():
    ver = read_kv(VERSION_FILE)
    return {
        "version":  ver.get("NGEOS_VERSION", "0.2.0"),
        "codename": ver.get("NGEOS_CODENAME", "Aurora"),
        "base":     ver.get("NGEOS_BASE", "Fedora 44 (bootc)"),
        "desktop":  ver.get("NGEOS_DESKTOP", "COSMIC"),
        "kernel":   platform.release(),
        "arch":     platform.machine(),
    }


def load_release_notes():
    """全リリースノートを新しい順のリストで返す"""
    try:
        with open(NOTES_FILE, "r", encoding="utf-8") as f:
            data = json.load(f)
        releases = data.get("releases", [])
        return sorted(releases, key=lambda r: str(r.get("version", "")),
                      reverse=True)
    except Exception:
        return []


def notes_for(version):
    for rel in load_release_notes():
        if str(rel.get("version")) == str(version):
            return rel
    return None


def current_notes():
    info = get_version_info()
    rel = notes_for(info["version"])
    if rel is None:
        releases = load_release_notes()
        rel = releases[0] if releases else None
    return rel


def localized(text, is_ja):
    """{ja, en} 形式のテキストを言語に合わせて取り出す"""
    if isinstance(text, dict):
        return text.get("ja" if is_ja else "en") or text.get("en") or text.get("ja") or ""
    return str(text or "")


# ----------------------------------------------------------------------------
# 更新バックエンド（bootc 優先、rpm-ostree フォールバック）
# ----------------------------------------------------------------------------
def update_backend():
    if shutil.which("bootc"):
        return "bootc"
    if shutil.which("rpm-ostree"):
        return "rpm-ostree"
    return "none"


def update_timer_unit():
    """自動更新タイマー名"""
    if update_backend() == "bootc":
        return "bootc-fetch-apply-updates.timer"
    return "rpm-ostreed-automatic.timer"


def auto_update_enabled():
    unit = update_timer_unit()
    return _run(["systemctl", "is-enabled", unit], "") == "enabled"


def _parse_bootc_status(data):
    """bootc status --format=json の構造を吸収して共通形式へ"""
    status = data.get("status", data)
    deployments = []

    def add(dep, role):
        if not isinstance(dep, dict):
            return
        ostree = dep.get("ostree") or {}
        image = dep.get("image") or {}
        version = (dep.get("version") or ostree.get("version")
                   or image.get("version") or "")
        checksum = ostree.get("checksum") or dep.get("checksum") or ""
        if not version:
            version = checksum[:8] if checksum else "?"
        deployments.append({
            "version": version,
            "image": image.get("image", "") if isinstance(image, dict) else "",
            "checksum": checksum,
            "timestamp": dep.get("timestamp") or ostree.get("timestamp") or "",
            "booted": bool(ostree.get("booted")) or role == "booted",
            "staged": bool(ostree.get("staged")) or role == "staged",
            "rollback": role == "rollback",
            "origin": image.get("image", "") if isinstance(image, dict) else "",
        })

    add(status.get("booted"), "booted")
    add(status.get("staged"), "staged")
    add(status.get("rollback"), "rollback")
    for other in status.get("other") or []:
        add(other, "other")
    return deployments


def list_deployments():
    """デプロイ履歴（新しいバックエンドを自動選択）"""
    backend = update_backend()
    if backend == "bootc":
        out = _run(["bootc", "status", "--format=json"], "", timeout=8)
        if out:
            try:
                return _parse_bootc_status(json.loads(out))
            except Exception:
                pass
    out = _run(["rpm-ostree", "status", "--json"], "", timeout=8)
    if out:
        try:
            data = json.loads(out)
            deployments = []
            for d in data.get("deployments", []):
                checksum = d.get("checksum", "")
                version = d.get("version") or (checksum[:8] if checksum else "?")
                deployments.append({
                    "version": version,
                    "image": d.get("base-image-name", "") or d.get("origin", ""),
                    "checksum": checksum,
                    "timestamp": d.get("timestamp", ""),
                    "booted": bool(d.get("booted")),
                    "staged": bool(d.get("staged")),
                    "rollback": False,
                    "origin": d.get("origin", ""),
                })
            return deployments
        except Exception:
            pass
    return []


def check_for_update():
    """(更新あり: bool, メッセージ: str) を返す。

    bootc upgrade --check は常に終了コード 0 で、
    更新がないときは "No changes in: ..." と出力する。
    rpm-ostree は更新なしで終了コード 77 を返す。
    """
    backend = update_backend()
    if backend == "none":
        return False, "bootc / rpm-ostree が見つかりません"
    try:
        if backend == "bootc":
            r = subprocess.run(["bootc", "upgrade", "--check"],
                               capture_output=True, text=True, timeout=180)
            out = (r.stdout + "\n" + r.stderr).strip()
            if r.returncode != 0:
                return False, out or "確認に失敗しました"
            lowered = out.lower()
            if "no changes" in lowered or "up to date" in lowered or "no update" in lowered:
                return False, out
            return True, out
        r = subprocess.run(["rpm-ostree", "upgrade", "--check"],
                           capture_output=True, text=True, timeout=180)
        out = (r.stdout + "\n" + r.stderr).strip()
        if r.returncode == 77:
            return False, out
        if r.returncode == 0:
            return True, out
        return False, out or "確認に失敗しました"
    except subprocess.TimeoutExpired:
        return False, "タイムアウトしました"
    except Exception as e:
        return False, str(e)
PYEOF

python3 -m py_compile /usr/lib/ngeos/ngeos_release.py || \
    echo "[ERROR] ngeos_release.py 構文エラー"

# ----------------------------------------------------------------------------
# 2. バージョン情報ファイル（リリースノートと整合させる）
# ----------------------------------------------------------------------------
mkdir -p /usr/share/ngeos
if [ -f /usr/share/ngeos/release-notes.json ] && [ ! -f /usr/share/ngeos/version ]; then
    cat > /usr/share/ngeos/version << 'EOF'
NGEOS_VERSION=0.2.0
NGEOS_CODENAME=Aurora
NGEOS_BASE=Fedora 44 (bootc)
NGEOS_DESKTOP=COSMIC
EOF
fi

# ----------------------------------------------------------------------------
# 3. 設定アプリ: update.py を刷新（新着情報 + bootc 対応）
# ----------------------------------------------------------------------------
cat << 'PYEOF' > /usr/lib/ngeos/panel/update.py
"""NgeOS アップデート — 新着情報・bootc 更新・履歴"""
import datetime
import os
import re
import threading
import subprocess
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, GLib

from panel.common import BasePage, IS_JA, run, run_async, pkexec_run
from ngeos_release import (
    get_version_info, load_release_notes, current_notes, localized,
    update_backend, update_timer_unit, auto_update_enabled,
    list_deployments, check_for_update,
)


def get_auto_update_policy():
    try:
        with open("/etc/rpm-ostreed.conf") as f:
            for line in f:
                if line.startswith("AutomaticUpdatePolicy="):
                    return line.strip().split("=", 1)[1]
    except Exception:
        pass
    return "none"


class UpdatePage(BasePage):
    TITLE = "NgeOS Update"
    TITLE_JA = "NgeOS アップデート"

    def __init__(self, window, **kwargs):
        self._updating = False
        self._state = "idle"
        super().__init__(window, **kwargs)

    def build(self):
        self._build_whats_new()
        self._build_current()
        self._build_manual_update()
        self._build_auto_update()
        self._build_history()

    # ==================================================================
    # 新着情報（オフラインのリリースノート）
    # ==================================================================
    def _build_whats_new(self):
        self.heading("新着情報" if IS_JA else "What's new")

        releases = load_release_notes()
        if not releases:
            grp = self.group()
            row = Adw.ActionRow()
            row.set_title("リリースノートが見つかりません" if IS_JA
                          else "No release notes found")
            row.add_prefix(Gtk.Image.new_from_icon_name("dialog-information-symbolic"))
            grp.add(row)
            return

        info = get_version_info()
        shown = 0
        for rel in releases:
            version = str(rel.get("version", ""))
            codename = rel.get("codename", "")
            is_current = (version == info["version"])
            changes = rel.get("changes", [])
            if not changes:
                continue

            grp = self.group()
            title = localized(rel.get("title"), IS_JA) or f"NgeOS {version}"
            if is_current:
                title = f"{title} — {'現在のバージョン' if IS_JA else 'current version'}"
            grp.set_title(title)

            summary = localized(rel.get("summary"), IS_JA)
            date = rel.get("date", "")
            if summary or date:
                grp.set_description(
                    f"{date}  ·  {summary}" if date and summary
                    else (summary or date))
            if codename and codename not in title:
                grp.set_title(f"{title} ({codename})")

            for item in changes:
                row = Adw.ActionRow()
                row.set_title(localized(item, IS_JA))
                row.add_prefix(Gtk.Image.new_from_icon_name(
                    "emblem-ok-symbolic" if is_current
                    else "go-next-symbolic"))
                grp.add(row)

            shown += 1
            if shown >= 4:
                break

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
        backend = update_backend()
        self.info_row(grp, "更新方式" if IS_JA else "Update backend",
                      backend if backend != "none"
                      else ("利用不可" if IS_JA else "Unavailable"))

        for dep in list_deployments():
            if dep.get("staged"):
                self.info_row(
                    grp,
                    "適用待ちの更新" if IS_JA else "Staged update",
                    dep.get("image") or dep.get("version", ""))

    # ==================================================================
    # 手動更新
    # ==================================================================
    def _build_manual_update(self):
        self.heading("アップデート" if IS_JA else "Update")
        grp = self.group()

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
        self.update_btn.connect("clicked", lambda b: self._on_update_btn_clicked())
        row.add_suffix(self.update_btn)
        grp.add(row)

        self.status_row = Adw.ActionRow()
        self.status_row.set_title("待機中" if IS_JA else "Ready")
        self.status_row.set_subtitle("アップデートを確認してください" if IS_JA
                                      else "Check for updates")
        self.status_row.add_prefix(
            Gtk.Image.new_from_icon_name("software-update-available-symbolic"))
        grp.add(self.status_row)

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

    def _on_update_btn_clicked(self):
        if self._state == "update_available":
            self._apply_update()
        else:
            self._check_update()

    def _check_update(self):
        if self._updating:
            return
        self._updating = True
        self._state = "checking"
        self.update_btn.set_sensitive(False)
        self.update_spinner.start()
        self.status_row.set_title("確認中…" if IS_JA else "Checking…")
        self.status_row.set_subtitle("新しいイメージを確認しています" if IS_JA
                                      else "Looking for updates")
        self.progress.set_fraction(0.0)
        self.progress.set_text("0%")

        def worker():
            available, msg = check_for_update()
            GLib.idle_add(self._finish_check, available, msg)

        threading.Thread(target=worker, daemon=True).start()

    def _finish_check(self, available, msg):
        self._updating = False
        self.update_spinner.stop()
        self.update_btn.set_sensitive(True)

        if available:
            self._state = "update_available"
            self.update_btn.set_label("適用" if IS_JA else "Apply")
            self.update_btn.remove_css_class("suggested-action")
            self.update_btn.add_css_class("destructive-action")
            self.status_row.set_title("アップデートあり" if IS_JA
                                      else "Update available")
            self.status_row.set_subtitle("「適用」を押してください"
                                          if IS_JA else
                                          "Click 'Apply' to proceed")
            self.reboot_btn.set_sensitive(False)
        else:
            self._state = "idle"
            self.update_btn.set_label("確認" if IS_JA else "Check")
            self.update_btn.remove_css_class("destructive-action")
            self.update_btn.add_css_class("suggested-action")
            lowered = (msg or "").lower()
            if "no changes" in lowered or "up to date" in lowered or "no update" in lowered:
                self.status_row.set_title("最新です" if IS_JA else "Up to date")
                self.status_row.set_subtitle(
                    "新しいアップデートはありません" if IS_JA
                    else "No updates available")
            else:
                self.status_row.set_title("確認できませんでした" if IS_JA
                                          else "Could not check")
                self.status_row.set_subtitle((msg or "").strip()[:100] or "—")

    def _apply_update(self):
        if self._updating:
            return
        self._updating = True
        self._state = "downloading"
        self.update_btn.set_sensitive(False)
        self.update_spinner.start()
        self.status_row.set_title("ダウンロード中…" if IS_JA
                                   else "Downloading…")
        self.status_row.set_subtitle("新しいイメージを取得しています"
                                      if IS_JA else "Fetching new image")
        self.progress.set_fraction(0.1)
        self.progress.set_text("10%")

        backend = update_backend()

        def worker():
            try:
                env = os.environ.copy()
                env["LC_ALL"] = "C"
                cmd = ["pkexec", backend, "upgrade"]
                proc = subprocess.Popen(
                    cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT,
                    text=True, env=env,
                )
                for line in proc.stdout:
                    line = line.strip()
                    m = re.search(r"(\d+)%", line)
                    if m:
                        pct = int(m.group(1))
                        GLib.idle_add(self._update_progress, pct, line[:80])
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
            self._state = "idle"
            self.progress.set_fraction(1.0)
            self.progress.set_text("100%")
            self.status_row.set_title("適用準備完了" if IS_JA
                                      else "Ready to reboot")
            self.status_row.set_subtitle("再起動すると新イメージが起動します"
                                          if IS_JA else
                                          "Reboot to boot the new image")
            self.reboot_btn.set_sensitive(True)
            self.update_btn.set_label("確認" if IS_JA else "Check")
            self.update_btn.remove_css_class("destructive-action")
            self.update_btn.add_css_class("suggested-action")
        else:
            self._state = "idle"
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
    # 自動更新（bootc のタイマーを操作）
    # ==================================================================
    def _build_auto_update(self):
        self.heading("自動更新" if IS_JA else "Automatic updates")
        grp = self.group()

        enabled = auto_update_enabled()
        backend = update_backend()
        subtitle = ("バックグラウンドで新イメージを取得（" + update_timer_unit() + "）"
                    if IS_JA else
                    "Fetch new image in background (" + update_timer_unit() + ")")
        if backend == "rpm-ostree":
            subtitle = ("rpm-ostreed-automatic.timer で更新" if IS_JA
                        else "Updates via rpm-ostreed-automatic.timer")

        self.switch_row(
            grp,
            "自動で更新を取得" if IS_JA else "Auto-fetch updates",
            subtitle,
            enabled,
            self._toggle_auto_update,
        )

    def _toggle_auto_update(self, sw, _pspec):
        unit = update_timer_unit()
        if sw.get_active():
            action = f"systemctl enable --now {unit}"
        else:
            action = f"systemctl disable --now {unit}"
        pkexec_run(["bash", "-c", action])
        self.toast("自動更新を変更しました" if IS_JA
                   else "Automatic update setting changed")

    # ==================================================================
    # デプロイ履歴
    # ==================================================================
    def _build_history(self):
        self.heading("デプロイ履歴" if IS_JA else "Deployment history")
        grp = self.group()

        deployments = list_deployments()
        if not deployments:
            row = Adw.ActionRow()
            row.set_title("履歴なし" if IS_JA else "No history")
            grp.add(row)
        else:
            for d in deployments:
                row = Adw.ActionRow()
                version = d.get("version", "?")
                timestamp = d.get("timestamp", "")
                try:
                    ts_int = int(timestamp)
                    timestamp = datetime.datetime.fromtimestamp(ts_int).strftime(
                        "%Y-%m-%d %H:%M")
                except (ValueError, TypeError):
                    pass

                title = f"v{version}"
                if d.get("booted"):
                    title = "✓ " + title + (" (起動中)" if IS_JA else " (booted)")
                elif d.get("staged"):
                    title = "⏳ " + title + (" (適用待ち)" if IS_JA else " (staged)")
                elif d.get("rollback"):
                    title = "↩ " + title + (" (ロールバック)" if IS_JA
                                           else " (rollback)")

                row.set_title(title)
                sub = timestamp
                if d.get("image"):
                    sub = f"{timestamp} · {d['image']}" if timestamp else d["image"]
                row.set_subtitle(sub)

                if d.get("booted") and not d.get("staged"):
                    notes = d.get("version") and version
                    if notes:
                        row.set_activatable(True)
                        row.add_suffix(Gtk.Image.new_from_icon_name(
                            "go-next-symbolic"))
                        row.connect(
                            "activated",
                            lambda r, ver=version: self._show_notes_dialog(ver))
                grp.add(row)

        self.action_row(
            grp,
            "確認中のデプロイを元に戻す（ロールバック）" if IS_JA
            else "Rollback to previous deployment",
            "直前のバージョンに戻す（再起動で反映）" if IS_JA
            else "Return to previous version (applied on reboot)",
            self._confirm_rollback,
        )

    def _show_notes_dialog(self, version):
        rel = None
        for r in load_release_notes():
            if str(r.get("version")) == str(version):
                rel = r
                break
        if not rel:
            self.toast("このバージョンの更新内容はありません" if IS_JA
                       else "No release notes for this version")
            return
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title(localized(rel.get("title"), IS_JA) or f"NgeOS {version}")
        dlg.set_default_size(560, 520)
        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())
        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)
        grp = Adw.PreferencesGroup()
        grp.set_title(localized(rel.get("title"), IS_JA) or f"NgeOS {version}")
        summary = localized(rel.get("summary"), IS_JA)
        if summary:
            grp.set_description(summary)
        page.add(grp)
        for item in rel.get("changes", []):
            row = Adw.ActionRow()
            row.set_title(localized(item, IS_JA))
            row.add_prefix(Gtk.Image.new_from_icon_name("emblem-ok-symbolic"))
            grp.add(row)
        dlg.present()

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
        backend = update_backend()
        if backend == "none":
            self.toast("bootc / rpm-ostree が見つかりません" if IS_JA
                       else "bootc / rpm-ostree not found")
            return
        try:
            cmd = ["pkexec", backend, "rollback"]
            subprocess.Popen(cmd)
            self.toast("ロールバックを実行しました（再起動で反映）"
                       if IS_JA else "Rollback performed (reboot to apply)")
        except Exception as e:
            self.toast(f"エラー: {e}")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/update.py || \
    echo "[ERROR] update.py 構文エラー"

# ----------------------------------------------------------------------------
# 4. 初回セットアップウィザード: 更新内容をローカルのリリースノートから表示
#    + Anaconda で実ユーザーを作成済みの場合の初回完了処理を修正
# ----------------------------------------------------------------------------
python3 << 'PYEOF'
path = "/usr/local/bin/ngeos-setup-wizard"
with open(path, encoding="utf-8") as f:
    c = f.read()

start = c.index("    def _build_version_update_pages(self):")
marker = '        self._add_page("whats-new", StepPage('
end = c.index(marker)

new_head = '''    def _build_version_update_pages(self):
        page = Adw.PreferencesPage()
        try:
            from ngeos_release import current_notes, get_version_info, localized
            info = get_version_info()
            codename = info.get("codename", "")
            rel = current_notes()
        except Exception:
            rel, codename = None, ""

        title = f"NgeOS {self.version}"
        if codename:
            title += f" ({codename})"

        if rel:
            grp = Adw.PreferencesGroup()
            grp.set_title(title)
            summary = localized(rel.get("summary"), IS_JA)
            if summary:
                grp.set_description(summary)
            page.add(grp)
            for item in rel.get("changes", []):
                row = Adw.ActionRow()
                row.set_title(localized(item, IS_JA))
                row.add_prefix(Gtk.Image.new_from_icon_name("emblem-ok-symbolic"))
                grp.add(row)
        else:
            grp = Adw.PreferencesGroup()
            grp.set_title(title)
            page.add(grp)
            row = Adw.ActionRow()
            row.set_title(T("最新の NgeOS です", "You are on the latest NgeOS"))
            grp.add(row)

'''

c = c[:start] + new_head + c[end:]

old_fin = '''    def _finalize_version_update(self):
        try:
            marker_dir = os.path.expanduser("~/.config/ngeos")
            os.makedirs(marker_dir, exist_ok=True)
            with open(os.path.join(marker_dir, f"version-{self.version}-done"), "w") as f:
                f.write("done")
            self.close()
        except Exception as e:
            self._show_error(str(e))'''

new_fin = '''    def _finalize_version_update(self):
        try:
            marker_dir = os.path.expanduser("~/.config/ngeos")
            os.makedirs(marker_dir, exist_ok=True)
            with open(os.path.join(marker_dir, f"version-{self.version}-done"), "w") as f:
                f.write("done")
            # Anaconda などで実ユーザーが既に作成済みの場合、
            # setup ユーザーでの初回起動を完了させる（次回から通常ログイン）。
            if not os.path.exists("/var/lib/ngeos/first-setup-done"):
                try:
                    subprocess.run(
                        ["sudo", "bash", "-c",
                         "mkdir -p /var/lib/ngeos && touch /var/lib/ngeos/first-setup-done"],
                        capture_output=True, text=True, timeout=15)
                except Exception:
                    pass
            self.close()
        except Exception as e:
            self._show_error(str(e))'''

if old_fin in c:
    c = c.replace(old_fin, new_fin)
    print("[OK] wizard: first-setup-done handling fixed")
else:
    print("[WARN] wizard: _finalize_version_update pattern mismatch")

with open(path, "w", encoding="utf-8") as f:
    f.write(c)
PYEOF

python3 -m py_compile /usr/local/bin/ngeos-setup-wizard || \
    echo "[ERROR] ngeos-setup-wizard 構文エラー"

# 旧ハードコードの壁紙パス（default.png は新既定壁紙として存在するので確認のみ）
if [ -f /usr/share/backgrounds/ngeos/default.png ]; then
    echo "[OK] default wallpaper present"
fi

echo "=== 53-ngeos-release-updates.sh done ==="
