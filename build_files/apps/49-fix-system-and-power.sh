#!/bin/bash
set -euo pipefail

# ============================================================================
# 1. power-profiles-daemon を確実にインストール
# ============================================================================
dnf5 install -y power-profiles-daemon 2>/dev/null || \
    dnf5 install -y tuned-ppd 2>/dev/null || \
    echo "[WARN] power-profiles-daemon / tuned-ppd が入手できません"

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
# 3. performance.py の powerprofilesctl 呼び出しを堅牢化
# ============================================================================
python3 << 'PYEOF'
import os

path = "/usr/lib/ngeos/panel/performance.py"
if not os.path.exists(path):
    print("[SKIP] performance.py not found")
    raise SystemExit(0)

with open(path) as f:
    content = f.read()

# pkexec でコマンドが見つからない問題の修正
old_set_power = '''    def _set_power(self, profile):
        try:
            r = subprocess.run(
                ["pkexec", "powerprofilesctl", "set", profile],
                capture_output=True, text=True, timeout=15,
            )
            if r.returncode == 0:
                self.toast(f"電源プロファイルを {profile} に変更" if IS_JA
                           else f"Power profile set to {profile}")
                GLib.timeout_add(500, self._reload_page)
            else:
                err = (r.stderr or r.stdout or "").strip()[:80]
                self.toast(f"エラー: {err}")
        except Exception as e:
            self.toast(f"エラー: {e}")'''

new_set_power = '''    def _set_power(self, profile):
        # フルパスを取得（pkexec は PATH を通さないため）
        import shutil
        ppdctl = shutil.which("powerprofilesctl") or "/usr/bin/powerprofilesctl"
        if not os.path.exists(ppdctl):
            self.toast("power-profiles-daemon がインストールされていません" if IS_JA
                       else "power-profiles-daemon is not installed")
            return

        try:
            r = subprocess.run(
                ["pkexec", ppdctl, "set", profile],
                capture_output=True, text=True, timeout=15,
            )
            if r.returncode == 0:
                self.toast(f"電源プロファイルを {profile} に変更" if IS_JA
                           else f"Power profile set to {profile}")
                GLib.timeout_add(500, self._reload_page)
            else:
                err = (r.stderr or r.stdout or "").strip()[:80]
                self.toast(f"エラー: {err}")
        except Exception as e:
            self.toast(f"エラー: {e}")'''

if old_set_power in content:
    content = content.replace(old_set_power, new_set_power)
    print("[OK] performance.py _set_power fixed")

# 起動時の powerprofilesctl 存在チェックを追加
old_build_power = '''        current = get_power_profile()
        profiles = [
            ("power-saver", "省電力" if IS_JA else "Power saver"),
            ("balanced",    "バランス" if IS_JA else "Balanced"),
            ("performance", "パフォーマンス" if IS_JA else "Performance"),
        ]'''

new_build_power = '''        import shutil
        if not shutil.which("powerprofilesctl"):
            row = Adw.ActionRow()
            row.set_title("power-profiles-daemon が見つかりません" if IS_JA
                          else "power-profiles-daemon not found")
            row.set_subtitle("sudo dnf install power-profiles-daemon" if IS_JA
                             else "sudo dnf install power-profiles-daemon")
            row.add_prefix(Gtk.Image.new_from_icon_name("dialog-warning-symbolic"))
            grp.add(row)
            return

        current = get_power_profile()
        profiles = [
            ("power-saver", "省電力" if IS_JA else "Power saver"),
            ("balanced",    "バランス" if IS_JA else "Balanced"),
            ("performance", "パフォーマンス" if IS_JA else "Performance"),
        ]'''

if old_build_power in content:
    content = content.replace(old_build_power, new_build_power)
    print("[OK] performance.py build_power fixed")

with open(path, "w") as f:
    f.write(content)
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/performance.py || \
    echo "[ERROR] performance.py 構文エラー"

echo "=== 49-fix-system-and-power.sh done ==="
