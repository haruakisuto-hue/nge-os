#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Notifications — 通知設定ページ
# ============================================================================

cat << 'PYEOF' > /usr/lib/ngeos/panel/notifications.py
"""通知 — Do Not Disturb・サウンド・アプリ別通知"""
import os
import json
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, GLib

from panel.common import BasePage, IS_JA, run, run_async

NOTIF_CONF = os.path.expanduser("~/.config/ngeos/notifications.json")


def load_notif():
    try:
        with open(NOTIF_CONF, "r", encoding="utf-8") as f:
            return json.load(f)
    except Exception:
        return {"dnd": False, "sound": True, "show_on_lock": True,
                "app_overrides": {}}


def save_notif(data):
    try:
        os.makedirs(os.path.dirname(NOTIF_CONF), exist_ok=True)
        with open(NOTIF_CONF, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2)
    except Exception:
        pass


class NotificationsPage(BasePage):
    TITLE = "Notifications"
    TITLE_JA = "通知"

    def build(self):
        self._build_general()
        self._build_cosmic()

    def _build_general(self):
        self.heading("通知" if IS_JA else "Notifications")
        grp = self.group()
        data = load_notif()

        self.switch_row(
            grp,
            "おやすみモード (Do Not Disturb)" if IS_JA else "Do Not Disturb",
            "通知を一時的に非表示にする" if IS_JA else "Temporarily hide notifications",
            data.get("dnd", False),
            lambda sw, ps: self._toggle("dnd", sw),
        )
        self.switch_row(
            grp,
            "通知音" if IS_JA else "Notification sound",
            "通知が届いたときに音を鳴らす" if IS_JA else "Play a sound on notification",
            data.get("sound", True),
            lambda sw, ps: self._toggle("sound", sw),
        )
        self.switch_row(
            grp,
            "ロック画面に表示" if IS_JA else "Show on lock screen",
            "ロック中も通知バナーを表示する" if IS_JA else "Show notification banners while locked",
            data.get("show_on_lock", True),
            lambda sw, ps: self._toggle("show_on_lock", sw),
        )

        self.action_row(
            grp,
            "COSMIC の通知設定を開く" if IS_JA else "Open COSMIC notification settings",
            "通知の詳細設定を COSMIC で行う" if IS_JA
            else "Fine-tune notifications in COSMIC settings",
            lambda: run_async(["cosmic-settings", "notifications"]),
        )

    def _build_cosmic(self):
        self.heading("システム通知サービス" if IS_JA else "System notification service")
        grp = self.group()
        active = run("systemctl is-active notification-daemon 2>/dev/null || "
                     "systemctl is-active dunst 2>/dev/null", "inactive")
        self.info_row(grp, "通知デーモン" if IS_JA else "Notification daemon",
                      active or "inactive")

    def _toggle(self, key, sw):
        data = load_notif()
        data[key] = bool(sw.get_active())
        save_notif(data)
        self.toast("通知設定を保存しました" if IS_JA else "Notification setting saved")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/notifications.py || \
    echo "[ERROR] notifications.py syntax error"

# 登録 (common.py)
python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/common.py"
with open(path, encoding="utf-8") as f:
    c = f.read()
if '("notifications"' not in c.split("PAGES = [")[1].split("]")[0]:
    c = c.replace('        ("desktop",        "desktop"),\n',
                  '        ("desktop",        "desktop"),\n        ("notifications","notifications"),\n', 1)
    block_start = c.index("GROUPS = [")
    block_end = c.index("]", block_start)
    block = c[block_start:block_end]
    if '("notifications"' not in block:
        block = block.replace(
            '        ("desktop",        "デスクトップ",        "Desktop"),\n',
            '        ("desktop",        "デスクトップ",        "Desktop"),\n'
            '        ("notifications","通知",              "Notifications"),\n', 1)
        c = c[:block_start] + block + c[block_end:]
    icon_start = c.index("ICONS = {")
    icon_end = c.index("}", icon_start)
    icons = c[icon_start:icon_end]
    if '"notifications":' not in icons:
        icons = icons.replace(
            '        "desktop":        "video-display-symbolic",\n',
            '        "desktop":        "video-display-symbolic",\n'
            '        "notifications":"preferences-system-notifications-symbolic",\n', 1)
        c = c[:icon_start] + icons + c[icon_end:]
    with open(path, "w", encoding="utf-8") as f:
        f.write(c)
    print("[OK] common.py: notifications page registered")
else:
    print("[SKIP] notifications page already registered")
PYEOF

echo "=== 57-ngeos-notifications.sh done ==="
