#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Home — 設定アプリの先頭に「ホーム」ページを追加
#  * この PC の状態（バージョン・ホスト名・稼働時間・メモリ・ストレージ・電池）
#  * おすすめの確認（空き容量・セキュリティ・バックアップ・アップデート）
#  * よく使うページへのショートカット
# 既存ページのコードは変更せず、先頭に新しいページを登録するだけ。
# ============================================================================

cat << 'PYEOF' > /usr/lib/ngeos/panel/home.py
"""ホーム — この PC の状態、おすすめの確認、よく使う設定への入口"""
import glob
import os
import socket
import time

import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw

from panel.common import (
    BasePage, IS_JA, run, get_version_info, get_disk_usage, get_battery,
)

BACKUP_DIR = os.path.expanduser("~/NgeOS-Backups")


# ============================================================================
# ヘルパー
# ============================================================================
def _mem_usage():
    """戻り値: (使用率%, 使用量, 合計) または None"""
    total = 0
    avail = 0
    try:
        with open("/proc/meminfo", "r", encoding="utf-8") as f:
            for line in f:
                if line.startswith("MemTotal:"):
                    total = int(line.split()[1])
                elif line.startswith("MemAvailable:"):
                    avail = int(line.split()[1])
    except Exception:
        return None
    if total <= 0:
        return None
    used = max(0, total - avail)
    pct = round(used / total * 100)

    def fmt(kb):
        return f"{kb / 1048576:.1f} GB"

    return pct, fmt(used), fmt(total)


def _uptime_text():
    try:
        secs = int(float(open("/proc/uptime", "r", encoding="utf-8").read().split()[0]))
    except Exception:
        return "—"
    days, rem = divmod(secs, 86400)
    hours, rem = divmod(rem, 3600)
    mins = rem // 60
    if IS_JA:
        if days:
            return f"{days} 日 {hours} 時間"
        if hours:
            return f"{hours} 時間 {mins} 分"
        return f"{mins} 分"
    if days:
        return f"{days} d {hours} h"
    if hours:
        return f"{hours} h {mins} min"
    return f"{mins} min"


def _service_active(name):
    return run(["systemctl", "is-active", name], "inactive") == "active"


def _latest_backup_age_days():
    files = (glob.glob(os.path.join(BACKUP_DIR, "*.tar.zst"))
             + glob.glob(os.path.join(BACKUP_DIR, "*.tar.gz")))
    if not files:
        return None
    newest = max(files, key=os.path.getmtime)
    return max(0.0, (time.time() - os.path.getmtime(newest)) / 86400.0)


def _add_progress_row(grp, title, subtitle, fraction, value_text):
    row = Adw.ActionRow()
    row.set_title(title)
    row.set_subtitle(subtitle)
    bar = Gtk.ProgressBar()
    bar.set_valign(Gtk.Align.CENTER)
    bar.set_size_request(160, -1)
    bar.set_fraction(max(0.0, min(1.0, fraction)))
    row.add_suffix(bar)
    lbl = Gtk.Label(label=value_text)
    lbl.add_css_class("ngeos-value")
    row.add_suffix(lbl)
    grp.add(row)
    return row


# ============================================================================
# ページ
# ============================================================================
class HomePage(BasePage):
    TITLE = "Home"
    TITLE_JA = "ホーム"

    def build(self):
        self._disk_percent = self._read_disk_percent()
        self._build_overview()
        self._build_recommended()
        self._build_shortcuts()

    def _read_disk_percent(self):
        usage = get_disk_usage()
        try:
            return int(str(usage.get("percent", "0")).replace("%", ""))
        except ValueError:
            return 0

    def _open_page(self, group_id):
        try:
            self.window._select_group(group_id)
        except Exception:
            pass

    # ------------------------------------------------------------------
    # この PC の状態
    # ------------------------------------------------------------------
    def _build_overview(self):
        self.heading("この PC の状態" if IS_JA else "This PC at a glance")
        grp = self.group()

        v = get_version_info()
        self.info_row(
            grp,
            "NgeOS" if IS_JA else "NgeOS",
            f"{v['version']} ({v['codename']})")
        self.info_row(
            grp,
            "ホスト名" if IS_JA else "Hostname",
            socket.gethostname())
        self.info_row(
            grp,
            "稼働時間" if IS_JA else "Uptime",
            _uptime_text())

        mem = _mem_usage()
        if mem:
            pct, used, total = mem
            _add_progress_row(
                grp,
                "メモリ" if IS_JA else "Memory",
                (f"{used} / {total}" if IS_JA else f"{used} of {total}"),
                pct / 100.0,
                f"{pct}%")

        usage = get_disk_usage()
        _add_progress_row(
            grp,
            "ストレージ" if IS_JA else "Storage",
            (("使用中 {used} / 合計 {total}" if IS_JA
              else "Used {used} of {total}").format(
                  used=usage.get("used", "?"),
                  total=usage.get("total", "?"))),
            self._disk_percent / 100.0,
            f"{self._disk_percent}%")

        bat = get_battery()
        if bat and bat.get("percent") is not None:
            health = f" / {bat['health']}%" if bat.get("health") else ""
            self.info_row(
                grp,
                "バッテリー" if IS_JA else "Battery",
                f"{bat['percent']}%{health}")

    # ------------------------------------------------------------------
    # おすすめの確認
    # ------------------------------------------------------------------
    def _build_recommended(self):
        self.heading("おすすめの確認" if IS_JA else "Recommended")
        grp = self.group(
            description=("項目を選ぶと該当するページを開きます" if IS_JA
                         else "Select an item to open its page"))

        # セキュリティ
        fw = _service_active("firewalld.service")
        realtime = _service_active("clamonacc.service")
        sec_row = Adw.ActionRow()
        sec_row.set_title("セキュリティ" if IS_JA else "Security")
        if IS_JA:
            sec_row.set_subtitle(
                f"ファイアウォール: {'有効' if fw else '無効'}"
                f"  ·  ClamAV リアルタイム保護: {'有効' if realtime else '無効'}")
        else:
            sec_row.set_subtitle(
                f"Firewall: {'on' if fw else 'off'}"
                f"  ·  ClamAV real-time protection: {'on' if realtime else 'off'}")
        sec_row.set_activatable(True)
        sec_row.add_prefix(Gtk.Image.new_from_icon_name("security-high-symbolic"))
        sec_row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
        sec_row.connect("activated", lambda r: self._open_page("security"))
        grp.add(sec_row)

        # 空き容量
        if self._disk_percent >= 85:
            self.action_row(
                grp,
                "ストレージの空きが少なくなっています" if IS_JA else "Low disk space",
                (f"使用率 {self._disk_percent}%。不要なファイルを確認しましょう" if IS_JA
                 else f"{self._disk_percent}% used. Review files you no longer need"),
                lambda: self._open_page("storage"),
            )

        # バックアップ
        age = _latest_backup_age_days()
        if age is None:
            self.action_row(
                grp,
                "まだバックアップがありません" if IS_JA else "No backup yet",
                ("便利ツールからホームフォルダのバックアップを作れます" if IS_JA
                 else "Create a home folder backup from Extras"),
                lambda: self._open_page("extras"),
            )
        elif age > 30:
            self.action_row(
                grp,
                "バックアップを見直しましょう" if IS_JA else "Time for a new backup",
                (f"最後のバックアップから {int(age)} 日経過しています" if IS_JA
                 else f"{int(age)} days since the last backup"),
                lambda: self._open_page("extras"),
            )

        # アップデート
        self.action_row(
            grp,
            "アップデートを確認" if IS_JA else "Check for updates",
            ("NgeOS 本体とアプリの更新を確認します" if IS_JA
             else "Check for NgeOS and app updates"),
            lambda: self._open_page("update"),
        )

    # ------------------------------------------------------------------
    # よく使う設定
    # ------------------------------------------------------------------
    def _build_shortcuts(self):
        self.heading("よく使う設定" if IS_JA else "Common settings")
        grp = self.group()

        shortcuts = [
            ("extras", "便利ツール" if IS_JA else "Extras",
             "バックアップ・起動時アプリ・クイック操作" if IS_JA
             else "Backups, startup apps, quick actions",
             "applications-utilities-symbolic"),
            ("automation", "自動化" if IS_JA else "Automation",
             "定期クリーンアップとアプリの自動更新" if IS_JA
             else "Scheduled cleanup and app updates",
             "emblem-system-symbolic"),
            ("storage", "ストレージ" if IS_JA else "Storage",
             "ディスク使用量・大きいファイル・ゴミ箱" if IS_JA
             else "Disk usage, large files, Trash",
             "drive-harddisk-symbolic"),
            ("desktop", "デスクトップ" if IS_JA else "Desktop",
             "パネル・ドック・壁紙" if IS_JA
             else "Panel, dock, wallpaper",
             "preferences-desktop-wallpaper-symbolic"),
            ("notifications", "通知" if IS_JA else "Notifications",
             "通知の表示とおやすみ設定" if IS_JA
             else "Notification display and quiet hours",
             "preferences-system-notifications-symbolic"),
        ]

        for key, title, subtitle, icon_name in shortcuts:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(subtitle)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, k=key: self._open_page(k))
            grp.add(row)
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/home.py || \
    echo "[ERROR] home.py syntax error"

# ----------------------------------------------------------------------------
# common.py の先頭に home を登録（既存の登録内容は変更しない）
# ----------------------------------------------------------------------------
python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/common.py"
with open(path, encoding="utf-8") as f:
    c = f.read()

if '("home"' not in c.split("PAGES = [")[1].split("]")[0]:
    c = c.replace(
        "PAGES = [\n",
        'PAGES = [\n        ("home",          "home"),\n', 1)
    c = c.replace(
        "GROUPS = [\n",
        'GROUPS = [\n        ("home",          "ホーム",            "Home"),\n', 1)
    c = c.replace(
        "ICONS = {\n",
        'ICONS = {\n        "home":           "go-home-symbolic",\n', 1)
    with open(path, "w", encoding="utf-8") as f:
        f.write(c)
    print("[OK] common.py: home を先頭に登録")
else:
    print("[SKIP] home は登録済み")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/common.py || \
    echo "[ERROR] common.py syntax error"

echo "=== 66-ngeos-home.sh done ==="
