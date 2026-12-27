#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Power Timer — 「便利ツール」ページにシャットダウン予約を追加
#  * 15 分 / 30 分 / 1 時間後に電源を切る予約と、予約のキャンセル
#  * systemd の shutdown を使う（管理者パスワードが必要）
# ============================================================================

python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/extras.py"
with open(path, encoding="utf-8") as f:
    c = f.read()

if "_build_power_timer" not in c:
    old_build = """        self._build_restore()
        self._build_quick_actions()"""

    new_build = """        self._build_restore()
        self._build_quick_actions()
        self._build_power_timer()"""

    if old_build in c:
        c = c.replace(old_build, new_build, 1)
    else:
        print("[WARN] extras.py: build() pattern mismatch (power timer)")

    methods = '''
    # ------------------------------------------------------------------
    # シャットダウンの予約
    # ------------------------------------------------------------------
    def _build_power_timer(self):
        self.heading("シャットダウンの予約" if IS_JA
                     else "Scheduled shutdown")
        grp = self.group()
        state = _scheduled_shutdown()
        self.info_row(
            grp,
            "予約の状態" if IS_JA else "Schedule",
            state if state else ("予約なし" if IS_JA else "Not scheduled"))
        self.action_row(
            grp,
            "シャットダウンを予約" if IS_JA else "Schedule a shutdown",
            "15 分後・30 分後・1 時間後から選ぶ" if IS_JA
            else "Choose 15 minutes, 30 minutes or 1 hour",
            self._show_power_timer_dialog,
        )
        if state:
            self.action_row(
                grp,
                "予約をキャンセル" if IS_JA else "Cancel the schedule",
                "予約したシャットダウンを取り消す" if IS_JA
                else "Cancel the scheduled shutdown",
                self._cancel_power_timer,
            )

    def _show_power_timer_dialog(self):
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title("シャットダウンを予約" if IS_JA
                      else "Schedule a shutdown")
        dlg.set_default_size(420, 260)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        root.append(Adw.HeaderBar())
        dlg.set_content(root)

        grp = Adw.PreferencesGroup()
        grp.set_margin_top(12)
        grp.set_margin_bottom(12)
        grp.set_margin_start(12)
        grp.set_margin_end(12)
        root.append(grp)

        def schedule(minutes):
            dlg.close()
            try:
                subprocess.Popen(["pkexec", "shutdown", f"+{int(minutes)}"])
                self.toast(
                    (f"{minutes} 分後にシャットダウンします" if IS_JA
                     else f"Shutting down in {minutes} minutes"))
                GLib.timeout_add(1500, self._reload_self)
            except Exception:
                self.toast("予約できませんでした" if IS_JA
                           else "Could not schedule")

        for minutes, label_ja, label_en in (
            (15, "15 分後", "In 15 minutes"),
            (30, "30 分後", "In 30 minutes"),
            (60, "1 時間後", "In 1 hour"),
        ):
            row = Adw.ActionRow()
            row.set_title(label_ja if IS_JA else label_en)
            row.set_activatable(True)
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, m=minutes: schedule(m))
            grp.add(row)

        dlg.present()

    def _cancel_power_timer(self):
        try:
            proc = subprocess.Popen(
                ["pkexec", "shutdown", "-c"],
                stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
            proc.wait(timeout=60)
            ok = proc.returncode == 0
        except Exception:
            ok = False
        if ok:
            self.toast("予約をキャンセルしました" if IS_JA
                       else "Schedule cancelled")
            GLib.timeout_add(500, self._reload_self)
        else:
            self.toast("キャンセルできませんでした" if IS_JA
                       else "Could not cancel")
'''

    c = c.rstrip() + "\n" + methods
    print("[OK] extras.py: power timer added")

    helper = '''

def _scheduled_shutdown():
    """systemd の予約ファイルを読み、予約があれば時刻の文字列を返す"""
    path = "/run/systemd/shutdown/scheduled"
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            for line in f:
                if line.startswith("USEC="):
                    usec = int(line.strip().split("=", 1)[1])
                    stamp = usec / 1000000.0
                    return time.strftime("%Y-%m-%d %H:%M",
                                         time.localtime(stamp))
    except Exception:
        pass
    return ""
'''

    anchor = "# ============================================================================\n# ページ\n# ============================================================================\nclass ExtrasPage(BasePage):"
    if anchor in c and "_scheduled_shutdown" not in c.split("class ExtrasPage")[0]:
        c = c.replace(anchor, helper.strip("\n") + "\n\n\n" + anchor, 1)
        print("[OK] extras.py: shutdown helper added")

    with open(path, "w", encoding="utf-8") as f:
        f.write(c)
else:
    print("[SKIP] extras.py power timer already present")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/extras.py || \
    echo "[ERROR] extras.py syntax error"

echo "=== 64-ngeos-shutdown-timer.sh done ==="
