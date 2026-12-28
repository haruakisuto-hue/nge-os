#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Features — 設定メニューにない機能を追加
#  * 新ページ「デスクトップ」: COSMIC パネル・ドックの位置と壁紙の回転
#  * ゲーミング: Wine / Winetricks のバージョン確認と更新
#  * システム: ストレージの健康状態（SMART）とエラーログ表示
# ============================================================================

# ----------------------------------------------------------------------------
# 1. デスクトップページ
# ----------------------------------------------------------------------------
cat << 'PYEOF' > /usr/lib/ngeos/panel/desktop.py
"""デスクトップ — XFCE の壁紙とレイアウトを管理"""
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw

from panel.common import BasePage, IS_JA, run_async


class DesktopPage(BasePage):
    TITLE = "Desktop"
    TITLE_JA = "デスクトップ"

    def build(self):
        self.heading("デスクトップ" if IS_JA else "Desktop")
        grp = self.group()

        self.action_row(
            grp,
            "壁紙と背景を設定" if IS_JA else "Set wallpaper and background",
            "XFCE の背景設定を開きます" if IS_JA
            else "Open XFCE background settings",
            lambda: run_async(["xfdesktop-settings"]),
        )
        self.action_row(
            grp,
            "パネル・ドックのレイアウトを初期状態に戻す" if IS_JA
            else "Reset panel and dock layout",
            "NgeOS 標準の Windows 風レイアウトに戻します" if IS_JA
            else "Restore the NgeOS Windows-style layout",
            lambda: run_async(["/usr/local/bin/ngeos-reset-layout"]),
        )
        self.action_row(
            grp,
            "XFCE 設定を開く" if IS_JA else "Open XFCE settings",
            "テーマ・フォント・ウィンドウの詳細設定" if IS_JA
            else "Theme, fonts and window settings",
            lambda: run_async(["xfce4-settings-manager"]),
        )
PYEOF

# common.py にデスクトップページを登録
python3 << 'PYEOF'
import re
path = "/usr/lib/ngeos/panel/common.py"
with open(path, encoding="utf-8") as f:
    c = f.read()

if '("desktop"' not in c.split("PAGES = [")[1].split("]")[0]:
    c = c.replace('        ("personalization","personalization"),\n',
                  '        ("personalization","personalization"),\n        ("desktop",        "desktop"),\n', 1)
    block_start = c.index("GROUPS = [")
    block_end = c.index("]", block_start)
    block = c[block_start:block_end]
    m = re.search(r'^(\s*\("personalization"[^\n]*\n)', block, re.M)
    if m:
        block = block[:m.end()] + \
            '        ("desktop",        "デスクトップ",        "Desktop"),\n' + \
            block[m.end():]
        c = c[:block_start] + block + c[block_end:]
    icon_start = c.index("ICONS = {")
    icon_end = c.index("}", icon_start)
    icons = c[icon_start:icon_end]
    if '"desktop":' not in icons:
        icons = icons.replace(
            '        "personalization":"preferences-desktop-wallpaper-symbolic",\n',
            '        "personalization":"preferences-desktop-wallpaper-symbolic",\n'
            '        "desktop":        "video-display-symbolic",\n', 1)
        c = c[:icon_start] + icons + c[icon_end:]
    with open(path, "w", encoding="utf-8") as f:
        f.write(c)
    print("[OK] common.py: desktop page registered")
else:
    print("[SKIP] desktop page already registered")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/desktop.py /usr/lib/ngeos/panel/common.py || \
    echo "[ERROR] desktop.py / common.py 構文エラー"

# ----------------------------------------------------------------------------
# 2. ゲーミング: Wine / Winetricks の更新機能
# ----------------------------------------------------------------------------
python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/gaming.py"
with open(path, encoding="utf-8") as f:
    c = f.read()

if "_build_wine_update" not in c:
    # ヘルパー関数を追加
    helper_anchor = "def get_wine_version():\n    return run(\"wine --version 2>/dev/null\", \"not installed\")"
    helpers = helper_anchor + '''


def get_wine_core_version():
    """'wine-10.0 (Staging)' のような文字列からバージョン部分だけ返す"""
    raw = get_wine_version()
    if raw == "not installed":
        return ""
    parts = raw.split()
    version = parts[0] if parts else ""
    return version.replace("wine-", "")


def get_winetricks_version():
    if not is_winetricks_installed():
        return "not installed"
    return run("winetricks --version 2>/dev/null | head -1", "unknown")


def get_latest_wine_version():
    """リポジトリにある最新の Wine バージョン（オフラインなら空文字）"""
    out = run(
        "dnf -q repoquery --latest-limit 1 --qf '%{version}' wine 2>/dev/null | tail -1",
        "", timeout=15)
    if out:
        return out.strip()
    out = run(
        "dnf -q info --available wine 2>/dev/null | awk -F: '/^Version/{gsub(/ /,\\\"\\\"); print $2; exit}'",
        "", timeout=15)
    return out.strip()


def installed_wine_packages():
    pkgs = []
    for name in ("wine", "winetricks", "wine.i686"):
        try:
            r = subprocess.run(["rpm", "-q", name],
                               capture_output=True, text=True, timeout=3)
            if r.returncode == 0:
                pkgs.append(name)
        except Exception:
            pass
    return pkgs'''
    if helper_anchor in c:
        c = c.replace(helper_anchor, helpers, 1)
    else:
        print("[WARN] gaming.py: get_wine_version anchor not found")

    # build() に Wine 更新セクションを追加
    old_build = """    def build(self):
        self._build_overview()
        self._build_prefixes()
        self._build_winetricks()
        self._build_tools()"""
    new_build = """    def build(self):
        self._build_overview()
        self._build_wine_update()
        self._build_prefixes()
        self._build_winetricks()
        self._build_tools()"""
    if old_build in c:
        c = c.replace(old_build, new_build, 1)
    else:
        print("[WARN] gaming.py: build() pattern mismatch")

    # メソッドを追加
    marker = """    # ==================================================================
    # プレフィックス管理
    # ==================================================================
    def _build_prefixes(self):"""
    method = '''    # ==================================================================
    # Wine の更新
    # ==================================================================
    def _build_wine_update(self):
        self.heading("Wine の更新" if IS_JA else "Wine updates")
        grp = self.group()

        installed = get_wine_version()
        self.info_row(grp, "インストール済み" if IS_JA else "Installed", installed)

        latest = get_latest_wine_version()
        if latest:
            self.info_row(grp, "リポジトリの最新" if IS_JA else "Latest in repositories",
                          latest)
            current = get_wine_core_version()
            if current and latest and not current.startswith(latest):
                self.update_available = True
            else:
                self.update_available = False
        else:
            self.info_row(grp, "リポジトリの最新" if IS_JA else "Latest in repositories",
                          "確認できません" if IS_JA else "Unavailable")
            self.update_available = False

        self.info_row(grp, "Winetricks", get_winetricks_version())

        row = Adw.ActionRow()
        if self.update_available:
            row.set_title("Wine を更新できます" if IS_JA
                          else "A Wine update is available")
            row.set_subtitle("最新版へアップグレードします" if IS_JA
                             else "Upgrade to the latest version")
        else:
            row.set_title("Wine と Winetricks を更新" if IS_JA
                          else "Update Wine and Winetricks")
            row.set_subtitle("最新の状態に保つ（管理者パスワードが必要）" if IS_JA
                             else "Keep them up to date (requires admin password)")
        row.add_prefix(Gtk.Image.new_from_icon_name(
            "software-update-available-symbolic"))

        self.wine_update_spinner = Gtk.Spinner()
        self.wine_update_spinner.set_valign(Gtk.Align.CENTER)
        row.add_suffix(self.wine_update_spinner)

        self.wine_update_status = Gtk.Label()
        self.wine_update_status.add_css_class("ngeos-value")
        row.add_suffix(self.wine_update_status)

        self.wine_update_btn = Gtk.Button(
            label="更新" if IS_JA else "Update")
        self.wine_update_btn.set_valign(Gtk.Align.CENTER)
        self.wine_update_btn.add_css_class(
            "suggested-action" if self.update_available else "flat")
        self.wine_update_btn.connect("clicked", lambda b: self._run_wine_update())
        row.add_suffix(self.wine_update_btn)
        grp.add(row)

    def _run_wine_update(self):
        if getattr(self, "_wine_updating", False):
            return
        self._wine_updating = True
        self.wine_update_btn.set_sensitive(False)
        self.wine_update_spinner.start()
        self.wine_update_status.set_text(
            "更新中…" if IS_JA else "Updating…")

        pkgs = installed_wine_packages() or ["wine", "winetricks"]

        def worker():
            try:
                r = subprocess.run(
                    ["pkexec", "/usr/bin/dnf", "upgrade", "-y"] + pkgs,
                    capture_output=True, text=True, timeout=600,
                )
                ok = r.returncode == 0
                msg = "" if ok else ((r.stderr or r.stdout or "").strip()[-200:])
                GLib.idle_add(self._finish_wine_update, ok, msg)
            except Exception as e:
                GLib.idle_add(self._finish_wine_update, False, str(e))

        threading.Thread(target=worker, daemon=True).start()

    def _finish_wine_update(self, ok, msg):
        self._wine_updating = False
        self.wine_update_spinner.stop()
        self.wine_update_btn.set_sensitive(True)
        if ok:
            self.wine_update_status.set_text(
                "更新しました" if IS_JA else "Updated")
            self.toast("Wine を更新しました" if IS_JA else "Wine updated")
            GLib.timeout_add(800, self._reload_after_wine_update)
        else:
            self.wine_update_status.set_text("失敗" if IS_JA else "Failed")
            self.toast(f"Wine の更新に失敗しました: {msg[:80]}" if IS_JA
                       else f"Wine update failed: {msg[:80]}")

    def _reload_after_wine_update(self):
        try:
            self.window.reload_current_page()
        except Exception:
            pass
        return False

''' + marker
    if marker in c:
        c = c.replace(marker, method, 1)
    else:
        print("[WARN] gaming.py: prefixes marker not found")

    with open(path, "w", encoding="utf-8") as f:
        f.write(c)
    print("[OK] gaming.py: Wine update added")
else:
    print("[SKIP] gaming.py already has Wine update")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/gaming.py || \
    echo "[ERROR] gaming.py 構文エラー"

# ----------------------------------------------------------------------------
# 3. システム: ストレージ健康状態（SMART）とエラーログ表示
# ----------------------------------------------------------------------------
python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/system.py"
with open(path, encoding="utf-8") as f:
    c = f.read()

if "_build_maintenance" not in c:
    old_build = """    def build(self):
        self._build_display()
        self._build_battery()
        self._build_storage()
        self._build_multitasking()
        self._build_about()"""
    new_build = """    def build(self):
        self._build_display()
        self._build_battery()
        self._build_storage()
        self._build_multitasking()
        self._build_maintenance()
        self._build_about()"""
    if old_build in c:
        c = c.replace(old_build, new_build, 1)
    else:
        print("[WARN] system.py: build() pattern mismatch")

    marker = "    # ------------------------------------------------------------------\n    def _build_about(self):"
    method = '''    # ------------------------------------------------------------------
    def _smart_summary(self):
        """ディスクの SMART 健康状態を短くまとめる"""
        import shutil
        if not shutil.which("smartctl"):
            return "smartmontools 未インストール" if IS_JA else "smartmontools not installed"
        disks = run(
            "lsblk -dn -o NAME,TYPE 2>/dev/null | awk '$2==\\"disk\\"{print $1}'",
            "")
        if not disks:
            return "未検出" if IS_JA else "Not detected"
        results = []
        for name in disks.splitlines()[:3]:
            out = run(f"smartctl -H /dev/{name.replace('/dev/', '')} 2>/dev/null",
                      "", timeout=4)
            if not out:
                continue
            if "PASSED" in out or "OK" in out:
                state = "正常" if IS_JA else "Healthy"
            elif "FAILED" in out:
                state = "異常" if IS_JA else "Failing"
            else:
                state = "不明" if IS_JA else "Unknown"
            results.append(f"{state} ({name})")
        return ", ".join(results) if results else ("不明" if IS_JA else "Unknown")

    def _show_error_log(self):
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title("最近のエラーログ" if IS_JA else "Recent error log")
        dlg.set_default_size(680, 560)
        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        log_text = run(
            "journalctl -p 3 -b --no-pager -n 120 2>/dev/null | tail -60",
            "", timeout=4)
        if not log_text:
            log_text = ("エラーログはありません" if IS_JA
                        else "No error entries found")

        view = Gtk.TextView()
        view.set_editable(False)
        view.set_monospace(True)
        view.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
        view.get_buffer().set_text(log_text)
        view.set_margin_top(12)
        view.set_margin_bottom(12)
        view.set_margin_start(12)
        view.set_margin_end(12)

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        scrolled.set_child(view)

        frame = Gtk.Frame()
        frame.set_margin_top(8)
        frame.set_margin_bottom(8)
        frame.set_margin_start(12)
        frame.set_margin_end(12)
        frame.set_child(scrolled)

        root.append(frame)

        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        btn_box.set_halign(Gtk.Align.END)
        btn_box.set_margin_top(8)
        btn_box.set_margin_bottom(12)
        btn_box.set_margin_start(12)
        btn_box.set_margin_end(12)

        def copy_log():
            try:
                subprocess.run(["wl-copy"], input=log_text, text=True,
                               timeout=2, check=False)
                self.toast("ログをコピーしました" if IS_JA else "Log copied")
            except Exception:
                self.toast("コピーに失敗しました" if IS_JA else "Copy failed")

        copy_btn = Gtk.Button(label="コピー" if IS_JA else "Copy")
        copy_btn.connect("clicked", lambda b: copy_log())
        btn_box.append(copy_btn)

        close_btn = Gtk.Button(label="閉じる" if IS_JA else "Close")
        close_btn.add_css_class("suggested-action")
        close_btn.add_css_class("pill")
        close_btn.connect("clicked", lambda b: dlg.close())
        btn_box.append(close_btn)
        root.append(btn_box)

        dlg.present()

    def _build_maintenance(self):
        self.heading("メンテナンス" if IS_JA else "Maintenance")
        grp = self.group()

        self.info_row(grp, "ディスクの健康状態" if IS_JA else "Disk health",
                      self._smart_summary())

        self.action_row(
            grp,
            "最近のエラーログを表示" if IS_JA else "Show recent error log",
            "今回の起動で記録された重大なメッセージ" if IS_JA
            else "Important messages from this boot",
            self._show_error_log,
        )

        self.action_row(
            grp,
            "システム診断を開く" if IS_JA else "Open system diagnostics",
            "CPU・メモリ・GPU・ネットワークの詳細" if IS_JA
            else "CPU, memory, GPU and network details",
            self._show_sysinfo,
        )

''' + marker
    if marker in c:
        c = c.replace(marker, method, 1)
    else:
        print("[WARN] system.py: about marker not found")

    with open(path, "w", encoding="utf-8") as f:
        f.write(c)
    print("[OK] system.py: maintenance section added")
else:
    print("[SKIP] system.py already has maintenance")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/system.py || \
    echo "[ERROR] system.py 構文エラー"

echo "=== 54-ngeos-features.sh done ==="
