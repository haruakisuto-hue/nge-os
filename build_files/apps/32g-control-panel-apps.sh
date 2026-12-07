#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/lib/ngeos/panel/apps.py
"""アプリ — インストール済み・既定のアプリ・自動起動"""
import os
import subprocess
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, GLib

from panel.common import BasePage, IS_JA, run, list_flatpaks


# 既定アプリのカテゴリ
DEFAULT_APP_MIMES = [
    ("Web", "x-scheme-handler/http"),
    ("メール" if IS_JA else "Mail", "x-scheme-handler/mailto"),
    ("画像" if IS_JA else "Image", "image/png"),
    ("動画" if IS_JA else "Video", "video/mp4"),
    ("音楽" if IS_JA else "Audio", "audio/mpeg"),
    ("PDF", "application/pdf"),
    ("テキスト" if IS_JA else "Text", "text/plain"),
    ("ターミナル" if IS_JA else "Terminal", "application/x-terminal-emulator"),
]


class AppsPage(BasePage):
    TITLE = "Apps"
    TITLE_JA = "アプリ"

    def build(self):
        self._build_installed()
        self._build_defaults()
        self._build_autostart()

    # ==================================================================
    # インストール済み
    # ==================================================================
    def _build_installed(self):
        self.heading("インストール済みのアプリ" if IS_JA
                     else "Installed apps")

        grp = self.group()

        # Flatpak
        flatpaks = list_flatpaks()
        if flatpaks:
            head = Adw.ActionRow()
            head.set_title(f"Flatpak ({len(flatpaks)})")
            head.add_prefix(Gtk.Image.new_from_icon_name("application-x-executable-symbolic"))
            grp.add(head)

            for app in flatpaks:
                row = Adw.ActionRow()
                row.set_title(app["name"])
                row.set_subtitle(f"{app['id']} · {app['version']}")

                btn = Gtk.Button(label="削除" if IS_JA else "Remove")
                btn.set_valign(Gtk.Align.CENTER)
                btn.add_css_class("flat")
                btn.connect(
                    "clicked",
                    lambda b, aid=app["id"], name=app["name"]:
                    self._confirm_uninstall(aid, name),
                )
                row.add_suffix(btn)
                grp.add(row)
        else:
            row = Adw.ActionRow()
            row.set_title("Flatpak アプリなし" if IS_JA
                          else "No Flatpak apps")
            row.set_subtitle("COSMIC Store からアプリを追加" if IS_JA
                             else "Add apps from COSMIC Store")
            grp.add(row)

        # COSMIC Store を開く
        self.action_row(
            grp,
            "COSMIC Store を開く" if IS_JA else "Open COSMIC Store",
            "アプリを検索・インストール" if IS_JA
            else "Search and install apps",
            lambda: subprocess.Popen(["cosmic-store"]),
        )

    def _confirm_uninstall(self, app_id, name):
        dlg = Adw.MessageDialog(
            transient_for=self.window,
            heading="アプリを削除" if IS_JA else "Remove app",
            body=(f"{name} を削除しますか？" if IS_JA
                  else f"Remove {name}?"),
        )
        dlg.add_response("cancel", "キャンセル" if IS_JA else "Cancel")
        dlg.add_response("remove", "削除" if IS_JA else "Remove")
        dlg.set_response_appearance("remove",
                                     Adw.ResponseAppearance.DESTRUCTIVE)
        dlg.connect(
            "response",
            lambda d, r: self._do_uninstall(r, app_id, name),
        )
        dlg.present()

    def _do_uninstall(self, response, app_id, name):
        if response != "remove":
            return
        try:
            subprocess.Popen(["flatpak", "uninstall", "-y", app_id])
            self.toast(f"{name} を削除しています…" if IS_JA
                       else f"Removing {name}…")
            GLib.timeout_add(1500, self._reload)
        except Exception as e:
            self.toast(f"エラー: {e}")

    def _reload(self):
        try:
            self.window.nav_view.pop()
            self.window._select_group("apps")
        except Exception:
            pass
        return False

    # ==================================================================
    # 既定のアプリ
    # ==================================================================
    def _build_defaults(self):
        self.heading("既定のアプリ" if IS_JA else "Default apps")
        grp = self.group()

        for label, mime in DEFAULT_APP_MIMES:
            current = run(f"xdg-mime query default {mime}", "")
            row = Adw.ActionRow()
            row.set_title(label)
            row.set_subtitle(self._friendly_app_name(current) or
                             ("未設定" if IS_JA else "Not set"))
            row.set_activatable(True)
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect(
                "activated",
                lambda r, m=mime, l=label: self._pick_default_app(l, m),
            )
            grp.add(row)

    def _friendly_app_name(self, desktop_id):
        if not desktop_id:
            return ""
        # .desktop ファイルを探して Name= を取得
        search_paths = [
            "/usr/share/applications",
            "/var/lib/flatpak/exports/share/applications",
            os.path.expanduser("~/.local/share/applications"),
            os.path.expanduser("~/.local/share/flatpak/exports/share/applications"),
        ]
        for p in search_paths:
            path = os.path.join(p, desktop_id)
            if os.path.exists(path):
                try:
                    with open(path) as f:
                        for line in f:
                            if line.startswith("Name=") and "[ja]" not in line:
                                return line.strip().split("=", 1)[1]
                except Exception:
                    pass
        return desktop_id

    def _pick_default_app(self, label, mime):
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title(f"{label} を開くアプリ" if IS_JA
                      else f"Open {label} with")
        dlg.set_default_size(520, 600)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("利用可能なアプリ" if IS_JA else "Available apps")
        page.add(grp)

        # xdg-mime で推奨アプリ一覧
        out = run(f"gio mime {mime} 2>/dev/null | grep -E '^\\s*[a-zA-Z]'", "")
        apps = []
        for line in out.splitlines():
            parts = line.strip().split()
            if parts and not parts[0].startswith("Recommended"):
                desktop_id = parts[0]
                if desktop_id.endswith(".desktop"):
                    apps.append(desktop_id)

        # 追加: 全 .desktop ファイルから該当 MIME を持つものを探す
        for d in (
            "/usr/share/applications",
            "/var/lib/flatpak/exports/share/applications",
            os.path.expanduser("~/.local/share/applications"),
        ):
            if not os.path.isdir(d):
                continue
            for f in os.listdir(d):
                if not f.endswith(".desktop"):
                    continue
                if f in apps:
                    continue
                path = os.path.join(d, f)
                try:
                    with open(path) as fh:
                        content = fh.read()
                        if mime in content:
                            apps.append(f)
                except Exception:
                    pass

        if not apps:
            row = Adw.ActionRow()
            row.set_title("アプリが見つかりません" if IS_JA
                          else "No apps found")
            grp.add(row)
        else:
            for desktop_id in apps:
                row = Adw.ActionRow()
                row.set_title(self._friendly_app_name(desktop_id))
                row.set_subtitle(desktop_id)
                row.set_activatable(True)
                row.connect(
                    "activated",
                    lambda r, d=desktop_id:
                    (self._set_default(mime, d), dlg.close()),
                )
                grp.add(row)

        dlg.present()

    def _set_default(self, mime, desktop_id):
        try:
            subprocess.Popen(["xdg-mime", "default", desktop_id, mime])
            self.toast(f"既定のアプリを変更しました" if IS_JA
                       else f"Default app changed")
            GLib.timeout_add(500, self._reload)
        except Exception as e:
            self.toast(f"エラー: {e}")

    # ==================================================================
    # 自動起動
    # ==================================================================
    def _build_autostart(self):
        self.heading("起動時のアプリ" if IS_JA else "Startup apps")
        grp = self.group()

        entries = self._list_autostart()
        if not entries:
            row = Adw.ActionRow()
            row.set_title("起動時のアプリなし" if IS_JA
                          else "No startup apps")
            grp.add(row)
            return

        for e in entries:
            row = Adw.ActionRow()
            row.set_title(e["name"])
            row.set_subtitle(os.path.basename(e["path"]))

            btn = Gtk.Button(label="無効化" if IS_JA else "Disable")
            btn.set_valign(Gtk.Align.CENTER)
            btn.add_css_class("flat")
            btn.connect(
                "clicked",
                lambda b, path=e["path"], name=e["name"]:
                self._disable_autostart(path, name),
            )
            row.add_suffix(btn)
            grp.add(row)

    def _list_autostart(self):
        entries = []
        seen = set()
        for d in ("/etc/xdg/autostart", os.path.expanduser("~/.config/autostart")):
            if not os.path.isdir(d):
                continue
            for f in sorted(os.listdir(d)):
                if not f.endswith(".desktop") or f in seen:
                    continue
                seen.add(f)
                path = os.path.join(d, f)
                name = f[:-8]
                hidden = False
                try:
                    with open(path) as fh:
                        for line in fh:
                            if line.startswith("Name=") and "[ja]" not in line:
                                name = line.strip().split("=", 1)[1]
                            if line.strip() == "Hidden=true":
                                hidden = True
                except Exception:
                    pass
                if not hidden:
                    entries.append({"path": path, "name": name})
        return entries

    def _disable_autostart(self, path, name):
        # ユーザー側に Hidden=true のコピーを置く
        basename = os.path.basename(path)
        user_dir = os.path.expanduser("~/.config/autostart")
        os.makedirs(user_dir, exist_ok=True)
        target = os.path.join(user_dir, basename)
        try:
            with open(path) as f:
                content = f.read()
            if "Hidden=" not in content:
                content += "\nHidden=true\n"
            else:
                import re
                content = re.sub(r"^Hidden=.*$", "Hidden=true",
                                 content, flags=re.MULTILINE)
            with open(target, "w") as f:
                f.write(content)
            self.toast(f"{name} を無効化しました" if IS_JA
                       else f"Disabled {name}")
            GLib.timeout_add(500, self._reload)
        except Exception as e:
            self.toast(f"エラー: {e}")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/apps.py || \
    echo "[WARN] apps.py の構文エラー"

echo "=== 32g-control-panel-apps.sh done ==="
