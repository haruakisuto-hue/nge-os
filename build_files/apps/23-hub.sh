#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/local/bin/ngeos-hub
#!/usr/bin/env python3
import os, subprocess, sys
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA, safe_popen

ALL_TOOLS = [
    ("NgeOS コントロールパネル", "NgeOS Control Panel", "全設定の統合ハブ", "Unified settings hub", "preferences-system-symbolic", "/usr/local/bin/ngeos-control-panel"),
    ("タスクマネージャー", "Task Manager", "プロセス・CPU／メモリ・サービス管理", "Processes, CPU/memory & services", "utilities-system-monitor-symbolic", "/usr/local/bin/ngeos-task-manager"),
    ("NgeOS ファイル", "NgeOS Files", "独自のファイルマネージャー", "Custom file manager", "system-file-manager-symbolic", "/usr/local/bin/ngeos-files"),
    ("テーマカラー設定", "Theme Color Settings", "ダーク/ライト基調とアクセントカラー", "Dark/light mode & accent colors", "preferences-desktop-theme-symbolic", "/usr/local/bin/ngeos-theme-manager"),
    ("NgeOS ガイド & コントロール", "NgeOS Control & Guide", "基本ガイド・クイックツール", "Essential guide & quick actions", "help-about-symbolic", "/usr/local/bin/ngeos-center"),
    ("NgeOS 統合ハブ Pro", "NgeOS Control Hub Pro", "拡張ツール一覧", "Extended tools hub", "preferences-system-symbolic", "/usr/local/bin/ngeos-center-pro"),
    ("システム更新 & 状態管理", "System & Update Manager", "rpm-ostree 状態確認・更新・Flatpak", "rpm-ostree status, updates & Flatpak", "system-software-update-symbolic", "/usr/local/bin/ngeos-system-manager"),
    ("NgeOS アップデート画面", "NgeOS Update Screen", "bootc/Flatpak/deb/ClamAV 更新ログ", "Update log for bootc/Flatpak/deb/ClamAV", "software-update-available-symbolic", "/usr/local/bin/ngeos-update-screen"),
    ("Debian アプリストア (Synaptic)", "Debian App Store (Synaptic)", "apt パッケージを GUI で導入", "Browse and install apt packages", "package-x-generic-symbolic", "/usr/local/bin/ngeos-debian-store"),
    ("Wine プレフィックス管理", "Wine Prefix Manager", "用途別 Wine 環境・winecfg・winetricks", "Wine prefixes, winecfg & winetricks", "application-x-ms-dos-executable-symbolic", "/usr/local/bin/ngeos-wine-manager"),
    ("ディスク寿命・健康診断", "Disk Health & Lifespan", "SMART 状態・寿命指標・空き容量", "SMART health, lifespan & usage", "drive-harddisk-symbolic", "/usr/local/bin/ngeos-disk-health"),
    ("オーディオイコライザー", "Audio Equalizer", "プリセット・帯域別 dB 調整", "Presets & frequency band gain", "multimedia-volume-control-symbolic", "/usr/local/bin/ngeos-equalizer"),
    ("バッテリー寿命・健康診断", "Battery Health & Lifespan", "バッテリー健康度・サイクル数", "Battery health & cycles", "battery-full-symbolic", "/usr/local/bin/ngeos-battery-health"),
    ("スクリーンショット & 録画", "Screen Capture", "全画面・範囲キャプチャ・録画", "Full/region screenshot & recording", "camera-photo-symbolic", "/usr/local/bin/ngeos-capture"),
    ("ネットワーク診断", "Network Check", "IP・DNS・疎通・接続確認", "IP, DNS, ping & connections", "network-workgroup-symbolic", "/usr/local/bin/ngeos-net-check"),
    ("開発環境セットアップ", "Dev Environment Kit", "開発コンテナ・VS Code・Git設定", "Dev containers, VS Code & Git", "utilities-terminal-symbolic", "/usr/local/bin/ngeos-dev-kit"),
    ("システム診断", "System Doctor", "システム全体の状態診断", "Overall system health check", "utilities-system-monitor-symbolic", "/usr/local/bin/ngeos-doctor"),
    ("コンテナ環境作成 (Distrobox)", "Distrobox Presets", "Ubuntu/Fedora/Arch 環境作成", "Create Ubuntu/Fedora/Arch environments", "utilities-terminal-symbolic", "/usr/local/bin/ngeos-box-setup"),
    ("クリップボード履歴", "Clipboard History", "コピー履歴の保持・再コピー", "Clipboard history & re-copy", "edit-paste-symbolic", "/usr/local/bin/ngeos-clipboard"),
    ("ナイトライト & 色温度", "Night Light & Color Temp", "色温度（ブルーライト軽減）調整", "Color temperature adjustment", "weather-clear-night-symbolic", "/usr/local/bin/ngeos-nightlight"),
    ("キャッシュ & 一時ファイル掃除", "Cache Cleaner", "キャッシュ・サムネイル・ジャーナル整理", "Clean caches, thumbnails & journals", "edit-clear-symbolic", "/usr/local/bin/ngeos-cleaner"),
    ("作業セット & ディスプレイ確認", "Workspace & Display Helper", "作業セット起動・解像度変更", "Launch workspace sets & manage displays", "video-display-symbolic", "/usr/local/bin/ngeos-window-helper"),
    ("COSMIC Tweaks", "COSMIC Tweaks", "パネル・フォント・アニメーション調整", "Customize panel, fonts & animations", "preferences-desktop-tweaks-symbolic", "/usr/local/bin/ngeos-open-tweaks"),
    ("システム情報 (msinfo32)", "System Information (msinfo32)", "OS・CPU・メモリ・GPU 等の詳細", "Detailed OS, CPU, memory & GPU info", "dialog-information-symbolic", "/usr/local/bin/ngeos-msinfo"),
    ("NgeOS について (ngever)", "About NgeOS (ngever)", "バージョン・ビルド情報", "Version & build information", "help-about-symbolic", "/usr/local/bin/ngeos-ver"),
]

class HubWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS 統合ランチャー" if IS_JA else "NgeOS All-in-One Hub")
        self.set_default_size(840, 760)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())
        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("NgeOS ツール一覧" if IS_JA else "NgeOS Tools")
        page.add(grp)

        for ja_t, en_t, ja_s, en_s, icon_name, exe_path in ALL_TOOLS:
            row = Adw.ActionRow()
            row.set_title(ja_t if IS_JA else en_t)
            row.set_subtitle(ja_s if IS_JA else en_s)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, p=exe_path: safe_popen([p]) if os.path.exists(p) else None)
            grp.add(row)

class HubApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Hub", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or HubWindow(application=self)
        win.present()

if __name__ == "__main__":
    HubApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-hub

cat > /usr/share/applications/org.ngeos.Hub.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS All-in-One Hub
Name[ja]=NgeOS 統合ランチャー
Comment=Launch any NgeOS utility from a single place
Comment[ja]=NgeOS の各種専用ツールをまとめて起動できます
Exec=/usr/local/bin/ngeos-hub
Icon=preferences-system
Terminal=false
Type=Application
Categories=System;Utility;
EOF
