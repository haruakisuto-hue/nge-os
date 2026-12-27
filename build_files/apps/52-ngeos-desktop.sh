#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Desktop Experience — COSMIC の既定値を NgeOS らしく整える
#  * 既定の壁紙・アクセントカラー・パネル／ドック設定を /etc/skel に配置
#  * KDE Plasma は使わない（COSMIC + GTK アプリ中心）
#  * コントロールパネルのアイコンを NgeOS ロゴに変更
# ============================================================================

WALLPAPER="/usr/share/backgrounds/ngeos/default.png"
ACCENT_RON='Some(Color {
    red: 0.1843,
    green: 0.4196,
    blue: 1.0000,
    alpha: 1.0,
})'

write_cosmic_defaults() {
    local home="$1"
    local cfg="$home/.config/cosmic"

    # アクセントカラー（Aurora ブルー #2f6bff）
    mkdir -p "$cfg/com.system76.CosmicTheme.Dark.Builder/v1" \
             "$cfg/com.system76.CosmicTheme.Light.Builder/v1"
    printf '%s\n' "$ACCENT_RON" > "$cfg/com.system76.CosmicTheme.Dark.Builder/v1/accent"
    printf '%s\n' "$ACCENT_RON" > "$cfg/com.system76.CosmicTheme.Light.Builder/v1/accent"

    # 壁紙（Aurora）
    if [ -f "$WALLPAPER" ]; then
        mkdir -p "$cfg/com.system76.CosmicBackground/v1"
        cat > "$cfg/com.system76.CosmicBackground/v1/all" << EOF
(
    output: "all",
    source: Path("$WALLPAPER"),
    filter_by_theme: true,
    rotation_frequency: 300,
    filter_method: Lanczos,
    scaling_mode: Zoom,
    sampling_method: Alphanumeric,
)
EOF
    fi

    # トップパネル（読みやすさ重視の S サイズ）
    mkdir -p "$cfg/com.system76.CosmicPanel.Panel/v1"
    printf 'Top\n'  > "$cfg/com.system76.CosmicPanel.Panel/v1/anchor"
    printf 'S\n'    > "$cfg/com.system76.CosmicPanel.Panel/v1/size"
    printf 'Never\n' > "$cfg/com.system76.CosmicPanel.Panel/v1/autohide"
    printf '1.0\n'  > "$cfg/com.system76.CosmicPanel.Panel/v1/opacity"

    # ドック
    mkdir -p "$cfg/com.system76.CosmicPanel.Dock/v1"
    printf 'M\n'    > "$cfg/com.system76.CosmicPanel.Dock/v1/size"
    printf '1.0\n'  > "$cfg/com.system76.CosmicPanel.Dock/v1/opacity"

    # ウィンドウの自動タイルはオフから始める（必要な人は設定で有効化）
    mkdir -p "$cfg/com.system76.CosmicComp/v1"
    printf 'false\n' > "$cfg/com.system76.CosmicComp/v1/autotile"
}

mkdir -p /etc/skel/.config
write_cosmic_defaults /etc/skel

# 初回起動用の setup ユーザーにも同じ既定を適用
if id setup >/dev/null 2>&1; then
    SETUP_HOME=$(getent passwd setup | cut -d: -f6)
    if [ -n "$SETUP_HOME" ] && [ -d "$SETUP_HOME" ]; then
        write_cosmic_defaults "$SETUP_HOME"
        chown -R setup:setup "$SETUP_HOME/.config/cosmic" 2>/dev/null || true
    fi
fi

# ブランドアイコン（pixmaps のロゴを優先利用）
if [ -f /usr/share/pixmaps/ngeos-logo.png ]; then
    if [ -f /usr/share/applications/org.ngeos.ControlPanel.desktop ]; then
        sed -i 's|^Icon=.*|Icon=/usr/share/pixmaps/ngeos-logo.png|' \
            /usr/share/applications/org.ngeos.ControlPanel.desktop
    fi
    if [ -f /usr/share/applications/org.ngeos.Setup.desktop ]; then
        sed -i 's|^Icon=.*|Icon=/usr/share/pixmaps/ngeos-logo.png|' \
            /usr/share/applications/org.ngeos.Setup.desktop
    fi
fi

# 画像ビューア・エディタなどの既定アプリ（GTK ネイティブ）
cat > /etc/xdg/ngeos-defaults.conf << 'EOF'
# NgeOS 既定アプリのメモ（mimeapps は各アプリのインストール時に解決）
[Default Applications]
text/plain=org.gnome.TextEditor.desktop
image/png=org.gnome.Loupe.desktop
application/pdf=org.gnome.Papers.desktop
EOF

echo "[OK] NgeOS COSMIC defaults installed"
echo "=== 52-ngeos-desktop.sh done ==="
