#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/local/bin/ngeos-cleaner
#!/usr/bin/env python3
import os, subprocess, sys
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA

def run_in_term(cmd_str):
    subprocess.Popen(["xfce4-terminal", "-e", "bash", "-c",
                      f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"])

class CleanerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS キャッシュ & 一時ファイル掃除" if IS_JA else "NgeOS Cache Cleaner")
        self.set_default_size(760, 520)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())
        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("クリーンアップ操作" if IS_JA else "Cleanup Actions")
        page.add(grp)

        items = [
            ("キャッシュ使用量を確認" if IS_JA else "Check Cache Usage",
             "~/.cache とサムネイルの容量" if IS_JA else "Size of ~/.cache and thumbnails",
             "folder-saved-search-symbolic",
             "du -sh ~/.cache ~/.cache/thumbnails 2>/dev/null || true"),
            ("サムネイルキャッシュを掃除" if IS_JA else "Clean Thumbnail Cache",
             "古いサムネイルを削除" if IS_JA else "Remove cached thumbnails",
             "user-trash-symbolic",
             "rm -rf ~/.cache/thumbnails/* && echo 'サムネイルキャッシュを掃除しました。'"),
            ("未使用の Flatpak ランタイムを整理" if IS_JA else "Prune Unused Flatpak Runtimes",
             "使われていないランタイムを削除" if IS_JA else "Remove unused runtimes",
             "edit-clear-symbolic",
             "flatpak uninstall --unused -y"),
            ("ジャーナルログを縮小（7日以上前を削除）" if IS_JA else "Vacuum Journal Logs (>7 days)",
             "systemd ジャーナルの古いログを削除" if IS_JA else "Remove old journal entries",
             "utilities-terminal-symbolic",
             "pkexec journalctl --vacuum-time=7d || sudo journalctl --vacuum-time=7d"),
        ]

        for title, sub, icon_name, cmd in items:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, c=cmd: run_in_term(c))
            grp.add(row)

class CleanerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Cleaner", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or CleanerWindow(application=self)
        win.present()

if __name__ == "__main__":
    CleanerApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-cleaner

cat > /usr/share/applications/org.ngeos.Cleaner.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Cache Cleaner
Name[ja]=NgeOS キャッシュ & 一時ファイル掃除
Comment=Clean caches, thumbnails, unused Flatpak runtimes, and journal logs
Comment[ja]=キャッシュ・サムネイル・Flatpakランタイム・ジャーナルログを整理します
Exec=/usr/local/bin/ngeos-cleaner
Icon=edit-clear
Terminal=false
Type=Application
Categories=System;Utility;
EOF
