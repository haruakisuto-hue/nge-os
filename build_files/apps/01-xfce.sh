#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS XFCE デスクトップ環境
#  * COSMIC を置き換え、XFCE を標準デスクトップにする
#  * Windows 風の下部パネル + docklike タスクバー
#  * 見た目を整えるプラグイン・テーマ・合成効果を多数導入
# ============================================================================

# 必須パッケージ（1 つでも入らないとログインできない）。失敗はビルドエラーにする。
dnf5 install -y \
    xfce4-session xfwm4 xfce4-panel xfce4-settings \
    xfce4-appfinder thunar thunar-volman thunar-archive-plugin \
    xfce4-terminal xfce4-notifyd xfce4-screenshooter \
    xfce4-power-manager xfce4-screensaver \
    xfce4-pulseaudio-plugin xfce4-clipman-plugin xfce4-taskmanager \
    xfce4-whiskermenu-plugin xfce4-docklike-plugin \
    xfce4-statusnotifier-plugin xfce4-xkb-plugin \
    xfce4-battery-plugin xfce4-mount-plugin \
    lightdm lightdm-gtk-greeter \
    xorg-x11-server-Xorg xorg-x11-xinit xorg-x11-drv-libinput \
    picom arc-theme gtk-murrine-engine gtk2-engines

# ログインに必須ではないが基本セット。無いパッケージはスキップする。
install_optional() {
    local available=()
    for pkg in "$@"; do
        if dnf5 list --installed "$pkg" >/dev/null 2>&1; then
            continue
        fi
        if dnf5 repoquery --quiet "$pkg" >/dev/null 2>&1; then
            available+=("$pkg")
        else
            echo "[WARN] package not found, skipping: $pkg"
        fi
    done
    if [ "${#available[@]}" -gt 0 ]; then
        dnf5 install -y "${available[@]}"
    fi
}

install_optional \
    xfce4-panel-profiles lightdm-gtk-greeter-settings \
    xfce4-cpugraph-plugin xfce4-systemload-plugin xfce4-netload-plugin \
    xfce4-diskperf-plugin xfce4-sensors-plugin xfce4-weather-plugin \
    xfce4-datetime-plugin xfce4-mpc-plugin xfce4-fsguard-plugin \
    xfce4-genmon-plugin xfce4-notes-plugin xfce4-eyes-plugin \
    xfce4-wavelan-plugin xfce4-smartbookmark-plugin xfce4-time-out-plugin \
    xfce4-verve-plugin xfce4-calculator-plugin xfce4-cpufreq-plugin \
    xfce4-mailwatch-plugin xfce4-places-plugin xfce4-embed-plugin

install_optional \
    bubblewrap greetd \
    python3-gobject gtk3 gtk4 libadwaita \
    xdg-desktop-portal xdg-desktop-portal-gtk xdg-desktop-portal-xapp \
    gnome-keyring gvfs-smb \
    NetworkManager-wifi iwlwifi-mvm-firmware \
    bluez bluez-tools \
    flatpak polkit desktop-file-utils xdg-utils xdg-user-dirs \
    imsettings pipewire pipewire-pulseaudio wireplumber \
    gnome-disk-utility file-roller \
    grub2-efi-x64 grub2-efi-x64-modules grub2-tools grub2-tools-minimal \
    shim-x64 efibootmgr dosfstools mtools systemd-boot-unsigned

# NgeOS 標準アプリ（軽量な GTK / libadwaita アプリ）
install_optional \
    gnome-text-editor loupe papers gnome-calculator gnome-clocks \
    gnome-software smartmontools xrandr

# XFCE の設定マネージャーを NgeOS 設定アプリから開けるようにする
cat > /usr/share/applications/xfce4-settings-manager.desktop << 'DESKTOPEOF'
[Desktop Entry]
Name=XFCE Settings
Exec=xfce4-settings-manager
Type=Application
NoDisplay=true
DESKTOPEOF
update-desktop-database /usr/share/applications 2>/dev/null || true
