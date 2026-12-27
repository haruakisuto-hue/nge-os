#!/bin/bash
set -euo pipefail

dnf5 install -y \
    bubblewrap greetd \
    cosmic-session cosmic-comp cosmic-panel cosmic-applets \
    cosmic-app-library cosmic-bg cosmic-icon-theme cosmic-launcher \
    cosmic-notifications cosmic-osd cosmic-settings cosmic-settings-daemon \
    cosmic-greeter cosmic-files cosmic-term cosmic-store cosmic-initial-setup \
    python3-gobject gtk4 libadwaita \
    xdg-desktop-portal xdg-desktop-portal-gtk xdg-desktop-portal-cosmic \
    gnome-keyring gvfs-smb \
    NetworkManager-wifi iwlwifi-mvm-firmware \
    bluez bluez-tools \
    flatpak polkit desktop-file-utils xdg-utils xdg-user-dirs \
    imsettings pipewire pipewire-pulseaudio wireplumber \
    gnome-disk-utility file-roller \
    grub2-efi-x64 grub2-efi-x64-modules grub2-tools grub2-tools-minimal \
    shim-x64 efibootmgr dosfstools mtools systemd-boot-unsigned

dnf5 install -y --skip-broken cosmic-tweaks qt5ct qt6ct 2>/dev/null || true

# NgeOS 標準アプリ（軽量な GTK / libadwaita アプリ。KDE Plasma は入れない）
dnf5 install -y --skip-broken \
    gnome-text-editor loupe papers gnome-calculator gnome-clocks \
    cosmic-screenshot smartmontools 2>/dev/null || true

cat > /usr/share/applications/cosmic-settings.desktop << 'EOF'
[Desktop Entry]
Name=COSMIC Settings (Internal)
Exec=cosmic-settings
Type=Application
NoDisplay=true
Hidden=true
EOF
update-desktop-database /usr/share/applications 2>/dev/null || true
