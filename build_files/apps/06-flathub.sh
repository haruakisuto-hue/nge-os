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
      <family>Noto Sans CJK SC</family>
      <family>Noto Sans CJK KR</family>
    </prefer>
  </alias>
  <alias>
    <family>serif</family>
    <prefer>
      <family>Noto Serif CJK JP</family>
      <family>Noto Serif CJK SC</family>
      <family>Noto Serif CJK KR</family>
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

# Flatpak アプリごとに plain <dir> の fontconfig drop-in を生成する。
# Flatpak 1.18+ は /run/host/font-dirs.xml を <remap-dir> だけで生成するため、
# Chromium/Electron が内蔵する新しい fontconfig (cache-11) はホストの
# cache-9 を読めず、ホストフォント (CJK を含む) が見えなくなる。
# ユーザー設定 (conf.d) は 50-flatpak.conf の後に読み込まれるため、
# ここに plain <dir> を置くと remap-dir を上書きして再スキャンが走る。
cat > /usr/local/bin/ngeos-flatpak-font-cache << 'EOF'
#!/bin/bash
# ホストの fontconfig キャッシュを再構築
command -v fc-cache >/dev/null 2>&1 && fc-cache -f >/dev/null 2>&1 || true

command -v flatpak >/dev/null 2>&1 || exit 0

HOST_FONT_DIRS_CONF='<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig>
  <dir>/run/host/fonts</dir>
  <dir>/run/host/local-fonts</dir>
  <dir>/run/host/user-fonts</dir>
  <alias>
    <family>sans-serif</family>
    <prefer>
      <family>Noto Sans CJK JP</family>
      <family>Noto Sans CJK SC</family>
      <family>Noto Sans CJK KR</family>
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
</fontconfig>'

for appdir in "$HOME"/.var/app/*/; do
    [ -d "$appdir" ] || continue
    confd="$appdir/config/fontconfig/conf.d"
    mkdir -p "$confd"
    target="$confd/99-ngeos-flatpak-host-fonts.conf"
    printf '%s\n' "$HOST_FONT_DIRS_CONF" > "$target"
    # キャッシュ形式の不一致を避けるため、キャッシュを破棄して再スキャンを強制
    rm -rf "$appdir/cache/fontconfig"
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

echo "=== 06-flathub.sh done ==="