#!/bin/bash
set -euo pipefail

useradd -m -u 1000 -G wheel -s /bin/bash setup
passwd -d setup 2>/dev/null || true

echo "setup ALL=(ALL) NOPASSWD: ALL" > /etc/sudoers.d/99-ngeos-setup
chmod 0440 /etc/sudoers.d/99-ngeos-setup

mkdir -p /var/lib/ngeos
chmod 0755 /var/lib/ngeos

# ============================================================================
# LightDM + XFCE セッション
# ============================================================================
mkdir -p /etc/lightdm

cat > /etc/lightdm/lightdm.conf.login << 'EOF'
[Seat:*]
greeter-session=lightdm-gtk-greeter
user-session=xfce
allow-guest=false
EOF

cat > /etc/lightdm/lightdm.conf.setup << 'EOF'
[Seat:*]
greeter-session=lightdm-gtk-greeter
user-session=xfce
allow-guest=false
autologin-user=setup
autologin-user-timeout=0
EOF

cp /etc/lightdm/lightdm.conf.setup /etc/lightdm/lightdm.conf

cat > /etc/systemd/system/ngeos-lightdm-config.service << 'EOF'
[Unit]
Description=NgeOS LightDM config selector
Before=lightdm.service
After=local-fs.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/ngeos-select-lightdm-config
RemainAfterExit=yes

[Install]
WantedBy=graphical.target
EOF

cat > /usr/local/bin/ngeos-select-lightdm-config << 'EOF'
#!/bin/bash
if [ ! -f /var/lib/ngeos/first-setup-done ] && id setup >/dev/null 2>&1; then
    cp /etc/lightdm/lightdm.conf.setup /etc/lightdm/lightdm.conf
else
    cp /etc/lightdm/lightdm.conf.login /etc/lightdm/lightdm.conf
fi
EOF
chmod +x /usr/local/bin/ngeos-select-lightdm-config
systemctl enable ngeos-lightdm-config.service 2>/dev/null || true

# LightDM の見た目
cat > /etc/lightdm/lightdm-gtk-greeter.conf << 'EOF'
[greeter]
theme-name=NgeOS-Fluent
icon-theme-name=Adwaita
font-name=Noto Sans CJK JP 10
background=/usr/share/backgrounds/ngeos/default.png
user-background=true
hide-user-image=false
show-clock=true
clock-format=%H:%M
position=center
EOF

systemctl disable greetd.service 2>/dev/null || true
systemctl enable lightdm.service 2>/dev/null || true
systemctl enable bluetooth.service 2>/dev/null || true
systemctl enable rpm-ostreed-automatic.timer 2>/dev/null || true
systemctl set-default graphical.target 2>/dev/null || true

# 初回セットアップ用ユーザーの自動起動
mkdir -p /home/setup/.config/autostart
cat > /home/setup/.config/autostart/ngeos-setup-wizard.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Setup
Exec=/usr/local/bin/ngeos-setup-wizard
Type=Application
OnlyShowIn=XFCE;
EOF

chown -R setup:setup /home/setup/.config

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
OnlyShowIn=XFCE;
NoDisplay=true
EOF
