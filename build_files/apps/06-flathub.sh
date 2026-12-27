#!/bin/bash
set -euo pipefail

flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo 2>/dev/null || true
flatpak remote-modify --no-filter --enable flathub 2>/dev/null || true

# Flatpak アプリの Locale 拡張に日本語と英語を必ず含める（日本語表示の復旧）
flatpak config --system --set languages "en;ja" 2>/dev/null || true

cat > /usr/local/bin/ngeos-sync-flatpak-locale << 'EOF'
#!/bin/bash
# Flatpak の Locale 拡張に日本語と英語を設定する（ログイン時に実行）
command -v flatpak >/dev/null 2>&1 || exit 0
flatpak config --user --set languages "en;ja" 2>/dev/null || true
EOF
chmod +x /usr/local/bin/ngeos-sync-flatpak-locale

cat > /etc/xdg/autostart/ngeos-flatpak-locale.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Flatpak Locale Sync
Exec=/usr/local/bin/ngeos-sync-flatpak-locale
Type=Application
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF
