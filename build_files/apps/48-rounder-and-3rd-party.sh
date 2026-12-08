#!/bin/bash
set -euo pipefail

# ============================================================================
# 1. 丸角強化 CSS（ngeos.css の末尾に追加）
# ============================================================================
mkdir -p /usr/share/ngeos/css
cat >> /usr/share/ngeos/css/ngeos.css << 'CSSEOF'

/* ============================================================================
 * 丸角強化パッチ
 * ============================================================================ */

/* ウィンドウ（さらに丸く） */
window.csd {
    border-radius: 22px;
}
window.background {
    border-radius: 22px;
}
headerbar {
    border-radius: 22px 22px 0 0;
}

/* カード（さらに丸く・大きめ余白） */
.card, preferencesgroup {
    border-radius: 18px;
    margin: 10px 8px;
}
preferencesgroup row {
    border-radius: 18px;
    margin: 3px 8px;
    padding: 18px 22px;
}

/* ボタン（完全ピル形状） */
button {
    border-radius: 999px;
    padding: 10px 24px;
    min-height: 40px;
}
button.flat {
    border-radius: 12px;
}
button.pill {
    border-radius: 999px;
    padding: 10px 28px;
}

/* 入力欄（丸っこく） */
entry, spinbutton, textview text {
    border-radius: 14px;
    padding: 12px 16px;
    min-height: 40px;
}

/* スイッチ（丸） */
switch {
    border-radius: 999px;
    min-width: 52px;
    min-height: 28px;
}
switch > slider {
    border-radius: 999px;
    min-width: 22px;
    min-height: 22px;
    margin: 3px;
}
switch:checked > slider {
    margin-left: 27px;
}

/* セグメント（丸） */
.ngeos-segmented {
    border-radius: 14px;
    padding: 4px;
}
button.ngeos-segment {
    border-radius: 11px;
    padding: 10px 20px;
    min-height: 34px;
}
button.ngeos-segment:checked {
    border-radius: 11px;
}

/* ポップオーバー・メニュー（丸） */
popover, menu {
    border-radius: 18px;
}
popover modelbutton {
    border-radius: 10px;
    padding: 12px 16px;
}

/* ダイアログ（丸） */
window.dialog {
    border-radius: 22px;
}

/* サイドバー（丸） */
.navigation-sidebar row {
    border-radius: 12px;
    padding: 12px 16px;
    margin: 3px 6px;
}

/* スクロールバー（丸） */
scrollbar slider {
    border-radius: 999px;
    min-width: 10px;
    min-height: 10px;
}

/* 音量ボタン（丸） */
.ngeos-vol-btn {
    border-radius: 999px;
    min-width: 40px;
    min-height: 40px;
    font-size: 20px;
}

/* トースト（丸） */
toast {
    border-radius: 999px;
    padding: 12px 24px;
}

/* タブ（丸） */
tabbar tab {
    border-radius: 12px;
}
CSSEOF

echo "[OK] 丸角強化 CSS を追加"

# ============================================================================
# 2. Flatpak アプリに GTK テーマを適用
# ============================================================================
cat > /usr/local/bin/ngeos-apply-flatpak-theme << 'EOF'
#!/bin/bash
# Flatpak アプリに NgeOS-Fluent テーマを強制適用
set -u

# ユーザーのホームにテーマをコピー（Flatpak は ~/.local/share/themes を読む）
THEME_SRC="/usr/share/themes/NgeOS-Fluent"
THEME_DST="$HOME/.local/share/themes/NgeOS-Fluent"

if [ ! -d "$THEME_SRC" ]; then
    echo "[SKIP] $THEME_SRC が存在しません"
    exit 0
fi

mkdir -p "$HOME/.local/share/themes"
if [ ! -d "$THEME_DST" ] || [ "$THEME_SRC/index.theme" -nt "$THEME_DST/index.theme" ]; then
    rm -rf "$THEME_DST"
    cp -r "$THEME_SRC" "$THEME_DST"
    echo "[OK] テーマを $THEME_DST にコピー"
fi

# インストール済み Flatpak アプリに override
if ! command -v flatpak >/dev/null 2>&1; then
    exit 0
fi

# GTK テーマを強制
flatpak override --user --env=GTK_THEME=NgeOS-Fluent 2>/dev/null || true
flatpak override --user --env=GTK_CSD=1 2>/dev/null || true
flatpak override --user --filesystem=xdg-config/gtk-4.0 2>/dev/null || true
flatpak override --user --filesystem=xdg-config/gtk-3.0 2>/dev/null || true

# 各アプリ個別に override（環境変数のみ）
for app_id in $(flatpak list --app --columns=application 2>/dev/null); do
    flatpak override --user --env=GTK_THEME=NgeOS-Fluent "$app_id" 2>/dev/null || true
done

echo "[OK] Flatpak アプリにテーマを適用"
EOF
chmod +x /usr/local/bin/ngeos-apply-flatpak-theme

# ============================================================================
# 3. Electron アプリに GTK4 強制
# ============================================================================
cat > /usr/local/bin/ngeos-apply-electron-theme << 'EOF'
#!/bin/bash
# Electron / Chromium アプリに GTK4 テーマを強制
set -u

# グローバル環境変数
mkdir -p /etc/environment.d
cat > /etc/environment.d/60-ngeos-electron.conf << 'ENVEOF'
# Electron / Chromium アプリに GTK4 を強制
ELECTRON_OZONE_PLATFORM_HINT=auto
GTK_THEME=NgeOS-Fluent
GTK_CSD=1
ENVEOF

# VSCode / Chrome / Edge 等の .desktop を書き換え
for desktop_file in \
    "/usr/share/applications/code.desktop" \
    "/usr/share/applications/code-insiders.desktop" \
    "/usr/share/applications/code-oss.desktop" \
    "/usr/share/applications/google-chrome.desktop" \
    "/usr/share/applications/microsoft-edge.desktop" \
    "/usr/share/applications/discord.desktop" \
    "/usr/share/applications/slack.desktop" \
    "/usr/share/applications/spotify.desktop"; do
    [ -f "$desktop_file" ] || continue
    # Exec 行に GTK_THEME を追加（まだ無ければ）
    if ! grep -q "GTK_THEME=NgeOS-Fluent" "$desktop_file"; then
        sudo sed -i 's|^Exec=\(.*\)$|Exec=env GTK_THEME=NgeOS-Fluent ELECTRON_OZONE_PLATFORM_HINT=auto \1|' "$desktop_file"
        echo "[OK] $desktop_file にテーマ適用"
    fi
done

echo "[OK] Electron アプリにテーマを適用"
EOF
chmod +x /usr/local/bin/ngeos-apply-electron-theme

# ============================================================================
# 4. COSMIC アプリ用の配色（COSMIC は GTK テーマ非対応だが、アクセントカラーは反映可能）
# ============================================================================
cat > /usr/local/bin/ngeos-apply-cosmic-accent << 'EOF'
#!/bin/bash
# COSMIC アプリにアクセントカラーを反映（COSMIC ネイティブの設定）
set -u

ACCENT="${1:-#005fb8}"

# COSMIC テーマのアクセントカラー設定
mkdir -p "$HOME/.config/cosmic/com.system76.CosmicTheme.Dark.Builder/v1"
mkdir -p "$HOME/.config/cosmic/com.system76.CosmicTheme.Light.Builder/v1"

# RON 形式でアクセントカラーを書く
python3 << PYEOF
import os
accent = "$ACCENT"
h = accent.lstrip("#")
r = int(h[0:2], 16) / 255.0
g = int(h[2:4], 16) / 255.0
b = int(h[4:6], 16) / 255.0
for theme_dir in (
    "$HOME/.config/cosmic/com.system76.CosmicTheme.Dark.Builder/v1",
    "$HOME/.config/cosmic/com.system76.CosmicTheme.Light.Builder/v1",
):
    os.makedirs(theme_dir, exist_ok=True)
    with open(os.path.join(theme_dir, "accent"), "w") as f:
        f.write("Some(Color {\\n")
        f.write("    red: %.4f,\\n" % r)
        f.write("    green: %.4f,\\n" % g)
        f.write("    blue: %.4f,\\n" % b)
        f.write("    alpha: 1.0,\\n")
        f.write("})\\n")
print("[OK] COSMIC アクセントカラーを $ACCENT に設定")
PYEOF
EOF
chmod +x /usr/local/bin/ngeos-apply-cosmic-accent

# ============================================================================
# 5. 既存ユーザーに即時適用
# ============================================================================
if [ -n "${HOME:-}" ] && [ -d "$HOME" ]; then
    # テーマコピー
    mkdir -p "$HOME/.local/share/themes"
    if [ -d /usr/share/themes/NgeOS-Fluent ]; then
        rm -rf "$HOME/.local/share/themes/NgeOS-Fluent"
        cp -r /usr/share/themes/NgeOS-Fluent "$HOME/.local/share/themes/"
    fi

    # GTK4/GTK3
    mkdir -p "$HOME/.config/gtk-4.0" "$HOME/.config/gtk-3.0"
    echo '@import url("/usr/share/themes/NgeOS-Fluent/gtk-4.0/gtk.css");' > "$HOME/.config/gtk-4.0/gtk.css"
    echo '@import url("/usr/share/themes/NgeOS-Fluent/gtk-3.0/gtk.css");' > "$HOME/.config/gtk-3.0/gtk.css"
fi

# ============================================================================
# 6. 自動起動スクリプト（新規ユーザー・再ログイン時）
# ============================================================================
cat > /etc/xdg/autostart/ngeos-apply-theme.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Apply Theme
Exec=/usr/local/bin/ngeos-apply-flatpak-theme
Type=Application
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF

echo "=== 48-rounder-and-3rd-party.sh done ==="
