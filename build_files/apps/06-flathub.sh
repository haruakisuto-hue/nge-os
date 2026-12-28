#!/bin/bash
set -euo pipefail

flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo 2>/dev/null || true
flatpak remote-modify --no-filter --enable flathub 2>/dev/null || true

# Flatpak アプリの Locale 拡張に日本語と英語を必ず含める（日本語表示の復旧）
flatpak config --system --set languages "en;ja" 2>/dev/null || true

# Flatpak アプリからホストのフォント (特に CJK) を確実に参照させる
flatpak override --system --filesystem=/usr/share/fonts:ro 2>/dev/null || true
flatpak override --system --filesystem=/usr/local/share/fonts:ro 2>/dev/null || true
flatpak override --system --filesystem=xdg-data/fonts:ro 2>/dev/null || true

# CJK フォントを優先する fontconfig 設定 (ホスト + Flatpak 共通)
cat > /etc/fonts/conf.d/65-ngeos-cjk.conf << 'EOF'
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig>
  <alias>
    <family>sans-serif</family>
    <prefer>
      <family>Noto Sans CJK JP</family>
    </prefer>
  </alias>
  <alias>
    <family>serif</family>
    <prefer>
      <family>Noto Serif CJK JP</family>
    </prefer>
  </alias>
  <alias>
    <family>monospace</family>
    <prefer>
      <family>Noto Sans Mono CJK JP</family>
    </prefer>
  </alias>
</fontconfig>
EOF

# Flatpak アプリのフォントキャッシュをログイン時に再構築
cat > /usr/local/bin/ngeos-flatpak-font-cache << 'EOF'
#!/bin/bash
command -v flatpak >/dev/null 2>&1 || exit 0
fc-cache -f >/dev/null 2>&1 || true
for d in "$HOME"/.var/app/*/cache/fontconfig; do
    [ -d "$d" ] || continue
    rm -rf "$d"
done
EOF
chmod +x /usr/local/bin/ngeos-flatpak-font-cache
cat > /etc/xdg/autostart/ngeos-flatpak-font-cache.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Flatpak Font Cache
Exec=/usr/local/bin/ngeos-flatpak-font-cache
Type=Application
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF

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
