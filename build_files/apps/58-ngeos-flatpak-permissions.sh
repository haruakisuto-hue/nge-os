#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Flatpak Permissions — Flatseal 相当の権限管理
# ============================================================================

cat << 'PYEOF' > /usr/lib/ngeos/panel/flatpak_perms.py
"""Flatpak 権限管理 — Flatseal 相当"""
import subprocess
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, GLib

from panel.common import BasePage, IS_JA, run, run_async, pkexec_run


def list_flatpak_apps():
    out = run("flatpak list --app --columns=application,name 2>/dev/null", "")
    apps = []
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) >= 2 and parts[0]:
            apps.append((parts[0].strip(), parts[1].strip() or parts[0].strip()))
    return apps


def get_perm(app_id, key):
    """flatpak permission-show から値を取得（簡易）"""
    out = run(f"flatpak permission-show {app_id} 2>/dev/null", "")
    for line in out.splitlines():
        if key in line:
            return "yes" in line.lower() or "granted" in line.lower()
    return False


def set_perm(app_id, table, permission, granted):
    if granted:
        cmd = ["flatpak", "permission-set", table, permission, app_id, "yes"]
    else:
        cmd = ["flatpak", "permission-remove", table, permission, app_id]
    try:
        subprocess.run(cmd, capture_output=True, text=True, timeout=10)
        return True
    except Exception:
        return False


PERMS = [
    ("network", "ネットワーク" if True else "Network", "network", "network"),
    ("home", "ホームフォルダ" if True else "Home folder", "filesystems", "home"),
    ("removable", "リムーバブルメディア" if True else "Removable media", "filesystems", "host-removable"),
    ("all_fs", "全ファイルシステム" if True else "All filesystems", "filesystems", "host"),
    ("devices", "デバイス (USB等)" if True else "Devices", "devices", "all"),
    ("bluetooth", "Bluetooth" if True else "Bluetooth", "bluetooth", "true"),
]


class FlatpakPermsPage(BasePage):
    TITLE = "App Permissions"
    TITLE_JA = "アプリ権限"

    def build(self):
        self.heading("Flatpak アプリの権限" if IS_JA else "Flatpak app permissions")
        grp = self.group()
        apps = list_flatpak_apps()
        if not apps:
            row = Adw.ActionRow()
            row.set_title("Flatpak アプリが見つかりません" if IS_JA
                          else "No Flatpak apps found")
            grp.add(row)
            return

        for app_id, name in apps:
            exp = Adw.ExpanderRow()
            exp.set_title(name)
            exp.set_subtitle(app_id)
            for key, label_ja, table, perm in PERMS:
                row = Adw.ActionRow()
                row.set_title(label_ja if IS_JA else key.replace("_", " ").title())
                granted = get_perm(app_id, perm)
                sw = Gtk.Switch()
                sw.set_active(granted)
                sw.set_valign(Gtk.Align.CENTER)
                sw.connect(
                    "notify::active",
                    lambda s, ps, aid=app_id, t=table, p=perm:
                    set_perm(aid, t, p, s.get_active()),
                )
                row.add_suffix(sw)
                exp.add_row(row)
            grp.add(exp)

        self.action_row(
            grp,
            "Flatseal をインストール" if IS_JA else "Install Flatseal",
            "より詳細な権限管理が必要な場合" if IS_JA
            else "For advanced permission management",
            lambda: run_async(["flatpak", "install", "-y", "flathub",
                               "com.github.tchx84.Flatseal"]),
        )
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/flatpak_perms.py || \
    echo "[ERROR] flatpak_perms.py syntax error"

python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/common.py"
with open(path, encoding="utf-8") as f:
    c = f.read()
if '("flatpak_perms"' not in c.split("PAGES = [")[1].split("]")[0]:
    c = c.replace('        ("desktop",        "desktop"),\n',
                  '        ("desktop",        "desktop"),\n        ("flatpak_perms","flatpak_perms"),\n', 1)
    block_start = c.index("GROUPS = [")
    block_end = c.index("]", block_start)
    block = c[block_start:block_end]
    if '("flatpak_perms"' not in block:
        block = block.replace(
            '        ("desktop",        "デスクトップ",        "Desktop"),\n',
            '        ("desktop",        "デスクトップ",        "Desktop"),\n'
            '        ("flatpak_perms","アプリ権限",        "App Permissions"),\n', 1)
        c = c[:block_start] + block + c[block_end:]
    icon_start = c.index("ICONS = {")
    icon_end = c.index("}", icon_start)
    icons = c[icon_start:icon_end]
    if '"flatpak_perms":' not in icons:
        icons = icons.replace(
            '        "desktop":        "video-display-symbolic",\n',
            '        "desktop":        "video-display-symbolic",\n'
            '        "flatpak_perms":"preferences-system-privacy-symbolic",\n', 1)
        c = c[:icon_start] + icons + c[icon_end:]
    with open(path, "w", encoding="utf-8") as f:
        f.write(c)
    print("[OK] common.py: flatpak_perms page registered")
else:
    print("[SKIP] flatpak_perms page already registered")
PYEOF

echo "=== 58-ngeos-flatpak-permissions.sh done ==="
