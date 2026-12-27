#!/bin/bash
set -euo pipefail

# ============================================================================
# COSMIC 設定へのリダイレクトボタン（アイコン起動はそのまま）
# ============================================================================

# system.py: ディスプレイページに COSMIC ディスプレイ設定を開くボタン
python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/system.py"
with open(path, encoding="utf-8") as f:
    c = f.read()

old = '''        for o in outputs:
            row = Adw.ActionRow()
            row.set_title(o["name"])'''

new = '''        # COSMIC のディスプレイ設定を開く（リダイレクトのみ、アイコン起動は維持）
        self.action_row(
            grp,
            "COSMIC ディスプレイ設定を開く" if IS_JA else "Open COSMIC display settings",
            "解像度・リフレッシュレート・スケーリングの詳細" if IS_JA
            else "Resolution, refresh rate and scaling details",
            lambda: run_async(["cosmic-settings", "display"]),
        )

        for o in outputs:
            row = Adw.ActionRow()
            row.set_title(o["name"])'''

if old in c and "cosmic-settings\", \"display" not in c:
    c = c.replace(old, new, 1)
    with open(path, "w", encoding="utf-8") as f:
        f.write(c)
    print("[OK] system.py: COSMIC display redirect added")
else:
    print("[SKIP] system.py display redirect already present")
PYEOF

# desktop.py: COSMIC パネル設定を開くボタン
python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/desktop.py"
with open(path, encoding="utf-8") as f:
    c = f.read()

old = '''    def _build_wallpaper(self):
        self.heading("壁紙" if IS_JA else "Wallpaper")'''

new = '''    def _build_wallpaper(self):
        self.heading("壁紙" if IS_JA else "Wallpaper")

        # COSMIC の外観設定を開く（リダイレクトのみ）
        grp = self.group()
        self.action_row(
            grp,
            "COSMIC の外観設定を開く" if IS_JA else "Open COSMIC appearance settings",
            "テーマ・アクセント・壁紙の詳細" if IS_JA
            else "Theme, accent and wallpaper details",
            lambda: run_async(["cosmic-settings", "appearance"]),
        )
        # 上の group() は _build_wallpaper の先頭で作成済みのため、ここでは追加のみ
'''

# desktop.py は BasePage を継承しており action_row は利用可能
if "cosmic-settings\", \"appearance" not in c:
    c = c.replace(old, new, 1)
    with open(path, "w", encoding="utf-8") as f:
        f.write(c)
    print("[OK] desktop.py: COSMIC appearance redirect added")
else:
    print("[SKIP] desktop.py redirect already present")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/system.py /usr/lib/ngeos/panel/desktop.py || \
    echo "[ERROR] compile error"

echo "=== 59-ngeos-cosmic-redirect.sh done ==="
