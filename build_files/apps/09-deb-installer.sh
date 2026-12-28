#!/bin/bash
set -euo pipefail

cat > /usr/local/bin/ngeos-deb-installer << 'EOF'
#!/bin/bash
DEB_FILE="$(realpath "$1")"
[ -f "$DEB_FILE" ] || exit 1
xfce4-terminal -e bash -c '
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
