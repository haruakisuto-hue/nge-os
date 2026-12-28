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

# パネル・ドックの標準レイアウト（位置のみ変更可能、構成は固定）
write_panel_layout() {
    local cfg="$1"
    mkdir -p "$cfg/com.system76.CosmicPanel/v1" \
             "$cfg/com.system76.CosmicPanel.Panel/v1" \
             "$cfg/com.system76.CosmicPanel.Dock/v1" \
             "$cfg/com.system76.CosmicAppList/v1"

    # 読み込むパネルの一覧（トップパネル + ドック）
    printf '["Panel", "Dock"]\n' > "$cfg/com.system76.CosmicPanel/v1/entries"

    # トップパネル: 左にワークスペース/アプリ、中央に時計、右にステータス
    printf 'Top\n'   > "$cfg/com.system76.CosmicPanel.Panel/v1/anchor"
    printf 'S\n'     > "$cfg/com.system76.CosmicPanel.Panel/v1/size"
    printf 'Never\n' > "$cfg/com.system76.CosmicPanel.Panel/v1/autohide"
    printf '0.92\n'  > "$cfg/com.system76.CosmicPanel.Panel/v1/opacity"
    printf 'true\n'  > "$cfg/com.system76.CosmicPanel.Panel/v1/expand_to_edges"
    printf 'Some(["com.system76.CosmicAppletTime"])\n' \
        > "$cfg/com.system76.CosmicPanel.Panel/v1/plugins_center"
    printf '%s\n' 'Some((["com.system76.CosmicPanelWorkspacesButton", "com.system76.CosmicPanelAppButton"], ["com.system76.CosmicAppletInputSources", "com.system76.CosmicAppletA11y", "com.system76.CosmicAppletStatusArea", "com.system76.CosmicAppletTiling", "com.system76.CosmicAppletAudio", "com.system76.CosmicAppletBluetooth", "com.system76.CosmicAppletNetwork", "com.system76.CosmicAppletBattery", "com.system76.CosmicAppletNotifications", "com.system76.CosmicAppletPower"]))' \
        > "$cfg/com.system76.CosmicPanel.Panel/v1/plugins_wings"

    # ドック: アプリ一覧だけを置く（アプレット追加なし、ピン留めは可）
    printf 'Bottom\n' > "$cfg/com.system76.CosmicPanel.Dock/v1/anchor"
    printf 'M\n'      > "$cfg/com.system76.CosmicPanel.Dock/v1/size"
    printf 'Never\n'  > "$cfg/com.system76.CosmicPanel.Dock/v1/autohide"
    printf '0.92\n'   > "$cfg/com.system76.CosmicPanel.Dock/v1/opacity"
    printf 'false\n'  > "$cfg/com.system76.CosmicPanel.Dock/v1/expand_to_edges"
    printf 'Some(["com.system76.CosmicAppList"])\n' \
        > "$cfg/com.system76.CosmicPanel.Dock/v1/plugins_center"
    printf 'None\n'   > "$cfg/com.system76.CosmicPanel.Dock/v1/plugins_wings"

    # 既定のピン留めアプリ（NgeOS 標準）
    printf '%s\n' '["org.ngeos.ControlPanel", "org.ngeos.Files", "com.system76.CosmicTerm", "com.system76.CosmicStore"]' \
        > "$cfg/com.system76.CosmicAppList/v1/favorites"
}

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

    # パネル・ドックの標準レイアウト
    write_panel_layout "$cfg"

    # ウィンドウの自動タイルはオフから始める（必要な人は設定で有効化）
    mkdir -p "$cfg/com.system76.CosmicComp/v1"
    printf 'false\n' > "$cfg/com.system76.CosmicComp/v1/autotile"
}

mkdir -p /etc/skel/.config
write_cosmic_defaults /etc/skel

# システム既定にも NgeOS レイアウトを明示する（ユーザー設定が無い項目に使われる）
write_panel_layout /usr/share/cosmic

# 初回起動用の setup ユーザーにも同じ既定を適用
if id setup >/dev/null 2>&1; then
    SETUP_HOME=$(getent passwd setup | cut -d: -f6)
    if [ -n "$SETUP_HOME" ] && [ -d "$SETUP_HOME" ]; then
        write_cosmic_defaults "$SETUP_HOME"
        chown -R setup:setup "$SETUP_HOME/.config/cosmic" 2>/dev/null || true
    fi
fi

# ============================================================================
# パネル・ドックのレイアウト固定ガード
#  * 位置 (anchor) とアプリのピン留め (favorites) は自由に変更できる
#  * パネル/ドックのアプレット構成は NgeOS 標準に固定し、追加できないようにする
# ============================================================================
cat > /usr/local/bin/ngeos-dock-layout-guard << 'PYEOF'
#!/usr/bin/python3
import os
import gi

gi.require_version('GLib', '2.0')
gi.require_version('Gio', '2.0')
from gi.repository import GLib, Gio

ROOT = os.path.expanduser("~/.config/cosmic")
PANEL_WINGS = (
    'Some((["com.system76.CosmicPanelWorkspacesButton", '
    '"com.system76.CosmicPanelAppButton"], ['
    '"com.system76.CosmicAppletInputSources", "com.system76.CosmicAppletA11y", '
    '"com.system76.CosmicAppletStatusArea", "com.system76.CosmicAppletTiling", '
    '"com.system76.CosmicAppletAudio", "com.system76.CosmicAppletBluetooth", '
    '"com.system76.CosmicAppletNetwork", "com.system76.CosmicAppletBattery", '
    '"com.system76.CosmicAppletNotifications", "com.system76.CosmicAppletPower"]))\n'
)
FILES = {
    os.path.join(ROOT, "com.system76.CosmicPanel.Dock", "v1", "plugins_center"):
        'Some(["com.system76.CosmicAppList"])\n',
    os.path.join(ROOT, "com.system76.CosmicPanel.Dock", "v1", "plugins_wings"):
        'None\n',
    os.path.join(ROOT, "com.system76.CosmicPanel.Panel", "v1", "plugins_center"):
        'Some(["com.system76.CosmicAppletTime"])\n',
    os.path.join(ROOT, "com.system76.CosmicPanel.Panel", "v1", "plugins_wings"):
        PANEL_WINGS,
}


def ensure(path, expected):
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        try:
            with open(path, "r", encoding="utf-8") as f:
                if f.read() == expected:
                    return
        except OSError:
            pass
        with open(path, "w", encoding="utf-8") as f:
            f.write(expected)
    except Exception:
        pass


for path, value in FILES.items():
    ensure(path, value)

monitors = []


def watch_dir(dirpath):
    try:
        os.makedirs(dirpath, exist_ok=True)
        monitor = Gio.File.new_for_path(dirpath).monitor_directory(
            Gio.FileMonitorFlags.NONE, None)

        def on_changed(_mon, file, _other, _event, base=dirpath):
            if file is None:
                return
            path = os.path.join(base, file.get_basename())
            if path in FILES:
                GLib.idle_add(lambda p=path: (ensure(p, FILES[p]), False)[1])

        monitor.connect("changed", on_changed)
        monitors.append(monitor)
    except Exception:
        pass


for directory in sorted({os.path.dirname(p) for p in FILES}):
    watch_dir(directory)

GLib.MainLoop().run()
PYEOF
chmod +x /usr/local/bin/ngeos-dock-layout-guard

cat > /etc/xdg/autostart/ngeos-dock-layout.desktop << 'EOF'
[Desktop Entry]
Type=Application
Name=NgeOS Panel Layout Guard
Comment=Keep the NgeOS panel and dock layout fixed
Exec=/usr/local/bin/ngeos-dock-layout-guard
Terminal=false
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF

# COSMIC 設定のパネル/ドック編集ページは NgeOS 側に統合したため隠す
for desktop_id in \
    com.system76.CosmicSettings \
    com.system76.CosmicSettings.Dock \
    com.system76.CosmicSettings.Panel \
    com.system76.CosmicSettings.Desktop; do
    desktop_file="/usr/share/applications/${desktop_id}.desktop"
    [ -f "$desktop_file" ] || continue
    if grep -q '^NoDisplay=' "$desktop_file"; then
        sed -i 's|^NoDisplay=.*|NoDisplay=true|' "$desktop_file"
    else
        printf 'NoDisplay=true\n' >> "$desktop_file"
    fi
    if grep -q '^Hidden=' "$desktop_file"; then
        sed -i 's|^Hidden=.*|Hidden=true|' "$desktop_file"
    else
        printf 'Hidden=true\n' >> "$desktop_file"
    fi
done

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

# レイアウト初期化スクリプト（ユーザーが現在のレイアウトを初期状態に戻す）
cat > /usr/local/bin/ngeos-reset-layout << 'RESETEOF'
#!/bin/bash
set -euo pipefail
cfg="$HOME/.config/cosmic"
mkdir -p "$cfg/com.system76.CosmicPanel/v1" \
         "$cfg/com.system76.CosmicPanel.Panel/v1" \
         "$cfg/com.system76.CosmicPanel.Dock/v1" \
         "$cfg/com.system76.CosmicAppList/v1"

printf '["Panel", "Dock"]\n' > "$cfg/com.system76.CosmicPanel/v1/entries"
printf 'Top\n'   > "$cfg/com.system76.CosmicPanel.Panel/v1/anchor"
printf 'S\n'     > "$cfg/com.system76.CosmicPanel.Panel/v1/size"
printf 'Never\n' > "$cfg/com.system76.CosmicPanel.Panel/v1/autohide"
printf '0.92\n'  > "$cfg/com.system76.CosmicPanel.Panel/v1/opacity"
printf 'true\n'  > "$cfg/com.system76.CosmicPanel.Panel/v1/expand_to_edges"
printf 'Some(["com.system76.CosmicAppletTime"])\n' \
    > "$cfg/com.system76.CosmicPanel.Panel/v1/plugins_center"
printf '%s\n' 'Some((["com.system76.CosmicPanelWorkspacesButton", "com.system76.CosmicPanelAppButton"], ["com.system76.CosmicAppletInputSources", "com.system76.CosmicAppletA11y", "com.system76.CosmicAppletStatusArea", "com.system76.CosmicAppletTiling", "com.system76.CosmicAppletAudio", "com.system76.CosmicAppletBluetooth", "com.system76.CosmicAppletNetwork", "com.system76.CosmicAppletBattery", "com.system76.CosmicAppletNotifications", "com.system76.CosmicAppletPower"]))' \
    > "$cfg/com.system76.CosmicPanel.Panel/v1/plugins_wings"
printf 'Bottom\n' > "$cfg/com.system76.CosmicPanel.Dock/v1/anchor"
printf 'M\n'      > "$cfg/com.system76.CosmicPanel.Dock/v1/size"
printf 'Never\n'  > "$cfg/com.system76.CosmicPanel.Dock/v1/autohide"
printf '0.92\n'   > "$cfg/com.system76.CosmicPanel.Dock/v1/opacity"
printf 'false\n'  > "$cfg/com.system76.CosmicPanel.Dock/v1/expand_to_edges"
printf 'Some(["com.system76.CosmicAppList"])\n' \
    > "$cfg/com.system76.CosmicPanel.Dock/v1/plugins_center"
printf 'None\n'   > "$cfg/com.system76.CosmicPanel.Dock/v1/plugins_wings"
printf '%s\n' '["org.ngeos.ControlPanel", "org.ngeos.Files", "com.system76.CosmicTerm", "com.system76.CosmicStore"]' \
    > "$cfg/com.system76.CosmicAppList/v1/favorites"
echo "OK"
RESETEOF
chmod +x /usr/local/bin/ngeos-reset-layout

echo "[OK] NgeOS COSMIC defaults installed"
echo "=== 52-ngeos-desktop.sh done ==="
