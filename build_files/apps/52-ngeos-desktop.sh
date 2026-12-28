#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Desktop Experience — XFCE の既定値を NgeOS らしく整える
#  * 下部パネル + docklike による Windows 風タスクバー
#  * パネルレイアウトを固定し、初期状態に戻せるようにする
#  * NgeOS Aurora (GTK3/GTK4) テーマを XFCE に適用
# ============================================================================

WALLPAPER="/usr/share/backgrounds/ngeos/default.png"
DEFAULTS_DIR="/etc/xdg/ngeos-xfce"
mkdir -p "$DEFAULTS_DIR"

cat > "$DEFAULTS_DIR/xfce4-panel.xml" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfce4-panel" version="1.0">
  <property name="configver" type="int" value="2"/>
  <property name="panels" type="array">
    <value type="int" value="1"/>
    <property name="dark-mode" type="bool" value="true"/>
    <property name="panel-1" type="empty">
      <property name="position" type="string" value="p=6;x=0;y=0"/>
      <property name="length" type="double" value="100"/>
      <property name="position-locked" type="bool" value="true"/>
      <property name="icon-size" type="uint" value="24"/>
      <property name="size" type="uint" value="44"/>
      <property name="plugin-ids" type="array">
        <value type="int" value="1"/>
        <value type="int" value="2"/>
        <value type="int" value="3"/>
        <value type="int" value="4"/>
        <value type="int" value="5"/>
        <value type="int" value="6"/>
        <value type="int" value="7"/>
      </property>
    </property>
  </property>
  <property name="plugins" type="empty">
    <property name="plugin-1" type="string" value="whiskermenu"/>
    <property name="plugin-2" type="string" value="docklike"/>
    <property name="plugin-3" type="string" value="separator">
      <property name="expand" type="bool" value="true"/>
      <property name="style" type="uint" value="0"/>
    </property>
    <property name="plugin-4" type="string" value="pulseaudio"/>
    <property name="plugin-5" type="string" value="statusnotifier"/>
    <property name="plugin-6" type="string" value="clock"/>
    <property name="plugin-7" type="string" value="actions"/>
  </property>
</channel>
EOF

cat > "$DEFAULTS_DIR/xsettings.xml" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xsettings" version="1.0">
  <property name="Net" type="empty">
    <property name="ThemeName" type="string" value="NgeOS-Fluent"/>
    <property name="IconThemeName" type="string" value="Adwaita"/>
    <property name="DoubleClickTime" type="int" value="400"/>
    <property name="EnableEventSounds" type="bool" value="false"/>
    <property name="EnableInputFeedbackSounds" type="bool" value="false"/>
  </property>
  <property name="Xft" type="empty">
    <property name="DPI" type="int" value="-1"/>
    <property name="Antialias" type="int" value="1"/>
    <property name="Hinting" type="int" value="1"/>
    <property name="HintStyle" type="string" value="hintslight"/>
    <property name="RGBA" type="int" value="1"/>
  </property>
  <property name="Gtk" type="empty">
    <property name="FontName" type="string" value="Noto Sans CJK JP 10"/>
    <property name="MonospaceFontName" type="string" value="Noto Sans Mono CJK JP 10"/>
    <property name="MenuImages" type="bool" value="true"/>
    <property name="ButtonImages" type="bool" value="true"/>
    <property name="ShowMenuAccels" type="bool" value="true"/>
  </property>
</channel>
EOF

cat > "$DEFAULTS_DIR/xfwm4.xml" << 'EOF'
<?xml version="1.0" encoding="UTF-8"?>
<channel name="xfwm4" version="1.0">
  <property name="general" type="empty">
    <property name="theme" type="string" value="Arc"/>
    <property name="title_font" type="string" value="Noto Sans CJK JP Bold 10"/>
    <property name="button_layout" type="string" value="O|HMC"/>
    <property name="use_theme_cursor" type="bool" value="true"/>
    <property name="activate_action" type="string" value="bring"/>
    <property name="click_to_focus" type="bool" value="true"/>
    <property name="focus_delay" type="int" value="0"/>
    <property name="snap_to_border" type="bool" value="true"/>
    <property name="snap_to_window" type="bool" value="true"/>
    <property name="tile_on_move" type="bool" value="true"/>
    <property name="box_move" type="bool" value="false"/>
    <property name="box_resize" type="bool" value="false"/>
    <property name="double_click_action" type="string" value="maximize"/>
    <property name="double_click_titlebar" type="string" value="toggle_maximize"/>
    <property name="use_compositing" type="bool" value="true"/>
    <property name="frame_opacity" type="double" value="1.0"/>
    <property name="move_opacity" type="double" value="0.95"/>
    <property name="resize_opacity" type="double" value="0.90"/>
  </property>
</channel>
EOF

write_xfce_defaults() {
    local home="$1"
    local cfg="$home/.config/xfce4/xfconf/xfce-perchannel-xml"
    mkdir -p "$cfg"
    cp "$DEFAULTS_DIR/xfce4-panel.xml" "$cfg/xfce4-panel.xml"
    cp "$DEFAULTS_DIR/xsettings.xml" "$cfg/xsettings.xml"
    cp "$DEFAULTS_DIR/xfwm4.xml" "$cfg/xfwm4.xml"
    mkdir -p "$home/.config/gtk-3.0" "$home/.config/gtk-4.0"
    cat > "$home/.config/gtk-3.0/gtk.css" << 'EOF'
@import url("/usr/share/themes/NgeOS-Fluent/gtk-3.0/gtk.css");
EOF
    cat > "$home/.config/gtk-4.0/gtk.css" << 'EOF'
@import url("/usr/share/themes/NgeOS-Fluent/gtk-4.0/gtk.css");
EOF
}

mkdir -p /etc/skel/.config
write_xfce_defaults /etc/skel

# 初回起動用の setup ユーザーにも同じ既定を適用
if id setup >/dev/null 2>&1; then
    SETUP_HOME=$(getent passwd setup | cut -d: -f6)
    if [ -n "$SETUP_HOME" ] && [ -d "$SETUP_HOME" ]; then
        write_xfce_defaults "$SETUP_HOME"
        chown -R setup:setup "$SETUP_HOME/.config" 2>/dev/null || true
    fi
fi

# ============================================================================
# パネルレイアウト固定ガード
#  * XFCE 設定からパネル構成を変更しても NgeOS 標準に戻す
# ============================================================================
cat > /usr/local/bin/ngeos-xfce-layout-guard << 'PYEOF'
#!/usr/bin/python3
import os
import shutil
import gi

gi.require_version('GLib', '2.0')
gi.require_version('Gio', '2.0')
from gi.repository import GLib, Gio

DEFAULT = "/etc/xdg/ngeos-xfce/xfce4-panel.xml"
ROOT = os.path.expanduser("~/.config/xfce4/xfconf/xfce-perchannel-xml")
TARGET = os.path.join(ROOT, "xfce4-panel.xml")


def restore():
    try:
        os.makedirs(ROOT, exist_ok=True)
        with open(DEFAULT, "rb") as f:
            expected = f.read()
        try:
            with open(TARGET, "rb") as f:
                if f.read() == expected:
                    return
        except OSError:
            pass
        shutil.copyfile(DEFAULT, TARGET)
    except Exception:
        pass


restore()
mons = []
try:
    os.makedirs(ROOT, exist_ok=True)
    monitor = Gio.File.new_for_path(ROOT).monitor_directory(
        Gio.FileMonitorFlags.NONE, None)

    def on_changed(_mon, file, _other, _event):
        if file is None or file.get_basename() == "xfce4-panel.xml":
            GLib.idle_add(lambda: (restore(), False)[1])

    monitor.connect("changed", on_changed)
    mons.append(monitor)
except Exception:
    pass

GLib.MainLoop().run()
PYEOF
chmod +x /usr/local/bin/ngeos-xfce-layout-guard

cat > /etc/xdg/autostart/ngeos-xfce-layout.desktop << 'EOF'
[Desktop Entry]
Type=Application
Name=NgeOS XFCE Layout Guard
Comment=Keep the NgeOS panel layout fixed
Exec=/usr/local/bin/ngeos-xfce-layout-guard
Terminal=false
NoDisplay=true
OnlyShowIn=XFCE;
EOF

# ============================================================================
# 壁紙を XFCE に適用
# ============================================================================
cat > /usr/local/bin/ngeos-xfce-apply-wallpaper << 'EOF'
#!/bin/bash
WALL="${1:-/usr/share/backgrounds/ngeos/default.png}"
[ -f "$WALL" ] || exit 0
for i in 1 2 3 4 5 6 7 8 9 10; do
    PROPS=$(xfconf-query -c xfce4-desktop -l 2>/dev/null | grep '/last-image$' || true)
    [ -n "$PROPS" ] && break
    sleep 0.5
done
if [ -z "$PROPS" ]; then
    xfconf-query -c xfce4-desktop -p /backdrop/screen0/monitor0/workspace0/last-image -s "$WALL" 2>/dev/null || true
else
    while IFS= read -r prop; do
        xfconf-query -c xfce4-desktop -p "$prop" -s "$WALL" 2>/dev/null || true
    done <<< "$PROPS"
fi
for prop in $(xfconf-query -c xfce4-desktop -l 2>/dev/null | grep '/image-style$' || true); do
    xfconf-query -c xfce4-desktop -p "$prop" -s 5 2>/dev/null || true
done
EOF
chmod +x /usr/local/bin/ngeos-xfce-apply-wallpaper

cat > /etc/xdg/autostart/ngeos-xfce-wallpaper.desktop << 'EOF'
[Desktop Entry]
Type=Application
Name=NgeOS XFCE Wallpaper
Exec=/usr/local/bin/ngeos-xfce-apply-wallpaper
Terminal=false
NoDisplay=true
OnlyShowIn=XFCE;
EOF

# ============================================================================
# レイアウト初期化スクリプト
# ============================================================================
cat > /usr/local/bin/ngeos-reset-layout << 'RESETEOF'
#!/bin/bash
set -euo pipefail
cfg="$HOME/.config/xfce4/xfconf/xfce-perchannel-xml"
mkdir -p "$cfg"
cp /etc/xdg/ngeos-xfce/xfce4-panel.xml "$cfg/xfce4-panel.xml"
cp /etc/xdg/ngeos-xfce/xfwm4.xml "$cfg/xfwm4.xml"
cp /etc/xdg/ngeos-xfce/xsettings.xml "$cfg/xsettings.xml"
if command -v xfce4-panel >/dev/null 2>&1; then
    xfce4-panel -r >/dev/null 2>&1 || true
fi
echo "OK"
RESETEOF
chmod +x /usr/local/bin/ngeos-reset-layout

# XFCE パネル設定の直接編集ページは NgeOS 側で固定するため隠す
for desktop_id in xfce4-panel-settings xfce4-session-settings xfwm4-settings; do
    desktop_file="/usr/share/applications/${desktop_id}.desktop"
    [ -f "$desktop_file" ] || continue
    if grep -q '^NoDisplay=' "$desktop_file"; then
        sed -i 's|^NoDisplay=.*|NoDisplay=true|' "$desktop_file"
    else
        printf 'NoDisplay=true\n' >> "$desktop_file"
    fi
done

echo "[OK] NgeOS XFCE defaults installed"
echo "=== 52-ngeos-desktop.sh done ==="
