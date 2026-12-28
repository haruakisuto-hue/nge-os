#!/bin/bash
set -euo pipefail

# ============================================================================
# 1. 電源プロファイル（Fedora は tuned-ppd が既定。PPD と競合させない）
# ============================================================================
if ! rpm -q tuned-ppd >/dev/null 2>&1 && ! rpm -q power-profiles-daemon >/dev/null 2>&1; then
    dnf5 install -y tuned-ppd 2>/dev/null || \
        dnf5 install -y power-profiles-daemon 2>/dev/null || \
        echo "[WARN] tuned-ppd / power-profiles-daemon が入手できません"
fi
if rpm -q tuned-ppd >/dev/null 2>&1; then
    systemctl disable --now power-profiles-daemon.service 2>/dev/null || true
    systemctl mask power-profiles-daemon.service 2>/dev/null || true
    systemctl enable tuned.service tuned-ppd.service 2>/dev/null || true
elif rpm -q power-profiles-daemon >/dev/null 2>&1; then
    systemctl disable --now tuned.service tuned-ppd.service 2>/dev/null || true
    systemctl enable power-profiles-daemon.service 2>/dev/null || true
fi

# ============================================================================
# 2. system.py の import GLib 漏れを修正
# ============================================================================
python3 << 'PYEOF'
import os

path = "/usr/lib/ngeos/panel/system.py"
if os.path.exists(path):
    with open(path) as f:
        content = f.read()

    # 先頭の import 部分に GLib が無ければ追加
    if "from gi.repository import" in content and "GLib" not in content.split("\n\n")[0]:
        # 既存の "from gi.repository import ..." 行を探して GLib を追加
        import re
        if "from gi.repository import Gtk, Adw" in content:
            content = content.replace(
                "from gi.repository import Gtk, Adw",
                "from gi.repository import Gtk, Adw, GLib"
            )
        elif "from gi.repository import Gtk" in content:
            content = content.replace(
                "from gi.repository import Gtk",
                "from gi.repository import Gtk, GLib"
            )
        else:
            # ヘッダーに追加
            content = content.replace(
                "from gi.repository import",
                "from gi.repository import GLib,"
            )
        print("[OK] system.py に GLib を追加")

    # バッテリーの _refresh_battery は GLib.timeout_add_seconds を使うので
    # 既に GLib がインポートされていれば問題ない

    with open(path, "w") as f:
        f.write(content)
else:
    print("[WARN] system.py が見つかりません")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/system.py || \
    echo "[ERROR] system.py 構文エラー"

# ============================================================================
# 3. performance.py の構文チェック
#    （電源プロファイルは powerprofilesctl / D-Bus / tuned-adm に対応済み）
# ============================================================================
if [ -f /usr/lib/ngeos/panel/performance.py ]; then
    python3 -m py_compile /usr/lib/ngeos/panel/performance.py || \
        echo "[ERROR] performance.py 構文エラー"
else
    echo "[SKIP] performance.py not found"
fi

echo "=== 49-fix-system-and-power.sh done ==="
