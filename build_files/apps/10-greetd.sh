#!/bin/bash
set -euo pipefail

# セットアップユーザー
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

# Flatpak フォントキャッシュ修正スクリプト
cat > /usr/local/bin/ngeos-fix-flatpak-fonts << 'EOF'
#!/bin/bash
# Flatpak アプリの fontconfig キャッシュを再構築
# 日本語フォントが見えない場合の救済措置
echo "Flatpak フォントキャッシュを修正しています..."
for app_dir in "$HOME"/.var/app/*/; do
    [ -d "$app_dir" ] || continue
    app_id=$(basename "$app_dir")
    # fontconfig ディレクトリ作成
    mkdir -p "$app_dir/config/fontconfig"
    # 日本語設定をコピー
    if [ -f /etc/fonts/conf.d/99-ngeos-ja.conf ]; then
        cp /etc/fonts/conf.d/99-ngeos-ja.conf "$app_dir/config/fontconfig/fonts.conf" 2>/dev/null || true
    fi
    # キャッシュ削除（古い .cache-8/.cache-9 の混在対策）
    rm -rf "$app_dir/cache/fontconfig" 2>/dev/null || true
done
# ユーザーキャッシュも削除
rm -rf "$HOME/.cache/fontconfig" 2>/dev/null || true
echo "完了。Flatpak アプリを再起動してください。"
EOF
chmod +x /usr/local/bin/ngeos-fix-flatpak-fonts
