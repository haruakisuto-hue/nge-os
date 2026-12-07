#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/lib/ngeos/panel/privacy.py
"""プライバシーとセキュリティ — アプリごとの通知・権限・診断"""
import os
import json
import subprocess
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, GLib

from panel.common import (
    BasePage, IS_JA, run, run_async, load_json, save_json,
    CONFIG_DIR, list_flatpaks,
)

APP_NOTIF_CFG = os.path.join(CONFIG_DIR, "app_notifications.json")


# Flatpak 権限カテゴリ
FLATPAK_PERMISSIONS = [
    ("--share=network",   "ネットワークアクセス", "Network access"),
    ("--share=ipc",       "IPC",                  "IPC"),
    ("--socket=wayland",  "Wayland",              "Wayland"),
    ("--socket=fallback-x11", "X11 (fallback)",    "X11 (fallback)"),
    ("--socket=pulseaudio", "オーディオ",          "Audio"),
    ("--device=dri",      "GPU (DRI)",            "GPU (DRI)"),
    ("--device=all",      "全デバイス",           "All devices"),
    ("--filesystem=home", "ホーム",               "Home"),
    ("--filesystem=host", "ホスト全体",           "Host (all)"),
]


def get_app_notif_settings():
    return load_json(APP_NOTIF_CFG, {})


def get_notif_state(app_id):
    """アプリの通知状態: True/False/None(未設定)"""
    settings = get_app_notif_settings()
    return settings.get(app_id)


def set_notif_state(app_id, enabled):
    settings = get_app_notif_settings()
    settings[app_id] = bool(enabled)
    save_json(APP_NOTIF_CFG, settings)


class PrivacyPage(BasePage):
    TITLE = "Privacy & security"
    TITLE_JA = "プライバシーとセキュリティ"

    def build(self):
        self._build_app_notifications()
        self._build_app_permissions()
        self._build_diagnostics()

    # ==================================================================
    # アプリごとの通知
    # ==================================================================
    def _build_app_notifications(self):
        self.heading("アプリごとの通知" if IS_JA
                     else "Per-app notifications")

        grp = self.group()
        grp.set_description(
            "各アプリの通知をオン/オフできます" if IS_JA
            else "Enable/disable notifications per app"
        )

        flatpaks = list_flatpaks()
        if not flatpaks:
            row = Adw.ActionRow()
            row.set_title("通知設定可能なアプリなし" if IS_JA
                          else "No apps to configure")
            grp.add(row)
        else:
            for app in flatpaks:
                row = Adw.ActionRow()
                row.set_title(app["name"])
                row.set_subtitle(app["id"])

                state = get_notif_state(app["id"])
                sw = Gtk.Switch()
                sw.set_active(True if state is None else state)
                sw.set_valign(Gtk.Align.CENTER)
                sw.connect(
                    "notify::active",
                    lambda s, ps, aid=app["id"]:
                    self._toggle_app_notif(aid, s.get_active()),
                )
                row.add_suffix(sw)
                row.set_activatable_widget(sw)
                grp.add(row)

        # 全体設定
        global_grp = self.group()
        global_grp.set_title("全体" if IS_JA else "Global")

        notif_cfg = load_json(os.path.join(CONFIG_DIR, "notifications.json"), {})

        self.switch_row(
            global_grp,
            "集中モード" if IS_JA else "Do Not Disturb",
            "すべての通知を一時停止" if IS_JA
            else "Silence all notifications",
            notif_cfg.get("do_not_disturb", False),
            self._toggle_dnd,
        )

    def _toggle_app_notif(self, app_id, enabled):
        set_notif_state(app_id, enabled)
        # gsettings で通知を制御（GNOME 系の通知デーモン向け）
        if enabled:
            run_async(["gsettings", "reset",
                       "org.gnome.desktop.notifications.application",
                       "enable"])
        self.toast(f"{app_id}: {'オン' if enabled else 'オフ'}"
                   if IS_JA else
                   f"{app_id}: {'ON' if enabled else 'OFF'}")

    def _toggle_dnd(self, sw, _pspec):
        notif_path = os.path.join(CONFIG_DIR, "notifications.json")
        cfg = load_json(notif_path, {})
        cfg["do_not_disturb"] = sw.get_active()
        save_json(notif_path, cfg)
        # gsettings にも反映
        run_async(["gsettings", "set",
                   "org.gnome.desktop.notifications",
                   "show-banners",
                   "false" if sw.get_active() else "true"])

    # ==================================================================
    # アプリの権限（Flatpak）
    # ==================================================================
    def _build_app_permissions(self):
        self.heading("アプリの権限" if IS_JA else "App permissions")

        grp = self.group()
        grp.set_description(
            "Flatpak アプリの権限を確認・変更" if IS_JA
            else "Review and change Flatpak app permissions"
        )

        flatpaks = list_flatpaks()
        if not flatpaks:
            row = Adw.ActionRow()
            row.set_title("Flatpak アプリなし" if IS_JA
                          else "No Flatpak apps")
            grp.add(row)
            return

        for app in flatpaks:
            row = Adw.ActionRow()
            row.set_title(app["name"])
            row.set_subtitle(app["id"])
            row.set_activatable(True)
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect(
                "activated",
                lambda r, aid=app["id"], name=app["name"]:
                self._show_permissions_dialog(aid, name),
            )
            grp.add(row)

    def _show_permissions_dialog(self, app_id, app_name):
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title(f"{app_name} の権限" if IS_JA
                      else f"{app_name} permissions")
        dlg.set_default_size(600, 700)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        # 現在の権限を取得
        out = run(f"flatpak info --show-permissions {app_id} 2>/dev/null", "")

        current_perms = set()
        for line in out.splitlines():
            line = line.strip()
            if "=" in line:
                key, val = line.split("=", 1)
                if key == "shared":
                    for v in val.split(";"):
                        if v:
                            current_perms.add(f"--share={v}")
                elif key == "sockets":
                    for v in val.split(";"):
                        if v:
                            current_perms.add(f"--socket={v}")
                elif key == "devices":
                    for v in val.split(";"):
                        if v:
                            current_perms.add(f"--device={v}")
                elif key == "filesystems":
                    for v in val.split(";"):
                        if v:
                            current_perms.add(f"--filesystem={v}")

        grp = Adw.PreferencesGroup()
        grp.set_title("権限" if IS_JA else "Permissions")
        page.add(grp)

        for flag, label_ja, label_en in FLATPAK_PERMISSIONS:
            row = Adw.ActionRow()
            row.set_title(label_ja if IS_JA else label_en)
            row.set_subtitle(flag)

            sw = Gtk.Switch()
            sw.set_active(flag in current_perms)
            sw.set_valign(Gtk.Align.CENTER)
            sw.connect(
                "notify::active",
                lambda s, ps, f=flag, aid=app_id:
                self._toggle_permission(aid, f, s.get_active()),
            )
            row.add_suffix(sw)
            row.set_activatable_widget(sw)
            grp.add(row)

        # 閉じるボタン
        btn_grp = Adw.PreferencesGroup()
        page.add(btn_grp)
        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        btn_box.set_halign(Gtk.Align.END)
        btn_box.set_margin_top(8)
        btn_box.set_margin_bottom(8)
        btn_box.set_margin_start(18)
        btn_box.set_margin_end(18)

        close_btn = Gtk.Button(label="閉じる" if IS_JA else "Close")
        close_btn.add_css_class("suggested-action")
        close_btn.add_css_class("pill")
        close_btn.connect("clicked", lambda b: dlg.close())
        btn_box.append(close_btn)
        btn_grp.add(btn_box)

        dlg.present()

    def _toggle_permission(self, app_id, flag, enabled):
        action = "override" if enabled else "remove"
        cmd = ["flatpak", "override", f"--{action}", flag, app_id]
        try:
            r = subprocess.run(cmd, capture_output=True, text=True, timeout=15)
            if r.returncode == 0:
                self.toast(f"{app_id}: {flag} {'ON' if enabled else 'OFF'}"
                           if IS_JA else
                           f"{app_id}: {flag} {'ON' if enabled else 'OFF'}")
            else:
                self.toast(f"エラー: {(r.stderr or r.stdout).strip()[:80]}")
        except Exception as e:
            self.toast(f"エラー: {e}")

    # ==================================================================
    # 診断
    # ==================================================================
    def _build_diagnostics(self):
        self.heading("診断とフィードバック" if IS_JA
                     else "Diagnostics & feedback")

        grp = self.group()

        # 匿名統計
        analytics_file = os.path.join(CONFIG_DIR, "analytics-optin")
        self.switch_row(
            grp,
            "匿名の利用統計を送信" if IS_JA
            else "Send anonymous usage statistics",
            "NgeOS の改善に役立てる" if IS_JA
            else "Help improve NgeOS",
            os.path.exists(analytics_file),
            self._toggle_analytics,
        )

        # システム情報
        self.action_row(
            grp,
            "システム情報を表示" if IS_JA
            else "View system information",
            "診断用のシステム詳細" if IS_JA
            else "System details for diagnostics",
            self._show_diagnostics,
        )

    def _toggle_analytics(self, sw, _pspec):
        analytics_file = os.path.join(CONFIG_DIR, "analytics-optin")
        try:
            os.makedirs(CONFIG_DIR, exist_ok=True)
            if sw.get_active():
                with open(analytics_file, "w") as f:
                    f.write("opt-in\n")
                self.toast("匿名統計を送信します" if IS_JA
                           else "Anonymous stats enabled")
            else:
                if os.path.exists(analytics_file):
                    os.remove(analytics_file)
                self.toast("匿名統計を停止しました" if IS_JA
                           else "Anonymous stats disabled")
        except Exception as e:
            self.toast(f"エラー: {e}")

    def _show_diagnostics(self):
        info = {
            "OS": run("cat /etc/os-release | grep PRETTY_NAME | cut -d= -f2", "NgeOS").strip('"'),
            "Kernel": run("uname -r", "unknown"),
            "Desktop": os.environ.get("XDG_CURRENT_DESKTOP", "COSMIC"),
            "Session": os.environ.get("XDG_SESSION_TYPE", "wayland"),
            "Locale": run("grep ^LANG= /etc/locale.conf 2>/dev/null | cut -d= -f2", "unknown"),
            "Deployment": run("rpm-ostree status 2>/dev/null | head -n 2 || bootc status 2>/dev/null | head -n 2", "unknown"),
            "Flatpak": f"{len(list_flatpaks())} apps",
            "Podman": run("podman --version 2>/dev/null", "unknown"),
            "Distrobox": run("distrobox --version 2>/dev/null", "unknown"),
        }

        dlg = Adw.MessageDialog(
            transient_for=self.window,
            heading="診断情報" if IS_JA else "Diagnostics",
            body="\n".join(f"{k}: {v}" for k, v in info.items()),
        )
        dlg.add_response("copy", "コピー" if IS_JA else "Copy")
        dlg.add_response("close", "閉じる" if IS_JA else "Close")
        dlg.set_response_appearance("copy",
                                     Adw.ResponseAppearance.SUGGESTED)
        dlg.connect(
            "response",
            lambda d, r: self._copy_diagnostics(r, info),
        )
        dlg.present()

    def _copy_diagnostics(self, response, info):
        if response != "copy":
            return
        text = "\n".join(f"{k}: {v}" for k, v in info.items())
        try:
            subprocess.run(["wl-copy"], input=text,
                           text=True, check=False, timeout=2)
            self.toast("コピーしました" if IS_JA else "Copied")
        except Exception:
            self.toast("コピーに失敗しました" if IS_JA
                       else "Copy failed")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/privacy.py || \
    echo "[WARN] privacy.py の構文エラー"

echo "=== 32l-control-panel-privacy.sh done ==="
