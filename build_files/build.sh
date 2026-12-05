#!/bin/bash
set -euo pipefail

# ==============================================================================
# NgeOS build.sh (Refined & Unified)
# Fedora 44 bootc base / COSMIC Desktop / EN & JP Support / Immutable
# ==============================================================================

export LANG=C.UTF-8
export LC_ALL=C.UTF-8

# Ensure DNF does not strip language packs or documentation prematurely
sed -i '/^override_install_langs/d' /etc/dnf/dnf.conf 2>/dev/null || true

# ==============================================================================
# 0. ロケール・タイムゾーン・キーボード・コンソール（日英両対応基盤）
# ==============================================================================
dnf5 install -y \
    glibc-langpack-en \
    glibc-langpack-ja \
    langpacks-en \
    langpacks-ja \
    glibc-common \
    google-noto-sans-cjk-jp-fonts

cat > /etc/locale.conf << 'EOF'
LANG=en_US.UTF-8
LC_CTYPE=en_US.UTF-8
LC_NUMERIC=en_US.UTF-8
LC_TIME=en_US.UTF-8
LC_COLLATE=en_US.UTF-8
LC_MONETARY=en_US.UTF-8
LC_MESSAGES=en_US.UTF-8
LC_PAPER=en_US.UTF-8
LC_NAME=en_US.UTF-8
LC_ADDRESS=en_US.UTF-8
LC_TELEPHONE=en_US.UTF-8
LC_MEASUREMENT=en_US.UTF-8
LC_IDENTIFICATION=en_US.UTF-8
EOF

cat > /etc/vconsole.conf << 'EOF'
KEYMAP=jp106
EOF

ln -sf /usr/share/zoneinfo/Asia/Tokyo /etc/localtime
echo "Asia/Tokyo" > /etc/timezone

# ==============================================================================
# 1. OS 表示名を NgeOS に設定
# ==============================================================================
sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="NgeOS"/' /usr/lib/os-release
sed -i 's/^NAME=.*/NAME="NgeOS"/' /usr/lib/os-release

# ==============================================================================
# 2. bootc 必須 + COSMIC デスクトップ + GUI 基盤 + インストーラ（GRUB/EFI）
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
    systemd-boot-unsigned \
    smartmontools \
    nvme-cli \
    easyeffects \
    pipewire-utils \
    upower \
    grim \
    slurp \
    wl-clipboard \
    brightnessctl \
    wlsunset

# ==============================================================================
# 3. 日本語入力（Fcitx5 + Mozc）と入力環境変数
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
Exec=sh -c 'if echo "${LANG:-} ${LC_ALL:-} ${LANGUAGE:-}" | grep -q "ja"; then exec fcitx5 -d; fi'
Type=Application
Categories=System;Utility;
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF

cat > /etc/environment << 'EOF'
GTK_IM_MODULE=fcitx
QT_IM_MODULE=fcitx
XMODIFIERS=@im=fcitx
SDL_IM_MODULE=fcitx
INPUT_METHOD=fcitx
EOF

cat > /etc/X11/xinit/xinputrc << 'EOF'
#!/bin/sh
export XMODIFIERS="@im=fcitx"
export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export SDL_IM_MODULE=fcitx
EOF
chmod +x /etc/X11/xinit/xinputrc

# ==============================================================================
# 4. Wine と winetricks（.exe 関連付け + 設定メニュー + 日本語フォント共有）
# ==============================================================================
dnf5 install -y \
    wine \
    wine.i686 \
    winetricks \
    cabextract \
    samba-winbind-clients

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
NOTO_REGULAR=$(find /usr/share/fonts -name "NotoSansCJK*Regular*" | head -n 1 || true)
NOTO_BOLD=$(find /usr/share/fonts -name "NotoSansCJK*Bold*" | head -n 1 || true)
[ -n "$NOTO_REGULAR" ] && ln -sf "$NOTO_REGULAR" "/usr/share/wine/fonts/$(basename "$NOTO_REGULAR")"
[ -n "$NOTO_BOLD" ] && ln -sf "$NOTO_BOLD" "/usr/share/wine/fonts/$(basename "$NOTO_BOLD")"

if [ -f /usr/share/wine/wine.inf ]; then
    if ! grep -q '^\[NgeOS.Fonts\]' /usr/share/wine/wine.inf; then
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
fi

# ==============================================================================
# 5. ClamAV ウイルス対策 + 定義自動更新
# ==============================================================================
dnf5 install -y \
    clamav \
    clamav-freshclam

systemctl enable clamav-freshclam.service 2>/dev/null || true

# ==============================================================================
# 6. コンテナ開発基盤（Podman Docker互換 + Distrobox + Git）
# ==============================================================================
dnf5 install -y \
    podman-docker \
    distrobox \
    git

systemctl enable podman.socket 2>/dev/null || true

# ==============================================================================
# 7. Flathub 有効化（フィルターなし）
# ==============================================================================
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo 2>/dev/null || true
flatpak remote-modify --no-filter --enable flathub 2>/dev/null || true

# ==============================================================================
# 7.5 ロケール同期・言語選択・NgeOS インストーラー基盤
# ==============================================================================
cat << 'EOF' > /usr/local/bin/ngeos-apply-locale
#!/usr/bin/env bash
set -euo pipefail

LOCALE_VAL="${1:-en_US.UTF-8}"
case "$LOCALE_VAL" in
    ja|ja_JP|ja_JP.UTF-8|ja_JP.utf8)
        TARGET_LANG="ja_JP.UTF-8"
        TARGET_MSG="ja_JP.UTF-8"
        TARGET_LANGUAGE="ja_JP:ja"
        ;;
    *)
        TARGET_LANG="en_US.UTF-8"
        TARGET_MSG="en_US.UTF-8"
        TARGET_LANGUAGE=""
        ;;
esac

if [ "$(id -u)" -eq 0 ]; then
    if [ -n "$TARGET_LANGUAGE" ]; then
        cat << LOCEOF > /etc/locale.conf
LANG=${TARGET_LANG}
LC_CTYPE=${TARGET_LANG}
LC_NUMERIC=${TARGET_LANG}
LC_TIME=${TARGET_LANG}
LC_COLLATE=${TARGET_LANG}
LC_MONETARY=${TARGET_LANG}
LC_MESSAGES=${TARGET_MSG}
LC_PAPER=${TARGET_LANG}
LC_NAME=${TARGET_LANG}
LC_ADDRESS=${TARGET_LANG}
LC_TELEPHONE=${TARGET_LANG}
LC_MEASUREMENT=${TARGET_LANG}
LC_IDENTIFICATION=${TARGET_LANG}
LANGUAGE=${TARGET_LANGUAGE}
LOCEOF
    else
        cat << LOCEOF > /etc/locale.conf
LANG=${TARGET_LANG}
LC_CTYPE=${TARGET_LANG}
LC_NUMERIC=${TARGET_LANG}
LC_TIME=${TARGET_LANG}
LC_COLLATE=${TARGET_LANG}
LC_MONETARY=${TARGET_LANG}
LC_MESSAGES=${TARGET_MSG}
LC_PAPER=${TARGET_LANG}
LC_NAME=${TARGET_LANG}
LC_ADDRESS=${TARGET_LANG}
LC_TELEPHONE=${TARGET_LANG}
LC_MEASUREMENT=${TARGET_LANG}
LC_IDENTIFICATION=${TARGET_LANG}
LOCEOF
    fi
    command -v localectl >/dev/null 2>&1 && localectl set-locale "LANG=$TARGET_LANG" 2>/dev/null || true
elif command -v pkexec >/dev/null 2>&1; then
    if [ -n "$TARGET_LANGUAGE" ]; then
        pkexec sh -c "printf 'LANG=%s\nLC_MESSAGES=%s\nLANGUAGE=%s\n' '$TARGET_LANG' '$TARGET_MSG' '$TARGET_LANGUAGE' > /etc/locale.conf" 2>/dev/null || true
    else
        pkexec sh -c "printf 'LANG=%s\nLC_MESSAGES=%s\n' '$TARGET_LANG' '$TARGET_MSG' > /etc/locale.conf" 2>/dev/null || true
    fi
fi

if [ -n "${HOME:-}" ]; then
    mkdir -p "$HOME/.config/environment.d"
    if [ -n "$TARGET_LANGUAGE" ]; then
        printf 'LANG=%s\nLC_MESSAGES=%s\nLANGUAGE=%s\n' "$TARGET_LANG" "$TARGET_MSG" "$TARGET_LANGUAGE" > "$HOME/.config/environment.d/10-ngeos-locale.conf"
    else
        printf 'LANG=%s\nLC_MESSAGES=%s\n' "$TARGET_LANG" "$TARGET_MSG" > "$HOME/.config/environment.d/10-ngeos-locale.conf"
    fi
fi

export LANG="$TARGET_LANG" LC_MESSAGES="$TARGET_MSG"
if [ -n "$TARGET_LANGUAGE" ]; then
    export LANGUAGE="$TARGET_LANGUAGE"
    systemctl --user import-environment LANG LC_MESSAGES LANGUAGE 2>/dev/null || true
    dbus-update-activation-environment --systemd LANG LC_MESSAGES LANGUAGE 2>/dev/null || true
else
    unset LANGUAGE 2>/dev/null || true
    systemctl --user unset-environment LANGUAGE 2>/dev/null || true
    systemctl --user import-environment LANG LC_MESSAGES 2>/dev/null || true
    dbus-update-activation-environment --systemd LANG LC_MESSAGES 2>/dev/null || true
fi
EOF
chmod +x /usr/local/bin/ngeos-apply-locale

cat << 'EOF' > /usr/local/bin/ngeos-sync-locale
#!/usr/bin/env bash
set -euo pipefail

CUR_LANG=""
if [ -f /etc/locale.conf ]; then
    while IFS='=' read -r k v; do
        v="${v%\"}"; v="${v#\"}"
        if [ "$k" = "LANG" ] && [ -n "$v" ]; then
            CUR_LANG="$v"
            break
        fi
    done < /etc/locale.conf
fi

exec /usr/local/bin/ngeos-apply-locale "${CUR_LANG:-${LANG:-en_US.UTF-8}}"
EOF
chmod +x /usr/local/bin/ngeos-sync-locale

cat << 'EOF' > /etc/profile.d/ngeos-locale.sh
if [ -f /etc/locale.conf ]; then
    while IFS='=' read -r k v; do
        v="${v%\"}"; v="${v#\"}"
        case "$k" in
            LANG) [ -n "$v" ] && export LANG="$v" ;;
            LC_MESSAGES) [ -n "$v" ] && export LC_MESSAGES="$v" ;;
            LANGUAGE) [ -n "$v" ] && export LANGUAGE="$v" ;;
        esac
    done < /etc/locale.conf
fi
EOF
chmod +x /etc/profile.d/ngeos-locale.sh

cat << 'EOF' > /etc/xdg/autostart/ngeos-locale-sync.desktop
[Desktop Entry]
Name=NgeOS Locale Sync
Exec=/usr/local/bin/ngeos-sync-locale
Type=Application
X-COSMIC-OnlyShowIn=COSMIC
NoDisplay=true
EOF

cat << 'EOF' > /usr/local/bin/ngeos-select-lang
#!/usr/bin/env bash
set -euo pipefail

CHOSEN="en_US.UTF-8"
if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] && python3 - << 'PYCHK' 2>/dev/null
import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
PYCHK
then
    CHOSEN=$(python3 - << 'PYUI'
import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Gtk, Adw, Gio

class LangApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.LangSelect", flags=Gio.ApplicationFlags.FLAGS_NONE)
        self.loc = "en_US.UTF-8"

    def do_activate(self):
        win = Adw.ApplicationWindow(application=self)
        win.set_title("Language / 言語選択")
        win.set_default_size(440, 230)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
        box.set_margin_top(24)
        box.set_margin_bottom(24)
        box.set_margin_start(24)
        box.set_margin_end(24)
        win.set_content(box)

        title = Gtk.Label(label="Select Language / 言語を選択してください")
        title.add_css_class("title-3")
        box.append(title)

        desc = Gtk.Label(label="English or Japanese (日本語)\nBoth language packs are included.")
        desc.set_justify(Gtk.Justification.CENTER)
        box.append(desc)

        hb = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=14)
        hb.set_halign(Gtk.Align.CENTER)
        box.append(hb)

        btn_en = Gtk.Button(label="English")
        btn_en.connect("clicked", lambda _b: (setattr(self, "loc", "en_US.UTF-8"), win.close()))
        hb.append(btn_en)

        btn_ja = Gtk.Button(label="日本語")
        btn_ja.add_css_class("suggested-action")
        btn_ja.connect("clicked", lambda _b: (setattr(self, "loc", "ja_JP.UTF-8"), win.close()))
        hb.append(btn_ja)

        win.present()

app = LangApp()
app.run(None)
print(app.loc)
PYUI
)
else
    echo "Select language / 言語を選択してください:"
    echo "  1) English (en_US.UTF-8)"
    echo "  2) 日本語 (ja_JP.UTF-8)"
    read -r -p "[1/2] (default: 1): " ans || true
    case "${ans:-1}" in
        2|ja|JA|j|J) CHOSEN="ja_JP.UTF-8" ;;
        *)             CHOSEN="en_US.UTF-8" ;;
    esac
fi

/usr/local/bin/ngeos-apply-locale "$CHOSEN"
printf '%s\n' "$CHOSEN"
EOF
chmod +x /usr/local/bin/ngeos-select-lang

cat << 'EOF' > /usr/local/bin/ngeos-installer
#!/usr/bin/env bash
set -euo pipefail

TARGET_DISK="${1:-}"
EFI_PART="${2:-}"
LOCALE_ARG="${3:-}"
ROOT_FS="${4:-ext4}"

if [ -z "$TARGET_DISK" ] || [ -z "$EFI_PART" ]; then
    echo "Usage: ngeos-installer <target-disk> <600mb-efi-partition> [en_US.UTF-8|ja_JP.UTF-8] [ext4|btrfs|xfs]"
    exit 1
fi

if [ -z "$LOCALE_ARG" ]; then
    LOCALE_ARG=$(/usr/local/bin/ngeos-select-lang | tail -n 1)
else
    /usr/local/bin/ngeos-apply-locale "$LOCALE_ARG"
fi

if [ ! -d /sys/firmware/efi ]; then
    echo "ERROR: UEFI mode is required (/sys/firmware/efi not found)."
    exit 1
fi

EFI_FS=$(blkid -o value -s TYPE "$EFI_PART" 2>/dev/null || true)
if [ "$EFI_FS" != "vfat" ]; then
    mkfs.vfat -F 32 "$EFI_PART"
fi

mkdir -p /mnt/ngeos-target/boot/efi
mountpoint -q /mnt/ngeos-target/boot/efi || mount "$EFI_PART" /mnt/ngeos-target/boot/efi

BOOTC_CMD=(bootc install to-disk --filesystem "$ROOT_FS" --bootloader grub)
if ! efibootmgr >/dev/null 2>&1; then
    BOOTC_CMD+=(--no-nvram)
fi
BOOTC_CMD+=("$TARGET_DISK")

"${BOOTC_CMD[@]}"

mkdir -p /mnt/ngeos-target/etc
if [ "$LOCALE_ARG" = "ja_JP.UTF-8" ]; then
    printf 'LANG=ja_JP.UTF-8\nLC_MESSAGES=ja_JP.UTF-8\nLANGUAGE=ja_JP:ja\n' > /mnt/ngeos-target/etc/locale.conf
else
    printf 'LANG=en_US.UTF-8\nLC_MESSAGES=en_US.UTF-8\n' > /mnt/ngeos-target/etc/locale.conf
fi

echo "Installed NgeOS to $TARGET_DISK (EFI: $EFI_PART, FS: $ROOT_FS, Locale: $LOCALE_ARG)"
EOF
chmod +x /usr/local/bin/ngeos-installer

# ==============================================================================
# 8-20. 専用アプリ①〜⑦（Control Center, Debian Store, DEB Installer, First-Boot, OOBE, System Manager, Wine Manager, Doctor, ClamAV Timer, Box Setup, Hub Pro）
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

        title_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        title_label = Gtk.Label()
        title_label.set_markup(
            "<span size='xx-large' weight='bold'>NgeOS へようこそ！</span>"
            if IS_JA else "<span size='xx-large' weight='bold'>Welcome to NgeOS!</span>"
        )
        title_label.set_halign(Gtk.Align.START)
        title_box.append(title_label)

        sub_label = Gtk.Label(
            label="次世代のイミュータブルOS — クイック操作と基本ガイド"
            if IS_JA else "Next-generation Immutable OS — Quick Actions & Essential Guide"
        )
        sub_label.add_css_class("dim-label")
        sub_label.set_halign(Gtk.Align.START)
        title_box.append(sub_label)
        content_box.append(title_box)

        actions_group = Adw.PreferencesGroup()
        actions_group.set_title("クイックツール & システム操作" if IS_JA else "Quick Tools & System Actions")
        content_box.append(actions_group)

        actions = [
            ("COSMIC ストアを開く" if IS_JA else "Open COSMIC Store",
             "コマンド不要でアプリやSteamを検索・インストール" if IS_JA else "Search and install apps or Steam without commands",
             "system-software-install-symbolic", lambda: subprocess.Popen(["cosmic-store"])),
            ("Debian アプリストア（Synaptic）を開く" if IS_JA else "Open Debian App Store (Synaptic)",
             "カテゴリ絞り込みや検索でDebianのaptアプリをGUI導入" if IS_JA else "Browse, filter, and install Debian apt packages via GUI",
             "package-x-generic-symbolic", lambda: subprocess.Popen(["/usr/local/bin/ngeos-debian-store"])),
            ("COSMIC システム設定を開く" if IS_JA else "Open System Settings",
             "Wi-Fi・Bluetooth・ディスプレイ・外観などのシステム設定" if IS_JA else "Configure Wi-Fi, Bluetooth, Display, and Appearance",
             "preferences-system-symbolic", lambda: subprocess.Popen(["cosmic-settings"])),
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

        guides_group = Adw.PreferencesGroup()
        guides_group.set_title("NgeOS 基本ガイド・免責事項" if IS_JA else "NgeOS Essential Guide & Disclaimer")
        content_box.append(guides_group)

        cards = [
            ("■ アプリの追加（コマンド不要）", "ソフトウェアをインストールするときにコマンドを打つ必要はありません。ストアや Debian アプリストア（Synaptic）、.deb ダブルクリック導入を利用できます。"),
            ("■ いままでのアプリを使いたいですか？（Windows .exe）", "exeはあまりおすすめしませんが、一部のexeファイルを実行できます。ウイルス混入の可能性があるため怪しいファイルは開かないようにしてください。"),
            ("■ ネイティブのみのアプリの実行・OS開発", "docker/podman や distrobox コンテナ内でコンソールを立ち上げて実行できます。"),
            ("■ ゲームが遊びたいですか？", "ストアの Steam などから Windows 用ゲームの一部をプレイできます。"),
            ("■ 圧倒的な堅牢性と安全性（イミュータブル構造）", "bootc と読み取り専用ベース構造によりシステムを壊しにくい設計です。"),
            ("■ 免責事項", "外部パッケージやアップデートの結果・損害について一切の責任を負いません。"),
        ] if IS_JA else [
            ("■ Installing Apps (No Commands Needed)", "Install software via the Store, Synaptic Debian Store, or double-clicking .deb packages."),
            ("■ Windows .exe Compatibility", "Running .exe files is generally discouraged; scan downloads and avoid untrusted executables."),
            ("■ Native Apps & OS Development", "Use containers (podman / distrobox) for native builds and development environments."),
            ("■ Gaming", "Many Windows games can run via Steam or compatible tools."),
            ("■ Immutable Reliability", "Built on bootc immutable layering for high resilience."),
            ("■ Disclaimer", "Provided as-is without warranty for data loss or update issues."),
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
        spacer = Gtk.Box()
        spacer.set_hexpand(True)
        footer_box.append(spacer)
        btn_close = Gtk.Button(label="デスクトップへ進む" if IS_JA else "Continue to Desktop")
        btn_close.add_css_class("suggested-action")
        btn_close.add_css_class("pill")
        btn_close.connect("clicked", lambda b: self.close())
        footer_box.append(btn_close)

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
Exec=/usr/local/bin/ngeos-center
Icon=preferences-system
Terminal=false
Type=Application
Categories=System;Settings;Utility;
EOF

cat << 'EOF' > /usr/local/bin/ngeos-debian-store
#!/bin/bash
cosmic-term -e bash -c '
if ! distrobox list | grep -q "ngeos-deb"; then
    distrobox create -i debian:latest -n ngeos-deb -Y
    distrobox enter ngeos-deb -- sudo apt-get update
    distrobox enter ngeos-deb -- sudo apt-get install -y synaptic fonts-noto-cjk
fi
distrobox enter ngeos-deb -- sudo synaptic
distrobox enter ngeos-deb -- bash -c '''
    for app in /usr/share/applications/*.desktop; do
        [ -e "$app" ] || continue
        base="$(basename "$app" .desktop)"
        [ "$base" = "synaptic" ] && continue
        distrobox-export --app "$base" 2>/dev/null || true
    done
'''
'
EOF
chmod +x /usr/local/bin/ngeos-debian-store

cat << 'EOF' > /usr/share/applications/org.ngeos.DebianStore.desktop
[Desktop Entry]
Name=Debian App Store (Synaptic)
Name[ja]=Debian アプリストア (Synaptic)
Exec=/usr/local/bin/ngeos-debian-store
Icon=system-software-install
Terminal=false
Type=Application
Categories=System;PackageManager;
EOF

cat << 'EOF' > /usr/local/bin/ngeos-deb-installer
#!/bin/bash
DEB_FILE="$(realpath "$1")"
[ -f "$DEB_FILE" ] || exit 1
cosmic-term -e bash -c '
DEB_PATH="$1"
if ! distrobox list | grep -q "ngeos-deb"; then
    distrobox create -i debian:latest -n ngeos-deb -Y
    distrobox enter ngeos-deb -- sudo apt-get update
    distrobox enter ngeos-deb -- sudo apt-get install -y synaptic fonts-noto-cjk
fi
distrobox enter ngeos-deb -- sudo apt-get update
distrobox enter ngeos-deb -- sudo apt-get install -y "$DEB_PATH"
distrobox enter ngeos-deb -- bash -c '''
    for app in /usr/share/applications/*.desktop; do
        [ -e "$app" ] || continue
        base="$(basename "$app" .desktop)"
        [ "$base" = "synaptic" ] && continue
        distrobox-export --app "$base" 2>/dev/null || true
    done
'''
read -p "Enterキーを押して閉じます..."
' _ "$DEB_FILE"
EOF
chmod +x /usr/local/bin/ngeos-deb-installer

cat << 'EOF' > /usr/share/applications/ngeos-deb-installer.desktop
[Desktop Entry]
Name=NgeOS DEB Package Installer
Name[ja]=NgeOS DEB インストーラー
Exec=/usr/local/bin/ngeos-deb-installer %f
Icon=package-x-generic
Terminal=false
Type=Application
MimeType=application/vnd.debian.binary-package;application/x-deb;
NoDisplay=true
EOF

cat << 'EOF' > /usr/local/bin/ngeos-first-boot
#!/bin/bash
set +e
DONE_FLAG="$HOME/.config/ngeos-first-boot-done"
[ -f "$DONE_FLAG" ] && exit 0
mkdir -p "$HOME/.config"
/usr/local/bin/ngeos-sync-locale || true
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

cat << 'EOF' > /etc/systemd/system/ngeos-oobe.service
[Unit]
Description=NgeOS Out-Of-Box Experience (Initial Setup)
After=systemd-user-sessions.service
ConditionFirstBoot=yes

[Service]
Type=oneshot
ExecStart=/bin/sh -c 'if /usr/bin/cosmic-initial-setup --help 2>&1 | grep -q -- "--oem"; then exec /usr/bin/cosmic-initial-setup --oem; else exec /usr/bin/cosmic-initial-setup; fi'
RemainAfterExit=yes

[Install]
WantedBy=graphical.target
EOF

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
systemctl disable NetworkManager-wait-online.service 2>/dev/null || true

# ==============================================================================
# 21. 専用アプリ⑧：NgeOS テーマカラー設定
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-theme-manager
#!/usr/bin/env python3
import os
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

    css_content = (
        "/* NgeOS Theme Color */\n"
        f"@define-color accent_bg_color {clean_hex};\n"
        f"@define-color accent_color {clean_hex};\n"
        f"@define-color ngeos_accent {clean_hex};\n"
    )
    for target_dir in (GTK4_DIR, GTK3_DIR):
        with open(os.path.join(target_dir, "ngeos-theme.css"), "w", encoding="utf-8") as f:
            f.write(css_content)

    is_dark = (mode_key == "dark")
    theme_subdir = "ComSystem76CosmicThemeDark" if is_dark else "ComSystem76CosmicThemeLight"
    cosmic_target = os.path.join(COSMIC_THEME_DIR, theme_subdir, "v1")
    os.makedirs(cosmic_target, exist_ok=True)

    accent_ron = (
        "(\n"
        "    custom_accent: Some(Rgb((\n"
        f"        {r:.4f},\n"
        f"        {g:.4f},\n"
        f"        {b:.4f},\n"
        "    ))),\n"
        ")\n"
    )
    with open(os.path.join(cosmic_target, "ngeos_accent.ron"), "w", encoding="utf-8") as f:
        f.write(accent_ron)

    with open(os.path.expanduser("~/.config/ngeos-theme.conf"), "w", encoding="utf-8") as f:
        f.write(f"MODE={mode_key}\nACCENT={clean_hex}\n")

    return clean_hex

class ThemeManagerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS テーマカラー設定" if IS_JA else "NgeOS Theme & Color Settings")
        self.set_default_size(720, 560)
        self.selected_mode = "dark"
        self.current_hex = "#2563EB"

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
        box.set_margin_top(24)
        box.set_margin_start(24)
        box.set_margin_end(24)
        root.append(box)

        grp = Adw.PreferencesGroup()
        grp.set_title("プリセットカラー" if IS_JA else "Preset Colors")
        box.append(grp)

        for en_name, ja_name, hex_val in PRESETS:
            row = Adw.ActionRow()
            row.set_title(f"{ja_name} ({en_name})" if IS_JA else en_name)
            row.set_subtitle(hex_val)
            row.set_activatable(True)
            btn = Gtk.Button(label="適用" if IS_JA else "Apply")
            btn.connect("clicked", lambda b, hv=hex_val: apply_theme_settings(self.selected_mode, hv))
            row.add_suffix(btn)
            grp.add(row)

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
Exec=/usr/local/bin/ngeos-theme-manager
Icon=preferences-desktop-theme
Terminal=false
Type=Application
Categories=Settings;DesktopSettings;Utility;
EOF

# ==============================================================================
# 31. 専用アプリ⑱：NgeOS ナイトライト＆色温度（wlsunset 導入済み）
# ==============================================================================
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
        self.set_title("NgeOS ナイトライト & 色温度" if IS_JA else "NgeOS Night Light & Color Temp")
        self.set_default_size(680, 420)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
        box.set_margin_top(24)
        box.set_margin_start(24)
        box.set_margin_end(24)
        root.append(box)

        grp = Adw.PreferencesGroup()
        grp.set_title("色温度プリセット" if IS_JA else "Color Temperature Presets")
        box.append(grp)

        for label_ja, label_en, kelvin in [
            ("標準昼光 (6500K)", "Standard Daylight (6500K)", 6500),
            ("夕方リラックス (4500K)", "Evening Relax (4500K)", 4500),
            ("深夜ナイトライト (3200K)", "Late Night Warm (3200K)", 3200),
        ]:
            row = Adw.ActionRow()
            row.set_title(label_ja if IS_JA else label_en)
            row.set_subtitle(f"{kelvin}K")
            row.set_activatable(True)
            row.connect("activated", lambda r, k=kelvin: (
                subprocess.run(["pkill", "-x", "wlsunset"], check=False),
                subprocess.Popen(["wlsunset", "-t", str(k), "-T", str(max(k, 6500))])
            ))
            grp.add(row)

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
Exec=/usr/local/bin/ngeos-nightlight
Icon=weather-clear-night
Terminal=false
Type=Application
Categories=Settings;Utility;
EOF

# ==============================================================================
# 32.5 専用アプリ⑳：NgeOS 独自グラフィカルインストーラー（ngeos-installer-gui）
# ==============================================================================
cat << 'PYEOF' > /usr/local/bin/ngeos-installer-gui
#!/usr/bin/env python3
import json
import os
import subprocess
import threading
import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Gtk, Adw, Gio, GLib


def detect_ja() -> bool:
    for k in ("LC_ALL", "LC_MESSAGES", "LANG"):
        v = os.environ.get(k, "")
        if v:
            return v.lower().startswith("ja")
    langs = os.environ.get("LANGUAGE", "")
    if langs:
        first = langs.split(":")[0].strip().lower()
        if first:
            return first.startswith("ja")
    return False


def list_block_devices():
    disks = []
    efi_parts = []
    try:
        out = subprocess.check_output(
            ["lsblk", "-J", "-o", "NAME,PATH,SIZE,TYPE,FSTYPE,MOUNTPOINT"],
            text=True,
        )
        data = json.loads(out)
        for dev in data.get("blockdevices", []):
            dtype = dev.get("type")
            path = dev.get("path", "")
            size = dev.get("size", "")
            if dtype == "disk" and path:
                disks.append((path, f"{path} ({size})"))
            for child in dev.get("children", []) or []:
                cpath = child.get("path", "")
                csize = child.get("size", "")
                cfstype = child.get("fstype") or "unformatted"
                if cpath and ("600M" in csize or cfstype == "vfat"):
                    efi_parts.append((cpath, f"{cpath} [{csize}, {cfstype}]"))
    except Exception:
        pass
    return disks, efi_parts


class NgeOSInstallerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.ja = detect_ja()
        self.running = False
        self.set_default_size(760, 620)
        self._build_ui()
        self._refresh_texts()

    def _t(self, en: str, ja: str) -> str:
        return ja if self.ja else en

    def _build_ui(self):
        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        self.header = Adw.HeaderBar()
        root.append(self.header)

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(700)
        clamp.set_margin_top(20)
        clamp.set_margin_bottom(24)
        clamp.set_margin_start(18)
        clamp.set_margin_end(18)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
        clamp.set_child(box)

        self.grp_lang = Adw.PreferencesGroup()
        box.append(self.grp_lang)
        self.row_lang = Adw.ActionRow()
        self.grp_lang.add(self.row_lang)

        lang_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        lang_box.set_valign(Gtk.Align.CENTER)
        self.btn_en = Gtk.Button(label="English")
        self.btn_en.connect("clicked", lambda _b: self._apply_locale_env("en_US.UTF-8"))
        self.btn_ja = Gtk.Button(label="日本語")
        self.btn_ja.connect("clicked", lambda _b: self._apply_locale_env("ja_JP.UTF-8"))
        lang_box.append(self.btn_en)
        lang_box.append(self.btn_ja)
        self.row_lang.add_suffix(lang_box)

        self.grp_disk = Adw.PreferencesGroup()
        box.append(self.grp_disk)

        disks, efi_parts = list_block_devices()
        self.row_disk = Adw.EntryRow()
        if disks:
            self.row_disk.set_text(disks[0][0])
        self.grp_disk.add(self.row_disk)

        self.row_efi = Adw.EntryRow()
        if efi_parts:
            self.row_efi.set_text(efi_parts[0][0])
        self.grp_disk.add(self.row_efi)

        self.row_fs = Adw.ComboRow()
        self.row_fs.set_model(Gtk.StringList.new(["ext4", "btrfs", "xfs"]))
        self.grp_disk.add(self.row_fs)

        action_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        action_box.set_halign(Gtk.Align.END)
        box.append(action_box)

        self.btn_install = Gtk.Button()
        self.btn_install.add_css_class("suggested-action")
        self.btn_install.add_css_class("pill")
        self.btn_install.connect("clicked", self._on_start_install)
        action_box.append(self.btn_install)

        self.progress = Gtk.ProgressBar()
        self.progress.set_show_text(True)
        box.append(self.progress)

        self.grp_log = Adw.PreferencesGroup()
        box.append(self.grp_log)

        frame = Gtk.Frame()
        frame.set_size_request(-1, 220)
        self.log_view = Gtk.TextView()
        self.log_view.set_editable(False)
        self.log_view.set_monospace(True)
        frame.set_child(self.log_view)
        box.append(frame)

    def _refresh_texts(self):
        self.set_title(self._t("NgeOS Installer", "NgeOS インストーラー"))
        self.grp_lang.set_title(self._t("Language", "言語設定"))
        self.row_lang.set_title(self._t("Installer & System Language", "インストーラーとシステムの言語"))
        self.row_lang.set_subtitle(
            self._t(
                "Switch UI immediately and write locale to target system",
                "画面表示を即座に切り替え、インストール先ロケールにも反映します",
            )
        )
        self.grp_disk.set_title(self._t("Partition & Boot Targets", "ディスクと EFI 設定"))
        self.row_disk.set_title(self._t("Target Disk (e.g. /dev/nvme0n1)", "インストール先ディスク（例: /dev/nvme0n1）"))
        self.row_efi.set_title(self._t("600MB EFI Partition (e.g. /dev/sda14)", "600MB EFI パーティション（例: /dev/sda14）"))
        self.row_fs.set_title(self._t("Root Filesystem", "ルートファイルシステム"))
        self.btn_install.set_label(self._t("Install NgeOS", "NgeOS をインストール"))
        self.grp_log.set_title(self._t("Installation Log", "インストールログ"))

    def _apply_locale_env(self, locale_code: str):
        os.environ["LANG"] = locale_code
        os.environ["LC_ALL"] = locale_code
        os.environ["LC_MESSAGES"] = locale_code
        if locale_code.startswith("ja"):
            os.environ["LANGUAGE"] = "ja_JP:ja"
        else:
            os.environ.pop("LANGUAGE", None)
        self.ja = locale_code.startswith("ja")
        self._refresh_texts()

    def _append_log(self, line: str):
        buf = self.log_view.get_buffer()
        buf.insert(buf.get_end_iter(), line + "\n")

    def _on_start_install(self, _btn):
        if self.running:
            return
        disk = self.row_disk.get_text().strip()
        efi = self.row_efi.get_text().strip()
        fs_idx = self.row_fs.get_selected()
        fs = ["ext4", "btrfs", "xfs"][fs_idx] if fs_idx < 3 else "ext4"
        locale_code = "ja_JP.UTF-8" if self.ja else "en_US.UTF-8"

        if not disk or not efi:
            self._append_log(
                self._t("Please specify both target disk and 600MB EFI partition.", "対象ディスクと600MB EFIパーティションを指定してください。")
            )
            return

        self.running = True
        self.btn_install.set_sensitive(False)
        self.log_view.get_buffer().set_text("")
        self.progress.set_fraction(0.15)
        self.progress.set_text("15%")

        def worker():
            cmd = ["pkexec", "/usr/local/bin/ngeos-installer", disk, efi, locale_code, fs]
            try:
                proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
                for line in proc.stdout:
                    GLib.idle_add(self._append_log, line.rstrip())
                rc = proc.wait()
                GLib.idle_add(self._finish, rc == 0, rc)
            except Exception as exc:
                GLib.idle_add(self._append_log, f"Error: {exc}")
                GLib.idle_add(self._finish, False, 1)

        threading.Thread(target=worker, daemon=True).start()

    def _finish(self, ok: bool, rc: int):
        self.running = False
        self.btn_install.set_sensitive(True)
        self.progress.set_fraction(1.0 if ok else 0.0)
        self.progress.set_text("100%" if ok else "Error")
        if ok:
            self._append_log(self._t("Installation finished successfully.", "インストールが完了しました。再起動してください。"))
        else:
            self._append_log(self._t(f"Installation failed (exit code {rc}).", f"インストールに失敗しました（終了コード: {rc}）。"))


class NgeOSInstallerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.InstallerGui", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or NgeOSInstallerWindow(application=self)
        win.present()


if __name__ == "__main__":
    NgeOSInstallerApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-installer-gui

cat << 'EOF' > /usr/share/applications/org.ngeos.InstallerGui.desktop
[Desktop Entry]
Name=NgeOS Installer
Name[ja]=NgeOS インストーラー
Comment=Custom graphical installer for NgeOS (UEFI / 600MB EFI / bootc)
Comment[ja]=NgeOS 用の独自グラフィカルインストーラーです
Exec=/usr/local/bin/ngeos-installer-gui
Icon=system-software-install
Terminal=false
Type=Application
Categories=System;
EOF

# ==============================================================================
# 32.8 全 NgeOS 専用 Python アプリの動的ロケール判定パッチ
# ==============================================================================
python3 - << 'PYPATCH'
import glob

old_line = 'IS_JA = os.environ.get("LANG", "").startswith("ja_JP")'
new_block = '''def _ngeos_is_ja():
    import locale as _loc
    for _k in ("LC_ALL", "LC_MESSAGES", "LANG"):
        _v = os.environ.get(_k, "")
        if _v:
            return _v.lower().startswith("ja")
    _langs = os.environ.get("LANGUAGE", "")
    if _langs:
        _first = _langs.split(":")[0].strip().lower()
        if _first:
            return _first.startswith("ja")
    try:
        if os.path.exists("/etc/locale.conf"):
            with open("/etc/locale.conf", "r", encoding="utf-8") as _f:
                for _l in _f:
                    if _l.startswith("LANG="):
                        _val = _l.split("=", 1)[1].strip().strip('"').lower()
                        if _val:
                            return _val.startswith("ja")
    except Exception:
        pass
    try:
        return (_loc.getlocale()[0] or "").lower().startswith("ja")
    except Exception:
        return False

IS_JA = _ngeos_is_ja()'''

for p in glob.glob("/usr/local/bin/ngeos-*"):
    try:
        with open(p, "r", encoding="utf-8") as f:
            txt = f.read()
        if old_line in txt:
            with open(p, "w", encoding="utf-8") as f:
                f.write(txt.replace(old_line, new_block))
    except Exception:
        pass
PYPATCH

# ==============================================================================
# 33. 最終処理・クリーンアップ集約
# ==============================================================================
update-desktop-database /usr/share/applications 2>/dev/null || true
systemctl daemon-reload 2>/dev/null || true
dnf5 clean all

echo "=== NgeOS build.sh 完了 ==="
