#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Automation — 自動メンテナンス（掃除・アプリ更新）のページと仕組み
#  * 週 1 回の自動クリーンアップ（サムネイル削除・未使用 Flatpak 整理）
#  * 毎日の Flatpak アプリ自動更新
#  * 設定アプリの「自動化」ページからオン／オフ・今すぐ実行・ログ確認
# 既存ページには手を入れず、新規ページとして追加するだけにしている。
# ============================================================================

# ----------------------------------------------------------------------------
# 1. 自動クリーンアップのスクリプト（一般ユーザー権限で動く）
# ----------------------------------------------------------------------------
cat > /usr/local/bin/ngeos-auto-clean << 'EOF'
#!/bin/bash
# NgeOS 自動クリーンアップ: サムネイルと一時ファイルを消し、未使用の Flatpak を整理する。
set -u

HOME_DIR="${HOME:-/root}"
STATE_DIR="$HOME_DIR/.local/state/ngeos"
LOG="$STATE_DIR/auto-clean.log"
mkdir -p "$STATE_DIR" 2>/dev/null || exit 1

{
    echo "=== NgeOS auto clean $(date '+%Y-%m-%d %H:%M:%S') ==="
    # サムネイルキャッシュ（再生成される）
    rm -rf "$HOME_DIR/.cache/thumbnails"/* 2>/dev/null || true
    # 自分専用キャッシュ内の一時ファイルだけ
    find "$HOME_DIR/.cache" -maxdepth 1 -type f -name '*.tmp' -delete 2>/dev/null || true
    # 未使用の Flatpak ランタイム
    if command -v flatpak >/dev/null 2>&1; then
        flatpak uninstall --unused -y --noninteractive 2>&1 || true
    fi
    echo "done"
} >> "$LOG" 2>&1

# ログは最新 200 行だけ残す
if [ -f "$LOG" ]; then
    tail -n 200 "$LOG" > "$LOG.tmp" 2>/dev/null && mv "$LOG.tmp" "$LOG" 2>/dev/null || true
fi
date +%s > "$STATE_DIR/auto-clean.last" 2>/dev/null || true
exit 0
EOF
chmod +x /usr/local/bin/ngeos-auto-clean
bash -n /usr/local/bin/ngeos-auto-clean && echo "[OK] ngeos-auto-clean"

# ----------------------------------------------------------------------------
# 2. 自動アプリ更新のスクリプト
# ----------------------------------------------------------------------------
cat > /usr/local/bin/ngeos-auto-update << 'EOF'
#!/bin/bash
# NgeOS 自動アプリ更新: Flatpak アプリとランタイムを更新する。
set -u

HOME_DIR="${HOME:-/root}"
STATE_DIR="$HOME_DIR/.local/state/ngeos"
LOG="$STATE_DIR/auto-update.log"
mkdir -p "$STATE_DIR" 2>/dev/null || exit 1

{
    echo "=== NgeOS auto update $(date '+%Y-%m-%d %H:%M:%S') ==="
    if command -v flatpak >/dev/null 2>&1; then
        flatpak update -y --noninteractive 2>&1 || true
    else
        echo "flatpak is not installed"
    fi
    echo "done"
} >> "$LOG" 2>&1

# ログは最新 200 行だけ残す
if [ -f "$LOG" ]; then
    tail -n 200 "$LOG" > "$LOG.tmp" 2>/dev/null && mv "$LOG.tmp" "$LOG" 2>/dev/null || true
fi
date +%s > "$STATE_DIR/auto-update.last" 2>/dev/null || true
exit 0
EOF
chmod +x /usr/local/bin/ngeos-auto-update
bash -n /usr/local/bin/ngeos-auto-update && echo "[OK] ngeos-auto-update"

# ----------------------------------------------------------------------------
# 3. systemd ユーザーユニット（各ユーザーが設定アプリから有効化する）
# ----------------------------------------------------------------------------
mkdir -p /usr/lib/systemd/user

cat > /usr/lib/systemd/user/ngeos-auto-clean.service << 'EOF'
[Unit]
Description=NgeOS automatic cleanup (thumbnails and unused Flatpak runtimes)

[Service]
Type=oneshot
ExecStart=/usr/local/bin/ngeos-auto-clean
EOF

cat > /usr/lib/systemd/user/ngeos-auto-clean.timer << 'EOF'
[Unit]
Description=NgeOS weekly automatic cleanup

[Timer]
OnCalendar=weekly
Persistent=true
RandomizedDelaySec=10min

[Install]
WantedBy=timers.target
EOF

cat > /usr/lib/systemd/user/ngeos-auto-update.service << 'EOF'
[Unit]
Description=NgeOS automatic application update (Flatpak)
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/ngeos-auto-update
EOF

cat > /usr/lib/systemd/user/ngeos-auto-update.timer << 'EOF'
[Unit]
Description=NgeOS daily automatic application update

[Timer]
OnCalendar=daily
Persistent=true
RandomizedDelaySec=15min

[Install]
WantedBy=timers.target
EOF

# systemd のユーザーインスタンスでは /usr/lib/systemd/user が既定の探索先
echo "[OK] systemd user units installed"

# ----------------------------------------------------------------------------
# 4. 設定アプリ: 自動化ページ
# ----------------------------------------------------------------------------
cat << 'PYEOF' > /usr/lib/ngeos/panel/automation.py
"""自動化 — 自動クリーンアップと自動アプリ更新"""
import os
import time
import threading
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, GLib

from panel.common import BasePage, IS_JA, run

STATE_DIR = os.path.expanduser("~/.local/state/ngeos")
CLEAN_SCRIPT = "/usr/local/bin/ngeos-auto-clean"
UPDATE_SCRIPT = "/usr/local/bin/ngeos-auto-update"
CLEAN_UNIT = "ngeos-auto-clean.timer"
UPDATE_UNIT = "ngeos-auto-update.timer"


def _last_run(name):
    try:
        with open(os.path.join(STATE_DIR, f"{name}.last"),
                  encoding="utf-8") as f:
            stamp = int(float(f.read().strip()))
        return time.strftime("%Y-%m-%d %H:%M", time.localtime(stamp))
    except Exception:
        return "—"


def _read_log(name, lines=200):
    try:
        with open(os.path.join(STATE_DIR, f"{name}.log"),
                  encoding="utf-8", errors="replace") as f:
            return "".join(f.readlines()[-lines:])
    except Exception:
        return ""


def _timer_enabled(unit):
    out = run(["systemctl", "--user", "is-enabled", unit], "", timeout=4)
    return out.strip() == "enabled"


def _set_timer(unit, enabled):
    action = "enable" if enabled else "disable"
    try:
        r = subprocess.run(
            ["systemctl", "--user", action, "--now", unit],
            capture_output=True, text=True, timeout=10)
        if r.returncode == 0:
            return True
        # --now が使えない環境では enable/disable だけ試す
        r = subprocess.run(
            ["systemctl", "--user", action, unit],
            capture_output=True, text=True, timeout=10)
        return r.returncode == 0
    except Exception:
        return False


def _run_script_now(script):
    if not os.path.exists(script):
        return False
    try:
        r = subprocess.run([script], capture_output=True, text=True,
                           timeout=900)
        return r.returncode == 0
    except Exception:
        return False


class AutomationPage(BasePage):
    TITLE = "Automation"
    TITLE_JA = "自動化"

    def build(self):
        self._build_timers()
        self._build_manual()
        self._build_logs()

    # ------------------------------------------------------------------
    # 自動実行の設定
    # ------------------------------------------------------------------
    def _build_timers(self):
        self.heading("自動メンテナンス" if IS_JA else "Automatic maintenance")
        grp = self.group(
            description=("決まった時間に自動で実行します（ログイン中のユーザーごとに設定）"
                         if IS_JA else
                         "Runs on a schedule (set per logged-in user)"))

        self.clean_sw = self.switch_row(
            grp,
            "週 1 回のクリーンアップ" if IS_JA else "Weekly cleanup",
            "サムネイルの削除と未使用 Flatpak の整理" if IS_JA
            else "Remove thumbnails and unused Flatpak runtimes",
            _timer_enabled(CLEAN_UNIT),
            lambda sw, ps: self._toggle_timer(CLEAN_UNIT, sw),
        )
        self.info_row(
            grp,
            "クリーンアップの最終実行" if IS_JA else "Last cleanup",
            _last_run("auto-clean"))

        self.update_sw = self.switch_row(
            grp,
            "毎日のアプリ自動更新" if IS_JA else "Daily app updates",
            "Flatpak アプリとランタイムを毎日更新" if IS_JA
            else "Update Flatpak apps and runtimes every day",
            _timer_enabled(UPDATE_UNIT),
            lambda sw, ps: self._toggle_timer(UPDATE_UNIT, sw),
        )
        self.info_row(
            grp,
            "更新の最終実行" if IS_JA else "Last update",
            _last_run("auto-update"))

    def _toggle_timer(self, unit, sw):
        enabled = bool(sw.get_active())
        ok = _set_timer(unit, enabled)
        if ok:
            self.toast(
                ("自動実行を有効にしました" if enabled else "自動実行を無効にしました")
                if IS_JA else
                ("Automatic task enabled" if enabled
                 else "Automatic task disabled"))
        else:
            sw.set_active(not enabled)
            self.toast("設定を変更できませんでした" if IS_JA
                       else "Could not change the setting")

    # ------------------------------------------------------------------
    # 今すぐ実行
    # ------------------------------------------------------------------
    def _build_manual(self):
        self.heading("今すぐ実行" if IS_JA else "Run now")
        grp = self.group()

        self._busy = False
        self.action_row(
            grp,
            "クリーンアップを実行" if IS_JA else "Run cleanup now",
            "サムネイルと一時ファイルを片付ける" if IS_JA
            else "Tidy thumbnails and temporary files",
            lambda: self._run_now(CLEAN_SCRIPT, "auto-clean"),
        )
        self.action_row(
            grp,
            "アプリを更新" if IS_JA else "Update apps now",
            "Flatpak アプリの更新を確認して適用（時間がかかります）" if IS_JA
            else "Check and install Flatpak updates (may take a while)",
            lambda: self._run_now(UPDATE_SCRIPT, "auto-update"),
        )

    def _run_now(self, script, name):
        if self._busy:
            self.toast("実行中です。少しお待ちください" if IS_JA
                       else "A task is already running")
            return
        self._busy = True
        self.toast("実行中…" if IS_JA else "Running…")

        def worker():
            ok = _run_script_now(script)
            GLib.idle_add(self._finish_run, ok, name)

        threading.Thread(target=worker, daemon=True).start()

    def _finish_run(self, ok, name):
        self._busy = False
        try:
            if ok:
                self.toast("完了しました" if IS_JA else "Finished")
                GLib.timeout_add(500, self._reload_self)
            else:
                self.toast("実行できませんでした" if IS_JA
                           else "Could not run the task")
        except Exception:
            pass
        return False

    def _reload_self(self):
        try:
            self.window.reload_current_page()
        except Exception:
            pass
        return False

    # ------------------------------------------------------------------
    # ログ
    # ------------------------------------------------------------------
    def _build_logs(self):
        self.heading("実行ログ" if IS_JA else "Logs")
        grp = self.group()
        self.action_row(
            grp,
            "自動更新のログを表示" if IS_JA else "Show update log",
            "最近の自動アプリ更新の記録" if IS_JA
            else "Recent automatic app update records",
            lambda: self._show_log("auto-update",
                                   "自動更新のログ" if IS_JA else "Update log",
                                   "更新の記録はまだありません" if IS_JA
                                   else "No update records yet"),
        )
        self.action_row(
            grp,
            "クリーンアップのログを表示" if IS_JA else "Show cleanup log",
            "最近の自動クリーンアップの記録" if IS_JA
            else "Recent automatic cleanup records",
            lambda: self._show_log("auto-clean",
                                   "クリーンアップのログ" if IS_JA
                                   else "Cleanup log",
                                   "クリーンアップの記録はまだありません" if IS_JA
                                   else "No cleanup records yet"),
        )

    def _show_log(self, name, title, empty_text):
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title(title)
        dlg.set_default_size(680, 520)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        text = _read_log(name) or empty_text
        view = Gtk.TextView()
        view.set_editable(False)
        view.set_monospace(True)
        view.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
        view.get_buffer().set_text(text)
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
        btn_box.set_margin_bottom(12)
        btn_box.set_margin_end(12)

        close_btn = Gtk.Button(label="閉じる" if IS_JA else "Close")
        close_btn.add_css_class("suggested-action")
        close_btn.add_css_class("pill")
        close_btn.connect("clicked", lambda b: dlg.close())
        btn_box.append(close_btn)
        root.append(btn_box)

        dlg.present()
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/automation.py || \
    echo "[ERROR] automation.py syntax error"

# ----------------------------------------------------------------------------
# 5. common.py に登録（既存の内容は変更しない）
# ----------------------------------------------------------------------------
python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/common.py"
with open(path, encoding="utf-8") as f:
    c = f.read()

if '("automation"' not in c.split("PAGES = [")[1].split("]")[0]:
    start = c.index("PAGES = [")
    end = c.index("]", start)
    block = c[start:end].rstrip()
    if not block.endswith(","):
        block += ","
    block += '\n        ("automation",     "automation"),\n    '
    c = c[:start] + block + c[end:]
    print("[OK] common.py: automation added to PAGES")

    start = c.index("GROUPS = [")
    end = c.index("]", start)
    block = c[start:end].rstrip()
    if not block.endswith(","):
        block += ","
    block += ('\n        ("automation",     "自動化",            "Automation"),\n    ')
    c = c[:start] + block + c[end:]
    print("[OK] common.py: automation added to GROUPS")

    start = c.index("ICONS = {")
    end = c.index("}", start)
    icons = c[start:end].rstrip()
    if '"automation":' not in icons:
        if not icons.endswith(","):
            icons += ","
        icons += ('\n        "automation":     "emblem-documents-symbolic",\n    ')
        c = c[:start] + icons + c[end:]
    print("[OK] common.py: automation icon added")

    with open(path, "w", encoding="utf-8") as f:
        f.write(c)
else:
    print("[SKIP] automation page already registered")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/common.py || \
    echo "[ERROR] common.py syntax error"

echo "=== 61-ngeos-automation.sh done ==="
