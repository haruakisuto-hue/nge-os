#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/local/bin/ngeos-wine-manager
#!/usr/bin/env python3
import os, subprocess, sys
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA

BASE_DIR = os.path.expanduser("~/.local/share/ngeos-wine-prefixes")

def launch_term(cmd):
    subprocess.Popen(["xfce4-terminal", "-e", "bash", "-c",
                      f"{cmd}; echo ''; read -p 'Enterキーで閉じます...'"])

class WineManagerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS Wine プレフィックス管理" if IS_JA else "NgeOS Wine Prefix Manager")
        self.set_default_size(760, 620)
        os.makedirs(BASE_DIR, exist_ok=True)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())
        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp_input = Adw.PreferencesGroup()
        grp_input.set_title("対象プレフィックス指定" if IS_JA else "Target Prefix")
        page.add(grp_input)

        self.entry_name = Adw.EntryRow()
        self.entry_name.set_title("プレフィックス名（例: default, jp-app, game）" if IS_JA else "Prefix Name")
        self.entry_name.set_text("default")
        grp_input.add(self.entry_name)

        grp_act = Adw.PreferencesGroup()
        grp_act.set_title("Wine 操作メニュー" if IS_JA else "Wine Actions")
        page.add(grp_act)

        actions = [
            ("プレフィックス初期化・作成" if IS_JA else "Initialize / Create Prefix",
             "指定した名前の Wine 環境を作成します" if IS_JA else "Create the selected Wine prefix",
             "folder-new-symbolic",
             lambda p: f"mkdir -p '{p}' && WINEPREFIX='{p}' wineboot -u"),
            ("Wine 設定（winecfg）を開く" if IS_JA else "Open Wine Configuration (winecfg)",
             "Windows バージョンや画面 DPI を設定" if IS_JA else "Configure Windows version and graphics",
             "preferences-system-symbolic",
             lambda p: f"mkdir -p '{p}' && WINEPREFIX='{p}' winecfg"),
            ("Winetricks を開く" if IS_JA else "Open Winetricks",
             "ランタイムやフォント・コンポーネントを追加" if IS_JA else "Install Windows runtimes, fonts, components",
             "system-software-install-symbolic",
             lambda p: f"mkdir -p '{p}' && WINEPREFIX='{p}' winetricks"),
            ("日本語フォントをセットアップ（cjkfonts）" if IS_JA else "Setup Japanese Fonts (cjkfonts)",
             "cjkfonts とフォント置換を自動適用します" if IS_JA else "Apply cjkfonts and font replacements",
             "font-x-generic-symbolic",
             lambda p: f"mkdir -p '{p}' && WINEPREFIX='{p}' /usr/local/bin/ngeos-wine-jp-setup"),
            ("Wine 内の cmd.exe を開く" if IS_JA else "Open Wine cmd.exe",
             "Windows コマンドプロンプト相当の CLI を起動" if IS_JA else "Launch Windows-like command prompt",
             "utilities-terminal-symbolic",
             lambda p: f"WINEPREFIX='{p}' xfce4-terminal -e wine cmd"),
            ("プレフィックスをバックアップ（tar.zst）" if IS_JA else "Backup Prefix (tar.zst)",
             "~/Backups/wine へ保存" if IS_JA else "Save under ~/Backups/wine",
             "document-save-symbolic",
             lambda p: f"mkdir -p ~/Backups/wine && tar --zstd -cf ~/Backups/wine/$(basename '{p}')-$(date +%Y%m%d-%H%M%S).tar.zst -C '{p}' ."),
        ]

        for title, sub, icon_name, cmd_fn in actions:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", self._on_action, cmd_fn)
            grp_act.add(row)

    def _on_action(self, row, cmd_fn):
        raw = self.entry_name.get_text().strip() or "default"
        safe = "".join(c for c in raw if c.isalnum() or c in ("-", "_")) or "default"
        prefix_path = os.path.join(BASE_DIR, safe)
        launch_term(cmd_fn(prefix_path))

class WineManagerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.WineManager", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or WineManagerWindow(application=self)
        win.present()

if __name__ == "__main__":
    WineManagerApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-wine-manager

cat > /usr/share/applications/org.ngeos.WineManager.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Wine Prefix Manager
Name[ja]=NgeOS Wine プレフィックス管理
Comment=Manage Wine prefixes, winecfg, winetricks, and backups
Comment[ja]=用途別Wineプレフィックスの作成・設定・バックアップを行います
Exec=/usr/local/bin/ngeos-wine-manager
Icon=wine
Terminal=false
Type=Application
Categories=System;Utility;
EOF
