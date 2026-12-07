#!/bin/bash
set -euo pipefail

# --- common.py に sound ページを登録 ---
python3 << 'PATCH_EOF'
path = "/usr/lib/ngeos/panel/common.py"
with open(path) as f:
    content = f.read()

# PAGES に追加
if '("sound",' not in content:
    content = content.replace(
        '("personalization","personalization"),',
        '("personalization","personalization"),\n        ("sound",         "sound"),'
    )

# GROUPS に追加
if '("sound",' not in content.split("GROUPS = [")[1].split("]")[0]:
    content = content.replace(
        '("personalization","個人用設定",          "Personalization"),',
        '("personalization","個人用設定",          "Personalization"),\n        ("sound",          "サウンド",            "Sound"),'
    )

# ICONS に追加
if '"sound":' not in content.split("ICONS = {")[1].split("}")[0]:
    content = content.replace(
        '"personalization":"preferences-desktop-wallpaper-symbolic",',
        '"personalization":"preferences-desktop-wallpaper-symbolic",\n        "sound":          "audio-volume-high-symbolic",'
    )

with open(path, "w") as f:
    f.write(content)
print("[OK] common.py patched with sound page")
PATCH_EOF

# --- personalization.py の set_corner_radius クラッシュ修正 ---
if [ -f /usr/lib/ngeos/panel/personalization.py ]; then
    sed -i '/pic\.set_corner_radius(8)/d' /usr/lib/ngeos/panel/personalization.py
    echo "[OK] personalization.py set_corner_radius removed"
fi

# --- do_activate に rounder.css 追加読み込みを追加 ---
python3 << 'CSS_PATCH'
path = "/usr/lib/ngeos/panel/common.py"
with open(path) as f:
    content = f.read()

old = """        if os.path.exists(FLUENT_CSS):
            provider = Gtk.CssProvider()
            try:
                provider.load_from_path(FLUENT_CSS)
                Gtk.StyleContext.add_provider_for_display(
                    Gdk.Display.get_default(),
                    provider,
                    Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
                )
            except Exception:
                pass"""

new = """        for css_path in (
            "/usr/share/ngeos/css/fluent.css",
            "/usr/share/ngeos/css/rounder.css",
        ):
            if not os.path.exists(css_path):
                continue
            provider = Gtk.CssProvider()
            try:
                provider.load_from_path(css_path)
                Gtk.StyleContext.add_provider_for_display(
                    Gdk.Display.get_default(),
                    provider,
                    Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
                )
            except Exception:
                pass"""

if old in content:
    content = content.replace(old, new)
    with open(path, "w") as f:
        f.write(content)
    print("[OK] common.py do_activate patched for rounder.css")
else:
    print("[SKIP] do_activate pattern not found")
CSS_PATCH

echo "=== 32b2-add-sound-and-fix.sh done ==="
