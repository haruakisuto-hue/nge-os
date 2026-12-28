#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/local/bin/ngeos-center
#!/usr/bin/env python3
import os, sys, subprocess
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio, GLib

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA, safe_popen


def _read_version():
    values = {}
    try:
        with open("/usr/share/ngeos/version", "r", encoding="utf-8") as f:
            for line in f:
                if "=" in line:
                    key, value = line.strip().split("=", 1)
                    values[key] = value
    except Exception:
        pass
    return (values.get("NGEOS_VERSION", "0.2.3"),
            values.get("NGEOS_CODENAME", "Aurora"))


NGEOS_VERSION, NGEOS_CODENAME = _read_version()

IS_FIRST_BOOT = "--first-boot" in sys.argv

class NgeOSCenterWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS ガイド & コントロール" if IS_JA else "NgeOS Control & Guide")
        self.set_default_size(1000, 740)
        if IS_FIRST_BOOT:
            self.fullscreen()

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        # タイトル
        title_grp = Adw.PreferencesGroup()
        page.add(title_grp)

        title_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        title_box.set_margin_top(14)
        title_box.set_margin_bottom(14)
        title_box.set_margin_start(18)
        title_box.set_margin_end(18)

        title_label = Gtk.Label()
        title_label.set_markup("<span size='xx-large' weight='bold'>"
            + ("NgeOS へようこそ！" if IS_JA else "Welcome to NgeOS!")
            + "</span>")
        title_label.set_halign(Gtk.Align.START)
        title_box.append(title_label)

        sub_label = Gtk.Label(label=f"ver{NGEOS_VERSION} ({NGEOS_CODENAME}) — 次世代のイミュータブルOS" if IS_JA else f"ver{NGEOS_VERSION} ({NGEOS_CODENAME}) — Next-generation Immutable OS")
        sub_label.add_css_class("dim-label")
        sub_label.set_halign(Gtk.Align.START)
        title_box.append(sub_label)
        title_grp.add(title_box)

        # クイックアクション
        actions_group = Adw.PreferencesGroup()
        actions_group.set_title("クイックツール & システム操作" if IS_JA else "Quick Tools & System Actions")
        page.add(actions_group)

        actions = [
            ("コントロールパネルを開く" if IS_JA else "Open Control Panel",
             "全設定を一か所に統合したコントロールパネル" if IS_JA else "Unified settings hub",
             "preferences-system-symbolic",
             lambda: safe_popen(["/usr/local/bin/ngeos-control-panel"])),
            ("COSMIC ストアを開く" if IS_JA else "Open COSMIC Store",
             "アプリやSteamを検索・インストール" if IS_JA else "Search and install apps or Steam",
             "system-software-install-symbolic",
             lambda: safe_popen(["cosmic-store"])),
            ("COSMIC Tweaks を開く" if IS_JA else "Open COSMIC Tweaks",
             "パネル・フォント・アニメーション調整" if IS_JA else "Customize panel, fonts, animations",
             "preferences-desktop-tweaks-symbolic",
             lambda: safe_popen(["/usr/local/bin/ngeos-open-tweaks"])),
            ("タスクマネージャー" if IS_JA else "Task Manager",
             "プロセス・CPU／メモリ・サービスを管理" if IS_JA else "Manage processes, CPU/memory and services",
             "utilities-system-monitor-symbolic",
             lambda: safe_popen(["/usr/local/bin/ngeos-task-manager"])),
            ("NgeOS ファイル" if IS_JA else "NgeOS Files",
             "ファイルやフォルダの閲覧・検索・管理" if IS_JA else "Browse, search and manage files and folders",
             "system-file-manager-symbolic",
             lambda: safe_popen(["/usr/local/bin/ngeos-files"])),
            ("Debian アプリストア（Synaptic）" if IS_JA else "Debian App Store (Synaptic)",
             "apt パッケージを GUI で導入" if IS_JA else "Browse and install apt packages",
             "package-x-generic-symbolic",
             lambda: safe_popen(["/usr/local/bin/ngeos-debian-store"])),
            ("システム情報 (msinfo32 相当)" if IS_JA else "System Information (msinfo32)",
             "OS・CPU・メモリ・GPU・ネットワーク詳細" if IS_JA else "OS, CPU, memory, GPU, network details",
             "dialog-information-symbolic",
             lambda: safe_popen(["/usr/local/bin/ngeos-msinfo"])),
            ("NgeOS について (ngever)" if IS_JA else "About NgeOS (ngever)",
             "バージョン・ビルド情報を表示" if IS_JA else "Show version & build information",
             "help-about-symbolic",
             lambda: safe_popen(["/usr/local/bin/ngeos-ver"])),
            ("ダウンロードフォルダをウイルススキャン" if IS_JA else "Scan Downloads Folder (ClamAV)",
             "ClamAV でマルウェアチェック" if IS_JA else "Check downloaded files for malware",
             "security-high-symbolic",
             lambda: safe_popen(["cosmic-term", "-e", "bash", "-c",
                "echo '=== ClamAV スキャン開始 ==='; clamscan -r -i ~/Downloads; echo ''; read -p 'Enterキーで閉じます...'"])),
        ]

        for act_title, act_sub, icon_name, callback in actions:
            row = Adw.ActionRow()
            row.set_title(act_title)
            row.set_subtitle(act_sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, cb=callback: cb())
            actions_group.add(row)

        # ガイド
        guides_group = Adw.PreferencesGroup()
        guides_group.set_title("NgeOS 基本ガイド・免責事項" if IS_JA else "NgeOS Essential Guide & Disclaimer")
        page.add(guides_group)

        cards = [
            ("■ アプリの追加（コマンド不要）",
             "ストアを開いて自分好みのアプリを入れましょう。Debian アプリストア（Synaptic）や .deb ダブルクリック導入にも対応しています。"),
            ("■ Windows .exe アプリの利用",
             "exe も実行できます。NgeOS には ClamAV のリアルタイム保護が組み込まれているため、不審なファイルは自動で検知されます。それでも信頼できる配布元のファイルだけを使ってください。"),
            ("■ ネイティブアプリの実行・OS開発",
             "docker内でコンソールを立ち上げて実行できます。コンテナ設定からOSの作成ができます。"),
            ("■ ゲーム",
             "ストアには steam も存在しているため windows 用の一部のゲームをそのままプレイ可能です。"),
            ("■ 圧倒的な堅牢性（イミュータブル構造）",
             "本OSを破壊することは本当に難しいです。"),
            ("■ システムのアップデート方法",
             "設定アプリのアップデート画面、またはターミナルで次のコマンドを実行してください：\n\n    sudo rpm-ostree upgrade\n\n実行後、再起動すると新しい NgeOS イメージが反映されます。\n\nロールバック：\n\n    sudo rpm-ostree rollback\n\n→ 再起動。"),
            ("■ 免責事項",
             "debファイルや外部パッケージなどをインストールした場合のデータの損害については一切責任を問いません。"),
        ] if IS_JA else [
            ("■ Installing Apps (No Commands Needed)",
             "Open the Store and install your favorite apps. Debian apt packages via Synaptic or double-click .deb are also supported."),
            ("■ Using Windows .exe Apps",
             "Running .exe files is possible. ClamAV real-time protection is built in and detects suspicious files automatically. Still, only open files from sources you trust."),
            ("■ Native Apps & OS Building",
             "Launch a console inside Docker to run native Linux apps, and build custom OS images."),
            ("■ Gaming",
             "Steam is available in the Store, allowing many Windows games to run directly."),
            ("■ Rock-Solid Reliability (Immutable Design)",
             "Breaking this OS is truly difficult."),
            ("■ How to Update NgeOS",
             "Use the Update page in Settings, or run in a terminal:\n\n    sudo rpm-ostree upgrade\n\nThen reboot.\n\nTo roll back:\n\n    sudo rpm-ostree rollback\n\nthen reboot."),
            ("■ Disclaimer",
             "We assume no responsibility for any data loss or damage resulting from installing external packages."),
        ]

        for c_title, c_body in cards:
            card_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
            card_box.add_css_class("card")
            card_box.set_margin_bottom(12)
            inner = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
            inner.set_margin_top(14)
            inner.set_margin_bottom(14)
            inner.set_margin_start(18)
            inner.set_margin_end(18)
            card_box.append(inner)

            lbl_t = Gtk.Label()
            lbl_t.set_markup(f"<span size='large' weight='bold'>{GLib.markup_escape_text(c_title)}</span>")
            lbl_t.set_halign(Gtk.Align.START)
            lbl_t.set_wrap(True)
            inner.append(lbl_t)

            lbl_b = Gtk.Label(label=c_body)
            lbl_b.set_halign(Gtk.Align.START)
            lbl_b.set_wrap(True)
            lbl_b.set_xalign(0.0)
            inner.append(lbl_b)
            guides_group.add(card_box)

        # フッター
        footer_group = Adw.PreferencesGroup()
        page.add(footer_group)

        footer_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        footer_box.set_margin_top(8)
        footer_box.set_margin_bottom(8)
        footer_box.set_margin_start(18)
        footer_box.set_margin_end(18)

        if IS_FIRST_BOOT:
            note_label = Gtk.Label(label="※この画面は初回起動時のみ表示されます" if IS_JA else "* Shown only on first boot.")
            note_label.add_css_class("dim-label")
            note_label.set_wrap(True)
            note_label.set_halign(Gtk.Align.START)
            note_label.set_hexpand(True)
            footer_box.append(note_label)
        else:
            spacer = Gtk.Box()
            spacer.set_hexpand(True)
            footer_box.append(spacer)

        btn_close = Gtk.Button(label="デスクトップへ進む" if IS_JA else "Continue to Desktop")
        btn_close.add_css_class("suggested-action")
        btn_close.add_css_class("pill")
        btn_close.connect("clicked", lambda b: self.close())
        footer_box.append(btn_close)
        footer_group.add(footer_box)

        version_group = Adw.PreferencesGroup()
        page.add(version_group)
        version_label = Gtk.Label(label=f"NgeOS ver{NGEOS_VERSION} ({NGEOS_CODENAME}) — Fedora 44 / COSMIC")
        version_label.add_css_class("dim-label")
        version_label.set_halign(Gtk.Align.CENTER)
        version_label.set_margin_top(12)
        version_label.set_margin_bottom(24)
        version_group.add(version_label)

class NgeOSCenterApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.ControlCenter", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or NgeOSCenterWindow(application=self)
        win.present()

if __name__ == "__main__":
    NgeOSCenterApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-center

cat > /usr/share/applications/org.ngeos.ControlCenter.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Control & Guide
Name[ja]=NgeOS ガイド & コントロール
Comment=NgeOS setup guide, Debian store, and security tools
Comment[ja]=NgeOSの使い方ガイド・Debianストア・ウイルススキャン統合ツール
Exec=/usr/local/bin/ngeos-center
Icon=preferences-system
Terminal=false
Type=Application
Categories=System;Settings;Utility;
EOF
