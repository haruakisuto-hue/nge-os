#!/bin/bash
set -euo pipefail

# ==============================================================================
# NgeOS ver0.1.2 (Genesis) build.sh
# Fedora 44 bootc / COSMIC / 日本語 / イミュータブル
# ==============================================================================

export LANG=C.UTF-8
export LC_ALL=C.UTF-8

# ==============================================================================
# 0. ロケール・タイムゾーン・キーボード
# ==============================================================================
dnf5 install -y glibc-langpack-ja langpacks-ja google-noto-sans-cjk-fonts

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
# 1. OS 表示名・バージョン
# ==============================================================================
sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="NgeOS 0.1.2"/' /usr/lib/os-release
sed -i 's/^NAME=.*/NAME="NgeOS"/' /usr/lib/os-release
sed -i 's/^VERSION=.*/VERSION="0.1.2 (Genesis)"/' /usr/lib/os-release
grep -q '^VARIANT=' /usr/lib/os-release && \
    sed -i 's/^VARIANT=.*/VARIANT="NgeOS"/' /usr/lib/os-release || \
    echo 'VARIANT="NgeOS"' >> /usr/lib/os-release
grep -q '^VARIANT_ID=' /usr/lib/os-release && \
    sed -i 's/^VARIANT_ID=.*/VARIANT_ID=ngeos/' /usr/lib/os-release || \
    echo 'VARIANT_ID=ngeos' >> /usr/lib/os-release

if [ -f /etc/os-release ] && [ ! -L /etc/os-release ]; then
    cp /usr/lib/os-release /etc/os-release
fi

echo "NgeOS 0.1.2" > /etc/ngeos-version
mkdir -p /usr/share/ngeos
cat > /usr/share/ngeos/version << 'EOF'
NGEOS_VERSION=0.1.2
NGEOS_CODENAME=Genesis
NGEOS_BASE=Fedora 44 (bootc)
NGEOS_DESKTOP=COSMIC
EOF

# ==============================================================================
# 2. COSMIC デスクトップ + GUI 基盤 + インストーラ
# ==============================================================================
dnf5 install -y \
    bubblewrap greetd \
    cosmic-session cosmic-comp cosmic-panel cosmic-applets \
    cosmic-app-library cosmic-bg cosmic-icon-theme cosmic-launcher \
    cosmic-notifications cosmic-osd cosmic-settings cosmic-settings-daemon \
    cosmic-greeter cosmic-files cosmic-term cosmic-store cosmic-initial-setup \
    kate python3-gobject gtk4 libadwaita \
    xdg-desktop-portal xdg-desktop-portal-gtk xdg-desktop-portal-cosmic \
    gnome-keyring gvfs-smb \
    NetworkManager-wifi iwlwifi-mvm-firmware \
    bluez bluez-tools \
    flatpak polkit desktop-file-utils xdg-utils xdg-user-dirs \
    imsettings pipewire pipewire-pulseaudio wireplumber \
    gnome-disk-utility file-roller \
    grub2-efi-x64 grub2-efi-x64-modules grub2-tools grub2-tools-minimal \
    shim-x64 efibootmgr dosfstools mtools systemd-boot-unsigned

dnf5 install -y --skip-broken cosmic-tweaks qt5ct qt6ct 2>/dev/null || \
    echo "[WARN] cosmic-tweaks / qt5ct / qt6ct 一部が入手できません"

# ==============================================================================
# 3. 日本語入力 + ロケール根本修正（VT フォールバック対策）
# ==============================================================================
dnf5 install -y fcitx5 fcitx5-mozc fcitx5-configtool

mkdir -p /etc/environment.d
cat > /etc/environment.d/99-ngeos-locale.conf << 'EOF'
LANG=ja_JP.UTF-8
LANGUAGE=ja_JP:ja
EOF

mkdir -p /usr/lib/systemd/user-environment-generators
cat > /usr/lib/systemd/user-environment-generators/99-ngeos-locale << 'EOF'
#!/bin/bash
echo "LANG=ja_JP.UTF-8"
echo "LANGUAGE=ja_JP:ja"
EOF
chmod +x /usr/lib/systemd/user-environment-generators/99-ngeos-locale

mkdir -p /etc/xdg/autostart
cat > /etc/xdg/autostart/ngeos-fcitx5-jp.desktop << 'EOF'
[Desktop Entry]
Name=Fcitx5 (Japanese Locale Only)
Comment=Start fcitx5 when user locale is Japanese
Exec=/usr/local/bin/ngeos-fcitx5-autostart
Type=Application
Categories=System;Utility;
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF

cat > /usr/local/bin/ngeos-fcitx5-autostart << 'EOF'
#!/bin/bash
EFFECTIVE_LOCALE="${LC_ALL:-${LC_CTYPE:-${LANG:-}}}"
if ! echo "$EFFECTIVE_LOCALE" | grep -q '^ja'; then
    if [ -f /etc/locale.conf ]; then
        CONF_LANG=$(grep -E '^LANG=' /etc/locale.conf | cut -d= -f2 | tr -d '"')
        case "$CONF_LANG" in
            ja*) EFFECTIVE_LOCALE="$CONF_LANG" ;;
        esac
    fi
fi
case "$EFFECTIVE_LOCALE" in
    ja*) pgrep -x fcitx5 >/dev/null 2>&1 || exec fcitx5 -d --replace ;;
esac
EOF
chmod +x /usr/local/bin/ngeos-fcitx5-autostart

cat > /etc/environment << 'EOF'
GTK_IM_MODULE=fcitx
QT_IM_MODULE=fcitx
XMODIFIERS=@im=fcitx
SDL_IM_MODULE=fcitx
INPUT_METHOD=fcitx
WINEDLLOVERRIDES=winemenubuilder.exe=d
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
# 4. Wine + 日本語入力ライブラリ自動導入
# ==============================================================================
dnf5 install -y wine winetricks cabextract samba-winbind-clients
dnf5 install -y wine.i686 2>/dev/null || echo "[WARN] wine.i686 unavailable"

if [ -f /usr/share/doc/wine/wine.desktop ]; then
    cp /usr/share/doc/wine/wine.desktop /usr/share/applications/wine.desktop
elif [ ! -f /usr/share/applications/wine.desktop ]; then
    cat > /usr/share/applications/wine.desktop << 'EOF'
[Desktop Entry]
Name=Wine Windows Program Loader
Exec=wine start /unix %f
Type=Application
MimeType=application/x-ms-dos-executable;application/x-executable;application/x-msdownload;
NoDisplay=true
EOF
fi

cat > /usr/share/applications/winecfg.desktop << 'EOF'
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

cat > /usr/local/bin/ngeos-wine-jp-setup << 'EOF'
#!/bin/bash
PREFIX="${WINEPREFIX:-$HOME/.wine}"
if [ ! -d "$PREFIX" ]; then
    echo "Wine プレフィックスを初期化中: $PREFIX"
    WINEPREFIX="$PREFIX" wineboot -u 2>/dev/null
fi
echo "cjkfonts をインストール中..."
WINEPREFIX="$PREFIX" winetricks -q cjkfonts 2>/dev/null || \
    echo "[WARN] cjkfonts 導入失敗（ネットワークまたは winetricks 更新が必要）"
WINEPREFIX="$PREFIX" wine reg add 'HKCU\Software\Wine\Fonts\Replacements' \
    /v 'MS Gothic' /t REG_SZ /d 'Noto Sans CJK JP' /f 2>/dev/null || true
WINEPREFIX="$PREFIX" wine reg add 'HKCU\Software\Wine\Fonts\Replacements' \
    /v 'Meiryo' /t REG_SZ /d 'Noto Sans CJK JP' /f 2>/dev/null || true
echo "完了しました。"
EOF
chmod +x /usr/local/bin/ngeos-wine-jp-setup

cat > /usr/local/bin/ngeos-wine-cmd << 'EOF'
#!/bin/bash
WINEPREFIX="${WINEPREFIX:-$HOME/.wine}" exec wine cmd
EOF
chmod +x /usr/local/bin/ngeos-wine-cmd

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
# 7. Flathub
# ==============================================================================
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo 2>/dev/null || true
flatpak remote-modify --no-filter --enable flathub 2>/dev/null || true

# ==============================================================================
# 8. 専用アプリ①：NgeOS Control & Guide
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-center
#!/usr/bin/env python3
import os, sys, subprocess, locale
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio, GLib

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    try:
        if (locale.getlocale()[0] or "").startswith("ja"):
            return True
    except Exception:
        pass
    return False

IS_FIRST_BOOT = "--first-boot" in sys.argv
IS_JA = _detect_ja()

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

        title_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        title_label = Gtk.Label()
        title_label.set_markup(
            "<span size='xx-large' weight='bold'>NgeOS へようこそ！</span>"
            if IS_JA else
            "<span size='xx-large' weight='bold'>Welcome to NgeOS!</span>"
        )
        title_label.set_halign(Gtk.Align.START)
        title_box.append(title_label)

        sub_label = Gtk.Label(label="ver0.1.2 (Genesis) — 次世代のイミュータブルOS"
                              if IS_JA else
                              "ver0.1.2 (Genesis) — Next-generation Immutable OS")
        sub_label.add_css_class("dim-label")
        sub_label.set_halign(Gtk.Align.START)
        title_box.append(sub_label)
        content_box.append(title_box)

        actions_group = Adw.PreferencesGroup()
        actions_group.set_title("クイックツール & システム操作" if IS_JA else "Quick Tools & System Actions")
        content_box.append(actions_group)

        actions = [
            ("コントロールパネルを開く" if IS_JA else "Open Control Panel",
             "全設定を一か所に統合したコントロールパネル" if IS_JA else "Unified settings hub",
             "preferences-system-symbolic",
             lambda: subprocess.Popen(["/usr/local/bin/ngeos-control-panel"])),
            ("COSMIC ストアを開く" if IS_JA else "Open COSMIC Store",
             "アプリやSteamを検索・インストール" if IS_JA else "Search and install apps or Steam",
             "system-software-install-symbolic",
             lambda: subprocess.Popen(["cosmic-store"])),
            ("COSMIC Tweaks を開く" if IS_JA else "Open COSMIC Tweaks",
             "パネル・フォント・アニメーション調整" if IS_JA else "Customize panel, fonts, animations",
             "preferences-desktop-tweaks-symbolic",
             lambda: subprocess.Popen(["/usr/local/bin/ngeos-open-tweaks"])),
            ("Debian アプリストア（Synaptic）" if IS_JA else "Debian App Store (Synaptic)",
             "apt パッケージを GUI で導入" if IS_JA else "Browse and install apt packages",
             "package-x-generic-symbolic",
             lambda: subprocess.Popen(["/usr/local/bin/ngeos-debian-store"])),
            ("システム情報 (msinfo32 相当)" if IS_JA else "System Information (msinfo32)",
             "OS・CPU・メモリ・GPU・ネットワーク詳細" if IS_JA else "OS, CPU, memory, GPU, network details",
             "dialog-information-symbolic",
             lambda: subprocess.Popen(["/usr/local/bin/ngeos-msinfo"])),
            ("NgeOS について (ngever)" if IS_JA else "About NgeOS (ngever)",
             "バージョン・ビルド情報を表示" if IS_JA else "Show version & build information",
             "help-about-symbolic",
             lambda: subprocess.Popen(["/usr/local/bin/ngeos-ver"])),
            ("ダウンロードフォルダをウイルススキャン" if IS_JA else "Scan Downloads Folder (ClamAV)",
             "ClamAV でマルウェアチェック" if IS_JA else "Check downloaded files for malware",
             "security-high-symbolic",
             lambda: subprocess.Popen(["cosmic-term", "-e", "bash", "-c",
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

        guides_group = Adw.PreferencesGroup()
        guides_group.set_title("NgeOS 基本ガイド・免責事項" if IS_JA else "NgeOS Essential Guide & Disclaimer")
        content_box.append(guides_group)

        cards = [
            ("■ アプリの追加（コマンド不要）",
             "ストアを開いて自分好みのアプリを入れましょう。Debian アプリストア（Synaptic）や .deb ダブルクリック導入にも対応しています。"),
            ("■ Windows .exe アプリの利用",
             "exe はあまりおすすめしませんが、実行可能です。ただしリアルタイム監視型のセキュリティソフトは導入されていないため、怪しいファイルは開かないでください（上のウイルススキャンで事前チェック可能）。"),
            ("■ ネイティブアプリの実行・OS開発",
             "docker内でコンソールを立ち上げて実行できます。コンテナ設定からOSの作成ができます。"),
            ("■ ゲーム",
             "ストアには steam も存在しているため windows 用の一部のゲームをそのままプレイ可能です。"),
            ("■ 圧倒的な堅牢性（イミュータブル構造）",
             "本OSを破壊することは本当に難しいです。外部のPCからなにかファイルをいじる、または物理的に破壊しない限り壊すことはできません。"),
            ("■ システムのアップデート方法",
             "ターミナルで次のコマンドを実行してください：\n\n    sudo rpm-ostree upgrade\n\n実行後、再起動すると新しい NgeOS イメージが反映されます。\nGUI から行いたい場合は「NgeOS アップデート画面」または「システム更新 & 状態管理」を開いてください。\n\nロールバック：\n\n    sudo rpm-ostree rollback\n\n→ 再起動。"),
            ("■ 免責事項",
             "debファイルや外部パッケージなどをインストールした場合のデータの損害については一切責任を問いません。また、OSやアプリのアップデート時の不具合についても一切責任を取りません。"),
        ] if IS_JA else [
            ("■ Installing Apps (No Commands Needed)",
             "Open the Store and install your favorite apps. Debian apt packages via Synaptic or double-click .deb are also supported."),
            ("■ Using Windows .exe Apps",
             "Running .exe files is not recommended but possible. Real-time antivirus is not active, so avoid suspicious files (you can pre-scan with the tool above)."),
            ("■ Native Apps & OS Building",
             "Launch a console inside Docker to run native Linux apps, and build custom OS images from container configurations."),
            ("■ Gaming",
             "Steam is available in the Store, allowing many Windows games to run directly."),
            ("■ Rock-Solid Reliability (Immutable Design)",
             "Breaking this OS is truly difficult unless files are modified from an external PC or hardware is physically damaged."),
            ("■ How to Update NgeOS",
             "Run in a terminal:\n\n    sudo rpm-ostree upgrade\n\nThen reboot.\nGUI option: 'NgeOS Update Screen' or 'System & Update Manager'.\n\nTo roll back:\n\n    sudo rpm-ostree rollback\n\nthen reboot."),
            ("■ Disclaimer",
             "We assume no responsibility for any data loss or damage resulting from installing .deb files or external packages, nor for any issues caused during updates."),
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

        footer_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        footer_box.set_margin_top(8)
        content_box.append(footer_box)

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

        version_label = Gtk.Label(label="NgeOS ver0.1.2 (Genesis) — Fedora 44 / COSMIC")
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

# ==============================================================================
# 9. 専用アプリ②：Debian アプリストア
# ==============================================================================
cat > /usr/local/bin/ngeos-debian-store << 'EOF'
#!/bin/bash
cosmic-term -e bash -c '
echo "===================================================="
echo "  NgeOS Debian アプリストア (Synaptic)"
echo "===================================================="
if ! distrobox list 2>/dev/null | grep -q "ngeos-deb"; then
    echo "初回セットアップ：Debian 環境と Synaptic を構築中（数分）..."
    distrobox create -i debian:latest -n ngeos-deb -Y
    distrobox enter ngeos-deb -- sudo apt-get update
    distrobox enter ngeos-deb -- sudo apt-get install -y synaptic fonts-noto-cjk
fi
distrobox enter ngeos-deb -- sudo synaptic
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

cat > /usr/share/applications/org.ngeos.DebianStore.desktop << 'EOF'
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
cat > /usr/local/bin/ngeos-deb-installer << 'EOF'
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

cat > /usr/share/applications/ngeos-deb-installer.desktop << 'EOF'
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
# 11. セットアップユーザー + greetd 二段設定
# ==============================================================================
useradd -m -u 1000 -G wheel -s /bin/bash setup
passwd -d setup 2>/dev/null || true

echo "setup ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/99-ngeos-setup
chmod 0440 /etc/sudoers.d/99-ngeos-setup

mkdir -p /var/lib/ngeos
chmod 0755 /var/lib/ngeos

mkdir -p /etc/greetd
cat > /etc/greetd/config.toml.login << 'EOF'
[terminal]
vt = 1

[default_session]
command = "cosmic-greeter"
user = "greetd"
EOF

cat > /etc/greetd/config.toml.setup << 'EOF'
[terminal]
vt = 1

[initial_session]
command = "cosmic-session"
user = "setup"

[default_session]
command = "cosmic-greeter"
user = "greetd"
EOF

cp /etc/greetd/config.toml.setup /etc/greetd/config.toml

cat > /etc/systemd/system/ngeos-greetd-config.service << 'EOF'
[Unit]
Description=NgeOS greetd config selector
Before=greetd.service
After=local-fs.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/ngeos-select-greetd-config
RemainAfterExit=yes

[Install]
WantedBy=graphical.target
EOF

cat > /usr/local/bin/ngeos-select-greetd-config << 'EOF'
#!/bin/bash
if [ ! -f /var/lib/ngeos/first-setup-done ] && id setup >/dev/null 2>&1; then
    cp /etc/greetd/config.toml.setup /etc/greetd/config.toml
else
    cp /etc/greetd/config.toml.login /etc/greetd/config.toml
fi
EOF
chmod +x /usr/local/bin/ngeos-select-greetd-config
systemctl enable ngeos-greetd-config.service

rm -f /etc/xdg/autostart/cosmic-initial-setup.desktop 2>/dev/null || true

systemctl enable greetd.service 2>/dev/null || \
    systemctl enable cosmic-greeter.service 2>/dev/null || true
systemctl enable bluetooth.service 2>/dev/null || true
systemctl enable bootc-fetch-apply-updates.timer 2>/dev/null || true
systemctl set-default graphical.target

# setup ユーザーの autostart
mkdir -p /home/setup/.config/autostart
cat > /home/setup/.config/autostart/ngeos-setup-wizard.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Setup
Exec=/usr/local/bin/ngeos-setup-wizard
Type=Application
X-COSMIC-OnlyShowIn=COSMIC
EOF

cat > /home/setup/.config/autostart/cosmic-initial-setup.desktop << 'EOF'
[Desktop Entry]
Name=COSMIC Initial Setup (Disabled)
Type=Application
Hidden=true
EOF

chown -R setup:setup /home/setup/.config

# バージョンアップデート通知
cat > /usr/local/bin/ngeos-check-version-update << 'EOF'
#!/bin/bash
[ "$(whoami)" = "setup" ] && exit 0
[ ! -f /var/lib/ngeos/first-setup-done ] && exit 0

CURRENT_VER=$(grep '^NGEOS_VERSION=' /usr/share/ngeos/version 2>/dev/null | cut -d= -f2)
[ -z "$CURRENT_VER" ] && exit 0

MARKER="$HOME/.config/ngeos/version-${CURRENT_VER}-done"
[ -f "$MARKER" ] && exit 0

/usr/local/bin/ngeos-setup-wizard --mode=version-update
EOF
chmod +x /usr/local/bin/ngeos-check-version-update

cat > /etc/xdg/autostart/ngeos-version-update.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Version Update
Exec=/usr/local/bin/ngeos-check-version-update
Type=Application
X-COSMIC-OnlyShowIn=COSMIC
NoDisplay=true
EOF

# ==============================================================================
# 12. 専用アプリ④：NgeOS システム更新 & ロールバック管理
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-system-manager
#!/usr/bin/env python3
import os, subprocess, locale
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()

def run_in_term(cmd_str):
    subprocess.Popen(["cosmic-term", "-e", "bash", "-c",
                      f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"])

class SystemManagerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS システム更新 & 状態管理" if IS_JA else "NgeOS System & Update Manager")
        self.set_default_size(760, 640)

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

        # 自動更新
        grp_auto = Adw.PreferencesGroup()
        grp_auto.set_title("自動更新" if IS_JA else "Automatic Updates")
        box.append(grp_auto)

        def get_auto_state():
            try:
                r = subprocess.run(["systemctl", "is-enabled", "rpm-ostreed-automatic.timer"],
                                   capture_output=True, text=True, timeout=3)
                return r.stdout.strip() == "enabled"
            except Exception:
                return False

        auto_row = Adw.ActionRow()
        auto_row.set_title("バックグラウンドで OS 更新を自動取得" if IS_JA else "Auto-stage OS updates in background")
        auto_row.set_subtitle("rpm-ostreed-automatic.timer が stage ポリシーで更新を取得（再起動で反映）" if IS_JA
                              else "rpm-ostreed-automatic.timer stages updates (applied on reboot)")
        auto_row.add_prefix(Gtk.Image.new_from_icon_name("software-update-available-symbolic"))
        sw_auto = Gtk.Switch()
        sw_auto.set_active(get_auto_state())
        sw_auto.set_valign(Gtk.Align.CENTER)
        auto_row.add_suffix(sw_auto)
        auto_row.set_activatable_widget(sw_auto)

        def on_auto_toggle(switch, _pspec):
            enabled = switch.get_active()
            if enabled:
                cmd = '''pkexec bash -c '
if grep -q "^\\[Daemon\\]" /etc/rpm-ostreed.conf; then
    if grep -q "^AutomaticUpdatePolicy=" /etc/rpm-ostreed.conf; then
        sed -i "s/^AutomaticUpdatePolicy=.*/AutomaticUpdatePolicy=stage/" /etc/rpm-ostreed.conf
    else
        sed -i "/^\\[Daemon\\]/a AutomaticUpdatePolicy=stage" /etc/rpm-ostreed.conf
    fi
else
    printf "\\n[Daemon]\\nAutomaticUpdatePolicy=stage\\n" >> /etc/rpm-ostreed.conf
fi
rpm-ostree reload
systemctl enable --now rpm-ostreed-automatic.timer
' '''
            else:
                cmd = '''pkexec bash -c '
sed -i "s/^AutomaticUpdatePolicy=.*/AutomaticUpdatePolicy=none/" /etc/rpm-ostreed.conf 2>/dev/null || true
rpm-ostree reload
systemctl disable --now rpm-ostreed-automatic.timer
' '''
            run_in_term(cmd)

        sw_auto.connect("notify::active", on_auto_toggle)
        grp_auto.add(auto_row)

        # 手動操作
        grp_ops = Adw.PreferencesGroup()
        grp_ops.set_title("手動システム操作" if IS_JA else "Manual System Operations")
        box.append(grp_ops)

        items = [
            ("デプロイ状態を表示" if IS_JA else "Show Deployment Status",
             "rpm-ostree status で確認" if IS_JA else "Inspect via rpm-ostree status",
             "dialog-information-symbolic",
             "if command -v rpm-ostree >/dev/null 2>&1; then rpm-ostree status; else bootc status 2>/dev/null || echo 'bootc/rpm-ostree 未検出'; fi"),
            ("システムアップデート（sudo rpm-ostree upgrade）" if IS_JA else "System Update (sudo rpm-ostree upgrade)",
             "新しいOSイメージを取得（次回再起動で反映）" if IS_JA else "Fetch latest OS image (applies on next reboot)",
             "software-update-available-symbolic",
             "if command -v rpm-ostree >/dev/null 2>&1; then pkexec rpm-ostree upgrade; else pkexec bootc upgrade; fi"),
            ("ロールバック" if IS_JA else "Rollback",
             "前のデプロイに戻す" if IS_JA else "Revert to the previous deployment",
             "edit-undo-symbolic",
             "if command -v rpm-ostree >/dev/null 2>&1; then rpm-ostree status; echo ''; echo '--- ロールバック ---'; echo 'sudo rpm-ostree rollback を実行後、再起動してください。'; else bootc status; echo ''; echo '--- ロールバック ---'; echo 'sudo bootc rollback を実行後、再起動してください。'; fi"),
            ("Flatpak アプリを一括更新" if IS_JA else "Update All Flatpak Apps",
             "Flathub 等からインストールしたアプリを最新化" if IS_JA else "Update all installed Flatpak applications",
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

cat > /usr/share/applications/org.ngeos.SystemManager.desktop << 'EOF'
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
# 13. 専用アプリ⑤：NgeOS Wine プレフィックス管理
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-wine-manager
#!/usr/bin/env python3
import os, subprocess, locale
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()
BASE_DIR = os.path.expanduser("~/.local/share/ngeos-wine-prefixes")

def launch_term(cmd):
    subprocess.Popen(["cosmic-term", "-e", "bash", "-c",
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
        self.entry_name.set_title("プレフィックス名（例: default, jp-app, game）" if IS_JA else "Prefix Name (e.g. default, jp-app, game)")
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
            ("Wine 設定（winecfg）を開く" if IS_JA else "Open Wine Configuration (winecfg)",
             "Windows バージョンや画面 DPI を設定" if IS_JA else "Configure Windows version and graphics",
             "preferences-system-symbolic",
             lambda p: f"mkdir -p '{p}' && WINEPREFIX='{p}' winecfg"),
            ("Winetricks を開く" if IS_JA else "Open Winetricks",
             "ランタイムやフォント・コンポーネントを追加" if IS_JA else "Install Windows runtimes, fonts, components",
             "system-software-install-symbolic",
             lambda p: f"mkdir -p '{p}' && WINEPREFIX='{p}' winetricks"),
            ("日本語フォントをセットアップ（cjkfonts）" if IS_JA else "Setup Japanese Fonts (cjkfonts)",
             "cjkfonts とフォント置換を自動適用します" if IS_JA else "Apply cjkfonts and font replacements automatically",
             "font-x-generic-symbolic",
             lambda p: f"mkdir -p '{p}' && WINEPREFIX='{p}' /usr/local/bin/ngeos-wine-jp-setup"),
            ("Wine 内の cmd.exe を開く" if IS_JA else "Open Wine cmd.exe",
             "Windows コマンドプロンプト相当の CLI を起動" if IS_JA else "Launch Windows-like command prompt",
             "utilities-terminal-symbolic",
             lambda p: f"WINEPREFIX='{p}' cosmic-term -e wine cmd"),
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

# ==============================================================================
# 14. 専用アプリ⑥：NgeOS システム診断
# ==============================================================================
cat > /usr/local/bin/ngeos-doctor << 'EOF'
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

cat > /usr/share/applications/org.ngeos.Doctor.desktop << 'EOF'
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
# 15. ClamAV 定期スキャン
# ==============================================================================
cat > /usr/local/bin/ngeos-scheduled-scan << 'EOF'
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

cat > /etc/systemd/system/ngeos-clamscan.service << 'EOF'
[Unit]
Description=NgeOS Scheduled ClamAV Home Scan
After=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/ngeos-scheduled-scan
EOF

cat > /etc/systemd/system/ngeos-clamscan.timer << 'EOF'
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
# 16. Distrobox プリセット
# ==============================================================================
cat > /usr/local/bin/ngeos-box-setup << 'EOF'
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

cat > /usr/share/applications/org.ngeos.BoxSetup.desktop << 'EOF'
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
# 17. 専用アプリ⑦：NgeOS 統合ハブ Pro
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-center-pro
#!/usr/bin/env python3
import os, subprocess, locale
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()

class NgeOSProWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS 統合ハブ Pro" if IS_JA else "NgeOS Control Hub Pro")
        self.set_default_size(820, 720)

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
            ("コントロールパネル" if IS_JA else "Control Panel",
             "全設定の統合ハブ" if IS_JA else "Unified settings hub",
             "preferences-system-symbolic", ["/usr/local/bin/ngeos-control-panel"]),
            ("基本ガイド & コントロール" if IS_JA else "Basic Guide & Control",
             "ウェルカム画面・基本ガイド" if IS_JA else "Welcome screen and guide",
             "help-about-symbolic", ["/usr/local/bin/ngeos-center"]),
            ("システム更新 & 状態管理" if IS_JA else "System & Update Manager",
             "rpm-ostree 状態確認・更新・Flatpak" if IS_JA else "rpm-ostree status, updates, Flatpak",
             "system-software-update-symbolic", ["/usr/local/bin/ngeos-system-manager"]),
            ("Wine プレフィックス管理" if IS_JA else "Wine Prefix Manager",
             "用途別 Wine 環境・winecfg・winetricks" if IS_JA else "Wine prefixes, winecfg, winetricks",
             "application-x-ms-dos-executable-symbolic", ["/usr/local/bin/ngeos-wine-manager"]),
            ("システム診断" if IS_JA else "System Doctor",
             "ネットワーク・容量・コンテナ・セキュリティ診断" if IS_JA else "Network, storage, container, security diagnostics",
             "utilities-system-monitor-symbolic", ["/usr/local/bin/ngeos-doctor"]),
            ("コンテナ環境作成" if IS_JA else "Distrobox Presets",
             "Ubuntu / Fedora / Arch 環境作成" if IS_JA else "Create Ubuntu, Fedora, Arch environments",
             "utilities-terminal-symbolic", ["/usr/local/bin/ngeos-box-setup"]),
            ("作業セット & ディスプレイ確認" if IS_JA else "Workspace & Display Helper",
             "作業セット一括起動・解像度変更" if IS_JA else "Launch workspace sets & switch display modes",
             "video-display-symbolic", ["/usr/local/bin/ngeos-window-helper"]),
            ("COSMIC Tweaks" if IS_JA else "COSMIC Tweaks",
             "パネル・フォント・アニメーション調整" if IS_JA else "Customize panel, fonts, animations",
             "preferences-desktop-tweaks-symbolic", ["/usr/local/bin/ngeos-open-tweaks"]),
            ("システム情報 (msinfo32)" if IS_JA else "System Information (msinfo32)",
             "OS・CPU・メモリ・GPU・ネットワーク詳細" if IS_JA else "OS, CPU, memory, GPU, network details",
             "dialog-information-symbolic", ["/usr/local/bin/ngeos-msinfo"]),
            ("NgeOS について (ngever)" if IS_JA else "About NgeOS (ngever)",
             "バージョン・ビルド情報" if IS_JA else "Version & build information",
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

update-desktop-database /usr/share/applications 2>/dev/null || true

# ==============================================================================
# 18. 専用アプリ⑧：NgeOS ディスク健康診断
# ==============================================================================
dnf5 install -y smartmontools nvme-cli

cat << 'PYEOF' > /usr/local/bin/ngeos-disk-health
#!/usr/bin/env python3
import os, glob, subprocess, locale
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()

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
            ("SMART 総合診断 & 寿命指標" if IS_JA else "Run SMART Health Check",
             "smartctl で健康状態・摩耗・温度を確認" if IS_JA else "Check SMART health, wear, and temperature",
             "drive-harddisk-symbolic",
             lambda d: f"echo '=== SMART ({d}) ==='; pkexec smartctl -H -A '{d}' || sudo smartctl -H -A '{d}'"),
            ("NVMe スマートログ" if IS_JA else "Show NVMe Smart Log",
             "Percentage Used / Data Units Written 等" if IS_JA else "NVMe percentage used and data written",
             "drive-optical-symbolic",
             lambda d: f"if command -v nvme >/dev/null 2>&1; then pkexec nvme smart-log '{d}' || sudo nvme smart-log '{d}'; else echo 'nvme-cli が見つかりません'; fi"),
            ("全ドライブ構成と空き容量" if IS_JA else "Show Block Devices & Usage",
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

cat > /usr/share/applications/org.ngeos.DiskHealth.desktop << 'EOF'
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
# 19. 専用アプリ⑨：NgeOS オーディオイコライザー
# ==============================================================================
dnf5 install -y --skip-broken easyeffects pipewire-utils 2>/dev/null || true

cat << 'PYEOF' > /usr/local/bin/ngeos-equalizer
#!/usr/bin/env python3
import os, json, subprocess, locale
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()
CFG_PATH = os.path.expanduser("~/.config/ngeos-equalizer.json")

BANDS = [
    ("60Hz", "60 Hz (超低音 / Sub Bass)"),
    ("230Hz", "230 Hz (低音 / Bass)"),
    ("910Hz", "910 Hz (中低音 / Low-Mid)"),
    ("4kHz", "4 kHz (中高音・声 / Presence)"),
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
        self.status_lbl.set_text(f"設定を保存しました ({CFG_PATH})" if IS_JA else f"Saved ({CFG_PATH})")

    def _open_easyeffects(self, _btn):
        try:
            subprocess.Popen(["easyeffects"])
        except FileNotFoundError:
            self.status_lbl.set_text("EasyEffects が未インストールです" if IS_JA else "EasyEffects is not installed")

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

cat > /usr/share/applications/org.ngeos.Equalizer.desktop << 'EOF'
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
# 20. 専用アプリ⑩：NgeOS バッテリー健康診断
# ==============================================================================
dnf5 install -y upower

cat << 'PYEOF' > /usr/local/bin/ngeos-battery-health
#!/usr/bin/env python3
import os, glob, subprocess, locale
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()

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
                    if IS_JA else f"Charge: {cap_str} / Status: {b['status']} / Cycles: {cyc_str}")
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

cat > /usr/share/applications/org.ngeos.BatteryHealth.desktop << 'EOF'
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
# 21. 専用アプリ⑪：NgeOS スクリーンショット＆画面録画
# ==============================================================================
dnf5 install -y grim slurp wl-clipboard
dnf5 install -y --skip-broken wf-recorder 2>/dev/null || true

cat << 'PYEOF' > /usr/local/bin/ngeos-capture
#!/usr/bin/env python3
import os, subprocess, locale
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()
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

cat > /usr/share/applications/org.ngeos.Capture.desktop << 'EOF'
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
# 22. 専用アプリ⑫：NgeOS ネットワーク診断
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-net-check
#!/usr/bin/env python3
import os, subprocess, locale
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()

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

cat > /usr/share/applications/org.ngeos.NetCheck.desktop << 'EOF'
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
# 23. 専用アプリ⑬：NgeOS 開発環境セットアップ
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-dev-kit
#!/usr/bin/env python3
import os, subprocess, locale
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()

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

# ==============================================================================
# 24. 専用アプリ⑭：NgeOS 統合ランチャー
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-hub
#!/usr/bin/env python3
import os, subprocess, locale
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()

ALL_TOOLS = [
    ("NgeOS コントロールパネル", "NgeOS Control Panel", "全設定の統合ハブ", "Unified settings hub", "preferences-system-symbolic", "/usr/local/bin/ngeos-control-panel"),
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

# ==============================================================================
# 25. 専用アプリ⑮：NgeOS アップデート画面
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-update-screen
#!/usr/bin/env python3
import os, subprocess, threading, locale
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio, GLib

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()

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
        self.status_row.set_subtitle("更新したい項目を選択して「アップデート開始」を押してください" if IS_JA else "Select targets and click Start Update")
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
            "OS本体の最新イメージを取得（反映には再起動が必要）" if IS_JA else "Fetch latest OS image (reboot required)",
            True)
        self.sw_flatpak = self._add_switch_row(grp_targets,
            "Flatpak アプリケーション" if IS_JA else "Flatpak Applications",
            "Flathub 等から導入したアプリを更新" if IS_JA else "Update installed Flatpak apps",
            True)
        self.sw_deb = self._add_switch_row(grp_targets,
            "Debian コンテナ (ngeos-deb)" if IS_JA else "Debian Container (ngeos-deb)",
            "存在する場合のみ apt パッケージを更新" if IS_JA else "Update apt packages if ngeos-deb exists",
            True)
        self.sw_clam = self._add_switch_row(grp_targets,
            "ClamAV ウイルス定義" if IS_JA else "ClamAV Virus Definitions",
            "最新のマルウェア定義データベースを取得" if IS_JA else "Update ClamAV signature database",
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
            steps.append(("NgeOS システムイメージ (rpm-ostree upgrade)",
                          ["bash", "-c",
                           "if command -v rpm-ostree >/dev/null 2>&1; then exec pkexec rpm-ostree upgrade; "
                           "elif command -v bootc >/dev/null 2>&1; then exec pkexec bootc upgrade; "
                           "else echo 'rpm-ostree も bootc も見つかりません'; exit 1; fi"],
                          True))
        if self.sw_flatpak.get_active():
            steps.append(("Flatpak アプリケーション", ["flatpak", "update", "-y"], False))
        if self.sw_deb.get_active():
            steps.append(("Debian コンテナ (ngeos-deb)",
                          ["bash", "-c", "if distrobox list 2>/dev/null | grep -q ngeos-deb; then distrobox enter ngeos-deb -- sudo apt-get update && distrobox enter ngeos-deb -- sudo apt-get upgrade -y; else echo 'ngeos-deb 未作成のためスキップ'; fi"],
                          False))
        if self.sw_clam.get_active():
            steps.append(("ClamAV ウイルス定義", ["pkexec", "freshclam"], False))

        if not steps:
            self._append_log("更新対象が選択されていません。" if IS_JA else "No targets selected.")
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

cat > /usr/share/applications/org.ngeos.UpdateScreen.desktop << 'EOF'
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
# 26. 専用アプリ⑯：NgeOS クリップボード履歴
# ==============================================================================
dnf5 install -y wl-clipboard brightnessctl

cat << 'PYEOF' > /usr/local/bin/ngeos-clipboard
#!/usr/bin/env python3
import os, json, subprocess, locale
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio, GLib

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()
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

cat > /usr/share/applications/org.ngeos.Clipboard.desktop << 'EOF'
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
# 27. 専用アプリ⑰：NgeOS ナイトライト
# ==============================================================================
dnf5 install -y --skip-broken wlsunset 2>/dev/null || true

cat << 'PYEOF' > /usr/local/bin/ngeos-nightlight
#!/usr/bin/env python3
import os, subprocess, locale
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()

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
            self.status.set_text(f"色温度を {kelvin}K に設定しました" if IS_JA else f"Set to {kelvin}K")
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

cat > /usr/share/applications/org.ngeos.NightLight.desktop << 'EOF'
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
# 28. 専用アプリ⑱：NgeOS キャッシュ掃除
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-cleaner
#!/usr/bin/env python3
import os, subprocess, locale
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()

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

# ==============================================================================
# 29. 専用アプリ⑲：NgeOS 作業セット起動 & ディスプレイ確認
# ==============================================================================
dnf5 install -y --skip-broken wlr-randr 2>/dev/null || true

cat << 'PYEOF' > /usr/local/bin/ngeos-window-helper
#!/usr/bin/env python3
import os, json, shutil, subprocess, locale
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()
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
            if IS_JA else f"Launched '{prof.get('name_en')}' ({launched}/{len(cmds)})")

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
                capture_output=True, text=True, timeout=8)
            if res.returncode == 0:
                self.status.set_text(
                    f"{self.selected_output} を {mode_str} に切り替えました"
                    if IS_JA else f"Switched {self.selected_output} to {mode_str}")
                return
        except FileNotFoundError:
            pass
        if shutil.which("xrandr"):
            mode_base = mode_str.split("@")[0]
            try:
                res2 = subprocess.run(
                    ["xrandr", "--output", self.selected_output, "--mode", mode_base],
                    capture_output=True, text=True, timeout=8)
                if res2.returncode == 0:
                    self.status.set_text(
                        f"{self.selected_output} を {mode_base} に切り替えました (xrandr)"
                        if IS_JA else f"Switched {self.selected_output} to {mode_base} (xrandr)")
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

cat > /usr/share/applications/org.ngeos.WindowHelper.desktop << 'EOF'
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
# 30. 専用アプリ⑳：COSMIC Tweaks 起動ラッパー
# ==============================================================================
cat > /usr/local/bin/ngeos-open-tweaks << 'EOF'
#!/bin/bash
if command -v cosmic-tweaks >/dev/null 2>&1; then
    exec cosmic-tweaks
fi
if command -v flatpak >/dev/null 2>&1 && \
   flatpak info com.github.cosmic_utils.cosmic_tweaks >/dev/null 2>&1; then
    exec flatpak run com.github.cosmic_utils.cosmic_tweaks
fi
if command -v cosmic-settings >/dev/null 2>&1; then
    exec cosmic-settings
fi
cosmic-term -e bash -c '
echo "COSMIC Tweaks が見つかりません。"
echo "  sudo dnf install cosmic-tweaks"
echo "  (または) Flatpak から Tweaks for COSMIC"
read -p "Enterキーで閉じます..."
'
EOF
chmod +x /usr/local/bin/ngeos-open-tweaks

cat > /usr/share/applications/org.ngeos.OpenTweaks.desktop << 'EOF'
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
# 31. 専用アプリ㉑：NgeOS システム情報（msinfo32 相当）
# ==============================================================================
dnf5 install -y pciutils usbutils lshw dmidecode iproute util-linux

cat << 'PYEOF' > /usr/local/bin/ngeos-msinfo
#!/usr/bin/env python3
import os, shutil, subprocess, platform, locale
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()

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

def get_system_locale():
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            for line in f:
                if line.startswith("LANG="):
                    return line.strip().split("=", 1)[1].strip('"')
    except Exception:
        pass
    return os.environ.get("LANG", "unknown")

def get_deployment_info():
    if shutil.which("rpm-ostree"):
        return run("rpm-ostree status 2>/dev/null | head -n 5", "unknown")
    if shutil.which("bootc"):
        return run("bootc status 2>/dev/null | head -n 5", "unknown")
    return "unknown"

def collect_info():
    info = {}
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
    info["cpu_model"] = run("grep -m1 'model name' /proc/cpuinfo | cut -d: -f2", "unknown").strip()
    info["cpu_cores"] = str(os.cpu_count() or "?")
    info["mem_total"] = run("free -h | awk '/^Mem:/{print $2\" total / \"$3\" used / \"$7\" available\"}'", "unknown")
    info["product"] = run("cat /sys/class/dmi/id/product_name 2>/dev/null", "unknown")
    info["board_vendor"] = run("cat /sys/class/dmi/id/board_vendor 2>/dev/null", "unknown")
    info["board_name"] = run("cat /sys/class/dmi/id/board_name 2>/dev/null", "unknown")
    info["bios_vendor"] = run("cat /sys/class/dmi/id/bios_vendor 2>/dev/null", "unknown")
    info["bios_version"] = run("cat /sys/class/dmi/id/bios_version 2>/dev/null", "unknown")
    info["gpu"] = run("lspci 2>/dev/null | grep -Ei 'vga|3d|display' | cut -d: -f3 | sed 's/^ //'", "unknown")
    info["storage"] = run("lsblk -d -o NAME,SIZE,MODEL 2>/dev/null | tail -n +2", "")
    info["ip"] = run("ip -br addr show scope global | awk '{print $1\": \"$3}'", "unknown")
    info["gateway"] = run("ip route | awk '/default/{print $3}' | head -1", "unknown")
    info["dns"] = run("resolvectl status 2>/dev/null | awk '/DNS Servers/{getline; print $1; exit}'", "unknown")
    info["desktop"] = os.environ.get("XDG_CURRENT_DESKTOP", "COSMIC")
    info["session_type"] = os.environ.get("XDG_SESSION_TYPE", "wayland")
    info["locale"] = get_system_locale()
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

cat > /usr/share/applications/org.ngeos.Msinfo.desktop << 'EOF'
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
# 32. 専用アプリ㉒：NgeOS バージョン情報（winver 相当 / ngever）
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-ver
#!/usr/bin/env python3
import os, subprocess, locale
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()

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
        "ngeos_version": ver.get("NGEOS_VERSION", "0.1.2"),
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
        version.set_markup(f"<span size='x-large'>ver {v['ngeos_version']} ({v['ngeos_codename']})</span>")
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
            "<span size='small'>COSMIC desktop with a robust immutable design.</span>")
        desc.set_justify(Gtk.Justification.CENTER)
        desc.set_margin_top(12)
        desc.add_css_class("dim-label")
        outer.append(desc)

        update_hint = Gtk.Label()
        update_hint.set_markup(
            "<span size='small'>更新方法：<tt>sudo rpm-ostree upgrade</tt> → 再起動</span>"
            if IS_JA else
            "<span size='small'>Update: <tt>sudo rpm-ostree upgrade</tt> → reboot</span>")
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
ln -sf /usr/local/bin/ngeos-ver /usr/local/bin/ngever

cat > /usr/share/applications/org.ngeos.Ver.desktop << 'EOF'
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
# 33. 専用アプリ㉓：NgeOS コントロールパネル（GTK4 / 全設定統合）
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-control-panel
#!/usr/bin/env python3
import os, locale, subprocess
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    try:
        if (locale.getlocale()[0] or "").startswith("ja"):
            return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()

def safe_popen(cmd):
    try:
        subprocess.Popen(cmd)
    except FileNotFoundError:
        subprocess.Popen(["cosmic-term", "-e", "bash", "-c",
                          f"echo 'コマンドが見つかりません: {cmd[0]}'; read -p 'Enterキーで閉じます...'"])

def launch_cosmic(panel):
    try:
        subprocess.Popen(["cosmic-settings", panel])
    except Exception:
        subprocess.Popen(["cosmic-settings"])

CATEGORIES = [
    ("システム", "System", [
        ("セットアップウィザード", "Setup Wizard", "system-software-install-symbolic",
         "初期設定ウィザードを再実行（アップデート通知確認等）" if IS_JA else "Re-run setup wizard (e.g. for update notes)",
         "SPECIAL_SETUP_WIZARD"),
        ("バッテリー", "Battery", "battery-full-symbolic",
         "パーセント表示・電源モード・省電力設定" if IS_JA else "Percentage, power mode, and energy saving",
         "power"),
        ("言語・ロケーション", "Language & Region", "preferences-desktop-locale-symbolic",
         "表示言語・地域・日付書式の設定（ja_JP 推奨）" if IS_JA else "Language, region, and date format (ja_JP recommended)",
         "region-language"),
        ("ネットワーク接続", "Network", "network-wireless-symbolic",
         "Wi-Fi / 有線 / VPN の接続管理" if IS_JA else "Manage Wi-Fi, wired, and VPN connections",
         "network"),
        ("Bluetooth", "Bluetooth", "bluetooth-symbolic",
         "Bluetooth デバイスの検出・ペアリング" if IS_JA else "Discover and pair Bluetooth devices",
         None),
        ("オーディオ（イコライザー付き）", "Audio (with Equalizer)", "multimedia-volume-control-symbolic",
         "音量・出力デバイス・NgeOS イコライザー" if IS_JA else "Volume, output devices, and NgeOS equalizer",
         "sound"),
        ("入力メソッド（Fcitx5）", "Input Method (Fcitx5)", "input-keyboard-symbolic",
         "Fcitx5 設定（Mozc 日本語入力）" if IS_JA else "Fcitx5 configuration (Mozc Japanese input)",
         "SPECIAL_FCITX5"),
        ("日時", "Date & Time", "preferences-system-time-symbolic",
         "タイムゾーン・時刻同期・表示形式" if IS_JA else "Timezone, NTP, and time format",
         "time"),
        ("ユーザー管理", "Users", "system-users-symbolic",
         "ユーザーアカウント・パスワード・自動ログイン" if IS_JA else "User accounts, passwords, and auto-login",
         "users"),
    ]),
    ("ハードウェア", "Hardware", [
        ("ディスク容量と診断", "Disk & Diagnostics", "drive-harddisk-symbolic",
         "空き容量・SMART 健康診断" if IS_JA else "Free space and SMART health check",
         "SPECIAL_DISK"),
        ("ディスプレイ", "Display", "video-display-symbolic",
         "解像度・リフレッシュレート・配置" if IS_JA else "Resolution, refresh rate, and arrangement",
         "desktop"),
        ("入力デバイス", "Input Devices", "input-mouse-symbolic",
         "キーボード・マウス・タッチパッド" if IS_JA else "Keyboard, mouse, and touchpad",
         "touchpad"),
        ("ナイトライト", "Night Light", "weather-clear-night-symbolic",
         "色温度（ブルーライト軽減）調整" if IS_JA else "Color temperature adjustment",
         "SPECIAL_NIGHTLIGHT"),
    ]),
    ("アプリと権限", "Apps & Permissions", [
        ("アプリ一覧・権限", "Applications & Permissions", "application-x-executable-symbolic",
         "インストール済みアプリ・Flatpak 権限の管理" if IS_JA else "Installed apps and Flatpak permissions",
         "applications"),
        ("自動更新", "Automatic Updates", "software-update-available-symbolic",
         "OS 更新の自動取得 ON/OFF・手動更新" if IS_JA else "Auto-stage OS updates toggle and manual update",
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

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(840)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        title_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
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
        box.append(title_box)

        for cat_ja, cat_en, items in CATEGORIES:
            grp = Adw.PreferencesGroup()
            grp.set_title(cat_ja if IS_JA else cat_en)
            box.append(grp)

            for item_ja, item_en, icon_name, desc_ja, desc_en, panel in items:
                row = Adw.ActionRow()
                row.set_title(item_ja if IS_JA else item_en)
                row.set_subtitle(desc_ja if IS_JA else desc_en)
                row.set_activatable(True)
                row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
                row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
                row.connect("activated", self._on_item, panel)
                grp.add(row)

        # 外部ツールリンク
        grp_ext = Adw.PreferencesGroup()
        grp_ext.set_title("外部設定ツール" if IS_JA else "External Settings")
        box.append(grp_ext)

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
        if panel == "SPECIAL_SETUP_WIZARD":
            safe_popen(["/usr/local/bin/ngeos-setup-wizard", "--mode=version-update"])
        elif panel == "SPECIAL_FCITX5":
            safe_popen(["fcitx5-configtool"])
        elif panel == "SPECIAL_DISK":
            safe_popen(["/usr/local/bin/ngeos-disk-health"])
        elif panel == "SPECIAL_NIGHTLIGHT":
            safe_popen(["/usr/local/bin/ngeos-nightlight"])
        elif panel == "SPECIAL_UPDATE":
            safe_popen(["/usr/local/bin/ngeos-system-manager"])
        elif panel is None:
            safe_popen(["cosmic-settings"])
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

# ==============================================================================
# 34. 専用アプリ㉔：NgeOS セットアップウィザード（first-boot / version-update）
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-setup-wizard
#!/usr/bin/env python3
import os, sys, re, locale, subprocess, threading, tempfile, unicodedata
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
gi.require_version('Gdk', '4.0')
from gi.repository import Gtk, Adw, Gio, GLib, Gdk

def _detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    try:
        if (locale.getlocale()[0] or "").startswith("ja"):
            return True
    except Exception:
        pass
    return False

IS_JA = _detect_ja()

MODE = "auto"
for arg in sys.argv[1:]:
    if arg == "--mode=first-boot":
        MODE = "first-boot"
    elif arg == "--mode=version-update":
        MODE = "version-update"

def T(ja, en):
    return ja if IS_JA else en

def get_current_version():
    try:
        with open("/usr/share/ngeos/version", "r") as f:
            for line in f:
                if line.startswith("NGEOS_VERSION="):
                    return line.strip().split("=", 1)[1]
    except Exception:
        pass
    return "0.1.2"

def has_real_users():
    try:
        r = subprocess.run(["getent", "passwd"], capture_output=True, text=True, timeout=3)
        for line in r.stdout.splitlines():
            parts = line.split(":")
            if len(parts) < 3:
                continue
            try:
                uid = int(parts[2])
            except ValueError:
                continue
            if 1000 <= uid < 60000 and parts[0] not in ("setup", "nobody", "nfsnobody"):
                return True
    except Exception:
        pass
    return False

def detect_timezone():
    try:
        with open("/etc/timezone", "r") as f:
            return f.read().strip()
    except Exception:
        pass
    return "Asia/Tokyo"

def suggest_username(fullname):
    if not fullname:
        return ""
    normalized = unicodedata.normalize("NFKD", fullname).encode("ascii", "ignore").decode()
    s = re.sub(r"[^a-z0-9]", "", normalized.lower())[:20]
    if not s:
        return ""
    if not s[0].isalpha():
        s = "user" + s
    return s

def check_network():
    try:
        r = subprocess.run(
            ["nmcli", "-t", "-f", "STATE", "g", "connectivity"],
            capture_output=True, text=True, timeout=3)
        return r.stdout.strip() in ("full", "limited")
    except Exception:
        return False

class StepPage(Gtk.Box):
    def __init__(self, icon_name, title, description, content_widget=None,
                 icon_size=112, auto_focus=True):
        super().__init__(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        self.auto_focus = auto_focus
        self.content_widget = content_widget

        clamp = Adw.Clamp()
        clamp.set_maximum_size(560)
        clamp.set_margin_top(56)
        clamp.set_margin_bottom(24)
        clamp.set_vexpand(True)
        self.append(clamp)

        inner = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(inner)

        icon = Gtk.Image.new_from_icon_name(icon_name)
        icon.set_pixel_size(icon_size)
        icon.set_halign(Gtk.Align.CENTER)
        icon.set_margin_bottom(4)
        icon.add_css_class("ngeos-step-icon")
        inner.append(icon)

        title_label = Gtk.Label()
        title_label.set_markup(
            f"<span size='xx-large' weight='bold'>{GLib.markup_escape_text(title)}</span>")
        title_label.set_halign(Gtk.Align.CENTER)
        title_label.set_justify(Gtk.Justification.CENTER)
        title_label.set_wrap(True)
        inner.append(title_label)

        if description:
            desc_label = Gtk.Label(label=description)
            desc_label.set_halign(Gtk.Align.CENTER)
            desc_label.set_justify(Gtk.Justification.CENTER)
            desc_label.set_wrap(True)
            desc_label.set_max_width_chars(48)
            desc_label.add_css_class("dim-label")
            desc_label.add_css_class("body")
            inner.append(desc_label)

        if content_widget:
            content_widget.set_margin_top(16)
            inner.append(content_widget)

        self.connect("map", self._on_map)

    def _on_map(self, _w):
        if self.auto_focus and self.content_widget:
            GLib.idle_add(self._focus_first, self.content_widget)

    def _focus_first(self, w):
        if isinstance(w, (Adw.EntryRow, Adw.PasswordEntryRow)):
            w.grab_focus()
            return False
        if isinstance(w, Adw.PreferencesGroup):
            return False
        child = w.get_first_child()
        while child:
            if not self._focus_first(child):
                return False
            child = child.get_next_sibling()
        return True

class SetupWizard(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title(T("NgeOS セットアップ", "NgeOS Setup"))
        self.set_default_size(980, 760)

        self.version = get_current_version()
        self.needs_user_creation = not has_real_users()
        self.mode = MODE
        if self.mode == "auto":
            self.mode = "first-boot" if self.needs_user_creation else "version-update"

        if self.mode == "first-boot":
            self.fullscreen()

        self.chosen_lang = "ja_JP.UTF-8" if IS_JA else "en_US.UTF-8"
        self.chosen_tz = detect_timezone()
        self.username = ""
        self.fullname = ""
        self.password = ""
        self.is_admin = True
        self.autologin = True
        self.analytics_optin = False
        self._finalizing = False

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)

        header = Adw.HeaderBar()
        header.set_show_end_title_buttons(self.mode != "first-boot")
        self.step_label = Gtk.Label()
        self.step_label.add_css_class("caption")
        self.step_label.add_css_class("dim-label")
        header.pack_start(self.step_label)

        self.dots_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        self.dots_box.set_valign(Gtk.Align.CENTER)
        header.set_title_widget(self.dots_box)
        root.append(header)

        self.stack = Gtk.Stack()
        self.stack.set_transition_type(Gtk.StackTransitionType.SLIDE_LEFT_RIGHT)
        self.stack.set_transition_duration(280)
        self.stack.set_vexpand(True)
        root.append(self.stack)

        self.page_names = []
        self._build_pages()

        footer = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        footer.set_margin_top(16)
        footer.set_margin_bottom(22)
        footer.set_margin_start(36)
        footer.set_margin_end(36)
        root.append(footer)

        self.back_btn = Gtk.Button(label=T("戻る", "Back"))
        self.back_btn.add_css_class("pill")
        self.back_btn.connect("clicked", lambda b: self._go_back())
        footer.append(self.back_btn)

        spacer = Gtk.Box()
        spacer.set_hexpand(True)
        footer.append(spacer)

        self.next_btn = Gtk.Button(label=T("次へ", "Continue"))
        self.next_btn.add_css_class("suggested-action")
        self.next_btn.add_css_class("pill")
        self.next_btn.set_size_request(140, -1)
        self.next_btn.connect("clicked", lambda b: self._go_next())
        footer.append(self.next_btn)

        kc = Gtk.EventControllerKey()
        kc.connect("key-pressed", self._on_key)
        self.add_controller(kc)

        self._install_css()
        self._update_ui()

    def _build_pages(self):
        if self.mode == "first-boot":
            self._build_first_boot_pages()
        else:
            self._build_version_update_pages()

    def _build_first_boot_pages(self):
        self._add_page("welcome", StepPage(
            "system-software-install-symbolic",
            T("NgeOS へようこそ", "Welcome to NgeOS"),
            T("次世代のイミュータブル OS をセットアップします。\n数分で完了します。",
              "Set up your next-generation immutable OS.\nTakes just a few minutes.")))

        lang_content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        grp = Adw.PreferencesGroup()
        grp.set_title(T("表示言語", "Display Language"))
        self.lang_row = Adw.ComboRow()
        self.lang_row.set_title(T("言語", "Language"))
        self.lang_row.set_model(Gtk.StringList.new([
            "日本語 (Japanese) - ja_JP.UTF-8",
            "English (US) - en_US.UTF-8",
        ]))
        self.lang_row.set_selected(0 if IS_JA else 1)
        grp.add(self.lang_row)
        lang_content.append(grp)
        self._add_page("language", StepPage(
            "preferences-desktop-locale-symbolic",
            T("言語を選択", "Choose Your Language"),
            T("後からコントロールパネルで変更できます。",
              "You can change it later in Control Panel."),
            lang_content))

        tz_content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        grp_tz = Adw.PreferencesGroup()
        grp_tz.set_title(T("タイムゾーン", "Timezone"))
        self.tz_row = Adw.ComboRow()
        self.tz_row.set_title(T("地域", "Region"))
        tz_list = [
            "Asia/Tokyo (日本標準時)",
            "UTC",
            "America/New_York (Eastern)",
            "America/Los_Angeles (Pacific)",
            "Europe/London (GMT)",
            "Europe/Berlin (CET)",
        ]
        self.tz_row.set_model(Gtk.StringList.new(tz_list))
        idx = 0
        if self.chosen_tz == "UTC":
            idx = 1
        elif self.chosen_tz.startswith("America/New_York"):
            idx = 2
        elif self.chosen_tz.startswith("America/Los_Angeles"):
            idx = 3
        elif self.chosen_tz.startswith("Europe/London"):
            idx = 4
        elif self.chosen_tz.startswith("Europe/Berlin"):
            idx = 5
        self.tz_row.set_selected(idx)
        grp_tz.add(self.tz_row)
        tz_content.append(grp_tz)
        self._add_page("timezone", StepPage(
            "preferences-system-time-symbolic",
            T("タイムゾーン", "Set Timezone"),
            T("お住まいの地域を選択してください。", "Choose the region you're in."),
            tz_content))

        net_content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        grp_net = Adw.PreferencesGroup()
        connected = check_network()
        status_row = Adw.ActionRow()
        status_row.set_title(T("接続状態", "Connection Status"))
        status_row.set_subtitle(T("オンライン", "Online") if connected else T("オフライン", "Offline"))
        status_row.add_prefix(Gtk.Image.new_from_icon_name(
            "network-wireless-signal-excellent-symbolic" if connected
            else "network-wireless-offline-symbolic"))
        grp_net.add(status_row)

        net_btn_row = Adw.ActionRow()
        net_btn_row.set_title(T("Wi-Fi 設定を開く", "Open Wi-Fi Settings"))
        net_btn_row.set_subtitle(T("ネットワークに接続します", "Connect to a network"))
        net_btn_row.set_activatable(True)
        net_btn_row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
        net_btn_row.connect("activated",
            lambda r: subprocess.Popen(["cosmic-settings", "network"]))
        grp_net.add(net_btn_row)
        net_content.append(grp_net)
        self._add_page("network", StepPage(
            "network-wireless-symbolic",
            T("ネットワークに接続", "Connect to Network"),
            T("セットアップに必須ではありません。後からでも接続できます。",
              "Not required for setup. You can connect later."),
            net_content))

        an_content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        grp_an = Adw.PreferencesGroup()
        grp_an.set_title(T("利用状況の共有", "Usage Data"))
        self.analytics_row = Adw.SwitchRow()
        self.analytics_row.set_title(T("匿名の利用統計を送信", "Send anonymous usage statistics"))
        self.analytics_row.set_subtitle(T("NgeOS の改善に役立ちます（任意）",
                                          "Helps improve NgeOS (optional)"))
        self.analytics_row.set_active(False)
        grp_an.add(self.analytics_row)
        an_content.append(grp_an)
        self._add_page("analytics", StepPage(
            "utilities-system-monitor-symbolic",
            T("プライバシー設定", "Privacy"),
            T("既定では送信しません。あなたの選択を尊重します。",
              "Off by default. Your choice is respected."),
            an_content))

        if self.needs_user_creation:
            self._build_user_creation_page()

        finish_content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        grp_sum = Adw.PreferencesGroup()
        grp_sum.set_title(T("設定内容", "Summary"))
        self.summary_row = Adw.ActionRow()
        self.summary_row.set_title(T("準備が整いました", "Ready to apply"))
        self.summary_row.set_subtitle(T("「完了」でセットアップを実行します。",
                                        "Click Finish to apply settings."))
        grp_sum.add(self.summary_row)
        finish_content.append(grp_sum)
        self._add_page("finish", StepPage(
            "emblem-ok-symbolic",
            T("準備完了", "Ready to Go"),
            T("セットアップを適用して、まもなく再起動します。",
              "Setup will be applied and the system will reboot."),
            finish_content))

    def _build_user_creation_page(self):
        content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)

        form = Adw.PreferencesGroup()
        form.set_title(T("アカウント情報", "Account Information"))
        content.append(form)

        self.username_row = Adw.EntryRow()
        self.username_row.set_title(T("ユーザー名（半角英数字）", "Username (letters, digits)"))
        self.username_row.connect("changed", self._on_username_changed)
        form.add(self.username_row)

        self.fullname_row = Adw.EntryRow()
        self.fullname_row.set_title(T("フルネーム（任意）", "Full Name (optional)"))
        self.fullname_row.connect("changed", self._on_fullname_changed)
        form.add(self.fullname_row)

        self.password_row = Adw.PasswordEntryRow()
        self.password_row.set_title(T("パスワード（8文字以上）", "Password (min 8 chars)"))
        self.password_row.connect("changed", self._on_password_changed)
        form.add(self.password_row)

        self.confirm_row = Adw.PasswordEntryRow()
        self.confirm_row.set_title(T("パスワード（確認）", "Confirm Password"))
        self.confirm_row.connect("changed", self._on_password_changed)
        form.add(self.confirm_row)

        self.strength_bar = Gtk.ProgressBar()
        self.strength_bar.set_margin_top(6)
        self.strength_bar.set_margin_start(12)
        self.strength_bar.set_margin_end(12)
        form.add(self.strength_bar)

        self.strength_lbl = Gtk.Label(label="")
        self.strength_lbl.set_margin_start(12)
        self.strength_lbl.set_margin_end(12)
        self.strength_lbl.add_css_class("caption")
        self.strength_lbl.add_css_class("dim-label")
        form.add(self.strength_lbl)

        opts = Adw.PreferencesGroup()
        opts.set_title(T("オプション", "Options"))
        content.append(opts)

        self.admin_row = Adw.SwitchRow()
        self.admin_row.set_title(T("管理者権限を付与", "Administrator privileges"))
        self.admin_row.set_subtitle(T("sudo で管理コマンドを実行可能", "Grant sudo access"))
        self.admin_row.set_active(True)
        opts.add(self.admin_row)

        self.autologin_row = Adw.SwitchRow()
        self.autologin_row.set_title(T("自動ログイン", "Auto login"))
        self.autologin_row.set_subtitle(T("パスワード入力なしで起動", "Log in without password"))
        self.autologin_row.set_active(True)
        opts.add(self.autologin_row)

        self._add_page("user", StepPage(
            "avatar-default-symbolic",
            T("アカウント作成", "Create Your Account"),
            T("初回ログインに使用するアカウントを作成します。",
              "Create the account for your first login."),
            content))

    def _build_version_update_pages(self):
        content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        grp = Adw.PreferencesGroup()
        grp.set_title(f"NgeOS {self.version} (Genesis)")
        content.append(grp)

        changes = [
            (T("日本語ロケールの完全対応", "Complete Japanese localization"),
             T("全アプリで ja_JP を維持", "ja_JP maintained across all apps")),
            (T("コントロールパネル追加", "Control Panel added"),
             T("全設定を 1 か所に統合", "All settings in one hub")),
            (T("自動更新 ON/OFF スイッチ", "Automatic update toggle"),
             T("rpm-ostree 自動更新を GUI 制御", "GUI control of rpm-ostree auto updates")),
            (T("Wine 日本語入力対応", "Japanese input for Wine"),
             T("cjkfonts 自動導入 + フォント置換", "cjkfonts auto-installed + font replacements")),
            (T("セットアップウィザードの刷新", "Redesigned Setup Wizard"),
             T("Mac 超えのセットアップ体験", "Setup experience beyond Mac")),
        ]
        for title, sub in changes:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.add_prefix(Gtk.Image.new_from_icon_name("emblem-ok-symbolic"))
            grp.add(row)

        self._add_page("whats-new", StepPage(
            "application-x-executable-symbolic",
            T("アップデート完了", "Update Complete"),
            T(f"NgeOS {self.version} へようこそ。主な変更点は以下の通りです。",
              f"Welcome to NgeOS {self.version}. Here are the highlights."),
            content))

        self._add_page("finish", StepPage(
            "emblem-ok-symbolic",
            T("さあ、始めましょう", "You're All Set"),
            T("最新の NgeOS をお楽しみください。",
              "Enjoy the latest NgeOS.")))

    def _add_page(self, name, widget):
        self.stack.add_named(widget, name)
        self.page_names.append(name)
        dot = Gtk.DrawingArea()
        dot.set_size_request(8, 8)
        dot.add_css_class("ngeos-dot")
        self.dots_box.append(dot)

    def _on_username_changed(self, entry):
        t = entry.get_text()
        if t and not re.match(r"^[a-z][a-z0-9_-]{2,31}$", t):
            entry.add_css_class("error")
        else:
            entry.remove_css_class("error")
        self._update_ui()

    def _on_fullname_changed(self, entry):
        if hasattr(self, "username_row") and not self.username_row.get_text():
            suggestion = suggest_username(entry.get_text())
            if suggestion:
                self.username_row.set_text(suggestion)

    def _on_password_changed(self, entry):
        pw = self.password_row.get_text()
        cf = self.confirm_row.get_text()
        strength, label = 0.0, ""
        if len(pw) >= 8:
            strength, label = 0.3, T("弱い", "Weak")
        if len(pw) >= 12:
            strength, label = 0.6, T("普通", "Medium")
        if len(pw) >= 12 and re.search(r"[A-Z]", pw) and re.search(r"[0-9]", pw):
            strength, label = 0.95, T("強い", "Strong")
        self.strength_bar.set_fraction(strength)
        self.strength_lbl.set_text(label)
        if cf and pw != cf:
            self.confirm_row.add_css_class("error")
        else:
            self.confirm_row.remove_css_class("error")
        self._update_ui()

    def _is_current_valid(self):
        cur = self.stack.get_visible_child_name()
        if cur == "user":
            u = self.username_row.get_text().strip()
            p = self.password_row.get_text()
            c = self.confirm_row.get_text()
            if not re.match(r"^[a-z][a-z0-9_-]{2,31}$", u):
                return False
            if len(p) < 8 or p != c:
                return False
        return True

    def _update_ui(self):
        cur = self.stack.get_visible_child_name()
        idx = self.page_names.index(cur) if cur in self.page_names else 0
        total = len(self.page_names)
        self.step_label.set_text(T(f"ステップ {idx + 1} / {total}", f"Step {idx + 1} of {total}"))
        child = self.dots_box.get_first_child()
        i = 0
        while child:
            if i == idx:
                child.add_css_class("active")
            else:
                child.remove_css_class("active")
            child = child.get_next_sibling()
            i += 1
        self.back_btn.set_visible(idx > 0)
        self.next_btn.set_label(T("完了", "Finish") if idx == total - 1 else T("次へ", "Continue"))
        self.next_btn.set_sensitive(self._is_current_valid())

    def _go_back(self):
        cur = self.stack.get_visible_child_name()
        idx = self.page_names.index(cur)
        if idx > 0:
            self.stack.set_visible_child_name(self.page_names[idx - 1])
            self._update_ui()

    def _go_next(self):
        if self._finalizing or not self._is_current_valid():
            return
        cur = self.stack.get_visible_child_name()
        idx = self.page_names.index(cur)
        total = len(self.page_names)

        if cur == "language":
            self.chosen_lang = ("ja_JP.UTF-8" if self.lang_row.get_selected() == 0 else "en_US.UTF-8")
        elif cur == "timezone":
            items = ["Asia/Tokyo", "UTC", "America/New_York", "America/Los_Angeles", "Europe/London", "Europe/Berlin"]
            self.chosen_tz = items[self.tz_row.get_selected()]
        elif cur == "analytics":
            self.analytics_optin = self.analytics_row.get_active()
        elif cur == "user":
            self.username = self.username_row.get_text().strip()
            self.fullname = self.fullname_row.get_text().strip() or self.username
            self.password = self.password_row.get_text()
            self.is_admin = self.admin_row.get_active()
            self.autologin = self.autologin_row.get_active()

        if idx == total - 1:
            self._finalize()
        else:
            self.stack.set_visible_child_name(self.page_names[idx + 1])
            self._update_ui()

    def _on_key(self, _c, keyval, _kc, state):
        if self._finalizing:
            return False
        if keyval == Gdk.KEY_Return and not (state & Gdk.ModifierType.SHIFT_MASK):
            if isinstance(self.get_focus(), Gtk.Button):
                return False
            self._go_next()
            return True
        if keyval == Gdk.KEY_Escape:
            self._go_back()
            return True
        return False

    def _finalize(self):
        self._finalizing = True
        if self.mode == "first-boot":
            self._finalize_first_boot()
        else:
            self._finalize_version_update()

    def _finalize_first_boot(self):
        self._show_loading(T("セットアップを適用しています…", "Applying setup…"))
        script = self._build_finalize_script()

        def worker():
            try:
                fd, path = tempfile.mkstemp(prefix="ngeos-setup-", suffix=".sh")
                with os.fdopen(fd, "w") as f:
                    f.write(script)
                os.chmod(path, 0o700)
                r = subprocess.run(["sudo", "bash", path], capture_output=True, text=True, timeout=180)
                try:
                    os.unlink(path)
                except Exception:
                    pass
                if r.returncode != 0:
                    GLib.idle_add(self._show_error, r.stderr or r.stdout)
                else:
                    GLib.idle_add(self._show_reboot)
            except Exception as e:
                GLib.idle_add(self._show_error, str(e))

        threading.Thread(target=worker, daemon=True).start()

    def _build_finalize_script(self):
        is_admin = "true" if self.is_admin else "false"
        autologin = "true" if self.autologin else "false"
        analytics = "true" if self.analytics_optin else "false"
        return f"""
set -e
userdel -r setup 2>/dev/null || true
rm -rf /home/setup 2>/dev/null || true
useradd -m -u 1000 -c "{self.fullname}" -s /bin/bash {self.username}
if [ "{is_admin}" = "true" ]; then
    usermod -aG wheel {self.username}
fi
echo "{self.username}:{self.password}" | chpasswd
cat > /etc/locale.conf << 'LEOF'
LANG={self.chosen_lang}
LEOF
ln -sf /usr/share/zoneinfo/{self.chosen_tz} /etc/localtime
echo "{self.chosen_tz}" > /etc/timezone
if [ "{autologin}" = "true" ]; then
    cat > /etc/greetd/config.toml << 'GEOF'
[terminal]
vt = 1

[initial_session]
command = "cosmic-session"
user = "{self.username}"

[default_session]
command = "cosmic-greeter"
user = "greetd"
GEOF
    chmod 0644 /etc/greetd/config.toml
else
    cp /etc/greetd/config.toml.login /etc/greetd/config.toml
fi
mkdir -p "/home/{self.username}/.config/cosmic/com.system76.CosmicBackground/v1"
cat > "/home/{self.username}/.config/cosmic/com.system76.CosmicBackground/v1/all" << 'BGEOF'
(
    output: "all",
    source: Path("/usr/share/backgrounds/ngeos/default.png"),
    filter_by_theme: true,
    rotation_frequency: 300,
    filter_method: Lanczos,
    scaling_mode: Zoom,
    sampling_method: Alphanumeric,
)
BGEOF
mkdir -p "/home/{self.username}/.config/ngeos"
touch "/home/{self.username}/.config/ngeos/version-{self.version}-done"
if [ "{analytics}" = "true" ]; then
    touch "/home/{self.username}/.config/ngeos/analytics-optin"
fi
chown -R {self.username}:{self.username} "/home/{self.username}/.config"
mkdir -p /var/lib/ngeos
touch /var/lib/ngeos/first-setup-done
echo "{self.version}" > /var/lib/ngeos/setup-version-done
sleep 2
systemctl reboot
"""

    def _finalize_version_update(self):
        try:
            marker_dir = os.path.expanduser("~/.config/ngeos")
            os.makedirs(marker_dir, exist_ok=True)
            with open(os.path.join(marker_dir, f"version-{self.version}-done"), "w") as f:
                f.write("done")
            self.close()
        except Exception as e:
            self._show_error(str(e))

    def _show_loading(self, message):
        page = StepPage("emblem-synchronizing-symbolic", message,
                        T("しばらくお待ちください…", "Please wait…"),
                        auto_focus=False)
        sp = Gtk.Spinner()
        sp.set_size_request(48, 48)
        sp.set_halign(Gtk.Align.CENTER)
        sp.start()
        page.append(sp)
        self.stack.add_named(page, "__loading")
        self.stack.set_visible_child_name("__loading")
        self.back_btn.set_visible(False)
        self.next_btn.set_visible(False)
        self.step_label.set_text("")

    def _show_error(self, msg):
        self._finalizing = False
        dlg = Adw.MessageDialog(
            transient_for=self,
            heading=T("エラーが発生しました", "An error occurred"),
            body=str(msg)[:1500])
        dlg.add_response("close", T("閉じる", "Close"))
        dlg.present()
        self.next_btn.set_visible(True)
        self.next_btn.set_sensitive(True)
        self.back_btn.set_visible(True)
        self._update_ui()

    def _show_reboot(self):
        page = StepPage("system-reboot-symbolic",
                        T("再起動してください", "Please Reboot"),
                        T("セットアップが完了しました。まもなく自動的に再起動します。",
                          "Setup complete. Rebooting shortly."),
                        auto_focus=False)
        self.stack.add_named(page, "__reboot")
        self.stack.set_visible_child_name("__reboot")
        self.back_btn.set_visible(False)
        self.next_btn.set_visible(False)

    def _install_css(self):
        css = Gtk.CssProvider()
        css.load_from_data(b"""
            window { background: transparent; }
            .ngeos-step-icon { color: alpha(currentColor, 0.92); }
            .ngeos-dot {
                border-radius: 999px;
                background: alpha(currentColor, 0.22);
                min-width: 8px; min-height: 8px;
                transition: background 200ms ease, transform 200ms ease;
            }
            .ngeos-dot.active {
                background: @accent_bg_color;
                transform: scale(1.3);
            }
            entry.error, entry.error:focus { color: @destructive_color; }
            button.pill { padding: 8px 22px; min-height: 36px; }
        """)
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(), css,
            Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)

class SetupApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Setup",
                         flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or SetupWizard(application=self)
        win.present()

if __name__ == "__main__":
    SetupApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-setup-wizard

cat > /usr/share/applications/org.ngeos.Setup.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Setup
Name[ja]=NgeOS セットアップ
Comment=NgeOS first-boot and version-update wizard
Comment[ja]=NgeOS の初回セットアップ・バージョンアップデートウィザード
Exec=/usr/local/bin/ngeos-setup-wizard
Icon=system-software-install
Terminal=false
Type=Application
NoDisplay=true
Categories=System;
EOF

# ==============================================================================
# 35. ISO インストーラUI（Calamares branding）
# ==============================================================================
mkdir -p /etc/calamares/branding/ngeos
cat > /etc/calamares/branding/ngeos/branding.desc << 'EOF'
---
componentName: ngeos
productName: NgeOS
shortProductName: NgeOS
version: "0.1.2"
shortVersion: "0.1.2"
versionedName: "NgeOS 0.1.2 (Genesis)"
shortVersionedName: "NgeOS 0.1.2"
bootloaderEntryName: NgeOS
productLogo: "logo.png"
productIcon: "logo.png"
productWelcome: "welcome.png"
slideshow: "show.qml"
style:
   sidebarBackground: "#1a1b26"
   sidebarText: "#c0caf5"
   sidebarTextSelect: "#7aa2f7"
   sidebarTextHighlight: "#bb9af7"
strings:
    welcomeStyleCalamares: "Welcome to NgeOS"
    welcome: "NgeOS へようこそ"
    bootsplash: "NgeOS を起動しています..."
    translating: "翻訳中..."
    debug: "デバッグ"
    fc: "ファイルシステム"
    options: "オプション"
    part: "パーティション"
    disk: "ディスク"
    device: "デバイス"
    size: "サイズ"
    mount: "マウント"
EOF

mkdir -p /etc/calamares/modules
cat > /etc/calamares/modules/ngeos-install.conf << 'EOF'
---
dontChroot: true
timeout: 3600
script:
    - "/usr/local/bin/ngeos-installer-run.sh"
EOF

cat > /usr/local/bin/ngeos-installer-run.sh << 'EOF'
#!/bin/bash
set -euo pipefail
DISK="${DISK:-/dev/nvme0n1}"
echo "NgeOS を ${DISK} にインストールしています..."
bootc install to-disk \
    --bootloader=grub \
    --wipe \
    --generic-image \
    --filesystem=ext4 \
    "${DISK}"
EOF
chmod +x /usr/local/bin/ngeos-installer-run.sh

# ==============================================================================
# 36. 最終処理
# ==============================================================================
update-desktop-database /usr/share/applications 2>/dev/null || true
dnf5 clean all

echo "=== NgeOS ver0.1.2 (Genesis) build 完了 ==="
echo "=== 全 24 アプリ統合 ==="
