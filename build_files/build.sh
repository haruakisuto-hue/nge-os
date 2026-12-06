#!/bin/bash
set -euo pipefail

# ==============================================================================
# NgeOS ver0.1.1 (Genesis) build.sh
# Fedora 44 bootc ベース / COSMIC デスクトップ / 日本語 / イミュータブル
# 全 24 アプリ統合完全版
# ==============================================================================

export LANG=C.UTF-8
export LC_ALL=C.UTF-8

# ==============================================================================
# 0. ロケール・タイムゾーン・キーボード
# ==============================================================================
dnf5 install -y \
    glibc-langpack-ja \
    langpacks-ja \
    google-noto-sans-cjk-fonts

cat > /etc/locale.conf << 'EOF'
LANG=ja_JP.UTF-8
LC_CTYPE=ja_JP.UTF-8
LC_NUMERIC=ja_JP.UTF-8
LC_TIME=ja_JP.UTF-8
LC_COLLATE=ja_JP.UTF-8
LC_MONETARY=ja_JP.UTF-8
LC_MESSAGES=ja_JP.UTF-8
LC_PAPER=ja_JP.UTF-8
LC_NAME=ja_JP.UTF-8
LC_ADDRESS=ja_JP.UTF-8
LC_TELEPHONE=ja_JP.UTF-8
LC_MEASUREMENT=ja_JP.UTF-8
LC_IDENTIFICATION=ja_JP.UTF-8
EOF

cat > /etc/vconsole.conf << 'EOF'
KEYMAP=jp106
EOF

ln -sf /usr/share/zoneinfo/Asia/Tokyo /etc/localtime
echo "Asia/Tokyo" > /etc/timezone

# ==============================================================================
# 1. OS 表示名・バージョンを NgeOS に設定（VERSION_ID は 44 のまま保持！）
# ==============================================================================
sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="NgeOS 0.1.1"/' /usr/lib/os-release
sed -i 's/^NAME=.*/NAME="NgeOS"/' /usr/lib/os-release
sed -i 's/^VERSION=.*/VERSION="0.1.1 (Genesis)"/' /usr/lib/os-release
sed -i 's/^VARIANT=.*/VARIANT="NgeOS"/' /usr/lib/os-release 2>/dev/null || echo 'VARIANT="NgeOS"' >> /usr/lib/os-release
sed -i 's/^VARIANT_ID=.*/VARIANT_ID=ngeos/' /usr/lib/os-release 2>/dev/null || echo 'VARIANT_ID=ngeos' >> /usr/lib/os-release

# VERSION_ID は 44 のまま（dnf/bootc が依存）— 変更しない！

# /etc/os-release がシンボリックリンクでない場合のみ同期
if [ -f /etc/os-release ] && [ ! -L /etc/os-release ]; then
    cp /usr/lib/os-release /etc/os-release
fi

# 独自バージョンファイル
echo "NgeOS 0.1.1" > /etc/ngeos-version
mkdir -p /usr/share/ngeos
cat > /usr/share/ngeos/version << 'EOF'
NGEOS_VERSION=0.1.1
NGEOS_CODENAME=Genesis
NGEOS_BASE=Fedora 44 (bootc)
NGEOS_DESKTOP=COSMIC
EOF

# ==============================================================================
# 2. bootc 必須 + COSMIC デスクトップ + GUI 基盤 + インストーラ
# ==============================================================================
dnf5 install -y \
    bubblewrap \
    greetd \
    cosmic-session \
    cosmic-comp \
    cosmic-panel \
    cosmic-applets \
    cosmic-app-library \
    cosmic-bg \
    cosmic-icon-theme \
    cosmic-launcher \
    cosmic-notifications \
    cosmic-osd \
    cosmic-settings \
    cosmic-settings-daemon \
    cosmic-greeter \
    cosmic-files \
    cosmic-term \
    cosmic-store \
    cosmic-initial-setup \
    kate \
    python3-gobject \
    gtk4 \
    libadwaita \
    xdg-desktop-portal \
    xdg-desktop-portal-gtk \
    xdg-desktop-portal-cosmic \
    gnome-keyring \
    gvfs-smb \
    NetworkManager-wifi \
    iwlwifi-mvm-firmware \
    bluez \
    bluez-tools \
    flatpak \
    polkit \
    desktop-file-utils \
    xdg-utils \
    xdg-user-dirs \
    imsettings \
    pipewire \
    pipewire-pulseaudio \
    wireplumber \
    gnome-disk-utility \
    file-roller \
    grub2-efi-x64 \
    grub2-efi-x64-modules \
    grub2-tools \
    grub2-tools-minimal \
    shim-x64 \
    efibootmgr \
    dosfstools \
    mtools \
    systemd-boot-unsigned

# COSMIC Tweaks（存在しない環境でもビルド継続）
dnf5 install -y --skip-broken cosmic-tweaks 2>/dev/null || \
    echo "[WARN] cosmic-tweaks not available, will fallback to cosmic-settings"

# ==============================================================================
# 3. 日本語入力（日本語ロケール時のみ自動起動）
# ==============================================================================
dnf5 install -y \
    fcitx5 \
    fcitx5-mozc \
    fcitx5-configtool

mkdir -p /etc/xdg/autostart
cat << 'EOF' > /etc/xdg/autostart/ngeos-fcitx5-jp.desktop
[Desktop Entry]
Name=Fcitx5 (Japanese Locale Only)
Comment=Start fcitx5 when user locale is Japanese
Exec=/usr/local/bin/ngeos-fcitx5-autostart
Type=Application
Categories=System;Utility;
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF

cat << 'EOF' > /usr/local/bin/ngeos-fcitx5-autostart
#!/bin/bash
# POSIX 準拠の優先順位: LC_ALL > LC_CTYPE > LANG
EFFECTIVE_LOCALE="${LC_ALL:-${LC_CTYPE:-${LANG:-}}}"
case "$EFFECTIVE_LOCALE" in
    ja_JP*|ja_*)
        if ! pgrep -x fcitx5 >/dev/null 2>&1; then
            exec fcitx5 -d --replace
        fi
        ;;
    *)
        exit 0
        ;;
esac
EOF
chmod +x /usr/local/bin/ngeos-fcitx5-autostart

cat > /etc/environment << 'EOF'
GTK_IM_MODULE=fcitx
QT_IM_MODULE=fcitx
XMODIFIERS=@im=fcitx
SDL_IM_MODULE=fcitx
INPUT_METHOD=fcitx
EOF

mkdir -p /etc/X11/xinit
cat > /etc/X11/xinit/xinputrc << 'EOF'
#!/bin/sh
export XMODIFIERS="@im=fcitx"
export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export SDL_IM_MODULE=fcitx
EOF
chmod +x /etc/X11/xinit/xinputrc

# ==============================================================================
# 4. Wine + winetricks（i686 は任意）
# ==============================================================================
dnf5 install -y \
    wine \
    winetricks \
    cabextract \
    samba-winbind-clients

# i686 はマルチリブ対応イメージのみ（失敗しても致命的ではない）
dnf5 install -y wine.i686 2>/dev/null || \
    echo "[WARN] wine.i686 unavailable — 32bit Windows apps may not work"

if [ -f /usr/share/doc/wine/wine.desktop ]; then
    cp /usr/share/doc/wine/wine.desktop /usr/share/applications/wine.desktop
elif [ ! -f /usr/share/applications/wine.desktop ]; then
    cat << 'EOF' > /usr/share/applications/wine.desktop
[Desktop Entry]
Name=Wine Windows Program Loader
Exec=wine start /unix %f
Type=Application
MimeType=application/x-ms-dos-executable;application/x-executable;application/x-msdownload;
NoDisplay=true
EOF
fi

cat << 'EOF' > /usr/share/applications/winecfg.desktop
[Desktop Entry]
Name=Wine Configuration
Name[ja]=Wine 設定
Comment=Configure Wine Windows compatibility environment
Comment[ja]=Windows互換環境（Wine）のバージョンやドライブ・表示設定を行います
Exec=winecfg
Icon=wine
Terminal=false
Type=Application
Categories=Settings;System;Utility;
EOF

update-desktop-database /usr/share/applications 2>/dev/null || true

mkdir -p /usr/share/wine/fonts
NOTO_REGULAR=$(find /usr/share/fonts -name "NotoSansCJK*Regular*" 2>/dev/null | head -n 1 || true)
NOTO_BOLD=$(find /usr/share/fonts -name "NotoSansCJK*Bold*" 2>/dev/null | head -n 1 || true)
[ -n "$NOTO_REGULAR" ] && ln -sf "$NOTO_REGULAR" "/usr/share/wine/fonts/$(basename "$NOTO_REGULAR")"
[ -n "$NOTO_BOLD" ] && ln -sf "$NOTO_BOLD" "/usr/share/wine/fonts/$(basename "$NOTO_BOLD")"

if [ -f /usr/share/wine/wine.inf ] && ! grep -q '^\[NgeOS.Fonts\]' /usr/share/wine/wine.inf; then
    cat >> /usr/share/wine/wine.inf << 'EOF'

[NgeOS.Fonts]
HKLM,Software\Wine\Fonts\Replacements,"MS UI Gothic",,"Noto Sans CJK JP"
HKLM,Software\Wine\Fonts\Replacements,"MS Gothic",,"Noto Sans CJK JP"
HKLM,Software\Wine\Fonts\Replacements,"ＭＳ ゴシック",,"Noto Sans CJK JP"
HKLM,Software\Wine\Fonts\Replacements,"ＭＳ Ｐゴシック",,"Noto Sans CJK JP"
HKLM,Software\Wine\Fonts\Replacements,"Meiryo",,"Noto Sans CJK JP"
HKLM,Software\Wine\Fonts\Replacements,"メイリオ",,"Noto Sans CJK JP"
EOF
fi

# ==============================================================================
# 5. ClamAV
# ==============================================================================
dnf5 install -y clamav clamav-freshclam
systemctl enable clamav-freshclam.service 2>/dev/null || true

# ==============================================================================
# 6. コンテナ開発基盤
# ==============================================================================
dnf5 install -y podman-docker distrobox git
systemctl enable podman.socket 2>/dev/null || true

# ==============================================================================
# 7. Flathub 有効化（オフライン時は初回起動時に再試行）
# ==============================================================================
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo 2>/dev/null || true
flatpak remote-modify --no-filter --enable flathub 2>/dev/null || true

# ==============================================================================
# 8. 専用アプリ①：NgeOS Control & Guide（ver0.1.1）
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-center
#!/usr/bin/env python3
import os
import sys
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio, GLib

IS_FIRST_BOOT = "--first-boot" in sys.argv
IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

class NgeOSCenterWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS ガイド & コントロール" if IS_JA else "NgeOS Control & Guide")
        self.set_default_size(1000, 740)

        if IS_FIRST_BOOT:
            self.fullscreen()

        main_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(main_box)
        main_box.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        main_box.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(900)
        clamp.set_margin_top(28)
        clamp.set_margin_bottom(36)
        clamp.set_margin_start(24)
        clamp.set_margin_end(24)
        scrolled.set_child(clamp)

        content_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=22)
        clamp.set_child(content_box)

        # タイトル
        title_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        title_label = Gtk.Label()
        title_label.set_markup(
            "<span size='xx-large' weight='bold'>NgeOS へようこそ！</span>"
            if IS_JA else
            "<span size='xx-large' weight='bold'>Welcome to NgeOS!</span>"
        )
        title_label.set_halign(Gtk.Align.START)
        title_box.append(title_label)

        sub_label = Gtk.Label(
            label="ver0.1.1 (Genesis) — 次世代のイミュータブルOS"
            if IS_JA else
            "ver0.1.1 (Genesis) — Next-generation Immutable OS"
        )
        sub_label.add_css_class("dim-label")
        sub_label.set_halign(Gtk.Align.START)
        title_box.append(sub_label)
        content_box.append(title_box)

        # クイックアクション
        actions_group = Adw.PreferencesGroup()
        actions_group.set_title("クイックツール & システム操作" if IS_JA else "Quick Tools & System Actions")
        content_box.append(actions_group)

        actions = [
            ("COSMIC ストアを開く" if IS_JA else "Open COSMIC Store",
             "コマンド不要でアプリやSteamを検索・インストール" if IS_JA else "Search and install apps or Steam without commands",
             "system-software-install-symbolic",
             lambda: subprocess.Popen(["cosmic-store"])),
            ("COSMIC Tweaks（外観・動作の微調整）を開く" if IS_JA else "Open COSMIC Tweaks",
             "パネル・フォント・アニメーション・ウィンドウ配置などを調整" if IS_JA else "Customize panel, fonts, animations, and window behavior",
             "preferences-desktop-tweaks-symbolic",
             lambda: subprocess.Popen(["/usr/local/bin/ngeos-open-tweaks"])),
            ("Debian アプリストア（Synaptic）を開く" if IS_JA else "Open Debian App Store (Synaptic)",
             "カテゴリ絞り込みや検索でDebianのaptアプリをGUI導入" if IS_JA else "Browse, filter, and install Debian apt packages via GUI",
             "package-x-generic-symbolic",
             lambda: subprocess.Popen(["/usr/local/bin/ngeos-debian-store"])),
            ("COSMIC システム設定を開く" if IS_JA else "Open System Settings",
             "Wi-Fi・Bluetooth・ディスプレイ・外観などのシステム設定" if IS_JA else "Configure Wi-Fi, Bluetooth, Display, and Appearance",
             "preferences-system-symbolic",
             lambda: subprocess.Popen(["cosmic-settings"])),
            ("システム情報（NgeOS 版 msinfo32）を表示" if IS_JA else "System Information (NgeOS msinfo32)",
             "OS・CPU・メモリ・ストレージ・ネットワークの詳細を一覧表示" if IS_JA else "Detailed OS, CPU, memory, storage, and network summary",
             "dialog-information-symbolic",
             lambda: subprocess.Popen(["/usr/local/bin/ngeos-msinfo"])),
            ("NgeOS のバージョン情報（ngever）を表示" if IS_JA else "About NgeOS (ngever)",
             "Windows の winver 相当。バージョン・ビルド・ライセンス情報を表示" if IS_JA else "Windows winver equivalent: version, build, and license info",
             "help-about-symbolic",
             lambda: subprocess.Popen(["/usr/local/bin/ngeos-ver"])),
            ("ダウンロードフォルダをウイルススキャン（ClamAV）" if IS_JA else "Scan Downloads Folder (ClamAV)",
             "入手したexeファイル等のマルウェアチェックを実行" if IS_JA else "Check downloaded exe files for malware",
             "security-high-symbolic",
             lambda: subprocess.Popen(["cosmic-term", "-e", "bash", "-c", "echo '=== ClamAV スキャン開始 ==='; clamscan -r -i ~/Downloads; echo ''; read -p 'Enterキーで閉じます...'"])),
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
        content_box.append(guides_group)

        cards = [
            ("■ アプリの追加（コマンド不要）",
             "ソフトウェアをインストールするときにコマンドを打つ必要はありません。\nストアを開いて自分好みのアプリを入れましょう。また、Debian アプリストア（Synaptic）からのカテゴリ検索や、ネットから落とした .deb ファイルのダブルクリック導入にも対応しています。"),
            ("■ いままでのアプリを使いたいですか？（Windows .exe）",
             "exeはあまりおすすめしませんが、どうしても使いたければネットから落としてきたexeファイルの一部を実行できます。ただし文字入力などに癖が残ることがあります。\n注意：リアルタイム監視型のセキュリティソフトは導入されていないため、ウイルスがexeファイルから混入する可能性があります。なるべく怪しいファイルは開かないようにしてください。"),
            ("■ ネイティブのみのアプリの実行・OS開発",
             "docker内でコンソールを立ち上げて実行できます。コンテナ設定からOSの作成ができます。"),
            ("■ ゲームが遊びたいですか？",
             "ストアにはsteamも存在しているためwindows用の一部のゲームをそのままプレイすることができます。"),
            ("■ 圧倒的な堅牢性と安全性（イミュータブル構造）",
             "本OSを破壊することは本当に難しいです。外部のPCからなにかファイルをいじる、またはこのPCを物理的に破壊しない限り壊すことはできません。"),
            ("■ システムのアップデート方法",
             "ターミナルで次のコマンドを実行してください：\n\n    sudo rpm-ostree upgrade\n\n実行後、再起動すると新しい NgeOS イメージが反映されます。\nGUI から行いたい場合は「NgeOS アップデート画面」または「システム更新 & 状態管理」を開いてください。\n\nロールバックしたい場合は：\n\n    sudo rpm-ostree rollback\n\nを実行後、再起動してください。"),
            ("■ 免責事項",
             "debファイルや外部パッケージなどをインストールした場合のデータの損害については一切責任を問いません。また、OSやアプリのアップデート時の不具合についても一切責任を取りません。"),
        ] if IS_JA else [
            ("■ Installing Apps (No Commands Needed)",
             "You don't need to type commands to install software.\nOpen the Store and install your favorite apps. You can also browse Debian apt packages via Synaptic or double-click downloaded .deb files."),
            ("■ Want to use your existing apps? (Windows .exe)",
             "Running .exe files is generally not recommended, but if you really need to, you can run some exe files downloaded from the web. However, some quirks may remain, such as with text input.\nNote: Real-time antivirus protection is not active, so viruses could enter through exe files. Avoid opening suspicious files."),
            ("■ Running Native-Only Apps & Building OS",
             "You can launch a console inside Docker to run native Linux apps, and build custom OS images from container configurations."),
            ("■ Want to play games?",
             "Steam is also available in the Store, allowing you to play many Windows games directly."),
            ("■ Rock-Solid Reliability (Immutable Design)",
             "Breaking this OS is truly difficult. Unless files are modified from an external PC or the hardware is physically damaged, the system cannot be broken."),
            ("■ How to Update NgeOS",
             "Run the following command in a terminal:\n\n    sudo rpm-ostree upgrade\n\nThen reboot to apply the new NgeOS image.\nTo update via GUI, open 'NgeOS Update Screen' or 'System & Update Manager'.\n\nTo roll back:\n\n    sudo rpm-ostree rollback\n\nthen reboot."),
            ("■ Disclaimer",
             "We assume no responsibility for any data loss or damage resulting from installing .deb files or external packages, nor for any issues caused during system or application updates."),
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
        footer_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        footer_box.set_margin_top(8)
        content_box.append(footer_box)

        if IS_FIRST_BOOT:
            note_label = Gtk.Label(
                label="※この画面は初回起動時のみ表示されます（次回以降はアプリ一覧からいつでも開けます）"
                if IS_JA else
                "* Shown only on first boot (reopenable from app menu)."
            )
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

        # バージョン表記（ver0.1.1）
        version_label = Gtk.Label(
            label="NgeOS ver0.1.1 (Genesis) — Fedora 44 / COSMIC"
        )
        version_label.add_css_class("dim-label")
        version_label.set_halign(Gtk.Align.CENTER)
        version_label.set_margin_top(12)
        content_box.append(version_label)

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

cat << 'EOF' > /usr/share/applications/org.ngeos.ControlCenter.desktop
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

# ==============================================================================
# 9. 専用アプリ②：Debian アプリストア
# ==============================================================================
cat << 'EOF' > /usr/local/bin/ngeos-debian-store
#!/bin/bash
cosmic-term -e bash -c '
echo "===================================================="
echo "  NgeOS Debian アプリストア (Synaptic)"
echo "===================================================="
if ! distrobox list 2>/dev/null | grep -q "ngeos-deb"; then
    echo "初回セットアップ：Debian 環境と Synaptic を構築しています（数分）..."
    distrobox create -i debian:latest -n ngeos-deb -Y
    distrobox enter ngeos-deb -- sudo apt-get update
    distrobox enter ngeos-deb -- sudo apt-get install -y synaptic fonts-noto-cjk
fi
echo "Synaptic を起動しています..."
distrobox enter ngeos-deb -- sudo synaptic
echo ""
echo "新規アプリをデスクトップ一覧へ同期中..."
distrobox enter ngeos-deb -- bash -c '\''
    for app in /usr/share/applications/*.desktop; do
        [ -e "$app" ] || continue
        base="$(basename "$app" .desktop)"
        [ "$base" = "synaptic" ] && continue
        distrobox-export --app "$base" 2>/dev/null || true
    done
'\''
echo "完了しました。"
sleep 2
'
EOF
chmod +x /usr/local/bin/ngeos-debian-store

cat << 'EOF' > /usr/share/applications/org.ngeos.DebianStore.desktop
[Desktop Entry]
Name=Debian App Store (Synaptic)
Name[ja]=Debian アプリストア (Synaptic)
Comment=Browse and install Debian apt packages via GUI
Comment[ja]=カテゴリ絞り込みや検索でDebianのaptアプリをGUI導入・自動登録します
Exec=/usr/local/bin/ngeos-debian-store
Icon=system-software-install
Terminal=false
Type=Application
Categories=System;PackageManager;
EOF

# ==============================================================================
# 10. 専用アプリ③：NgeOS DEB Installer
# ==============================================================================
cat << 'EOF' > /usr/local/bin/ngeos-deb-installer
#!/bin/bash
DEB_FILE="$(realpath "$1")"
[ -f "$DEB_FILE" ] || exit 1
cosmic-term -e bash -c '
DEB_PATH="$1"
echo "=== NgeOS DEB インストーラー ==="
echo "対象: $(basename "$DEB_PATH")"
if ! distrobox list 2>/dev/null | grep -q "ngeos-deb"; then
    distrobox create -i debian:latest -n ngeos-deb -Y
    distrobox enter ngeos-deb -- sudo apt-get update
    distrobox enter ngeos-deb -- sudo apt-get install -y synaptic fonts-noto-cjk
fi
distrobox enter ngeos-deb -- sudo apt-get update
distrobox enter ngeos-deb -- sudo apt-get install -y "$DEB_PATH"
distrobox enter ngeos-deb -- bash -c '\''
    for app in /usr/share/applications/*.desktop; do
        [ -e "$app" ] || continue
        base="$(basename "$app" .desktop)"
        [ "$base" = "synaptic" ] && continue
        distrobox-export --app "$base" 2>/dev/null || true
    done
'\''
echo "完了しました！"
read -p "Enterキーで閉じます..."
' _ "$DEB_FILE"
EOF
chmod +x /usr/local/bin/ngeos-deb-installer

cat << 'EOF' > /usr/share/applications/ngeos-deb-installer.desktop
[Desktop Entry]
Name=NgeOS DEB Package Installer
Name[ja]=NgeOS DEB インストーラー
Comment=Install Debian (.deb) packages automatically via container
Exec=/usr/local/bin/ngeos-deb-installer %f
Icon=package-x-generic
Terminal=false
Type=Application
MimeType=application/vnd.debian.binary-package;application/x-deb;
NoDisplay=true
EOF

update-desktop-database /usr/share/applications 2>/dev/null || true

# ==============================================================================
# 11. 初回起動ウィザード
# ==============================================================================
cat << 'EOF' > /usr/local/bin/ngeos-first-boot
#!/bin/bash
set +e
DONE_FLAG="$HOME/.config/ngeos-first-boot-done"
[ -f "$DONE_FLAG" ] && exit 0

mkdir -p "$HOME/.config"

WALLPAPER=""
for ext in png jpg jpeg webp; do
    if [ -f "/usr/share/backgrounds/ngeos/default.$ext" ]; then
        WALLPAPER="/usr/share/backgrounds/ngeos/default.$ext"
        break
    fi
done

if [ -n "$WALLPAPER" ]; then
    mkdir -p "$HOME/.config/cosmic/com.system76.CosmicBackground/v1"
    cat > "$HOME/.config/cosmic/com.system76.CosmicBackground/v1/all" << BG_EOF
(
    output: "all",
    source: Path("${WALLPAPER}"),
    filter_by_theme: true,
    rotation_frequency: 300,
    filter_method: Lanczos,
    scaling_mode: Zoom,
    sampling_method: Alphanumeric,
)
BG_EOF
fi

flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo 2>/dev/null || true

/usr/local/bin/ngeos-center --first-boot
RC=$?
if [ $RC -eq 0 ] || [ $RC -eq 130 ] || [ $RC -eq 143 ]; then
    touch "$DONE_FLAG"
fi
exit 0
EOF
chmod +x /usr/local/bin/ngeos-first-boot

cat << 'EOF' > /etc/xdg/autostart/ngeos-welcome.desktop
[Desktop Entry]
Name=NgeOS Welcome
Exec=/usr/local/bin/ngeos-first-boot
Type=Application
X-COSMIC-OnlyShowIn=COSMIC
EOF

# ==============================================================================
# 12. OOBE（初回ユーザー作成）
# ==============================================================================
cat << 'EOF' > /etc/systemd/system/ngeos-oobe.service
[Unit]
Description=NgeOS Out-Of-Box Experience (User Creation Setup)
Before=greetd.service
ConditionFirstBoot=yes

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'if /usr/bin/cosmic-initial-setup --help 2>&1 | grep -q -- "--oem"; then exec /usr/bin/cosmic-initial-setup --oem; else exec /usr/bin/cosmic-initial-setup; fi'
RemainAfterExit=yes
StandardInput=tty
StandardOutput=tty
TTYPath=/dev/tty1

[Install]
WantedBy=graphical.target
EOF

# ==============================================================================
# 13. greetd / systemd 有効化
# ==============================================================================
mkdir -p /etc/greetd
if [ ! -f /etc/greetd/config.toml ]; then
    cat > /etc/greetd/config.toml << 'EOF'
[terminal]
vt = 1

[default_session]
command = "cosmic-greeter"
user = "greetd"
EOF
fi

systemctl enable ngeos-oobe.service 2>/dev/null || true
systemctl enable greetd.service 2>/dev/null || systemctl enable cosmic-greeter.service 2>/dev/null || true
systemctl enable bluetooth.service 2>/dev/null || true
systemctl enable bootc-fetch-apply-updates.timer 2>/dev/null || true
systemctl set-default graphical.target

# ==============================================================================
# 14. 起動高速化
# ==============================================================================
systemctl disable NetworkManager-wait-online.service 2>/dev/null || true

# ==============================================================================
# 15. 専用アプリ④：NgeOS システム更新 & ロールバック管理
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-system-manager
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

def run_in_term(cmd_str):
    subprocess.Popen(["cosmic-term", "-e", "bash", "-c",
                      f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"])

class SystemManagerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS システム更新 & 状態管理" if IS_JA else "NgeOS System & Update Manager")
        self.set_default_size(760, 560)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(24)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        clamp.set_child(box)

        grp_ops = Adw.PreferencesGroup()
        grp_ops.set_title("システム操作" if IS_JA else "System Operations")
        box.append(grp_ops)

        items = [
            ("現在のデプロイ状態を表示（rpm-ostree status）" if IS_JA else "Show Deployment Status (rpm-ostree status)",
             "適用中イメージ・ステージング状態・履歴を確認します" if IS_JA else "Inspect active and staged deployments",
             "dialog-information-symbolic",
             "if command -v rpm-ostree >/dev/null 2>&1; then rpm-ostree status; else bootc status 2>/dev/null || echo 'bootc/rpm-ostree 未検出'; fi"),
            ("システムアップデートを取得・適用（sudo rpm-ostree upgrade）" if IS_JA else "Fetch & Apply System Updates (sudo rpm-ostree upgrade)",
             "新しいOSイメージを取得します（次回再起動で反映）" if IS_JA else "Fetch the latest OS image (applies on next reboot)",
             "software-update-available-symbolic",
             "if command -v rpm-ostree >/dev/null 2>&1; then pkexec rpm-ostree upgrade; else pkexec bootc upgrade; fi"),
            ("ロールバック手順・履歴の確認" if IS_JA else "Rollback Information & Status",
             "アップデート後に不具合が出た場合の戻し方を確認します" if IS_JA else "Check how to revert to the previous deployment",
             "edit-undo-symbolic",
             "if command -v rpm-ostree >/dev/null 2>&1; then rpm-ostree status; echo ''; echo '--- ロールバック ---'; echo 'sudo rpm-ostree rollback を実行後、再起動してください。'; else bootc status; echo ''; echo '--- ロールバック ---'; echo 'sudo bootc rollback を実行後、再起動してください。'; fi"),
            ("Flatpak アプリを一括更新" if IS_JA else "Update All Flatpak Apps",
             "Flathub 等からインストールしたアプリを最新化します" if IS_JA else "Update all installed Flatpak applications",
             "system-software-update-symbolic", "flatpak update -y"),
        ]

        for title, sub, icon_name, cmd in items:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, c=cmd: run_in_term(c))
            grp_ops.add(row)

class SystemManagerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.SystemManager", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or SystemManagerWindow(application=self)
        win.present()

if __name__ == "__main__":
    SystemManagerApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-system-manager

cat << 'EOF' > /usr/share/applications/org.ngeos.SystemManager.desktop
[Desktop Entry]
Name=NgeOS System & Update Manager
Name[ja]=NgeOS システム更新 & 状態管理
Comment=Check rpm-ostree status, apply system updates, and update Flatpaks
Comment[ja]=rpm-ostree状態確認・システム更新・Flatpak一括更新を行います
Exec=/usr/local/bin/ngeos-system-manager
Icon=system-software-update
Terminal=false
Type=Application
Categories=System;Settings;
EOF

# ==============================================================================
# 16. 専用アプリ⑤：NgeOS Wine プレフィックス管理
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-wine-manager
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")
BASE_DIR = os.path.expanduser("~/.local/share/ngeos-wine-prefixes")

def launch_term(cmd):
    subprocess.Popen(["cosmic-term", "-e", "bash", "-c",
                      f"{cmd}; echo ''; read -p 'Enterキーで閉じます...'"])

class WineManagerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS Wine プレフィックス管理" if IS_JA else "NgeOS Wine Prefix Manager")
        self.set_default_size(760, 560)
        os.makedirs(BASE_DIR, exist_ok=True)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(24)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        clamp.set_child(box)

        self.entry_name = Adw.EntryRow()
        self.entry_name.set_title("プレフィックス名（例: default, jp-app, game）" if IS_JA else "Prefix Name")
        self.entry_name.set_text("default")
        grp_input = Adw.PreferencesGroup()
        grp_input.set_title("対象プレフィックス指定" if IS_JA else "Target Prefix")
        grp_input.add(self.entry_name)
        box.append(grp_input)

        grp_act = Adw.PreferencesGroup()
        grp_act.set_title("Wine 操作メニュー" if IS_JA else "Wine Actions")
        box.append(grp_act)

        actions = [
            ("プレフィックス初期化・作成" if IS_JA else "Initialize / Create Prefix",
             "指定した名前の Wine 環境を作成します" if IS_JA else "Create the selected Wine prefix",
             "folder-new-symbolic",
             lambda p: f"mkdir -p '{p}' && WINEPREFIX='{p}' wineboot -u"),
            ("Wine 設定（winecfg）を開く" if IS_JA else "Open Wine Configuration",
             "Windows バージョンや画面 DPI を設定" if IS_JA else "Configure Windows version and graphics",
             "preferences-system-symbolic",
             lambda p: f"mkdir -p '{p}' && WINEPREFIX='{p}' winecfg"),
            ("Winetricks を開く" if IS_JA else "Open Winetricks",
             "ランタイムやフォント・コンポーネントを追加" if IS_JA else "Install Windows runtimes, fonts, components",
             "system-software-install-symbolic",
             lambda p: f"mkdir -p '{p}' && WINEPREFIX='{p}' winetricks"),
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

cat << 'EOF' > /usr/share/applications/org.ngeos.WineManager.desktop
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

# ==============================================================================
# 17. 専用アプリ⑥：NgeOS システム診断
# ==============================================================================
cat << 'EOF' > /usr/local/bin/ngeos-doctor
#!/bin/bash
cosmic-term -e bash -c '
echo "===================================================="
echo "  NgeOS システム診断レポート"
echo "===================================================="
echo ""
echo "[1] OS / カーネル情報"
grep -E "^(NAME|PRETTY_NAME|VERSION)=" /etc/os-release || true
uname -r
echo ""
echo "[2] メモリ & ディスク空き容量"
free -h | head -n 2
df -h / /var /home 2>/dev/null | awk "NR==1 || /\/$/ || /\/var$/ || /\/home$/"
echo ""
echo "[3] ネットワーク疎通確認"
if ping -c 1 -W 2 1.1.1.1 >/dev/null 2>&1; then
    echo "  インターネット接続: OK"
else
    echo "  インターネット接続: 確認不可"
fi
echo ""
echo "[4] Flatpak / Podman / Distrobox / ClamAV 状態"
echo "  Flatpak remotes: $(flatpak remotes 2>/dev/null | tr "\n" " " | xargs)"
systemctl is-active podman.socket >/dev/null 2>&1 && echo "  podman.socket: active" || echo "  podman.socket: inactive"
systemctl is-active clamav-freshclam.service >/dev/null 2>&1 && echo "  clamav-freshclam: active" || echo "  clamav-freshclam: inactive"
echo "  Distrobox containers: $(distrobox list --no-color 2>/dev/null | tail -n +2 | awk -F"|" "{print \$2}" | xargs)"
echo ""
read -p "Enterキーで閉じます..."
'
EOF
chmod +x /usr/local/bin/ngeos-doctor

cat << 'EOF' > /usr/share/applications/org.ngeos.Doctor.desktop
[Desktop Entry]
Name=NgeOS System Doctor
Name[ja]=NgeOS システム診断
Comment=Run health and environment diagnostics for NgeOS
Comment[ja]=ネットワーク・ストレージ・コンテナ・セキュリティの状態を診断します
Exec=/usr/local/bin/ngeos-doctor
Icon=utilities-system-monitor
Terminal=false
Type=Application
Categories=System;Utility;
EOF

# ==============================================================================
# 18. ClamAV 定期スキャン
# ==============================================================================
cat << 'EOF' > /usr/local/bin/ngeos-scheduled-scan
#!/bin/bash
LOG_DIR="/var/log/ngeos-clamav"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/scan-$(date +%Y%m%d).log"
{
    echo "=== NgeOS Scheduled ClamAV Scan ($(date)) ==="
    clamscan -r -i /home --exclude-dir='^/home/[^/]+/\.cache' || true
} >> "$LOG_FILE" 2>&1
find "$LOG_DIR" -name "scan-*.log" -mtime +30 -delete 2>/dev/null || true
EOF
chmod +x /usr/local/bin/ngeos-scheduled-scan

cat << 'EOF' > /etc/systemd/system/ngeos-clamscan.service
[Unit]
Description=NgeOS Scheduled ClamAV Home Scan
After=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/ngeos-scheduled-scan
EOF

cat << 'EOF' > /etc/systemd/system/ngeos-clamscan.timer
[Unit]
Description=Run NgeOS ClamAV Scan Daily

[Timer]
OnCalendar=daily
RandomizedDelaySec=30m
Persistent=true

[Install]
WantedBy=timers.target
EOF

systemctl enable ngeos-clamscan.timer 2>/dev/null || true

# ==============================================================================
# 19. Distrobox 環境プリセット
# ==============================================================================
cat << 'EOF' > /usr/local/bin/ngeos-box-setup
#!/bin/bash
cosmic-term -e bash -c '
echo "===================================================="
echo "  NgeOS Distrobox 環境プリセット作成ツール"
echo "===================================================="
echo "1) Ubuntu LTS (ngeos-ubuntu)"
echo "2) Fedora (ngeos-fedora)"
echo "3) Arch Linux (ngeos-arch)"
echo "4) 既存コンテナ一覧を表示"
echo "0) 終了"
read -p "番号を選択: " choice
case "$choice" in
    1) distrobox create -i docker.io/library/ubuntu:latest -n ngeos-ubuntu -Y ;;
    2) distrobox create -i registry.fedoraproject.org/fedora:latest -n ngeos-fedora -Y ;;
    3) distrobox create -i docker.io/library/archlinux:latest -n ngeos-arch -Y ;;
    4) distrobox list ;;
    *) exit 0 ;;
esac
read -p "Enterキーで閉じます..."
'
EOF
chmod +x /usr/local/bin/ngeos-box-setup

cat << 'EOF' > /usr/share/applications/org.ngeos.BoxSetup.desktop
[Desktop Entry]
Name=NgeOS Distrobox Presets
Name[ja]=NgeOS コンテナ環境作成
Comment=Create Ubuntu, Fedora, or Arch Distrobox environments
Comment[ja]=Ubuntu・Fedora・Arch などの開発/検証コンテナを簡単に作成します
Exec=/usr/local/bin/ngeos-box-setup
Icon=utilities-terminal
Terminal=false
Type=Application
Categories=Development;System;
EOF

# ==============================================================================
# 20. 専用アプリ⑦：NgeOS 統合ハブ Pro
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-center-pro
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

class NgeOSProWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS 統合ハブ Pro" if IS_JA else "NgeOS Control Hub Pro")
        self.set_default_size(820, 660)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(760)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(24)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        clamp.set_child(box)

        grp = Adw.PreferencesGroup()
        grp.set_title("NgeOS 拡張ツール一覧" if IS_JA else "NgeOS Extended Tools")
        box.append(grp)

        tools = [
            ("基本ガイド & コントロール (ngeos-center)" if IS_JA else "Basic Guide & Control (ngeos-center)",
             "従来のウェルカム画面・基本ガイドを開きます" if IS_JA else "Open the standard NgeOS guide",
             "help-about-symbolic", ["/usr/local/bin/ngeos-center"]),
            ("システム更新 & 状態管理" if IS_JA else "System & Update Manager",
             "rpm-ostree の状態確認・システム更新・Flatpak 一括更新" if IS_JA else "Check rpm-ostree status, apply updates, update Flatpaks",
             "system-software-update-symbolic", ["/usr/local/bin/ngeos-system-manager"]),
            ("Wine プレフィックス管理" if IS_JA else "Wine Prefix Manager",
             "用途別 Wine 環境の作成・winecfg・winetricks・バックアップ" if IS_JA else "Manage Wine prefixes, winecfg, winetricks, backups",
             "application-x-ms-dos-executable-symbolic", ["/usr/local/bin/ngeos-wine-manager"]),
            ("システム診断 (NgeOS Doctor)" if IS_JA else "System Doctor",
             "ネットワーク・容量・コンテナ・セキュリティの一括診断" if IS_JA else "Run diagnostics for network, storage, containers, security",
             "utilities-system-monitor-symbolic", ["/usr/local/bin/ngeos-doctor"]),
            ("コンテナ環境作成 (Ubuntu / Fedora / Arch)" if IS_JA else "Distrobox Presets",
             "用途別の Distrobox 環境を素早く作成" if IS_JA else "Create Ubuntu, Fedora, or Arch Distrobox containers",
             "utilities-terminal-symbolic", ["/usr/local/bin/ngeos-box-setup"]),
            ("作業セット & ディスプレイ確認" if IS_JA else "Workspace & Display Helper",
             "作業セット一括起動・解像度/リフレッシュレート変更" if IS_JA else "Launch workspace sets & switch display modes",
             "video-display-symbolic", ["/usr/local/bin/ngeos-window-helper"]),
            ("COSMIC Tweaks（外観・動作の微調整）" if IS_JA else "COSMIC Tweaks",
             "パネル・フォント・アニメーション等の微調整" if IS_JA else "Customize panel, fonts, animations",
             "preferences-desktop-tweaks-symbolic", ["/usr/local/bin/ngeos-open-tweaks"]),
            ("システム情報 (msinfo32 相当)" if IS_JA else "System Information (msinfo32)",
             "OS・CPU・メモリ・GPU・ネットワーク詳細" if IS_JA else "OS, CPU, memory, GPU, network details",
             "dialog-information-symbolic", ["/usr/local/bin/ngeos-msinfo"]),
            ("NgeOS について (ngever)" if IS_JA else "About NgeOS (ngever)",
             "バージョン・ビルド情報を表示" if IS_JA else "Show version & build information",
             "help-about-symbolic", ["/usr/local/bin/ngeos-ver"]),
        ]

        for title, sub, icon_name, cmd in tools:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, c=cmd: subprocess.Popen(c))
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

cat << 'EOF' > /usr/share/applications/org.ngeos.ControlHubPro.desktop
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

# ==============================================================================
# 21. 専用アプリ⑧：NgeOS テーマカラー設定
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-theme-manager
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio, Gdk

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")
COSMIC_THEME_DIR = os.path.expanduser("~/.config/cosmic")
GTK4_DIR = os.path.expanduser("~/.config/gtk-4.0")
GTK3_DIR = os.path.expanduser("~/.config/gtk-3.0")

PRESETS = [
    ("NgeOS Blue", "青（デフォルト系）", "#2563EB"),
    ("Emerald Green", "エメラルドグリーン", "#10B981"),
    ("Amber Gold", "アンバーゴールド", "#F59E0B"),
    ("Rose Crimson", "ローズクリムゾン", "#E11D48"),
    ("Cosmic Violet", "バイオレット", "#8B5CF6"),
    ("Nordic Teal", "ティール", "#0D9488"),
]

def hex_to_rgba_tuple(hex_str):
    h = hex_str.strip().lstrip("#")
    if len(h) == 3:
        h = "".join(c * 2 for c in h)
    if len(h) != 6:
        return None
    try:
        return (int(h[0:2], 16) / 255.0, int(h[2:4], 16) / 255.0, int(h[4:6], 16) / 255.0)
    except ValueError:
        return None

def apply_theme_settings(mode_key, hex_color):
    rgb = hex_to_rgba_tuple(hex_color) or (0.145, 0.388, 0.922)
    r, g, b = rgb
    clean_hex = "#{:02X}{:02X}{:02X}".format(int(r * 255), int(g * 255), int(b * 255))

    style_mgr = Adw.StyleManager.get_default()
    if mode_key == "dark":
        style_mgr.set_color_scheme(Adw.ColorScheme.FORCE_DARK)
    elif mode_key == "light":
        style_mgr.set_color_scheme(Adw.ColorScheme.FORCE_LIGHT)
    else:
        style_mgr.set_color_scheme(Adw.ColorScheme.DEFAULT)

    os.makedirs(GTK4_DIR, exist_ok=True)
    os.makedirs(GTK3_DIR, exist_ok=True)

    css_content = f"""/* NgeOS Theme Color */
@define-color accent_bg_color {clean_hex};
@define-color accent_color {clean_hex};
@define-color ngeos_accent {clean_hex};

button.suggested-action {{
    background-color: {clean_hex};
    color: #ffffff;
}}
"""
    for target_dir in (GTK4_DIR, GTK3_DIR):
        with open(os.path.join(target_dir, "ngeos-theme.css"), "w", encoding="utf-8") as f:
            f.write(css_content)
        gtk_css_path = os.path.join(target_dir, "gtk.css")
        import_line = '@import url("ngeos-theme.css");\n'
        existing = ""
        if os.path.exists(gtk_css_path):
            with open(gtk_css_path, "r", encoding="utf-8") as f:
                existing = f.read()
        if import_line.strip() not in existing:
            with open(gtk_css_path, "w", encoding="utf-8") as f:
                f.write(import_line + existing)

    is_dark = (mode_key == "dark")
    theme_subdir = "ComSystem76CosmicThemeDark" if is_dark else "ComSystem76CosmicThemeLight"
    cosmic_target = os.path.join(COSMIC_THEME_DIR, theme_subdir, "v1")
    os.makedirs(cosmic_target, exist_ok=True)

    mode_dir = os.path.join(COSMIC_THEME_DIR, "com.system76.CosmicTheme.Mode", "v1")
    os.makedirs(mode_dir, exist_ok=True)
    with open(os.path.join(mode_dir, "is_dark"), "w", encoding="utf-8") as f:
        f.write("true\n" if is_dark else "false\n")

    accent_ron = f"""(
    custom_accent: Some(Rgb((
        {r:.4f},
        {g:.4f},
        {b:.4f},
    ))),
)
"""
    with open(os.path.join(cosmic_target, "ngeos_accent.ron"), "w", encoding="utf-8") as f:
        f.write(accent_ron)

    with open(os.path.expanduser("~/.config/ngeos-theme.conf"), "w", encoding="utf-8") as f:
        f.write(f"MODE={mode_key}\nACCENT={clean_hex}\n")

    return clean_hex

class ThemeManagerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS テーマカラー設定" if IS_JA else "NgeOS Theme & Color Settings")
        self.set_default_size(760, 620)

        self.selected_mode = "dark"
        self.current_hex = "#2563EB"

        cfg = os.path.expanduser("~/.config/ngeos-theme.conf")
        if os.path.exists(cfg):
            with open(cfg, "r", encoding="utf-8") as f:
                for line in f:
                    if line.startswith("MODE="):
                        self.selected_mode = line.strip().split("=", 1)[1]
                    elif line.startswith("ACCENT="):
                        self.current_hex = line.strip().split("=", 1)[1]

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        grp_mode = Adw.PreferencesGroup()
        grp_mode.set_title("カラーモード（ダーク / ライト）" if IS_JA else "Color Mode")
        box.append(grp_mode)

        mode_row = Adw.ComboRow()
        mode_row.set_title("表示モード" if IS_JA else "Appearance Mode")
        modes_model = Gtk.StringList.new(
            ["ダーク (Dark)", "ライト (Light)", "システム既定 (Default)"]
            if IS_JA else ["Dark", "Light", "System Default"]
        )
        mode_row.set_model(modes_model)
        idx_map = {"dark": 0, "light": 1, "default": 2}
        mode_row.set_selected(idx_map.get(self.selected_mode, 0))
        mode_row.connect("notify::selected", self._on_mode_changed)
        grp_mode.add(mode_row)

        grp_presets = Adw.PreferencesGroup()
        grp_presets.set_title("プリセットテーマカラー" if IS_JA else "Preset Theme Colors")
        box.append(grp_presets)

        for en_name, ja_name, hex_val in PRESETS:
            row = Adw.ActionRow()
            row.set_title(f"{ja_name} ({en_name})" if IS_JA else en_name)
            row.set_subtitle(hex_val)
            row.set_activatable(True)

            swatch = Gtk.DrawingArea()
            swatch.set_size_request(28, 28)
            swatch.set_valign(Gtk.Align.CENTER)
            rgba = Gdk.RGBA()
            rgba.parse(hex_val)
            swatch.set_draw_func(lambda area, cr, w, h, c=rgba: (
                cr.set_source_rgba(c.red, c.green, c.blue, 1.0),
                cr.rectangle(0, 0, w, h),
                cr.fill()
            ))
            row.add_prefix(swatch)

            btn_apply = Gtk.Button(label="適用" if IS_JA else "Apply")
            btn_apply.set_valign(Gtk.Align.CENTER)
            btn_apply.connect("clicked", lambda b, hv=hex_val: self._apply_hex(hv))
            row.add_suffix(btn_apply)
            row.connect("activated", lambda r, hv=hex_val: self._apply_hex(hv))
            grp_presets.add(row)

        grp_custom = Adw.PreferencesGroup()
        grp_custom.set_title("カスタムカラー（HEXコード）" if IS_JA else "Custom Color (HEX)")
        box.append(grp_custom)

        self.hex_entry = Adw.EntryRow()
        self.hex_entry.set_title("16進カラーコード（例: #2563EB）" if IS_JA else "HEX Color")
        self.hex_entry.set_text(self.current_hex)
        grp_custom.add(self.hex_entry)

        btn_custom = Gtk.Button(label="カスタムカラーを適用" if IS_JA else "Apply Custom Color")
        btn_custom.add_css_class("suggested-action")
        btn_custom.add_css_class("pill")
        btn_custom.set_halign(Gtk.Align.END)
        btn_custom.connect("clicked", lambda b: self._apply_hex(self.hex_entry.get_text()))
        box.append(btn_custom)

        self.status_lbl = Gtk.Label(
            label=f"現在: {self.selected_mode} / {self.current_hex}"
        )
        self.status_lbl.add_css_class("dim-label")
        self.status_lbl.set_halign(Gtk.Align.START)
        box.append(self.status_lbl)

    def _on_mode_changed(self, row, _pspec):
        rev = {0: "dark", 1: "light", 2: "default"}
        self.selected_mode = rev.get(row.get_selected(), "dark")

    def _apply_hex(self, raw_hex):
        if not hex_to_rgba_tuple(raw_hex):
            self.status_lbl.set_text(
                "無効なカラーコードです（#RRGGBB 形式）"
                if IS_JA else "Invalid HEX color"
            )
            return
        applied = apply_theme_settings(self.selected_mode, raw_hex)
        self.current_hex = applied
        self.hex_entry.set_text(applied)
        self.status_lbl.set_text(
            f"適用しました: {self.selected_mode} / {applied}"
            if IS_JA else f"Applied: {self.selected_mode} / {applied}"
        )

class ThemeManagerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.ThemeManager", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or ThemeManagerWindow(application=self)
        win.present()

if __name__ == "__main__":
    ThemeManagerApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-theme-manager

cat << 'EOF' > /usr/share/applications/org.ngeos.ThemeManager.desktop
[Desktop Entry]
Name=NgeOS Theme Color Settings
Name[ja]=NgeOS テーマカラー設定
Comment=Configure dark/light mode and theme accent colors
Comment[ja]=ダーク/ライト基調とテーマカラー（アクセントカラー）を設定します
Exec=/usr/local/bin/ngeos-theme-manager
Icon=preferences-desktop-theme
Terminal=false
Type=Application
Categories=Settings;DesktopSettings;Utility;
EOF

# ==============================================================================
# 22. 専用アプリ⑨：NgeOS ディスク健康診断
# ==============================================================================
dnf5 install -y smartmontools nvme-cli

cat << 'PYEOF' > /usr/local/bin/ngeos-disk-health
#!/usr/bin/env python3
import os
import glob
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

def run_in_term(cmd_str):
    subprocess.Popen(["cosmic-term", "-e", "bash", "-c",
                      f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"])

def list_block_devices():
    devs = []
    for pat in ("/dev/nvme[0-9]n[0-9]", "/dev/sd[a-z]", "/dev/vd[a-z]", "/dev/mmcblk[0-9]"):
        devs.extend(sorted(glob.glob(pat)))
    return devs

class DiskHealthWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS ディスク寿命・健康診断" if IS_JA else "NgeOS Disk Health")
        self.set_default_size(780, 580)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(740)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        self.devices = list_block_devices()

        grp_dev = Adw.PreferencesGroup()
        grp_dev.set_title("対象ストレージデバイス" if IS_JA else "Target Storage")
        box.append(grp_dev)

        self.dev_combo = Adw.ComboRow()
        self.dev_combo.set_title("ドライブ選択" if IS_JA else "Select Drive")
        if self.devices:
            self.dev_combo.set_model(Gtk.StringList.new(self.devices))
        else:
            self.dev_combo.set_model(Gtk.StringList.new(["/dev/nvme0n1"]))
        self.dev_combo.set_selected(0)
        grp_dev.add(self.dev_combo)

        grp_diag = Adw.PreferencesGroup()
        grp_diag.set_title("診断メニュー" if IS_JA else "Diagnostics")
        box.append(grp_diag)

        items = [
            ("SMART 総合診断 & 寿命指標を表示" if IS_JA else "Run SMART Health Check",
             "smartctl で健康状態・摩耗・温度を確認" if IS_JA else "Check SMART health, wear, and temperature",
             "drive-harddisk-symbolic",
             lambda d: f"echo '=== SMART ({d}) ==='; pkexec smartctl -H -A '{d}' || sudo smartctl -H -A '{d}'"),
            ("NVMe スマートログを表示" if IS_JA else "Show NVMe Smart Log",
             "Percentage Used / Data Units Written 等" if IS_JA else "NVMe percentage used and data written",
             "drive-optical-symbolic",
             lambda d: f"if command -v nvme >/dev/null 2>&1; then pkexec nvme smart-log '{d}' || sudo nvme smart-log '{d}'; else echo 'nvme-cli が見つかりません'; fi"),
            ("全ドライブ構成と空き容量を表示" if IS_JA else "Show Block Devices & Usage",
             "lsblk と df -h" if IS_JA else "lsblk and df -h",
             "system-file-manager-symbolic",
             lambda d: "echo '=== ブロックデバイス ==='; lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT,MODEL; echo ''; echo '=== 空き容量 ==='; df -h"),
        ]

        for title, sub, icon_name, cmd_fn in items:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", self._on_run, cmd_fn)
            grp_diag.add(row)

    def _selected_dev(self):
        item = self.dev_combo.get_selected_item()
        return item.get_string() if item else "/dev/nvme0n1"

    def _on_run(self, row, cmd_fn):
        run_in_term(cmd_fn(self._selected_dev()))

class DiskHealthApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.DiskHealth", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or DiskHealthWindow(application=self)
        win.present()

if __name__ == "__main__":
    DiskHealthApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-disk-health

cat << 'EOF' > /usr/share/applications/org.ngeos.DiskHealth.desktop
[Desktop Entry]
Name=NgeOS Disk Health & Lifespan
Name[ja]=NgeOS ディスク寿命・健康診断
Comment=Check SSD/HDD SMART status, lifespan indicators, and disk usage
Comment[ja]=SSD/HDDのSMART状態・寿命指標・ストレージ空き容量を確認します
Exec=/usr/local/bin/ngeos-disk-health
Icon=drive-harddisk
Terminal=false
Type=Application
Categories=System;Utility;
EOF

# ==============================================================================
# 23. 専用アプリ⑩：NgeOS オーディオイコライザー
# ==============================================================================
dnf5 install -y --skip-broken easyeffects pipewire-utils 2>/dev/null || true

cat << 'PYEOF' > /usr/local/bin/ngeos-equalizer
#!/usr/bin/env python3
import os
import json
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")
CFG_PATH = os.path.expanduser("~/.config/ngeos-equalizer.json")

BANDS = [
    ("60Hz", "60 Hz (超低音 / Sub Bass)"),
    ("230Hz", "230 Hz (低音 / Bass)"),
    ("910Hz", "910 Hz (中低音 / Low-Mid)"),
    ("4kHz", "4 kHz (中高音 / Presence)"),
    ("14kHz", "14 kHz (高音 / Treble)"),
]

PRESETS = {
    "flat": {"60Hz": 0.0, "230Hz": 0.0, "910Hz": 0.0, "4kHz": 0.0, "14kHz": 0.0},
    "bass": {"60Hz": 6.0, "230Hz": 4.5, "910Hz": 0.0, "4kHz": -1.0, "14kHz": 1.0},
    "vocal": {"60Hz": -2.0, "230Hz": 0.0, "910Hz": 3.5, "4kHz": 4.5, "14kHz": 1.5},
    "cinema": {"60Hz": 5.0, "230Hz": 2.0, "910Hz": -1.0, "4kHz": 2.5, "14kHz": 3.5},
}

class EqualizerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS オーディオイコライザー" if IS_JA else "NgeOS Audio Equalizer")
        self.set_default_size(760, 640)

        self.values = dict(PRESETS["flat"])
        self.current_preset = "flat"
        self._load_config()

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        grp_preset = Adw.PreferencesGroup()
        grp_preset.set_title("サウンドプリセット" if IS_JA else "Sound Presets")
        box.append(grp_preset)

        for ja_lbl, en_lbl, key in [
            ("フラット", "Flat", "flat"),
            ("低音ブースト", "Bass Boost", "bass"),
            ("ボーカル強調", "Vocal", "vocal"),
            ("映画・シアター", "Cinema", "cinema"),
        ]:
            row = Adw.ActionRow()
            row.set_title(ja_lbl if IS_JA else en_lbl)
            row.set_subtitle(", ".join(f"{b}:{v:+.1f}dB" for b, v in PRESETS[key].items()))
            row.set_activatable(True)
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, k=key: self._apply_preset(k))
            grp_preset.add(row)

        grp_bands = Adw.PreferencesGroup()
        grp_bands.set_title("周波数帯域調整（dB）" if IS_JA else "Frequency Band Gain (dB)")
        box.append(grp_bands)

        self.scales = {}
        self.val_labels = {}

        for key, label_text in BANDS:
            row = Adw.ActionRow()
            row.set_title(label_text)
            val_lbl = Gtk.Label(label=f"{self.values.get(key, 0.0):+.1f} dB")
            val_lbl.set_width_chars(8)
            self.val_labels[key] = val_lbl

            adj = Gtk.Adjustment(value=self.values.get(key, 0.0), lower=-12.0, upper=12.0, step_increment=0.5, page_increment=1.0)
            scale = Gtk.Scale(orientation=Gtk.Orientation.HORIZONTAL, adjustment=adj)
            scale.set_size_request(220, -1)
            scale.set_valign(Gtk.Align.CENTER)
            scale.connect("value-changed", lambda s, k=key: self._on_scale_changed(k, s.get_value()))
            self.scales[key] = scale

            row.add_suffix(scale)
            row.add_suffix(val_lbl)
            grp_bands.add(row)

        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        btn_box.set_halign(Gtk.Align.END)
        box.append(btn_box)

        btn_ee = Gtk.Button(label="EasyEffects を開く" if IS_JA else "Open EasyEffects")
        btn_ee.connect("clicked", self._open_easyeffects)
        btn_box.append(btn_ee)

        btn_save = Gtk.Button(label="設定を保存" if IS_JA else "Save Settings")
        btn_save.add_css_class("suggested-action")
        btn_save.add_css_class("pill")
        btn_save.connect("clicked", lambda b: self._save_config())
        btn_box.append(btn_save)

        self.status_lbl = Gtk.Label(label="")
        self.status_lbl.add_css_class("dim-label")
        self.status_lbl.set_halign(Gtk.Align.START)
        box.append(self.status_lbl)

    def _load_config(self):
        if os.path.exists(CFG_PATH):
            try:
                with open(CFG_PATH, "r", encoding="utf-8") as f:
                    data = json.load(f)
                self.current_preset = data.get("preset", "flat")
                bands = data.get("bands", {})
                for k, _ in BANDS:
                    if k in bands:
                        self.values[k] = float(bands[k])
            except Exception:
                pass

    def _apply_preset(self, key):
        self.current_preset = key
        for b_key, val in PRESETS[key].items():
            self.values[b_key] = val
            if b_key in self.scales:
                self.scales[b_key].set_value(val)
            if b_key in self.val_labels:
                self.val_labels[b_key].set_label(f"{val:+.1f} dB")
        self._save_config()

    def _on_scale_changed(self, key, val):
        rounded = round(val * 2.0) / 2.0
        self.values[key] = rounded
        self.current_preset = "custom"
        if key in self.val_labels:
            self.val_labels[key].set_label(f"{rounded:+.1f} dB")

    def _save_config(self):
        os.makedirs(os.path.dirname(CFG_PATH), exist_ok=True)
        payload = {"preset": self.current_preset, "bands": self.values}
        with open(CFG_PATH, "w", encoding="utf-8") as f:
            json.dump(payload, f, indent=2, ensure_ascii=False)
        self.status_lbl.set_text(
            f"設定を保存しました ({CFG_PATH})"
            if IS_JA else f"Saved ({CFG_PATH})"
        )

    def _open_easyeffects(self, _btn):
        try:
            subprocess.Popen(["easyeffects"])
        except FileNotFoundError:
            self.status_lbl.set_text(
                "EasyEffects が未インストールです" if IS_JA else "EasyEffects is not installed"
            )

class EqualizerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Equalizer", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or EqualizerWindow(application=self)
        win.present()

if __name__ == "__main__":
    EqualizerApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-equalizer

cat << 'EOF' > /usr/share/applications/org.ngeos.Equalizer.desktop
[Desktop Entry]
Name=NgeOS Audio Equalizer
Name[ja]=NgeOS オーディオイコライザー
Comment=Adjust audio presets and frequency bands
Comment[ja]=サウンドプリセットや周波数帯域（dB）を調整します
Exec=/usr/local/bin/ngeos-equalizer
Icon=multimedia-volume-control
Terminal=false
Type=Application
Categories=AudioVideo;Audio;Settings;
EOF

# ==============================================================================
# 24. 専用アプリ⑪：NgeOS バッテリー健康診断
# ==============================================================================
dnf5 install -y upower

cat << 'PYEOF' > /usr/local/bin/ngeos-battery-health
#!/usr/bin/env python3
import os
import glob
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

def run_in_term(cmd_str):
    subprocess.Popen(["cosmic-term", "-e", "bash", "-c",
                      f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"])

def read_sys_float(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return float(f.read().strip())
    except Exception:
        return None

def read_sys_str(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return f.read().strip()
    except Exception:
        return None

def collect_batteries():
    results = []
    for bat_dir in sorted(glob.glob("/sys/class/power_supply/BAT*")):
        name = os.path.basename(bat_dir)
        status = read_sys_str(os.path.join(bat_dir, "status")) or "Unknown"
        cap_now = read_sys_float(os.path.join(bat_dir, "capacity"))
        cycle_cnt = read_sys_float(os.path.join(bat_dir, "cycle_count"))

        health_pct = None
        full = read_sys_float(os.path.join(bat_dir, "charge_full"))
        design = read_sys_float(os.path.join(bat_dir, "charge_full_design"))
        if not (full and design and design > 0):
            full = read_sys_float(os.path.join(bat_dir, "energy_full"))
            design = read_sys_float(os.path.join(bat_dir, "energy_full_design"))
        if full and design and design > 0:
            health_pct = (full / design) * 100.0

        results.append({
            "name": name, "status": status, "cap_now": cap_now,
            "health_pct": health_pct,
            "cycle_count": int(cycle_cnt) if cycle_cnt is not None else None,
        })
    return results

class BatteryHealthWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS バッテリー健康診断" if IS_JA else "NgeOS Battery Health")
        self.set_default_size(780, 580)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(740)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        bats = collect_batteries()
        grp_bat = Adw.PreferencesGroup()
        grp_bat.set_title("バッテリー健康度" if IS_JA else "Battery Health")
        box.append(grp_bat)

        if not bats:
            row = Adw.ActionRow()
            row.set_title("バッテリーが検出されませんでした" if IS_JA else "No Battery Detected")
            row.set_subtitle("デスクトップPC / VM の可能性があります" if IS_JA else "This may be a desktop PC or VM")
            row.add_prefix(Gtk.Image.new_from_icon_name("battery-missing-symbolic"))
            grp_bat.add(row)
        else:
            for b in bats:
                row = Adw.ActionRow()
                health_str = f"{b['health_pct']:.1f}%" if b["health_pct"] is not None else "N/A"
                cap_str = f"{b['cap_now']:.0f}%" if b["cap_now"] is not None else "N/A"
                cyc_str = str(b["cycle_count"]) if b["cycle_count"] is not None else "N/A"
                row.set_title(f"{b['name']} — 健康度: {health_str}" if IS_JA else f"{b['name']} — Health: {health_str}")
                row.set_subtitle(
                    f"残量: {cap_str} / 状態: {b['status']} / サイクル数: {cyc_str}"
                    if IS_JA else f"Charge: {cap_str} / Status: {b['status']} / Cycles: {cyc_str}"
                )
                row.add_prefix(Gtk.Image.new_from_icon_name("battery-full-symbolic"))
                grp_bat.add(row)

        grp_tools = Adw.PreferencesGroup()
        grp_tools.set_title("詳細診断" if IS_JA else "Detailed Diagnostics")
        box.append(grp_tools)

        row_up = Adw.ActionRow()
        row_up.set_title("UPower 詳細レポートを表示" if IS_JA else "Show UPower Details")
        row_up.set_activatable(True)
        row_up.add_prefix(Gtk.Image.new_from_icon_name("dialog-information-symbolic"))
        row_up.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
        row_up.connect("activated", lambda r: run_in_term(
            "if command -v upower >/dev/null 2>&1; then upower -e | xargs -r -I{} upower -i '{}'; else echo 'upower が見つかりません'; fi"
        ))
        grp_tools.add(row_up)

class BatteryHealthApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.BatteryHealth", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or BatteryHealthWindow(application=self)
        win.present()

if __name__ == "__main__":
    BatteryHealthApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-battery-health

cat << 'EOF' > /usr/share/applications/org.ngeos.BatteryHealth.desktop
[Desktop Entry]
Name=NgeOS Battery Health & Lifespan
Name[ja]=NgeOS バッテリー寿命・健康診断
Comment=Check battery health percentage, cycle count, and UPower details
Comment[ja]=バッテリーの健康度（寿命目安）・サイクル数・詳細情報を確認します
Exec=/usr/local/bin/ngeos-battery-health
Icon=battery
Terminal=false
Type=Application
Categories=System;Utility;
EOF

# ==============================================================================
# 25. 専用アプリ⑫：NgeOS スクリーンショット＆画面録画
# ==============================================================================
dnf5 install -y grim slurp wl-clipboard
dnf5 install -y --skip-broken wf-recorder 2>/dev/null || true

cat << 'PYEOF' > /usr/local/bin/ngeos-capture
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")
CAP_DIR = os.path.expanduser("~/Pictures/NgeOS-Captures")

def run_in_term(cmd_str):
    subprocess.Popen(["cosmic-term", "-e", "bash", "-c",
                      f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"])

class CaptureWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS スクリーンショット & 録画" if IS_JA else "NgeOS Screen Capture")
        self.set_default_size(760, 520)
        os.makedirs(CAP_DIR, exist_ok=True)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        grp = Adw.PreferencesGroup()
        grp.set_title("キャプチャ操作" if IS_JA else "Capture Actions")
        box.append(grp)

        items = [
            ("全画面スクリーンショット" if IS_JA else "Capture Full Screen",
             f"保存先: {CAP_DIR}" if IS_JA else f"Saved to: {CAP_DIR}",
             "camera-photo-symbolic",
             f"mkdir -p '{CAP_DIR}' && F='{CAP_DIR}/screen-$(date +%Y%m%d-%H%M%S).png' && if command -v grim >/dev/null 2>&1; then grim \"$F\" && (wl-copy < \"$F\" 2>/dev/null || true) && echo \"保存: $F\"; else echo 'grim 未導入'; fi"),
            ("選択範囲スクリーンショット" if IS_JA else "Capture Selected Region",
             "ドラッグで範囲を指定" if IS_JA else "Select a screen region",
             "insert-image-symbolic",
             f"mkdir -p '{CAP_DIR}' && F='{CAP_DIR}/region-$(date +%Y%m%d-%H%M%S).png' && if command -v grim >/dev/null 2>&1 && command -v slurp >/dev/null 2>&1; then REG=$(slurp) && [ -n \"$REG\" ] && grim -g \"$REG\" \"$F\" && (wl-copy < \"$F\" 2>/dev/null || true) && echo \"保存: $F\"; else echo 'grim/slurp 未導入'; fi"),
            ("画面録画（Ctrl+C で停止）" if IS_JA else "Screen Recording (Ctrl+C to Stop)",
             "wf-recorder が利用可能な場合に mp4 へ録画" if IS_JA else "Record to mp4 if wf-recorder is installed",
             "media-record-symbolic",
             f"mkdir -p '{CAP_DIR}' && V='{CAP_DIR}/record-$(date +%Y%m%d-%H%M%S).mp4' && if command -v wf-recorder >/dev/null 2>&1; then echo \"録画中... Ctrl+C で停止 (保存先: $V)\"; wf-recorder -f \"$V\"; else echo 'wf-recorder が未導入'; fi"),
            ("キャプチャ保存フォルダを開く" if IS_JA else "Open Captures Folder",
             CAP_DIR,
             "folder-open-symbolic",
             f"xdg-open '{CAP_DIR}' >/dev/null 2>&1 || ls -la '{CAP_DIR}'"),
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

class CaptureApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Capture", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or CaptureWindow(application=self)
        win.present()

if __name__ == "__main__":
    CaptureApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-capture

cat << 'EOF' > /usr/share/applications/org.ngeos.Capture.desktop
[Desktop Entry]
Name=NgeOS Screen Capture
Name[ja]=NgeOS スクリーンショット & 録画
Comment=Take full/region screenshots and start screen recordings
Comment[ja]=全画面・範囲指定スクリーンショットや画面録画を行います
Exec=/usr/local/bin/ngeos-capture
Icon=camera-photo
Terminal=false
Type=Application
Categories=Graphics;Utility;
EOF

# ==============================================================================
# 26. 専用アプリ⑬：NgeOS ネットワーク診断
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-net-check
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

def run_in_term(cmd_str):
    subprocess.Popen(["cosmic-term", "-e", "bash", "-c",
                      f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"])

class NetCheckWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS ネットワーク診断" if IS_JA else "NgeOS Network Check")
        self.set_default_size(760, 500)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        grp = Adw.PreferencesGroup()
        grp.set_title("ネットワーク確認" if IS_JA else "Network Diagnostics")
        box.append(grp)

        items = [
            ("IPアドレス・DNS状態を確認" if IS_JA else "Show IP & DNS",
             "ip addr / ip route / resolvectl" if IS_JA else "IP addresses, routes, DNS",
             "network-workgroup-symbolic",
             "echo '=== IP ==='; ip -br addr; echo ''; echo '=== ルート ==='; ip route; echo ''; echo '=== DNS ==='; resolvectl status 2>/dev/null || cat /etc/resolv.conf 2>/dev/null || true"),
            ("インターネット疎通テスト（Ping）" if IS_JA else "Connectivity Test (Ping)",
             "1.1.1.1 と flathub.org への疎通確認" if IS_JA else "Reachability to 1.1.1.1 and flathub.org",
             "network-transmit-receive-symbolic",
             "echo '--- 1.1.1.1 ---'; ping -c 4 1.1.1.1 || true; echo ''; echo '--- flathub.org ---'; ping -c 4 flathub.org || true"),
            ("NetworkManager 接続一覧" if IS_JA else "NetworkManager Connections",
             "nmcli で接続状態を確認" if IS_JA else "Inspect connections via nmcli",
             "network-wireless-symbolic",
             "nmcli device status; echo ''; nmcli connection show"),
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

class NetCheckApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.NetCheck", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or NetCheckWindow(application=self)
        win.present()

if __name__ == "__main__":
    NetCheckApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-net-check

cat << 'EOF' > /usr/share/applications/org.ngeos.NetCheck.desktop
[Desktop Entry]
Name=NgeOS Network Check
Name[ja]=NgeOS ネットワーク診断
Comment=Check IP address, DNS, ping connectivity, and NetworkManager status
Comment[ja]=IPアドレス・DNS・インターネット疎通・接続状態を確認します
Exec=/usr/local/bin/ngeos-net-check
Icon=network-workgroup
Terminal=false
Type=Application
Categories=System;Network;Utility;
EOF

# ==============================================================================
# 27. 専用アプリ⑭：NgeOS 開発環境セットアップ
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-dev-kit
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

def run_in_term(cmd_str):
    subprocess.Popen(["cosmic-term", "-e", "bash", "-c",
                      f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"])

class DevKitWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS 開発環境セットアップ" if IS_JA else "NgeOS Dev Environment Kit")
        self.set_default_size(760, 520)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        grp = Adw.PreferencesGroup()
        grp.set_title("開発ツール＆コンテナ" if IS_JA else "Developer Tools & Containers")
        box.append(grp)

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

cat << 'EOF' > /usr/share/applications/org.ngeos.DevKit.desktop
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

# ==============================================================================
# 28. 専用アプリ⑮：NgeOS 統合ランチャー
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-hub
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

ALL_TOOLS = [
    ("NgeOS ガイド & コントロール", "NgeOS Control & Guide", "基本ガイド・クイックツール", "Essential guide & quick actions", "help-about-symbolic", "/usr/local/bin/ngeos-center"),
    ("NgeOS 統合ハブ Pro", "NgeOS Control Hub Pro", "拡張ツール一覧", "Extended tools hub", "preferences-system-symbolic", "/usr/local/bin/ngeos-center-pro"),
    ("システム更新 & 状態管理", "System & Update Manager", "rpm-ostree 状態確認・更新・Flatpak", "rpm-ostree status, updates & Flatpak", "system-software-update-symbolic", "/usr/local/bin/ngeos-system-manager"),
    ("NgeOS アップデート画面", "NgeOS Update Screen", "bootc/Flatpak/deb/ClamAV 更新ログ", "Update log for bootc/Flatpak/deb/ClamAV", "software-update-available-symbolic", "/usr/local/bin/ngeos-update-screen"),
    ("Debian アプリストア (Synaptic)", "Debian App Store (Synaptic)", "apt パッケージを GUI で導入", "Browse and install apt packages", "package-x-generic-symbolic", "/usr/local/bin/ngeos-debian-store"),
    ("Wine プレフィックス管理", "Wine Prefix Manager", "用途別 Wine 環境・winecfg・winetricks", "Wine prefixes, winecfg & winetricks", "application-x-ms-dos-executable-symbolic", "/usr/local/bin/ngeos-wine-manager"),
    ("テーマカラー設定", "Theme Color Settings", "ダーク/ライト基調とアクセントカラー", "Dark/light mode & accent colors", "preferences-desktop-theme-symbolic", "/usr/local/bin/ngeos-theme-manager"),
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
    ("システム情報 (msinfo32 相当)", "System Information (msinfo32)", "OS・CPU・メモリ・GPU 等の詳細", "Detailed OS, CPU, memory & GPU info", "dialog-information-symbolic", "/usr/local/bin/ngeos-msinfo"),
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

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(780)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        clamp.set_child(box)

        grp = Adw.PreferencesGroup()
        grp.set_title("NgeOS ツール一覧" if IS_JA else "NgeOS Tools")
        box.append(grp)

        for ja_t, en_t, ja_s, en_s, icon_name, exe_path in ALL_TOOLS:
            row = Adw.ActionRow()
            row.set_title(ja_t if IS_JA else en_t)
            row.set_subtitle(ja_s if IS_JA else en_s)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, p=exe_path: subprocess.Popen([p]) if os.path.exists(p) else None)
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

cat << 'EOF' > /usr/share/applications/org.ngeos.Hub.desktop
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

# ==============================================================================
# 29. 専用アプリ⑯：NgeOS アップデート画面
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-update-screen
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio, GLib

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

class UpdateScreenWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS アップデート" if IS_JA else "NgeOS Updates")
        self.set_default_size(840, 660)
        self.is_running = False

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(780)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        clamp.set_child(box)

        grp_status = Adw.PreferencesGroup()
        grp_status.set_title("更新ステータス" if IS_JA else "Update Status")
        box.append(grp_status)

        self.status_row = Adw.ActionRow()
        self.status_row.set_title("待機中" if IS_JA else "Ready")
        self.status_row.set_subtitle(
            "更新したい項目を選択して「アップデート開始」を押してください"
            if IS_JA else "Select targets and click Start Update"
        )
        self.status_row.add_prefix(Gtk.Image.new_from_icon_name("software-update-available-symbolic"))
        grp_status.add(self.status_row)

        self.progress = Gtk.ProgressBar()
        self.progress.set_fraction(0.0)
        self.progress.set_show_text(True)
        self.progress.set_text("0%")
        box.append(self.progress)

        grp_targets = Adw.PreferencesGroup()
        grp_targets.set_title("更新対象" if IS_JA else "Update Targets")
        box.append(grp_targets)

        self.sw_bootc = self._add_switch_row(grp_targets,
            "NgeOS システムイメージ（sudo rpm-ostree upgrade）" if IS_JA else "NgeOS System Image (sudo rpm-ostree upgrade)",
            "OS本体の最新イメージを取得します（反映には再起動が必要）" if IS_JA else "Fetch latest OS image via rpm-ostree upgrade (reboot required)",
            True)
        self.sw_flatpak = self._add_switch_row(grp_targets,
            "Flatpak アプリケーション" if IS_JA else "Flatpak Applications",
            "Flathub 等から導入したアプリを更新します" if IS_JA else "Update installed Flatpak apps",
            True)
        self.sw_deb = self._add_switch_row(grp_targets,
            "Debian コンテナ環境 (ngeos-deb)" if IS_JA else "Debian Container (ngeos-deb)",
            "存在する場合のみ apt パッケージを更新します" if IS_JA else "Update apt packages if ngeos-deb exists",
            True)
        self.sw_clam = self._add_switch_row(grp_targets,
            "ClamAV ウイルス定義" if IS_JA else "ClamAV Virus Definitions",
            "最新のマルウェア定義データベースを取得します" if IS_JA else "Update ClamAV signature database",
            False)

        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        btn_box.set_halign(Gtk.Align.END)
        box.append(btn_box)

        self.btn_reboot = Gtk.Button(label="今すぐ再起動" if IS_JA else "Reboot Now")
        self.btn_reboot.set_sensitive(False)
        self.btn_reboot.connect("clicked", self._on_reboot)
        btn_box.append(self.btn_reboot)

        self.btn_start = Gtk.Button(label="アップデート開始" if IS_JA else "Start Update")
        self.btn_start.add_css_class("suggested-action")
        self.btn_start.add_css_class("pill")
        self.btn_start.connect("clicked", self._on_start_update)
        btn_box.append(self.btn_start)

        grp_log = Adw.PreferencesGroup()
        grp_log.set_title("更新ログ" if IS_JA else "Update Log")
        box.append(grp_log)

        log_frame = Gtk.Frame()
        log_frame.set_size_request(-1, 200)
        self.log_view = Gtk.TextView()
        self.log_view.set_editable(False)
        self.log_view.set_monospace(True)
        self.log_view.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
        log_frame.set_child(self.log_view)
        box.append(log_frame)

    def _add_switch_row(self, group, title, subtitle, active_default):
        row = Adw.ActionRow()
        row.set_title(title)
        row.set_subtitle(subtitle)
        sw = Gtk.Switch()
        sw.set_active(active_default)
        sw.set_valign(Gtk.Align.CENTER)
        row.add_suffix(sw)
        row.set_activatable_widget(sw)
        group.add(row)
        return sw

    def _append_log(self, text):
        buf = self.log_view.get_buffer()
        buf.insert(buf.get_end_iter(), text + "\n")
        mark = buf.create_mark(None, buf.get_end_iter(), False)
        self.log_view.scroll_mark_onscreen(mark)

    def _set_progress(self, frac, label_txt, status_title, status_sub):
        self.progress.set_fraction(frac)
        self.progress.set_text(f"{int(frac * 100)}%")
        self.status_row.set_title(status_title)
        self.status_row.set_subtitle(status_sub)
        if label_txt:
            self._append_log(label_txt)

    def _on_reboot(self, _btn):
        subprocess.Popen(["systemctl", "reboot"])

    def _on_start_update(self, _btn):
        if self.is_running:
            return
        steps = []
        if self.sw_bootc.get_active():
            steps.append((
                "NgeOS システムイメージ (rpm-ostree upgrade)",
                ["bash", "-c",
                 "if command -v rpm-ostree >/dev/null 2>&1; then exec pkexec rpm-ostree upgrade; "
                 "elif command -v bootc >/dev/null 2>&1; then exec pkexec bootc upgrade; "
                 "else echo 'rpm-ostree も bootc も見つかりません'; exit 1; fi"],
                True
            ))
        if self.sw_flatpak.get_active():
            steps.append(("Flatpak アプリケーション", ["flatpak", "update", "-y"], False))
        if self.sw_deb.get_active():
            steps.append(("Debian コンテナ (ngeos-deb)",
                          ["bash", "-c", "if distrobox list 2>/dev/null | grep -q ngeos-deb; then distrobox enter ngeos-deb -- sudo apt-get update && distrobox enter ngeos-deb -- sudo apt-get upgrade -y; else echo 'ngeos-deb 未作成のためスキップ'; fi"],
                          False))
        if self.sw_clam.get_active():
            steps.append(("ClamAV ウイルス定義", ["pkexec", "freshclam"], False))

        if not steps:
            self._append_log("更新対象が選択されていません。")
            return

        self.is_running = True
        self.btn_start.set_sensitive(False)
        buf = self.log_view.get_buffer()
        buf.set_text("")

        def worker():
            total = len(steps)
            bootc_updated = False
            for idx, (label, cmd, is_bootc) in enumerate(steps):
                base_frac = idx / total
                GLib.idle_add(self._set_progress, base_frac,
                    f"--- [{idx + 1}/{total}] {label} を更新中... ---",
                    f"更新中: {label}" if IS_JA else f"Updating: {label}",
                    f"ステップ {idx + 1} / {total}" if IS_JA else f"Step {idx + 1} of {total}")
                try:
                    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
                    for line in proc.stdout:
                        GLib.idle_add(self._append_log, line.rstrip())
                    rc = proc.wait()
                    if rc == 0:
                        if is_bootc:
                            bootc_updated = True
                        GLib.idle_add(self._append_log, f"完了: {label} (終了コード {rc})")
                    else:
                        GLib.idle_add(self._append_log, f"注意: {label} は終了コード {rc} で終了しました")
                except Exception as e:
                    GLib.idle_add(self._append_log, f"エラー ({label}): {e}")

            def finish_ui():
                self.is_running = False
                self.btn_start.set_sensitive(True)
                self.progress.set_fraction(1.0)
                self.progress.set_text("100%")
                if bootc_updated:
                    self.btn_reboot.set_sensitive(True)
                    self.status_row.set_title("アップデート完了（次回再起動で反映）" if IS_JA else "Updates Complete (Reboot to apply)")
                    self.status_row.set_subtitle("「今すぐ再起動」を押すか後ほど再起動してください" if IS_JA else "Click Reboot Now or restart later")
                else:
                    self.status_row.set_title("アップデート完了" if IS_JA else "Updates Complete")
                    self.status_row.set_subtitle("すべての処理が終了しました" if IS_JA else "All tasks finished")
                self._append_log("=== すべての更新処理が完了しました ===")

            GLib.idle_add(finish_ui)

        import threading
        threading.Thread(target=worker, daemon=True).start()

class UpdateScreenApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.UpdateScreen", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or UpdateScreenWindow(application=self)
        win.present()

if __name__ == "__main__":
    UpdateScreenApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-update-screen

cat << 'EOF' > /usr/share/applications/org.ngeos.UpdateScreen.desktop
[Desktop Entry]
Name=NgeOS Update Screen
Name[ja]=NgeOS アップデート画面
Comment=Visual update screen for rpm-ostree system, Flatpak, and containers
Comment[ja]=OS本体・Flatpak・コンテナ等のアップデート進捗とログを表示します
Exec=/usr/local/bin/ngeos-update-screen
Icon=system-software-update
Terminal=false
Type=Application
Categories=System;Settings;
EOF

# ==============================================================================
# 30. 専用アプリ⑰：NgeOS クリップボード履歴
# ==============================================================================
dnf5 install -y wl-clipboard brightnessctl

cat << 'PYEOF' > /usr/local/bin/ngeos-clipboard
#!/usr/bin/env python3
import os
import json
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio, GLib

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")
HIST_PATH = os.path.expanduser("~/.local/share/ngeos/clipboard-history.json")
MAX_ITEMS = 40

class ClipboardWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS クリップボード履歴" if IS_JA else "NgeOS Clipboard History")
        self.set_default_size(760, 560)
        self.history = self._load_history()

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        self.box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
        clamp.set_child(self.box)

        top_bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        self.box.append(top_bar)

        btn_cap = Gtk.Button(label="現在のクリップボードを取り込む" if IS_JA else "Capture Current")
        btn_cap.add_css_class("suggested-action")
        btn_cap.connect("clicked", lambda b: (self._capture_current(), self._rebuild_list()))
        top_bar.append(btn_cap)

        btn_clr = Gtk.Button(label="履歴をクリア" if IS_JA else "Clear History")
        btn_clr.connect("clicked", lambda b: (self._clear_history(), self._rebuild_list()))
        top_bar.append(btn_clr)

        self.grp = Adw.PreferencesGroup()
        self.grp.set_title("履歴" if IS_JA else "History")
        self.box.append(self.grp)

        self._capture_current()
        self._rebuild_list()
        GLib.timeout_add_seconds(2, self._poll_clipboard)

    def _load_history(self):
        if os.path.exists(HIST_PATH):
            try:
                with open(HIST_PATH, "r", encoding="utf-8") as f:
                    data = json.load(f)
                if isinstance(data, list):
                    return [str(x) for x in data][:MAX_ITEMS]
            except Exception:
                pass
        return []

    def _save_history(self):
        os.makedirs(os.path.dirname(HIST_PATH), exist_ok=True)
        with open(HIST_PATH, "w", encoding="utf-8") as f:
            json.dump(self.history[:MAX_ITEMS], f, ensure_ascii=False, indent=2)

    def _capture_current(self):
        try:
            res = subprocess.run(["wl-paste", "--no-newline"], capture_output=True, text=True, timeout=2)
            if res.returncode == 0 and res.stdout:
                txt = res.stdout.strip()
                if txt:
                    if txt in self.history:
                        self.history.remove(txt)
                    self.history.insert(0, txt)
                    self.history = self.history[:MAX_ITEMS]
                    self._save_history()
                    return True
        except Exception:
            pass
        return False

    def _poll_clipboard(self):
        if self._capture_current():
            self._rebuild_list()
        return True

    def _clear_history(self):
        self.history = []
        self._save_history()

    def _copy_entry(self, text):
        try:
            subprocess.run(["wl-copy"], input=text, text=True, timeout=2)
        except Exception:
            pass

    def _rebuild_list(self):
        self.box.remove(self.grp)
        self.grp = Adw.PreferencesGroup()
        self.grp.set_title("履歴（クリックで再コピー）" if IS_JA else "History (Click to Copy)")
        self.box.append(self.grp)

        if not self.history:
            r = Adw.ActionRow()
            r.set_title("履歴なし" if IS_JA else "No entries")
            r.add_prefix(Gtk.Image.new_from_icon_name("edit-paste-symbolic"))
            self.grp.add(r)
            return

        for item in self.history:
            single_line = " ".join(item.splitlines())
            preview = single_line[:80] + ("..." if len(single_line) > 80 else "")
            row = Adw.ActionRow()
            row.set_title(preview)
            row.set_subtitle(f"{len(item)} chars")
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name("edit-copy-symbolic"))
            row.connect("activated", lambda r, t=item: self._copy_entry(t))
            self.grp.add(row)

class ClipboardApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Clipboard", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or ClipboardWindow(application=self)
        win.present()

if __name__ == "__main__":
    ClipboardApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-clipboard

cat << 'EOF' > /usr/share/applications/org.ngeos.Clipboard.desktop
[Desktop Entry]
Name=NgeOS Clipboard History
Name[ja]=NgeOS クリップボード履歴
Comment=Keep and re-copy clipboard text entries
Comment[ja]=コピーしたテキスト履歴を保持してワンクリックで再コピーします
Exec=/usr/local/bin/ngeos-clipboard
Icon=edit-paste
Terminal=false
Type=Application
Categories=Utility;
EOF

# ==============================================================================
# 31. 専用アプリ⑱：NgeOS ナイトライト＆色温度
# ==============================================================================
dnf5 install -y --skip-broken wlsunset 2>/dev/null || true

cat << 'PYEOF' > /usr/local/bin/ngeos-nightlight
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

class NightLightWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS ナイトライト" if IS_JA else "NgeOS Night Light")
        self.set_default_size(760, 540)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        grp_p = Adw.PreferencesGroup()
        grp_p.set_title("色温度プリセット" if IS_JA else "Color Temperature Presets")
        box.append(grp_p)

        for ja_t, en_t, kelvin in [
            ("標準昼光 (6500K)", "Standard Daylight (6500K)", 6500),
            ("夕方リラックス (4500K)", "Evening Relax (4500K)", 4500),
            ("深夜ナイトライト (3200K)", "Late Night Warm (3200K)", 3200),
        ]:
            row = Adw.ActionRow()
            row.set_title(ja_t if IS_JA else en_t)
            row.set_subtitle(f"{kelvin}K")
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name("weather-clear-night-symbolic"))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, k=kelvin: self._apply_temp(k))
            grp_p.add(row)

        grp_c = Adw.PreferencesGroup()
        grp_c.set_title("カスタム色温度 (2000K-6500K)" if IS_JA else "Custom (2000K-6500K)")
        box.append(grp_c)

        row_s = Adw.ActionRow()
        row_s.set_title("温度" if IS_JA else "Temperature")
        self.lbl_k = Gtk.Label(label="4500K")
        adj = Gtk.Adjustment(value=4500, lower=2000, upper=6500, step_increment=100, page_increment=250)
        self.scale = Gtk.Scale(orientation=Gtk.Orientation.HORIZONTAL, adjustment=adj)
        self.scale.set_size_request(220, -1)
        self.scale.set_valign(Gtk.Align.CENTER)
        self.scale.connect("value-changed", lambda s: self.lbl_k.set_label(f"{int(s.get_value())}K"))
        row_s.add_suffix(self.scale)
        row_s.add_suffix(self.lbl_k)
        grp_c.add(row_s)

        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        btn_box.set_halign(Gtk.Align.END)
        box.append(btn_box)

        btn_off = Gtk.Button(label="停止 / リセット" if IS_JA else "Stop")
        btn_off.connect("clicked", lambda b: self._stop_temp())
        btn_box.append(btn_off)

        btn_apply = Gtk.Button(label="適用" if IS_JA else "Apply")
        btn_apply.add_css_class("suggested-action")
        btn_apply.add_css_class("pill")
        btn_apply.connect("clicked", lambda b: self._apply_temp(int(self.scale.get_value())))
        btn_box.append(btn_apply)

        self.status = Gtk.Label(label="")
        self.status.add_css_class("dim-label")
        self.status.set_halign(Gtk.Align.START)
        box.append(self.status)

    def _stop_temp(self):
        subprocess.run(["pkill", "-x", "wlsunset"], check=False)
        self.status.set_text("色温度フィルターを停止しました" if IS_JA else "Stopped")

    def _apply_temp(self, kelvin):
        self.scale.set_value(kelvin)
        self.lbl_k.set_label(f"{kelvin}K")
        subprocess.run(["pkill", "-x", "wlsunset"], check=False)
        try:
            subprocess.Popen(["wlsunset", "-t", str(kelvin), "-T", str(max(kelvin, 6500))])
            self.status.set_text(
                f"色温度を {kelvin}K に設定しました"
                if IS_JA else f"Set to {kelvin}K"
            )
        except FileNotFoundError:
            self.status.set_text("wlsunset 未インストール" if IS_JA else "wlsunset not found")

class NightLightApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.NightLight", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or NightLightWindow(application=self)
        win.present()

if __name__ == "__main__":
    NightLightApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-nightlight

cat << 'EOF' > /usr/share/applications/org.ngeos.NightLight.desktop
[Desktop Entry]
Name=NgeOS Night Light & Color Temp
Name[ja]=NgeOS ナイトライト & 色温度
Comment=Adjust screen color temperature for evening and night use
Comment[ja]=時間帯や好みに合わせて画面の色温度（ブルーライト軽減）を調整します
Exec=/usr/local/bin/ngeos-nightlight
Icon=weather-clear-night
Terminal=false
Type=Application
Categories=Settings;Utility;
EOF

# ==============================================================================
# 32. 専用アプリ⑲：NgeOS キャッシュ＆一時ファイル掃除
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-cleaner
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

def run_in_term(cmd_str):
    subprocess.Popen(["cosmic-term", "-e", "bash", "-c",
                      f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"])

class CleanerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS キャッシュ & 一時ファイル掃除" if IS_JA else "NgeOS Cache Cleaner")
        self.set_default_size(760, 520)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        grp = Adw.PreferencesGroup()
        grp.set_title("クリーンアップ操作" if IS_JA else "Cleanup Actions")
        box.append(grp)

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

cat << 'EOF' > /usr/share/applications/org.ngeos.Cleaner.desktop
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

# ==============================================================================
# 33. 専用アプリ⑳：NgeOS 作業セット起動 & ディスプレイ確認
# ==============================================================================
dnf5 install -y --skip-broken wlr-randr 2>/dev/null || true

cat << 'PYEOF' > /usr/local/bin/ngeos-window-helper
#!/usr/bin/env python3
import os
import json
import shutil
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")
PROFILES_PATH = os.path.expanduser("~/.config/ngeos/workspace-profiles.json")

DEFAULT_PROFILES = [
    {"id": "dev", "name_ja": "開発セット（エディタ + ターミナル）", "name_en": "Development (Editor + Terminal)",
     "commands": ["kate", "cosmic-term"]},
    {"id": "office", "name_ja": "オフィスセット（ファイル + ターミナル）", "name_en": "Office (Files + Terminal)",
     "commands": ["cosmic-files", "cosmic-term"]},
    {"id": "wine", "name_ja": "Wine 環境セット（設定 + ターミナル）", "name_en": "Wine Kit (winecfg + Terminal)",
     "commands": ["winecfg", "cosmic-term"]},
    {"id": "monitor", "name_ja": "監視セット（システム診断 + ディスク健康診断）", "name_en": "Monitor (Doctor + Disk Health)",
     "commands": ["/usr/local/bin/ngeos-doctor", "/usr/local/bin/ngeos-disk-health"]},
]

def run_in_term(cmd_str):
    subprocess.Popen(["cosmic-term", "-e", "bash", "-c",
                      f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"])

def load_profiles():
    if os.path.exists(PROFILES_PATH):
        try:
            with open(PROFILES_PATH, "r", encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data, list) and data:
                return data
        except Exception:
            pass
    return DEFAULT_PROFILES

def save_profiles(profiles):
    os.makedirs(os.path.dirname(PROFILES_PATH), exist_ok=True)
    with open(PROFILES_PATH, "w", encoding="utf-8") as f:
        json.dump(profiles, f, ensure_ascii=False, indent=2)

def list_outputs():
    if shutil.which("wlr-randr"):
        try:
            res = subprocess.run(["wlr-randr", "--json"], capture_output=True, text=True, timeout=3)
            if res.returncode == 0 and res.stdout.strip():
                data = json.loads(res.stdout)
                out = []
                for item in data:
                    name = item.get("name", "")
                    enabled = item.get("enabled", False)
                    current = item.get("current_mode")
                    modes = item.get("modes", []) or []
                    out.append({
                        "name": name, "enabled": enabled, "current": current,
                        "modes": [f"{m.get('width')}x{m.get('height')}@{m.get('refresh', 0):.2f}Hz"
                                  for m in modes if m.get("width")],
                    })
                return out
        except Exception:
            pass

    if shutil.which("xrandr"):
        try:
            res = subprocess.run(["xrandr", "--query"], capture_output=True, text=True, timeout=3)
            if res.returncode == 0:
                out = []
                for line in res.stdout.splitlines():
                    parts = line.split()
                    if parts and " connected" in line:
                        name = parts[0]
                        modes = [p for p in parts if "x" in p and not p.startswith("+")]
                        out.append({"name": name, "enabled": True, "current": None, "modes": modes})
                return out
        except Exception:
            pass
    return []

class WindowHelperWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS 作業セット & ディスプレイ" if IS_JA else "NgeOS Workspace & Display")
        self.set_default_size(820, 680)

        self.profiles = load_profiles()
        self.outputs = list_outputs()
        self.selected_output = self.outputs[0]["name"] if self.outputs else None

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(780)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        # 作業セット
        grp_prof = Adw.PreferencesGroup()
        grp_prof.set_title("作業セット（一括起動）" if IS_JA else "Workspace Sets (Batch Launch)")
        box.append(grp_prof)

        for prof in self.profiles:
            row = Adw.ActionRow()
            row.set_title(prof.get("name_ja") if IS_JA else prof.get("name_en"))
            cmds = prof.get("commands", [])
            row.set_subtitle(" / ".join(cmds) if cmds else "-")
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name("applications-system-symbolic"))
            row.add_suffix(Gtk.Image.new_from_icon_name("media-playback-start-symbolic"))
            row.connect("activated", self._launch_profile, prof)
            grp_prof.add(row)

        row_reset = Adw.ActionRow()
        row_reset.set_title("プリセットにリセット" if IS_JA else "Reset to Defaults")
        row_reset.set_activatable(True)
        row_reset.add_prefix(Gtk.Image.new_from_icon_name("edit-undo-symbolic"))
        row_reset.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
        row_reset.connect("activated", self._reset_profiles)
        grp_prof.add(row_reset)

        # ディスプレイ
        grp_disp = Adw.PreferencesGroup()
        grp_disp.set_title("ディスプレイ情報＆モード変更" if IS_JA else "Display Info & Mode Switch")
        box.append(grp_disp)

        if not self.outputs:
            r = Adw.ActionRow()
            r.set_title("出力を検出できませんでした" if IS_JA else "No outputs detected")
            r.set_subtitle("wlr-randr / xrandr 非対応環境の可能性" if IS_JA else "wlr-randr / xrandr unavailable")
            r.add_prefix(Gtk.Image.new_from_icon_name("video-display-symbolic"))
            grp_disp.add(r)
        else:
            combo = Adw.ComboRow()
            combo.set_title("対象ディスプレイ" if IS_JA else "Target Display")
            combo.set_model(Gtk.StringList.new([o["name"] for o in self.outputs]))
            combo.set_selected(0)
            combo.connect("notify::selected", self._on_output_changed)
            grp_disp.add(combo)
            self.combo = combo

            self.mode_combo = Adw.ComboRow()
            self.mode_combo.set_title("解像度 / リフレッシュレート" if IS_JA else "Resolution / Refresh Rate")
            self._refresh_mode_model()
            grp_disp.add(self.mode_combo)

            btn_apply = Gtk.Button(label="選択モードを適用" if IS_JA else "Apply Selected Mode")
            btn_apply.add_css_class("suggested-action")
            btn_apply.add_css_class("pill")
            btn_apply.set_halign(Gtk.Align.END)
            btn_apply.connect("clicked", lambda b: self._apply_mode())
            box.append(btn_apply)

            for o in self.outputs:
                info = Adw.ActionRow()
                cur = o.get("current") or {}
                cur_str = ""
                if isinstance(cur, dict) and cur.get("width"):
                    cur_str = f"{cur['width']}x{cur['height']}@{cur.get('refresh', 0):.2f}Hz"
                info.set_title(f"{o['name']} — {'ON' if o['enabled'] else 'OFF'}")
                info.set_subtitle(f"現在: {cur_str}" if cur_str else f"モード数: {len(o['modes'])}")
                info.add_prefix(Gtk.Image.new_from_icon_name("video-display-symbolic"))
                grp_disp.add(info)

        self.status = Gtk.Label(label="")
        self.status.add_css_class("dim-label")
        self.status.set_halign(Gtk.Align.START)
        self.status.set_wrap(True)
        box.append(self.status)

    def _launch_profile(self, _row, prof):
        cmds = prof.get("commands", [])
        launched = 0
        for c in cmds:
            try:
                subprocess.Popen(c if isinstance(c, list) else [c])
                launched += 1
            except Exception:
                pass
        self.status.set_text(
            f"「{prof.get('name_ja')}」起動 ({launched}/{len(cmds)})"
            if IS_JA else f"Launched '{prof.get('name_en')}' ({launched}/{len(cmds)})"
        )

    def _reset_profiles(self, _row):
        self.profiles = list(DEFAULT_PROFILES)
        save_profiles(self.profiles)
        self.status.set_text("リセットしました（再起動で反映）" if IS_JA else "Reset (restart to apply)")

    def _on_output_changed(self, row, _pspec):
        idx = row.get_selected()
        if 0 <= idx < len(self.outputs):
            self.selected_output = self.outputs[idx]["name"]
            self._refresh_mode_model()

    def _refresh_mode_model(self):
        if not hasattr(self, "mode_combo"):
            return
        current = next((o for o in self.outputs if o["name"] == self.selected_output), None)
        modes = current["modes"] if current else []
        if not modes:
            modes = ["(モード情報なし)" if IS_JA else "(no mode info)"]
        self.mode_combo.set_model(Gtk.StringList.new(modes))
        self.mode_combo.set_selected(0)

    def _apply_mode(self):
        if not self.selected_output:
            return
        sel = self.mode_combo.get_selected_item()
        if not sel:
            return
        mode_str = sel.get_string()
        try:
            res = subprocess.run(
                ["wlr-randr", "--output", self.selected_output, "--mode", mode_str],
                capture_output=True, text=True, timeout=8
            )
            if res.returncode == 0:
                self.status.set_text(
                    f"{self.selected_output} を {mode_str} に切り替えました"
                    if IS_JA else f"Switched {self.selected_output} to {mode_str}"
                )
                return
        except FileNotFoundError:
            pass
        if shutil.which("xrandr"):
            mode_base = mode_str.split("@")[0]
            try:
                res2 = subprocess.run(
                    ["xrandr", "--output", self.selected_output, "--mode", mode_base],
                    capture_output=True, text=True, timeout=8
                )
                if res2.returncode == 0:
                    self.status.set_text(
                        f"{self.selected_output} を {mode_base} に切り替えました (xrandr)"
                        if IS_JA else f"Switched {self.selected_output} to {mode_base} (xrandr)"
                    )
                    return
            except Exception:
                pass
        self.status.set_text("切替失敗" if IS_JA else "Switch failed")

class WindowHelperApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.WindowHelper", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or WindowHelperWindow(application=self)
        win.present()

if __name__ == "__main__":
    WindowHelperApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-window-helper

cat << 'EOF' > /usr/share/applications/org.ngeos.WindowHelper.desktop
[Desktop Entry]
Name=NgeOS Workspace & Display Helper
Name[ja]=NgeOS 作業セット & ディスプレイ確認
Comment=Launch workspace app sets and inspect/switch display modes
Comment[ja]=作業セットの一括起動とディスプレイ解像度・リフレッシュレートの確認/変更を行います
Exec=/usr/local/bin/ngeos-window-helper
Icon=video-display
Terminal=false
Type=Application
Categories=Utility;Settings;
EOF

# ==============================================================================
# 34. 専用アプリ㉑：COSMIC Tweaks 起動ラッパー
# ==============================================================================
cat << 'EOF' > /usr/local/bin/ngeos-open-tweaks
#!/bin/bash
# COSMIC Tweaks が RPM で入っていれば起動、無ければ cosmic-settings にフォールバック
if command -v cosmic-tweaks >/dev/null 2>&1; then
    exec cosmic-tweaks
fi

# Flatpak 版がインストール済みなら起動
if command -v flatpak >/dev/null 2>&1 && \
   flatpak info com.github.cosmic_utils.cosmic_tweaks >/dev/null 2>&1; then
    exec flatpak run com.github.cosmic_utils.cosmic_tweaks
fi

# フォールバック: cosmic-settings の Tweaks 相当画面
if command -v cosmic-settings >/dev/null 2>&1; then
    exec cosmic-settings
fi

cosmic-term -e bash -c '
echo "COSMIC Tweaks が見つかりません。"
echo "以下のいずれかでインストールできます:"
echo "  sudo dnf install cosmic-tweaks"
echo "  (または) Flatpak から Tweaks for COSMIC"
read -p "Enterキーで閉じます..."
'
EOF
chmod +x /usr/local/bin/ngeos-open-tweaks

cat << 'EOF' > /usr/share/applications/org.ngeos.OpenTweaks.desktop
[Desktop Entry]
Name=COSMIC Tweaks
Name[ja]=COSMIC Tweaks（外観・動作の微調整）
Comment=Launch Tweaks for COSMIC
Comment[ja]=COSMIC のパネル・フォント・アニメーション等を微調整します
Exec=/usr/local/bin/ngeos-open-tweaks
Icon=preferences-desktop-tweaks
Terminal=false
Type=Application
Categories=Settings;DesktopSettings;
EOF

# ==============================================================================
# 35. 専用アプリ㉒：NgeOS システム情報（msinfo32 相当）
# ==============================================================================
dnf5 install -y pciutils usbutils lshw dmidecode iproute util-linux

cat << 'PYEOF' > /usr/local/bin/ngeos-msinfo
#!/usr/bin/env python3
import os
import shutil
import subprocess
import platform
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

def read_first(path, default=""):
    try:
        with open(path, "r", encoding="utf-8", errors="ignore") as f:
            return f.readline().strip()
    except Exception:
        return default

def run(cmd, default=""):
    try:
        r = subprocess.run(cmd, shell=True, capture_output=True, text=True, timeout=3)
        out = r.stdout.strip()
        return out if out else default
    except Exception:
        return default

def get_deployment_info():
    """rpm-ostree を優先、無ければ bootc にフォールバック"""
    if shutil.which("rpm-ostree"):
        return run("rpm-ostree status 2>/dev/null | head -n 5", "unknown")
    if shutil.which("bootc"):
        return run("bootc status 2>/dev/null | head -n 5", "unknown")
    return "unknown"

def collect_info():
    info = {}

    # OS
    ngeos_ver = "unknown"
    if os.path.exists("/etc/ngeos-version"):
        ngeos_ver = read_first("/etc/ngeos-version")
    info["os_name"] = "NgeOS"
    info["os_version"] = ngeos_ver
    info["kernel"] = platform.release()
    info["arch"] = platform.machine()
    info["hostname"] = platform.node()
    info["uptime"] = run("uptime -p", "unknown")
    info["boot_time"] = run("uptime -s", "unknown")

    # CPU
    info["cpu_model"] = run("grep -m1 'model name' /proc/cpuinfo | cut -d: -f2", "unknown").strip()
    info["cpu_cores"] = str(os.cpu_count() or "?")

    # Memory
    info["mem_total"] = run("free -h | awk '/^Mem:/{print $2\" total / \"$3\" used / \"$7\" available\"}'", "unknown")

    # BIOS / Motherboard
    info["product"] = run("cat /sys/class/dmi/id/product_name 2>/dev/null", "unknown")
    info["board_vendor"] = run("cat /sys/class/dmi/id/board_vendor 2>/dev/null", "unknown")
    info["board_name"] = run("cat /sys/class/dmi/id/board_name 2>/dev/null", "unknown")
    info["bios_vendor"] = run("cat /sys/class/dmi/id/bios_vendor 2>/dev/null", "unknown")
    info["bios_version"] = run("cat /sys/class/dmi/id/bios_version 2>/dev/null", "unknown")

    # GPU
    info["gpu"] = run("lspci 2>/dev/null | grep -Ei 'vga|3d|display' | cut -d: -f3 | sed 's/^ //'", "unknown")

    # Storage
    info["storage"] = run("lsblk -d -o NAME,SIZE,MODEL 2>/dev/null | tail -n +2", "")

    # Network
    info["ip"] = run("ip -br addr show scope global | awk '{print $1\": \"$3}'", "unknown")
    info["gateway"] = run("ip route | awk '/default/{print $3}' | head -1", "unknown")
    info["dns"] = run("resolvectl status 2>/dev/null | awk '/DNS Servers/{getline; print $1; exit}'", "unknown")

    # Desktop
    info["desktop"] = os.environ.get("XDG_CURRENT_DESKTOP", "COSMIC")
    info["session_type"] = os.environ.get("XDG_SESSION_TYPE", "wayland")
    info["locale"] = os.environ.get("LANG", "unknown")

    # Deployment
    info["deployment"] = get_deployment_info()

    return info

class MsinfoWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS システム情報" if IS_JA else "NgeOS System Information")
        self.set_default_size(900, 720)

        info = collect_info()

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(860)
        clamp.set_margin_top(20)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=14)
        clamp.set_child(box)

        # バナー
        banner = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        banner.add_css_class("card")
        banner.set_margin_bottom(6)
        inner = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        inner.set_margin_top(14)
        inner.set_margin_bottom(14)
        inner.set_margin_start(18)
        inner.set_margin_end(18)
        banner.append(inner)

        title = Gtk.Label()
        title.set_markup(f"<span size='xx-large' weight='bold'>{info['os_name']}</span>")
        title.set_halign(Gtk.Align.START)
        inner.append(title)

        sub = Gtk.Label(label=f"{info['os_version']}  •  {info['kernel']}  •  {info['arch']}")
        sub.add_css_class("dim-label")
        sub.set_halign(Gtk.Align.START)
        inner.append(sub)
        box.append(banner)

        sections = [
            ("OS / システム" if IS_JA else "OS / System", [
                ("OS 名", "OS Name", info["os_name"]),
                ("NgeOS バージョン", "NgeOS Version", info["os_version"]),
                ("カーネル", "Kernel", info["kernel"]),
                ("アーキテクチャ", "Architecture", info["arch"]),
                ("ホスト名", "Hostname", info["hostname"]),
                ("起動時刻", "Boot Time", info["boot_time"]),
                ("稼働時間", "Uptime", info["uptime"]),
                ("ロケール", "Locale", info["locale"]),
                ("デスクトップ", "Desktop", info["desktop"]),
                ("セッション種別", "Session Type", info["session_type"]),
            ]),
            ("プロセッサ / メモリ" if IS_JA else "Processor / Memory", [
                ("CPU", "CPU", info["cpu_model"]),
                ("コア数", "Cores", info["cpu_cores"]),
                ("メモリ", "Memory", info["mem_total"]),
            ]),
            ("マザーボード / BIOS" if IS_JA else "Motherboard / BIOS", [
                ("製品名", "Product", info["product"]),
                ("マザーボード", "Motherboard", f"{info['board_vendor']} {info['board_name']}".strip()),
                ("BIOS ベンダ", "BIOS Vendor", info["bios_vendor"]),
                ("BIOS バージョン", "BIOS Version", info["bios_version"]),
            ]),
            ("GPU / ストレージ" if IS_JA else "GPU / Storage", [
                ("GPU", "GPU", info["gpu"]),
                ("ストレージ", "Storage", info["storage"]),
            ]),
            ("ネットワーク" if IS_JA else "Network", [
                ("IP アドレス", "IP Address", info["ip"]),
                ("ゲートウェイ", "Gateway", info["gateway"]),
                ("DNS", "DNS", info["dns"]),
            ]),
            ("デプロイ" if IS_JA else "Deployment", [
                ("rpm-ostree / bootc", "rpm-ostree / bootc", info["deployment"]),
            ]),
        ]

        for sec_title, rows in sections:
            grp = Adw.PreferencesGroup()
            grp.set_title(sec_title)
            box.append(grp)
            for ja_lbl, en_lbl, value in rows:
                row = Adw.ActionRow()
                row.set_title(ja_lbl if IS_JA else en_lbl)
                val_lbl = Gtk.Label(label=value or "unknown")
                val_lbl.set_selectable(True)
                val_lbl.set_wrap(True)
                val_lbl.set_xalign(1.0)
                val_lbl.set_max_width_chars(60)
                val_lbl.add_css_class("dim-label")
                row.add_suffix(val_lbl)
                grp.add(row)

        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        btn_box.set_halign(Gtk.Align.END)
        btn_box.set_margin_top(10)
        box.append(btn_box)

        def copy_all():
            lines = []
            for sec_title, rows in sections:
                lines.append(f"[{sec_title}]")
                for ja_lbl, en_lbl, value in rows:
                    lines.append(f"{ja_lbl if IS_JA else en_lbl}: {value}")
                lines.append("")
            try:
                subprocess.run(["wl-copy"], input="\n".join(lines), text=True, check=False, timeout=2)
            except Exception:
                pass

        btn_copy = Gtk.Button(label="すべてコピー" if IS_JA else "Copy All")
        btn_copy.connect("clicked", lambda b: copy_all())
        btn_box.append(btn_copy)

        btn_close = Gtk.Button(label="閉じる" if IS_JA else "Close")
        btn_close.add_css_class("suggested-action")
        btn_close.add_css_class("pill")
        btn_close.connect("clicked", lambda b: self.close())
        btn_box.append(btn_close)

class MsinfoApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Msinfo", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or MsinfoWindow(application=self)
        win.present()

if __name__ == "__main__":
    MsinfoApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-msinfo

cat << 'EOF' > /usr/share/applications/org.ngeos.Msinfo.desktop
[Desktop Entry]
Name=NgeOS System Information
Name[ja]=NgeOS システム情報 (msinfo32)
Comment=Detailed system information (msinfo32 equivalent)
Comment[ja]=OS・CPU・メモリ・ストレージ・ネットワークの詳細情報を表示します（msinfo32相当）
Exec=/usr/local/bin/ngeos-msinfo
Icon=dialog-information
Terminal=false
Type=Application
Categories=System;Utility;
EOF

# ==============================================================================
# 36. 専用アプリ㉓：NgeOS バージョン情報（winver 相当 / ngever）
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-ver
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

def read_kv(path):
    out = {}
    if os.path.exists(path):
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

def collect_version_info():
    ver = read_kv("/usr/share/ngeos/version")
    osrel = read_kv("/etc/os-release")

    return {
        "ngeos_version": ver.get("NGEOS_VERSION", "0.1.1"),
        "ngeos_codename": ver.get("NGEOS_CODENAME", "Genesis"),
        "ngeos_base": ver.get("NGEOS_BASE", "Fedora 44 (bootc)"),
        "ngeos_desktop": ver.get("NGEOS_DESKTOP", "COSMIC"),
        "pretty_name": osrel.get("PRETTY_NAME", "NgeOS"),
        "kernel": os.uname().release,
        "arch": os.uname().machine,
    }

class VerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS について" if IS_JA else "About NgeOS")
        self.set_default_size(600, 520)
        self.set_resizable(False)

        v = collect_version_info()

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        outer.set_valign(Gtk.Align.CENTER)
        outer.set_halign(Gtk.Align.CENTER)
        outer.set_margin_top(20)
        outer.set_margin_bottom(28)
        outer.set_margin_start(32)
        outer.set_margin_end(32)
        root.append(outer)

        logo = Gtk.Image.new_from_icon_name("computer-symbolic")
        logo.set_pixel_size(96)
        outer.append(logo)

        title = Gtk.Label()
        title.set_markup("<span size='xx-large' weight='bold'>NgeOS</span>")
        outer.append(title)

        version = Gtk.Label()
        version.set_markup(
            f"<span size='x-large'>ver {v['ngeos_version']} ({v['ngeos_codename']})</span>"
        )
        outer.append(version)

        card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        card.add_css_class("card")
        card.set_margin_top(12)
        inner = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        inner.set_margin_top(14)
        inner.set_margin_bottom(14)
        inner.set_margin_start(28)
        inner.set_margin_end(28)
        card.append(inner)

        details = [
            (("ベース", "Base"), v["ngeos_base"]),
            (("デスクトップ", "Desktop"), v["ngeos_desktop"]),
            (("カーネル", "Kernel"), v["kernel"]),
            (("アーキテクチャ", "Architecture"), v["arch"]),
            (("PRETTY_NAME", "PRETTY_NAME"), v["pretty_name"]),
        ]
        for (ja, en), value in details:
            lbl = Gtk.Label()
            lbl.set_markup(f"<b>{ja if IS_JA else en}:</b> {value}")
            lbl.set_halign(Gtk.Align.START)
            lbl.set_xalign(0.0)
            inner.append(lbl)
        outer.append(card)

        desc = Gtk.Label()
        desc.set_markup(
            "<span size='small' weight='bold'>次世代のイミュータブル OS</span>\n"
            "<span size='small'>COSMIC デスクトップと堅牢な設計で、壊れにくく安全に使えます。</span>"
            if IS_JA else
            "<span size='small' weight='bold'>Next-generation Immutable OS</span>\n"
            "<span size='small'>COSMIC desktop with a robust immutable design.</span>"
        )
        desc.set_justify(Gtk.Justification.CENTER)
        desc.set_margin_top(12)
        desc.add_css_class("dim-label")
        outer.append(desc)

        update_hint = Gtk.Label()
        update_hint.set_markup(
            "<span size='small'>更新方法：<tt>sudo rpm-ostree upgrade</tt> → 再起動</span>"
            if IS_JA else
            "<span size='small'>Update: <tt>sudo rpm-ostree upgrade</tt> → reboot</span>"
        )
        update_hint.add_css_class("dim-label")
        update_hint.set_margin_top(8)
        outer.append(update_hint)

        btn_close = Gtk.Button(label="閉じる" if IS_JA else "Close")
        btn_close.add_css_class("suggested-action")
        btn_close.add_css_class("pill")
        btn_close.set_halign(Gtk.Align.CENTER)
        btn_close.set_margin_top(16)
        btn_close.connect("clicked", lambda b: self.close())
        outer.append(btn_close)

class VerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Ver", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or VerWindow(application=self)
        win.present()

if __name__ == "__main__":
    VerApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-ver

# エイリアス: ngever（Windows の winver にちなんだ別名）
ln -sf /usr/local/bin/ngeos-ver /usr/local/bin/ngever

cat << 'EOF' > /usr/share/applications/org.ngeos.Ver.desktop
[Desktop Entry]
Name=About NgeOS (ngever)
Name[ja]=NgeOS について (ngever)
Comment=Show NgeOS version information (winver equivalent)
Comment[ja]=NgeOS のバージョン情報を表示します（winver 相当）
Exec=/usr/local/bin/ngeos-ver
Icon=help-about
Terminal=false
Type=Application
Categories=System;Utility;
EOF

# ==============================================================================
# 37. 最終処理
# ==============================================================================
update-desktop-database /usr/share/applications 2>/dev/null || true
dnf5 clean all

echo "=== NgeOS ver0.1.1 (Genesis) build 完了 ==="
echo "=== 全 24 アプリ統合 ==="
