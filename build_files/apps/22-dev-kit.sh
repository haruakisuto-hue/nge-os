#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/local/bin/ngeos-dev-kit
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

class DevKitWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS 開発環境セットアップ" if IS_JA else "NgeOS Dev Environment Kit")
        self.set_default_size(760, 520)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())
        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("開発ツール＆コンテナ" if IS_JA else "Developer Tools & Containers")
        page.add(grp)

        items = [
            ("開発用コンテナ（ngeos-dev）を作成" if IS_JA else "Create Dev Container (ngeos-dev)",
             "Ubuntu ベース + ビルドツール" if IS_JA else "Ubuntu-based with build tools",
             "utilities-terminal-symbolic",
             "distrobox create -i docker.io/library/ubuntu:latest -n ngeos-dev -Y && distrobox enter ngeos-dev -- bash -c 'sudo apt-get update && sudo apt-get install -y build-essential git curl python3-pip nodejs npm'"),
            ("VS Code を Flatpak で導入" if IS_JA else "Install VS Code via Flatpak",
             "com.visualstudio.code をインストール" if IS_JA else "Install com.visualstudio.code",
             "system-software-install-symbolic",
             "flatpak install -y flathub com.visualstudio.code"),
            ("Git ユーザー情報を設定" if IS_JA else "Configure Git User",
             "~/.gitconfig に user.name / user.email を設定" if IS_JA else "Set git user.name and user.email",
             "preferences-system-symbolic",
             "read -p 'Git user.name: ' gn; read -p 'Git user.email: ' ge; [ -n \"$gn\" ] && git config --global user.name \"$gn\"; [ -n \"$ge\" ] && git config --global user.email \"$ge\"; git config --global --list"),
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

class DevKitApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.DevKit", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or DevKitWindow(application=self)
        win.present()

if __name__ == "__main__":
    DevKitApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-dev-kit

cat > /usr/share/applications/org.ngeos.DevKit.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Dev Environment Kit
Name[ja]=NgeOS 開発環境セットアップ
Comment=Set up developer containers, editors, and Git configuration
Comment[ja]=開発コンテナ・エディタ・Git設定をセットアップします
Exec=/usr/local/bin/ngeos-dev-kit
Icon=utilities-terminal
Terminal=false
Type=Application
Categories=Development;System;
EOF
