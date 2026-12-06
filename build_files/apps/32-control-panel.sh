#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/local/bin/ngeos-control-panel
#!/usr/bin/env python3
import os, subprocess, sys
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA, safe_popen

def launch_cosmic(panel):
    try:
        subprocess.Popen(["cosmic-settings", panel])
    except Exception:
        subprocess.Popen(["cosmic-settings"])

# ============================================================================
# 6 要素タプル: (ja, en, icon, desc_ja, desc_en, panel)
# ============================================================================
CATEGORIES = [
    ("システム", "System", [
        ("セットアップウィザード", "Setup Wizard", "system-software-install-symbolic",
         "初期設定ウィザードを再実行", "Re-run setup wizard",
         "SPECIAL_SETUP_WIZARD"),
        ("バッテリー", "Battery", "battery-full-symbolic",
         "パーセント表示・電源モード・省電力設定", "Percentage, power mode, and energy saving",
         "power"),
        ("言語・ロケーション", "Language & Region", "preferences-desktop-locale-symbolic",
         "表示言語・地域・日付書式", "Language, region, and date format",
         "region-language"),
        ("ネットワーク接続", "Network", "network-wireless-symbolic",
         "Wi-Fi / 有線 / VPN の接続管理", "Manage Wi-Fi, wired, and VPN connections",
         "network"),
        ("Bluetooth", "Bluetooth", "bluetooth-symbolic",
         "Bluetooth デバイスの検出・ペアリング", "Discover and pair Bluetooth devices",
         None),
        ("オーディオ（イコライザー付き）", "Audio (with Equalizer)", "multimedia-volume-control-symbolic",
         "音量・出力デバイス・イコライザー", "Volume, output devices, and equalizer",
         "sound"),
        ("入力メソッド（Fcitx5）", "Input Method (Fcitx5)", "input-keyboard-symbolic",
         "Fcitx5 設定（Mozc 日本語入力）", "Fcitx5 configuration (Mozc Japanese input)",
         "SPECIAL_FCITX5"),
        ("日時", "Date & Time", "preferences-system-time-symbolic",
         "タイムゾーン・時刻同期・表示形式", "Timezone, NTP, and time format",
         "time"),
        ("ユーザー管理", "Users", "system-users-symbolic",
         "ユーザーアカウント・パスワード・自動ログイン", "User accounts, passwords, and auto-login",
         "users"),
    ]),
    ("ハードウェア", "Hardware", [
        ("ディスク容量と診断", "Disk & Diagnostics", "drive-harddisk-symbolic",
         "空き容量・SMART 健康診断", "Free space and SMART health check",
         "SPECIAL_DISK"),
        ("ディスプレイ", "Display", "video-display-symbolic",
         "解像度・リフレッシュレート・配置", "Resolution, refresh rate, and arrangement",
         "desktop"),
        ("入力デバイス", "Input Devices", "input-mouse-symbolic",
         "キーボード・マウス・タッチパッド", "Keyboard, mouse, and touchpad",
         "touchpad"),
        ("ナイトライト", "Night Light", "weather-clear-night-symbolic",
         "色温度（ブルーライト軽減）調整", "Color temperature adjustment",
         "SPECIAL_NIGHTLIGHT"),
    ]),
    ("アプリと権限", "Apps & Permissions", [
        ("アプリ一覧・権限", "Applications & Permissions", "application-x-executable-symbolic",
         "インストール済みアプリ・Flatpak 権限の管理", "Installed apps and Flatpak permissions",
         "applications"),
        ("自動更新", "Automatic Updates", "software-update-available-symbolic",
         "OS 更新の自動取得 ON/OFF・手動更新", "Auto-stage OS updates toggle and manual update",
         "SPECIAL_UPDATE"),
    ]),
]


class ControlPanelWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS コントロールパネル" if IS_JA else "NgeOS Control Panel")
        self.set_default_size(900, 820)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        # タイトル
        title_grp = Adw.PreferencesGroup()
        page.add(title_grp)

        title_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        title_box.set_margin_top(12)
        title_box.set_margin_bottom(12)
        title_box.set_margin_start(18)
        title_box.set_margin_end(18)

        title_label = Gtk.Label()
        title_label.set_markup("<span size='xx-large' weight='bold'>"
                               + ("コントロールパネル" if IS_JA else "Control Panel")
                               + "</span>")
        title_label.set_halign(Gtk.Align.START)
        title_box.append(title_label)

        sub_label = Gtk.Label(label="NgeOS の全設定を一か所に統合" if IS_JA else "All NgeOS settings in one hub")
        sub_label.add_css_class("dim-label")
        sub_label.set_halign(Gtk.Align.START)
        title_box.append(sub_label)
        title_grp.add(title_box)

        # カテゴリ
        for cat_ja, cat_en, items in CATEGORIES:
            grp = Adw.PreferencesGroup()
            grp.set_title(cat_ja if IS_JA else cat_en)
            page.add(grp)

            for item_ja, item_en, icon_name, desc_ja, desc_en, panel in items:
                row = Adw.ActionRow()
                row.set_title(item_ja if IS_JA else item_en)
                row.set_subtitle(desc_ja if IS_JA else desc_en)
                row.set_activatable(True)
                row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
                row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
                row.connect("activated", self._on_item, panel)
                grp.add(row)

        # 外部ツール
        grp_ext = Adw.PreferencesGroup()
        grp_ext.set_title("外部設定ツール" if IS_JA else "External Settings")
        page.add(grp_ext)

        ext_links = [
            ("COSMIC デスクトップ設定を開く" if IS_JA else "Open COSMIC Desktop Settings",
             "パネル・ドック・壁紙・アニメーション" if IS_JA else "Panel, dock, wallpaper, and animations",
             "preferences-desktop-symbolic",
             ["cosmic-settings", "desktop"]),
            ("Qt5 設定（qt5ct）" if IS_JA else "Qt5 Settings (qt5ct)",
             "Qt5 アプリの外観・フォント" if IS_JA else "Qt5 app appearance and fonts",
             "preferences-system-symbolic",
             ["qt5ct"]),
            ("Qt6 設定（qt6ct）" if IS_JA else "Qt6 Settings (qt6ct)",
             "Qt6 アプリの外観・フォント" if IS_JA else "Qt6 app appearance and fonts",
             "preferences-system-symbolic",
             ["qt6ct"]),
            ("Wine 設定（winecfg）" if IS_JA else "Wine Configuration (winecfg)",
             "Windows 互換環境の設定" if IS_JA else "Windows compatibility settings",
             "wine",
             ["winecfg"]),
            ("COSMIC Tweaks" if IS_JA else "COSMIC Tweaks",
             "パネル・フォント・アニメーション微調整" if IS_JA else "Panel, fonts, animations tweaks",
             "preferences-desktop-tweaks-symbolic",
             ["/usr/local/bin/ngeos-open-tweaks"]),
            ("システム情報 (msinfo32)" if IS_JA else "System Information (msinfo32)",
             "OS・CPU・メモリ・GPU・ネットワーク詳細" if IS_JA else "OS, CPU, memory, GPU, network details",
             "dialog-information-symbolic",
             ["/usr/local/bin/ngeos-msinfo"]),
            ("NgeOS について (ngever)" if IS_JA else "About NgeOS (ngever)",
             "バージョン・ビルド情報" if IS_JA else "Version & build information",
             "help-about-symbolic",
             ["/usr/local/bin/ngeos-ver"]),
        ]
        for title, sub, icon_name, cmd in ext_links:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, c=cmd: safe_popen(c))
            grp_ext.add(row)

    def _on_item(self, _row, panel):
        if panel is None:
            safe_popen(["cosmic-settings"])
        elif panel == "SPECIAL_SETUP_WIZARD":
            safe_popen(["/usr/local/bin/ngeos-setup-wizard", "--mode=version-update"])
        elif panel == "SPECIAL_FCITX5":
            safe_popen(["fcitx5-configtool"])
        elif panel == "SPECIAL_DISK":
            safe_popen(["/usr/local/bin/ngeos-disk-health"])
        elif panel == "SPECIAL_NIGHTLIGHT":
            safe_popen(["/usr/local/bin/ngeos-nightlight"])
        elif panel == "SPECIAL_UPDATE":
            safe_popen(["/usr/local/bin/ngeos-system-manager"])
        else:
            launch_cosmic(panel)


class ControlPanelApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.ControlPanel", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or ControlPanelWindow(application=self)
        win.present()


if __name__ == "__main__":
    ControlPanelApp().run(None)
PYEOF

chmod +x /usr/local/bin/ngeos-control-panel

cat > /usr/share/applications/org.ngeos.ControlPanel.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Control Panel
Name[ja]=NgeOS コントロールパネル
Comment=Unified settings hub for NgeOS
Comment[ja]=NgeOS の設定を一か所に統合したコントロールパネル
Exec=/usr/local/bin/ngeos-control-panel
Icon=preferences-system
Terminal=false
Type=Application
Categories=System;Settings;
EOF
