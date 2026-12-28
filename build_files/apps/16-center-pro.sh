#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/local/bin/ngeos-center-pro
#!/usr/bin/env python3
import os, subprocess, sys
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA, safe_popen

class NgeOSProWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS 統合ハブ Pro" if IS_JA else "NgeOS Control Hub Pro")
        self.set_default_size(820, 720)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())
        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("NgeOS 拡張ツール一覧" if IS_JA else "NgeOS Extended Tools")
        page.add(grp)

        tools = [
            ("コントロールパネル" if IS_JA else "Control Panel",
             "全設定の統合ハブ" if IS_JA else "Unified settings hub",
             "preferences-system-symbolic", "/usr/local/bin/ngeos-control-panel"),
            ("タスクマネージャー" if IS_JA else "Task Manager",
             "プロセス・CPU／メモリ・サービス管理" if IS_JA else "Processes, CPU/memory & services",
             "utilities-system-monitor-symbolic", "/usr/local/bin/ngeos-task-manager"),
            ("NgeOS ファイル" if IS_JA else "NgeOS Files",
             "ファイルやフォルダの閲覧・検索・管理" if IS_JA else "Browse, search and manage files and folders",
             "system-file-manager-symbolic", "/usr/local/bin/ngeos-files"),
            ("テーマカラー設定" if IS_JA else "Theme Color Settings",
             "ダーク/ライト基調とアクセントカラー" if IS_JA else "Dark/light mode & accent colors",
             "preferences-desktop-theme-symbolic", "/usr/local/bin/ngeos-theme-manager"),
            ("基本ガイド & コントロール" if IS_JA else "Basic Guide & Control",
             "ウェルカム画面・基本ガイド" if IS_JA else "Welcome screen and guide",
             "help-about-symbolic", "/usr/local/bin/ngeos-center"),
            ("システム更新 & 状態管理" if IS_JA else "System & Update Manager",
             "rpm-ostree 状態確認・更新・Flatpak" if IS_JA else "rpm-ostree status, updates, Flatpak",
             "system-software-update-symbolic", "/usr/local/bin/ngeos-system-manager"),
            ("Wine プレフィックス管理" if IS_JA else "Wine Prefix Manager",
             "用途別 Wine 環境・winecfg・winetricks" if IS_JA else "Wine prefixes, winecfg, winetricks",
             "application-x-ms-dos-executable-symbolic", "/usr/local/bin/ngeos-wine-manager"),
            ("システム診断" if IS_JA else "System Doctor",
             "ネットワーク・容量・コンテナ・セキュリティ診断" if IS_JA else "Network, storage, container, security",
             "utilities-system-monitor-symbolic", "/usr/local/bin/ngeos-doctor"),
            ("コンテナ環境作成" if IS_JA else "Distrobox Presets",
             "Ubuntu / Fedora / Arch 環境作成" if IS_JA else "Create Ubuntu, Fedora, Arch",
             "utilities-terminal-symbolic", "/usr/local/bin/ngeos-box-setup"),
            ("作業セット & ディスプレイ確認" if IS_JA else "Workspace & Display Helper",
             "作業セット一括起動・解像度変更" if IS_JA else "Launch workspace sets & switch display modes",
             "video-display-symbolic", "/usr/local/bin/ngeos-window-helper"),
            ("COSMIC Tweaks" if IS_JA else "COSMIC Tweaks",
             "パネル・フォント・アニメーション調整" if IS_JA else "Customize panel, fonts, animations",
             "preferences-desktop-tweaks-symbolic", "/usr/local/bin/ngeos-open-tweaks"),
            ("システム情報 (msinfo32)" if IS_JA else "System Information (msinfo32)",
             "OS・CPU・メモリ・GPU・ネットワーク詳細" if IS_JA else "OS, CPU, memory, GPU, network details",
             "dialog-information-symbolic", "/usr/local/bin/ngeos-msinfo"),
            ("NgeOS について (ngever)" if IS_JA else "About NgeOS (ngever)",
             "バージョン・ビルド情報" if IS_JA else "Version & build information",
             "help-about-symbolic", "/usr/local/bin/ngeos-ver"),
        ]

        for title, sub, icon_name, cmd in tools:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, c=cmd: safe_popen([c]))
            grp.add(row)

class NgeOSProApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.ControlHubPro", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or NgeOSProWindow(application=self)
        win.present()

if __name__ == "__main__":
    NgeOSProApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-center-pro

cat > /usr/share/applications/org.ngeos.ControlHubPro.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Control Hub Pro
Name[ja]=NgeOS 統合ハブ Pro
Comment=Launch NgeOS guide, system manager, Wine manager, and diagnostics
Comment[ja]=NgeOSの各種管理・診断・Wine・コンテナツールをまとめて開きます
Exec=/usr/local/bin/ngeos-center-pro
Icon=preferences-system
Terminal=false
Type=Application
Categories=System;Settings;Utility;
EOF
