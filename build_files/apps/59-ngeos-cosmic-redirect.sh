#!/bin/bash
set -euo pipefail

# ============================================================================
# XFCE 設定へのリダイレクト
#  * NgeOS 設定アプリ内の COSMIC 固有ページを XFCE の設定ツールへ置き換える
# ============================================================================

python3 << 'PYEOF'
import glob
import os

replacements = (
    ("cosmic-settings display", "xfce4-display-settings"),
    ("cosmic-settings appearance", "xfce4-appearance-settings"),
    ("cosmic-settings", "xfce4-settings-manager"),
    ("cosmic-term", "xfce4-terminal"),
    ("cosmic-store", "gnome-software"),
    ("cosmic-screenshot", "xfce4-screenshooter"),
)

for path in glob.glob("/usr/lib/ngeos/panel/*.py"):
    try:
        with open(path, encoding="utf-8") as f:
            c = f.read()
    except Exception:
        continue
    original = c
    for old, new in replacements:
        c = c.replace(old, new)
    if c != original:
        with open(path, "w", encoding="utf-8") as f:
            f.write(c)
        print(f"[OK] {os.path.basename(path)}: COSMIC references replaced")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/*.py 2>/dev/null || true

echo "=== 59-ngeos-cosmic-redirect.sh done ==="
