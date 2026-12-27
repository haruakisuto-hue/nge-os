#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Storage — ストレージ管理ページと、デスクトップページの不具合修正
#  * デスクトップページの壁紙セクションに空のグループが重複していた問題を修正
#  * 新ページ「ストレージ」: ディスク使用量・ホームの内訳・大きいファイル・ゴミ箱
# 既存ページの他の部分には手を入れない。
# ============================================================================

# ----------------------------------------------------------------------------
# 1. desktop.py の修正: 重複した group() を 1 つにまとめる
# ----------------------------------------------------------------------------
python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/desktop.py"
with open(path, encoding="utf-8") as f:
    c = f.read()

old = '''        # 上の group() は _build_wallpaper の先頭で作成済みのため、ここでは追加のみ

        grp = self.group()

        current = read_rotation()'''

new = '''        current = read_rotation()'''

if old in c:
    c = c.replace(old, new, 1)
    with open(path, "w", encoding="utf-8") as f:
        f.write(c)
    print("[OK] desktop.py: duplicate wallpaper group merged")
else:
    print("[SKIP] desktop.py: wallpaper group already merged")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/desktop.py || \
    echo "[ERROR] desktop.py syntax error"

# ----------------------------------------------------------------------------
# 2. ストレージページ
# ----------------------------------------------------------------------------
cat << 'PYEOF' > /usr/lib/ngeos/panel/storage.py
"""ストレージ — ディスク使用量・ホームの内訳・大きいファイル・ゴミ箱"""
import os
import shutil
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, GLib

from panel.common import BasePage, IS_JA, run, run_async, get_disk_usage

TRASH_FILES = os.path.expanduser("~/.local/share/Trash/files")
TRASH_INFO = os.path.expanduser("~/.local/share/Trash/info")


def human_size(kb):
    """キロバイト単位の数値を読みやすい表記にする"""
    try:
        value = float(kb)
    except Exception:
        return "?"
    for unit in ("KB", "MB", "GB", "TB"):
        if value < 1024 or unit == "TB":
            return f"{value:.1f} {unit}" if unit != "KB" else f"{int(value)} KB"
        value /= 1024
    return "?"


def human_bytes(size):
    try:
        value = float(size)
    except Exception:
        return "?"
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if value < 1024 or unit == "TB":
            return f"{int(value)} B" if unit == "B" else f"{value:.1f} {unit}"
        value /= 1024
    return "?"


def home_usage():
    """ホーム直下のフォルダ別使用量: [(name, size_text)]"""
    home = os.path.expanduser("~")
    if not shutil.which("du"):
        return []
    out = run(["du", "-x", "-d", "1", "-k", home], "", timeout=8)
    rows = []
    for line in out.splitlines():
        parts = line.split("\t", 1)
        if len(parts) != 2:
            continue
        try:
            kb = int(parts[0])
        except ValueError:
            continue
        path = parts[1].rstrip("/")
        if path == home.rstrip("/"):
            continue
        name = os.path.basename(path)
        rows.append((kb, name))
    rows.sort(key=lambda item: item[0], reverse=True)
    return [(name, human_size(kb)) for kb, name in rows[:8]]


def large_files(limit_mb=200, count=10):
    """ホーム内の大きいファイル: [(path, size_text)]"""
    home = os.path.expanduser("~")
    if not shutil.which("find"):
        return []
    cmd = (f"find {shlex_quote(home)} -xdev -type f "
           f"-size +{int(limit_mb)}M -printf '%s\\t%p\\n' 2>/dev/null "
           f"| sort -rn | head -{int(count)}")
    out = run(cmd, "", timeout=8)
    rows = []
    for line in out.splitlines():
        parts = line.split("\t", 1)
        if len(parts) != 2:
            continue
        try:
            size = int(parts[0])
        except ValueError:
            continue
        rows.append((os.path.basename(parts[1]),
                     parts[1].replace(home, "~", 1), human_bytes(size)))
    return rows


def shlex_quote(text):
    return "'" + text.replace("'", "'\"'\"'") + "'"


def trash_stats():
    """ゴミ箱のファイル数と合計サイズ"""
    if not os.path.isdir(TRASH_FILES):
        return 0, 0
    count = 0
    total = 0
    for root, _dirs, files in os.walk(TRASH_FILES):
        for name in files:
            try:
                total += os.path.getsize(os.path.join(root, name))
                count += 1
            except Exception:
                continue
    return count, total


def empty_trash():
    """ゴミ箱の中身だけを消す（ゴミ箱フォルダ自体は残す）"""
    ok = True
    for base in (TRASH_FILES, TRASH_INFO):
        if not os.path.isdir(base):
            continue
        try:
            for name in os.listdir(base):
                path = os.path.join(base, name)
                try:
                    if os.path.isdir(path) and not os.path.islink(path):
                        shutil.rmtree(path, ignore_errors=False)
                    else:
                        os.remove(path)
                except Exception:
                    ok = False
        except Exception:
            ok = False
    return ok


class StoragePage(BasePage):
    TITLE = "Storage"
    TITLE_JA = "ストレージ"

    def build(self):
        self._build_overview()
        self._build_home_breakdown()
        self._build_trash()

    # ------------------------------------------------------------------
    # 概要
    # ------------------------------------------------------------------
    def _build_overview(self):
        self.heading("ディスク使用量" if IS_JA else "Disk usage")
        grp = self.group()
        usage = get_disk_usage()

        row = Adw.ActionRow()
        row.set_title("ルート領域 ( / )" if IS_JA else "Root volume ( / )")
        row.set_subtitle(
            ("使用中 {used} / 合計 {total}" if IS_JA
             else "Used {used} of {total}").format(
                used=usage.get("used", "?"), total=usage.get("total", "?")))
        bar = Gtk.ProgressBar()
        bar.set_valign(Gtk.Align.CENTER)
        bar.set_size_request(160, -1)
        try:
            pct = int(str(usage.get("percent", "0")).replace("%", ""))
        except ValueError:
            pct = 0
        bar.set_fraction(max(0.0, min(1.0, pct / 100.0)))
        row.add_suffix(bar)
        grp.add(row)

        avail = run("df -h --output=avail / 2>/dev/null | tail -1", "")
        if avail:
            self.info_row(grp, "空き容量" if IS_JA else "Free space", avail.strip())

        self.info_row(
            grp,
            "ホームフォルダ" if IS_JA else "Home folder",
            os.path.expanduser("~"))

        self.action_row(
            grp,
            "ファイルマネージャーでホームを開く" if IS_JA
            else "Open home in file manager",
            os.path.expanduser("~"),
            lambda: run_async(["xdg-open", os.path.expanduser("~")]),
        )

    # ------------------------------------------------------------------
    # ホームの内訳と大きいファイル
    # ------------------------------------------------------------------
    def _build_home_breakdown(self):
        self.heading("ホームフォルダの内訳" if IS_JA
                     else "Home folder breakdown")
        grp = self.group(
            description=("大きい順に表示" if IS_JA
                         else "Shown from largest to smallest"))
        rows = home_usage()
        if not rows:
            self.info_row(grp, "使用量" if IS_JA else "Usage",
                          "取得できません" if IS_JA else "Unavailable")
        for name, size in rows:
            self.info_row(grp, name, size)

        files = large_files()
        if files:
            exp = Adw.ExpanderRow()
            exp.set_title("大きいファイル (200 MB 以上)" if IS_JA
                          else "Large files (200 MB and more)")
            exp.set_subtitle(f"{len(files)} " + ("件" if IS_JA else "files"))
            for name, path, size in files:
                r = Adw.ActionRow()
                r.set_title(name)
                r.set_subtitle(path)
                lbl = Gtk.Label(label=size)
                lbl.add_css_class("ngeos-value")
                r.add_suffix(lbl)
                exp.add_row(r)
            grp.add(exp)

    # ------------------------------------------------------------------
    # ゴミ箱
    # ------------------------------------------------------------------
    def _build_trash(self):
        self.heading("ゴミ箱" if IS_JA else "Trash")
        grp = self.group()
        count, total = trash_stats()
        self.info_row(
            grp,
            "ゴミ箱の中身" if IS_JA else "Items in Trash",
            (f"{count} 件 · {human_bytes(total)}" if IS_JA
             else f"{count} items · {human_bytes(total)}"))

        self.action_row(
            grp,
            "ゴミ箱を開く" if IS_JA else "Open Trash",
            "削除したファイルを確認する" if IS_JA
            else "View deleted files",
            self._open_trash,
        )
        if count > 0:
            self.action_row(
                grp,
                "ゴミ箱を空にする" if IS_JA else "Empty Trash",
                "ゴミ箱のファイルを完全に削除する" if IS_JA
                else "Permanently delete the files in Trash",
                self._confirm_empty_trash,
            )

    def _open_trash(self):
        try:
            os.makedirs(TRASH_FILES, exist_ok=True)
            run_async(["xdg-open", TRASH_FILES])
        except Exception:
            pass

    def _confirm_empty_trash(self):
        text = ("ゴミ箱のファイルを完全に削除します。元に戻せません。"
                if IS_JA else
                "All items in Trash will be deleted permanently.")
        try:
            dlg = Adw.MessageDialog.new(
                self.window,
                "ゴミ箱を空にしますか？" if IS_JA else "Empty Trash?",
                text)
            dlg.add_response("cancel", "キャンセル" if IS_JA else "Cancel")
            dlg.add_response("ok", "空にする" if IS_JA else "Empty")
            dlg.set_response_appearance(
                "ok", Adw.ResponseAppearance.DESTRUCTIVE)
            dlg.set_default_response("cancel")
            dlg.set_close_response("cancel")

            def on_response(d, response):
                if response == "ok":
                    if empty_trash():
                        self.toast("ゴミ箱を空にしました" if IS_JA
                                   else "Trash emptied")
                    else:
                        self.toast("一部のファイルを削除できませんでした" if IS_JA
                                   else "Some files could not be deleted")
                    GLib.timeout_add(300, self._reload_self)
                d.close()

            dlg.connect("response", on_response)
            dlg.present()
        except Exception:
            if empty_trash():
                self.toast("ゴミ箱を空にしました" if IS_JA else "Trash emptied")
            GLib.timeout_add(300, self._reload_self)

    def _reload_self(self):
        try:
            self.window.reload_current_page()
        except Exception:
            pass
        return False
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/storage.py || \
    echo "[ERROR] storage.py syntax error"

# ----------------------------------------------------------------------------
# 3. common.py に登録（既存の内容は変更しない）
# ----------------------------------------------------------------------------
python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/common.py"
with open(path, encoding="utf-8") as f:
    c = f.read()

if '("storage"' not in c.split("PAGES = [")[1].split("]")[0]:
    start = c.index("PAGES = [")
    end = c.index("]", start)
    block = c[start:end].rstrip()
    if not block.endswith(","):
        block += ","
    block += '\n        ("storage",        "storage"),\n    '
    c = c[:start] + block + c[end:]
    print("[OK] common.py: storage added to PAGES")

    start = c.index("GROUPS = [")
    end = c.index("]", start)
    block = c[start:end].rstrip()
    if not block.endswith(","):
        block += ","
    block += '\n        ("storage",        "ストレージ",        "Storage"),\n    '
    c = c[:start] + block + c[end:]
    print("[OK] common.py: storage added to GROUPS")

    start = c.index("ICONS = {")
    end = c.index("}", start)
    icons = c[start:end].rstrip()
    if '"storage":' not in icons:
        if not icons.endswith(","):
            icons += ","
        icons += '\n        "storage":        "drive-harddisk-symbolic",\n    '
        c = c[:start] + icons + c[end:]
    print("[OK] common.py: storage icon added")

    with open(path, "w", encoding="utf-8") as f:
        f.write(c)
else:
    print("[SKIP] storage page already registered")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/common.py || \
    echo "[ERROR] common.py syntax error"

echo "=== 62-ngeos-storage.sh done ==="
