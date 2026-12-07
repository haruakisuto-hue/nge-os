#!/bin/bash
set -euo pipefail

mkdir -p /etc/environment.d

dnf5 install -y --skip-broken \
    qt5ct qt6ct kvantum kvantum-qt5 \
    qt5-qtstyleplugins adwaita-qt5 adwaita-qt6 \
    breeze-icon-theme papirus-icon-theme 2>/dev/null || true

cat > /etc/environment.d/50-qt-unify.conf << 'EOF'
QT_QPA_PLATFORMTHEME=qt5ct
QT_STYLE_OVERRIDE=Adwaita-Dark
QT_QUICK_CONTROLS_STYLE=org.kde.desktop
QT_AUTO_SCREEN_SCALE_FACTOR=1
QT_ICON_THEME=Adwaita
ELECTRON_OZONE_PLATFORM_HINT=auto
EOF

mkdir -p /etc/skel/.config/qt5ct /etc/skel/.config/qt6ct

cat > /etc/skel/.config/qt5ct/qt5ct.conf << 'EOF'
[Appearance]
custom_palette=false
icon_theme=Adwaita
style=adwaita-dark

[Fonts]
general="Noto Sans CJK JP,10,-1,5,50,0,0,0,0,0"
EOF

cp /etc/skel/.config/qt5ct/qt5ct.conf /etc/skel/.config/qt6ct/qt6ct.conf

cat > /usr/share/applications/qt5ct.desktop << 'EOF'
[Desktop Entry]
Name=Qt5 Settings (Internal)
Exec=qt5ct
Type=Application
NoDisplay=true
Hidden=true
EOF

cat > /usr/share/applications/qt6ct.desktop << 'EOF'
[Desktop Entry]
Name=Qt6 Settings (Internal)
Exec=qt6ct
Type=Application
NoDisplay=true
Hidden=true
EOF

update-desktop-database /usr/share/applications 2>/dev/null || true

mkdir -p /etc/xdg-desktop-portal
cat > /etc/xdg-desktop-portal/portals.conf << 'EOF'
[preferred]
default=gtk
org.freedesktop.impl.portal.FileChooser=gtk
EOF
