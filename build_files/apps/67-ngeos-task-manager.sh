#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Task Manager — 独自のタスクマネージャー
#  * プロセス: 検索・並び替え・終了／強制終了（root 所有は pkexec）
#  * パフォーマンス: CPU／メモリ使用率のライブグラフ、コア別使用率、スワップ、ロードアベレージ
#  * サービス: systemd サービスの一覧と開始／停止／再起動
# /proc を直接読み取るので追加パッケージは不要です。
# ============================================================================

cat << 'PYEOF' > /usr/local/bin/ngeos-task-manager
#!/usr/bin/env python3
"""NgeOS Task Manager — プロセス・パフォーマンス・サービス管理"""
import os
import pwd
import signal
import subprocess
import sys
import threading
import time

import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
gi.require_version('Pango', '1.0')
from gi.repository import Gtk, Adw, Gio, GObject, GLib, Pango

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA

GRAPH_SAMPLES = 120
REFRESH_MS = 1500
USER_CACHE = {}


# ============================================================================
# データ収集（/proc を直接読む）
# ============================================================================
def user_name(uid):
    if uid not in USER_CACHE:
        try:
            USER_CACHE[uid] = pwd.getpwuid(uid).pw_name
        except Exception:
            USER_CACHE[uid] = str(uid)
    return USER_CACHE[uid]


def fmt_bytes(value):
    value = float(value or 0)
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if value < 1024 or unit == "TB":
            if unit == "B":
                return f"{int(value)} B"
            return f"{value:.1f} {unit}"
        value /= 1024.0
    return f"{value:.1f} TB"


def fmt_uptime(secs):
    try:
        secs = int(secs)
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


def read_cpu_total():
    with open("/proc/stat", "r", encoding="utf-8") as f:
        parts = f.readline().split()
    vals = [int(x) for x in parts[1:]]
    idle = vals[3] + (vals[4] if len(vals) > 4 else 0)
    return sum(vals), idle


def read_cpu_cores():
    cores = []
    try:
        with open("/proc/stat", "r", encoding="utf-8") as f:
            for line in f:
                if not line.startswith("cpu") or not line[3:4].isdigit():
                    continue
                parts = line.split()
                vals = [int(x) for x in parts[1:]]
                idle = vals[3] + (vals[4] if len(vals) > 4 else 0)
                cores.append((sum(vals), idle))
    except Exception:
        pass
    return cores


def read_meminfo():
    values = {}
    try:
        with open("/proc/meminfo", "r", encoding="utf-8") as f:
            for line in f:
                parts = line.split()
                if len(parts) >= 2:
                    values[parts[0].rstrip(":")] = int(parts[1]) * 1024
    except Exception:
        pass
    return values


def read_uptime():
    try:
        with open("/proc/uptime", "r", encoding="utf-8") as f:
            return float(f.read().split()[0])
    except Exception:
        return 0.0


def _cpu_percent(prev, cur):
    if not prev:
        return 0.0
    dt = cur[0] - prev[0]
    di = cur[1] - prev[1]
    if dt <= 0:
        return 0.0
    return max(0.0, min(100.0, (1.0 - di / dt) * 100.0))


def collect_snapshot(state):
    """1 回ぶんのスナップショットを作る。state に前回値を保持する。"""
    total = read_cpu_total()
    cores = read_cpu_cores()
    ncpu = len(cores) if cores else (os.cpu_count() or 1)

    cpu_pct = _cpu_percent(state.get("prev_total"), total)
    prev_cores = state.get("prev_cores") or []
    core_pcts = [
        _cpu_percent(prev_cores[i] if i < len(prev_cores) else None, cur)
        for i, cur in enumerate(cores)
    ]

    dt = 0
    if state.get("prev_total"):
        dt = total[0] - state["prev_total"][0]
    state["prev_total"] = total
    state["prev_cores"] = cores

    page_size = os.sysconf("SC_PAGE_SIZE")
    prev_proc = state.get("prev_proc") or {}
    new_prev = {}
    procs = []

    try:
        entries = os.listdir("/proc")
    except Exception:
        entries = []

    for entry in entries:
        if not entry.isdigit():
            continue
        pid = int(entry)
        try:
            with open(f"/proc/{pid}/stat", "r", encoding="utf-8",
                      errors="replace") as f:
                raw = f.read()
            lp = raw.rfind(")")
            name = raw[raw.find("(") + 1:lp]
            rest = raw[lp + 2:].split()
            ticks = int(rest[11]) + int(rest[12])
            threads = int(rest[17])
            rss = int(rest[21]) * page_size
            try:
                uid = os.stat(f"/proc/{pid}").st_uid
            except Exception:
                uid = -1
            try:
                with open(f"/proc/{pid}/cmdline", "rb") as f:
                    cmd = f.read().replace(b"\0", b" ").decode(
                        "utf-8", "replace").strip()
            except Exception:
                cmd = ""
            if not cmd:
                cmd = f"[{name}]"
            try:
                exe = os.readlink(f"/proc/{pid}/exe")
            except Exception:
                exe = ""
        except Exception:
            continue

        prev_ticks = prev_proc.get(pid)
        if prev_ticks is not None and dt > 0:
            dp = max(0, ticks - prev_ticks)
            cpu = dp / dt * ncpu * 100.0
        else:
            cpu = 0.0
        new_prev[pid] = ticks

        procs.append({
            "pid": pid,
            "name": name,
            "user": user_name(uid),
            "cpu": cpu,
            "rss": rss,
            "mem": (rss / 1048576.0),
            "threads": threads,
            "exe": exe,
            "cmd": cmd,
        })

    state["prev_proc"] = new_prev

    try:
        load = os.getloadavg()
    except Exception:
        load = (0.0, 0.0, 0.0)

    return {
        "procs": procs,
        "cpu": cpu_pct,
        "cores": core_pcts,
        "mem": read_meminfo(),
        "load": load,
        "uptime": read_uptime(),
        "count": len(procs),
        "ts": time.time(),
    }


def list_services():
    services = []
    try:
        result = subprocess.run(
            ["systemctl", "list-units", "--type=service", "--all",
             "--no-legend", "--no-pager"],
            capture_output=True, text=True, timeout=8)
        for raw in result.stdout.splitlines():
            line = raw.replace("●", " ").strip()
            if not line:
                continue
            parts = line.split(None, 4)
            if len(parts) < 4 or not parts[0].endswith(".service"):
                continue
            unit, _load, active, sub = parts[0], parts[1], parts[2], parts[3]
            desc = parts[4] if len(parts) > 4 else ""
            services.append((unit, active, sub, desc))
    except Exception:
        pass
    return services


# ============================================================================
# UI
# ============================================================================
class ProcItem(GObject.Object):
    __gtype_name__ = "NgeOSProcItem"

    def __init__(self, data):
        super().__init__()
        self.pid = data["pid"]
        self.name = data["name"]
        self.user = data["user"]
        self.cpu = data["cpu"]
        self.rss = data["rss"]
        self.mem = data["mem"]
        self.threads = data["threads"]
        self.exe = data["exe"]
        self.cmd = data["cmd"]


def _accent_rgb():
    hex_value = "#2563EB"
    try:
        with open(os.path.expanduser("~/.config/ngeos/theme.conf"),
                  "r", encoding="utf-8") as f:
            for line in f:
                if line.startswith("ACCENT="):
                    h = line.strip().split("=", 1)[1].strip().lstrip("#")
                    if len(h) == 6:
                        int(h, 16)
                        hex_value = "#" + h
    except Exception:
        pass
    try:
        h = hex_value.lstrip("#")
        if len(h) == 3:
            h = "".join(c * 2 for c in h)
        return tuple(int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    except Exception:
        return (0.145, 0.388, 0.922)


class TaskManagerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS タスクマネージャー" if IS_JA
                       else "NgeOS Task Manager")
        self.set_default_size(1060, 720)

        self._alive = True
        self._state = {"prev_proc": {}, "prev_total": None, "prev_cores": None}
        self._snapshot = None
        self._busy = False
        self._paused = False
        self._sort_key = "cpu"
        self._search_text = ""
        self._cpu_hist = []
        self._mem_hist = []
        self._core_bars = []
        self._core_bars_built = 0
        self._services_loading = False
        self._syncing = False

        self._toast_overlay = Adw.ToastOverlay()
        self.set_content(self._toast_overlay)
        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self._toast_overlay.set_child(root)

        self._stack = Adw.ViewStack()
        header = Adw.HeaderBar()
        switcher = Adw.ViewSwitcher(stack=self._stack,
                                    policy=Adw.ViewSwitcherPolicy.WIDE)
        header.set_title_widget(switcher)

        self._pause_btn = Gtk.ToggleButton(
            icon_name="media-playback-pause-symbolic")
        self._pause_btn.set_tooltip_text(
            "更新を一時停止" if IS_JA else "Pause updates")
        self._pause_btn.connect("toggled", self._on_pause_toggled)
        header.pack_end(self._pause_btn)

        self._refresh_btn = Gtk.Button(icon_name="view-refresh-symbolic")
        self._refresh_btn.set_tooltip_text(
            "今すぐ更新" if IS_JA else "Refresh now")
        self._refresh_btn.connect("clicked", self._on_refresh_clicked)
        header.pack_end(self._refresh_btn)
        root.append(header)

        self._stack.set_vexpand(True)
        root.append(self._stack)

        page_proc = self._stack.add_titled(
            self._build_processes_page(), "processes",
            "プロセス" if IS_JA else "Processes")
        page_proc.set_icon_name("utilities-system-monitor-symbolic")
        page_perf = self._stack.add_titled(
            self._build_performance_page(), "performance",
            "パフォーマンス" if IS_JA else "Performance")
        page_perf.set_icon_name("utilities-system-monitor-symbolic")
        page_svc = self._stack.add_titled(
            self._build_services_page(), "services",
            "サービス" if IS_JA else "Services")
        page_svc.set_icon_name("emblem-system-symbolic")

        self._stack.connect("notify::visible-child", self._on_page_changed)

        self.connect("close-request", self._on_close)
        self._tick()
        GLib.timeout_add(REFRESH_MS, self._tick)

    # ------------------------------------------------------------------
    # 小さなヘルパー
    # ------------------------------------------------------------------
    def _toast(self, message):
        try:
            self._toast_overlay.add_toast(Adw.Toast(title=message, timeout=2))
        except Exception:
            pass

    def _on_close(self, *_args):
        self._alive = False
        return False

    # ------------------------------------------------------------------
    # プロセスページ
    # ------------------------------------------------------------------
    def _build_processes_page(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)

        top = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        top.set_margin_top(8)
        top.set_margin_bottom(6)
        top.set_margin_start(12)
        top.set_margin_end(12)

        self._search = Gtk.SearchEntry()
        self._search.set_placeholder_text(
            "プロセスを検索（名前・PID・ユーザー・コマンド）" if IS_JA
            else "Search processes (name, PID, user, command)")
        self._search.set_hexpand(True)
        self._search.connect("search-changed", self._on_search_changed)
        top.append(self._search)

        sort_lbl = Gtk.Label(label="並び替え:" if IS_JA else "Sort:")
        sort_lbl.add_css_class("dim-label")
        top.append(sort_lbl)
        self._sort_dd = Gtk.DropDown.new_from_strings([
            "CPU",
            "メモリ" if IS_JA else "Memory",
            "PID",
            "名前" if IS_JA else "Name",
        ])
        self._sort_dd.connect("notify::selected", self._on_sort_changed)
        top.append(self._sort_dd)
        box.append(top)

        self._store = Gio.ListStore.new(ProcItem)
        self._selection = Gtk.SingleSelection(
            model=self._store, autoselect=False)
        self._selection.connect("notify::selected",
                                self._on_selection_changed)

        self._column_view = Gtk.ColumnView(model=self._selection)
        self._column_view.set_vexpand(True)
        self._column_view.set_hexpand(True)
        self._column_view.set_show_column_separators(True)
        self._column_view.set_show_row_separators(True)
        self._add_column("名前" if IS_JA else "Name",
                         lambda p: p.name, expand=True, xalign=0.0)
        self._add_column("PID", lambda p: str(p.pid), width=80, xalign=1.0)
        self._add_column("ユーザー" if IS_JA else "User",
                         lambda p: p.user, width=120, xalign=0.0)
        self._add_column("CPU %", lambda p: f"{p.cpu:.1f}%",
                         width=90, xalign=1.0)
        self._add_column("メモリ" if IS_JA else "Memory",
                         lambda p: fmt_bytes(p.rss), width=110, xalign=1.0)

        scroll = Gtk.ScrolledWindow()
        scroll.set_vexpand(True)
        scroll.set_child(self._column_view)
        box.append(scroll)

        footer = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        footer.set_margin_top(8)
        footer.set_margin_bottom(10)
        footer.set_margin_start(12)
        footer.set_margin_end(12)

        self._detail_lbl = Gtk.Label(
            label="プロセスを選ぶとここに詳細を表示します" if IS_JA
            else "Select a process to see details")
        self._detail_lbl.add_css_class("dim-label")
        self._detail_lbl.set_hexpand(True)
        self._detail_lbl.set_xalign(0.0)
        self._detail_lbl.set_ellipsize(Pango.EllipsizeMode.END)
        footer.append(self._detail_lbl)

        self._end_btn = Gtk.Button(
            label="終了" if IS_JA else "End task")
        self._end_btn.add_css_class("destructive-action")
        self._end_btn.set_sensitive(False)
        self._end_btn.connect(
            "clicked", lambda b: self._end_selected(signal.SIGTERM))
        footer.append(self._end_btn)

        self._kill_btn = Gtk.Button(
            label="強制終了" if IS_JA else "Force end")
        self._kill_btn.add_css_class("destructive-action")
        self._kill_btn.set_sensitive(False)
        self._kill_btn.connect(
            "clicked", lambda b: self._end_selected(signal.SIGKILL))
        footer.append(self._kill_btn)
        box.append(footer)

        return box

    def _add_column(self, title, text_func, expand=False, width=-1,
                    xalign=0.0):
        factory = Gtk.SignalListItemFactory()

        def setup(_factory, list_item):
            lbl = Gtk.Label(xalign=xalign)
            lbl.set_ellipsize(Pango.EllipsizeMode.END)
            if width > 0:
                lbl.set_size_request(width, -1)
            if expand:
                lbl.set_hexpand(True)
            list_item.set_child(lbl)

        def bind(_factory, list_item):
            item = list_item.get_item()
            lbl = list_item.get_child()
            try:
                lbl.set_text(text_func(item))
            except Exception:
                lbl.set_text("")

        factory.connect("setup", setup)
        factory.connect("bind", bind)
        column = Gtk.ColumnViewColumn(title=title, factory=factory)
        column.set_expand(expand)
        column.set_resizable(True)
        self._column_view.append_column(column)

    def _on_search_changed(self, entry):
        self._search_text = entry.get_text() or ""
        self._apply_processes()

    def _on_sort_changed(self, dropdown, _pspec):
        keys = ("cpu", "mem", "pid", "name")
        idx = dropdown.get_selected()
        if 0 <= idx < len(keys):
            self._sort_key = keys[idx]
            self._apply_processes()

    def _on_selection_changed(self, _selection, _pspec):
        if not self._syncing:
            self._update_detail()

    def _selected_item(self):
        idx = self._selection.get_selected()
        if idx is None or idx < 0 or idx >= self._store.get_n_items():
            return None
        return self._store.get_item(idx)

    def _update_detail(self):
        item = self._selected_item()
        has_sel = item is not None
        self._end_btn.set_sensitive(has_sel)
        self._kill_btn.set_sensitive(has_sel)
        if not item:
            self._detail_lbl.set_text(
                "プロセスを選ぶとここに詳細を表示します" if IS_JA
                else "Select a process to see details")
            self._detail_lbl.set_tooltip_text(None)
            return
        text = (f"{item.name} (PID {item.pid}, {item.user}) — "
                f"スレッド {item.threads} · {item.cmd}")
        if not IS_JA:
            text = (f"{item.name} (PID {item.pid}, {item.user}) — "
                    f"{item.threads} threads · {item.cmd}")
        self._detail_lbl.set_text(text)
        self._detail_lbl.set_tooltip_text(
            f"{item.exe}\n{item.cmd}" if item.exe else item.cmd)

    def _apply_processes(self):
        snap = self._snapshot
        if not snap:
            return
        procs = list(snap["procs"])
        query = self._search_text.strip().lower()
        if query:
            procs = [
                p for p in procs
                if (query in p["name"].lower()
                    or query in p["cmd"].lower()
                    or query in p["user"].lower()
                    or query == str(p["pid"])
                    or query in str(p["pid"]))
            ]
        key = self._sort_key
        if key == "cpu":
            procs.sort(key=lambda p: p["cpu"], reverse=True)
        elif key == "mem":
            procs.sort(key=lambda p: p["rss"], reverse=True)
        elif key == "pid":
            procs.sort(key=lambda p: p["pid"])
        else:
            procs.sort(key=lambda p: p["name"].lower())

        old = self._selected_item()
        old_pid = old.pid if old else None

        self._syncing = True
        self._store.remove_all()
        for proc in procs:
            self._store.append(ProcItem(proc))
        if old_pid is not None:
            for i in range(self._store.get_n_items()):
                if self._store.get_item(i).pid == old_pid:
                    self._selection.set_selected(i)
                    break
        self._syncing = False
        self._update_detail()

    def _end_selected(self, sig):
        item = self._selected_item()
        if not item:
            return
        pid = item.pid
        name = item.name
        if pid <= 1 or pid == os.getpid():
            self._toast("このプロセスは終了できません" if IS_JA
                        else "This process cannot be ended")
            return
        try:
            os.kill(pid, sig)
            self._toast(
                f"{name} (PID {pid}) に終了を送信しました" if IS_JA
                else f"Sent end signal to {name} (PID {pid})")
        except PermissionError:
            try:
                subprocess.Popen(["pkexec", "kill", f"-{int(sig)}", str(pid)])
                self._toast(
                    f"{name} (PID {pid}) の終了には管理者の確認が必要です" if IS_JA
                    else f"Ending {name} (PID {pid}) needs admin approval")
            except Exception:
                self._toast("終了できませんでした" if IS_JA
                            else "Could not end the process")
        except ProcessLookupError:
            self._toast("プロセスは既に終了しています" if IS_JA
                        else "The process has already exited")
        except Exception:
            self._toast("終了できませんでした" if IS_JA
                        else "Could not end the process")

    # ------------------------------------------------------------------
    # パフォーマンスページ
    # ------------------------------------------------------------------
    def _build_performance_page(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        box.append(page)

        # 概要
        grp = Adw.PreferencesGroup()
        grp.set_title("システム概要" if IS_JA else "System Overview")
        page.add(grp)
        self._cpu_val = self._overview_row(grp, "CPU 使用率" if IS_JA else "CPU Usage")
        self._mem_val = self._overview_row(grp, "メモリ" if IS_JA else "Memory")
        self._swap_val = self._overview_row(grp, "スワップ" if IS_JA else "Swap")
        self._load_val = self._overview_row(grp, "ロードアベレージ" if IS_JA else "Load Average")
        self._uptime_val = self._overview_row(grp, "稼働時間" if IS_JA else "Uptime")
        self._count_val = self._overview_row(grp, "プロセス数" if IS_JA else "Processes")

        # グラフ
        grp_graph = Adw.PreferencesGroup()
        grp_graph.set_title("使用率の推移（約 3 分）" if IS_JA
                            else "Usage History (about 3 minutes)")
        page.add(grp_graph)
        grp_graph.add(self._make_graph(
            "CPU 使用率" if IS_JA else "CPU Usage", "cpu"))
        grp_graph.add(self._make_graph(
            "メモリ使用率" if IS_JA else "Memory Usage", "mem"))

        # コア別
        self._cores_group = Adw.PreferencesGroup()
        self._cores_group.set_title("コア別 CPU 使用率" if IS_JA
                                    else "CPU Usage by Core")
        page.add(self._cores_group)

        return box

    def _overview_row(self, group, title):
        row = Adw.ActionRow()
        row.set_title(title)
        value = Gtk.Label(label="—")
        value.add_css_class("dim-label")
        value.set_xalign(1.0)
        row.add_suffix(value)
        group.add(row)
        return value

    def _make_graph(self, title, which):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        box.add_css_class("card")
        box.set_margin_bottom(10)

        label = Gtk.Label()
        label.set_markup(f"<b>{GLib.markup_escape_text(title)}</b>")
        label.set_halign(Gtk.Align.START)
        label.set_margin_top(10)
        label.set_margin_start(12)
        box.append(label)

        area = Gtk.DrawingArea()
        area.set_content_height(120)
        area.set_hexpand(True)
        area.set_margin_bottom(8)
        area.set_margin_start(6)
        area.set_margin_end(6)
        area.set_draw_func(self._draw_graph, which)
        if which == "cpu":
            self._cpu_graph = area
        else:
            self._mem_graph = area
        box.append(area)
        return box

    def _draw_graph(self, _area, cr, width, height, which):
        values = self._cpu_hist if which == "cpu" else self._mem_hist
        if width <= 0 or height <= 0:
            return

        # 背景の目盛り
        cr.set_source_rgba(0.5, 0.5, 0.5, 0.25)
        cr.set_line_width(1.0)
        for frac in (0.25, 0.5, 0.75):
            y = height * (1.0 - frac)
            cr.move_to(0, y)
            cr.line_to(width, y)
            cr.stroke()
        cr.move_to(0, height - 1)
        cr.line_to(width, height - 1)
        cr.stroke()

        if not values:
            return

        n = GRAPH_SAMPLES
        r, g, b = _accent_rgb()
        count = len(values)
        offset = n - count

        def x_at(i):
            return width * (offset + i) / float(n - 1)

        def y_at(v):
            return height * (1.0 - max(0.0, min(100.0, v)) / 100.0)

        # 塗りつぶし
        cr.set_source_rgba(r, g, b, 0.18)
        cr.move_to(x_at(0), height)
        for i, v in enumerate(values):
            cr.line_to(x_at(i), y_at(v))
        cr.line_to(x_at(count - 1), height)
        cr.close_path()
        cr.fill()

        # 折れ線
        cr.set_source_rgb(r, g, b)
        cr.set_line_width(2.0)
        cr.move_to(x_at(0), y_at(values[0]))
        for i in range(1, count):
            cr.line_to(x_at(i), y_at(values[i]))
        cr.stroke()

    def _update_cores(self, core_pcts):
        count = len(core_pcts)
        while self._core_bars_built < count:
            idx = self._core_bars_built
            row = Adw.ActionRow()
            row.set_title(f"CPU {idx}")
            bar = Gtk.ProgressBar()
            bar.set_valign(Gtk.Align.CENTER)
            bar.set_size_request(200, -1)
            row.add_suffix(bar)
            lbl = Gtk.Label(label="0%")
            lbl.add_css_class("dim-label")
            lbl.set_xalign(1.0)
            lbl.set_size_request(56, -1)
            row.add_suffix(lbl)
            self._cores_group.add(row)
            self._core_bars.append((bar, lbl))
            self._core_bars_built += 1
        for i, (bar, lbl) in enumerate(self._core_bars):
            if i < count:
                pct = core_pcts[i]
                bar.set_fraction(max(0.0, min(1.0, pct / 100.0)))
                lbl.set_text(f"{pct:.0f}%")

    def _update_performance(self, snap):
        cores = snap.get("cores") or []
        if cores:
            self._update_cores(cores)

        mem = snap.get("mem") or {}
        total = mem.get("MemTotal", 0)
        avail = mem.get("MemAvailable")
        if avail is None:
            avail = (mem.get("MemFree", 0) + mem.get("Buffers", 0)
                     + mem.get("Cached", 0))
        used = max(0, total - avail)
        mem_pct = (used / total * 100.0) if total else 0.0

        swap_total = mem.get("SwapTotal", 0)
        if swap_total > 0:
            swap_used = max(0, swap_total - mem.get("SwapFree", 0))
            swap_pct = swap_used / swap_total * 100.0
            self._swap_val.set_text(
                f"{fmt_bytes(swap_used)} / {fmt_bytes(swap_total)} ({swap_pct:.0f}%)")
        else:
            self._swap_val.set_text(
                "なし" if IS_JA else "None")

        self._cpu_val.set_text(f"{snap['cpu']:.1f}%")
        self._mem_val.set_text(
            f"{fmt_bytes(used)} / {fmt_bytes(total)} ({mem_pct:.0f}%)")
        self._load_val.set_text(" ".join(f"{x:.2f}" for x in snap["load"]))
        self._uptime_val.set_text(fmt_uptime(snap["uptime"]))
        self._count_val.set_text(str(snap["count"]))

        self._cpu_hist.append(snap["cpu"])
        self._mem_hist.append(mem_pct)
        if len(self._cpu_hist) > GRAPH_SAMPLES:
            self._cpu_hist = self._cpu_hist[-GRAPH_SAMPLES:]
        if len(self._mem_hist) > GRAPH_SAMPLES:
            self._mem_hist = self._mem_hist[-GRAPH_SAMPLES:]
        try:
            self._cpu_graph.queue_draw()
            self._mem_graph.queue_draw()
        except Exception:
            pass

    # ------------------------------------------------------------------
    # サービスページ
    # ------------------------------------------------------------------
    def _build_services_page(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)

        top = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        top.set_margin_top(8)
        top.set_margin_bottom(6)
        top.set_margin_start(12)
        top.set_margin_end(12)
        info = Gtk.Label(
            label="systemd サービスを選んで開始・停止・再起動できます" if IS_JA
            else "Select a systemd service to start, stop or restart it")
        info.add_css_class("dim-label")
        info.set_hexpand(True)
        info.set_xalign(0.0)
        top.append(info)
        btn_reload = Gtk.Button(
            label="再読み込み" if IS_JA else "Reload")
        btn_reload.connect("clicked", self._refresh_services)
        top.append(btn_reload)
        box.append(top)

        self._svc_list = Gtk.ListBox()
        self._svc_list.set_selection_mode(Gtk.SelectionMode.SINGLE)
        self._svc_list.connect("row-selected", self._on_service_selected)
        scroll = Gtk.ScrolledWindow()
        scroll.set_vexpand(True)
        scroll.set_child(self._svc_list)
        box.append(scroll)

        footer = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        footer.set_margin_top(8)
        footer.set_margin_bottom(10)
        footer.set_margin_start(12)
        footer.set_margin_end(12)
        spacer = Gtk.Box()
        spacer.set_hexpand(True)
        footer.append(spacer)

        self._svc_buttons = []
        for action, ja_lbl, en_lbl in (
            ("start", "開始", "Start"),
            ("stop", "停止", "Stop"),
            ("restart", "再起動", "Restart"),
        ):
            btn = Gtk.Button(label=ja_lbl if IS_JA else en_lbl)
            btn.set_sensitive(False)
            btn.connect(
                "clicked", lambda b, a=action: self._service_action(a))
            footer.append(btn)
            self._svc_buttons.append(btn)
        box.append(footer)
        return box

    def _on_page_changed(self, *_args):
        try:
            child = self._stack.get_visible_child()
            page = self._stack.get_page(child)
            if page and page.get_name() == "services":
                self._refresh_services()
        except Exception:
            pass

    def _refresh_services(self, *_args):
        if self._services_loading:
            return
        self._services_loading = True
        threading.Thread(target=self._services_worker, daemon=True).start()

    def _services_worker(self):
        services = list_services()
        GLib.idle_add(self._apply_services, services)

    def _apply_services(self, services):
        self._services_loading = False
        if not self._alive:
            return False
        child = self._svc_list.get_first_child()
        while child is not None:
            nxt = child.get_next_sibling()
            self._svc_list.remove(child)
            child = nxt
        for unit, active, sub, desc in services:
            row = Adw.ActionRow()
            row.set_title(unit)
            row.set_subtitle(desc)
            row._unit = unit
            status = Gtk.Label(label=f"{active} ({sub})" if sub else active)
            status.add_css_class("dim-label")
            row.add_suffix(status)
            self._svc_list.append(row)
        for btn in self._svc_buttons:
            btn.set_sensitive(False)
        return False

    def _on_service_selected(self, _listbox, row):
        has_sel = row is not None
        for btn in self._svc_buttons:
            btn.set_sensitive(has_sel)

    def _service_action(self, action):
        row = self._svc_list.get_selected_row()
        if row is None:
            return
        unit = getattr(row, "_unit", None)
        if not unit:
            return
        labels_ja = {"start": "開始", "stop": "停止", "restart": "再起動"}
        labels_en = {"start": "Starting", "stop": "Stopping",
                     "restart": "Restarting"}
        try:
            subprocess.Popen(["pkexec", "systemctl", action, unit])
            if IS_JA:
                self._toast(f"{unit} を{labels_ja.get(action, action)}しています")
            else:
                self._toast(f"{labels_en.get(action, action)} {unit}")
            GLib.timeout_add(1800, self._refresh_services)
        except Exception:
            self._toast("操作できませんでした" if IS_JA
                        else "Could not run the action")

    # ------------------------------------------------------------------
    # 定期更新
    # ------------------------------------------------------------------
    def _on_pause_toggled(self, button):
        self._paused = button.get_active()
        if self._paused:
            button.set_icon_name("media-playback-start-symbolic")
            button.set_tooltip_text(
                "更新を再開" if IS_JA else "Resume updates")
        else:
            button.set_icon_name("media-playback-pause-symbolic")
            button.set_tooltip_text(
                "更新を一時停止" if IS_JA else "Pause updates")
            self._tick()

    def _on_refresh_clicked(self, _button):
        self._tick()
        try:
            child = self._stack.get_visible_child()
            page = self._stack.get_page(child)
            if page and page.get_name() == "services":
                self._refresh_services()
        except Exception:
            pass

    def _tick(self):
        if not self._alive:
            return False
        if self._paused or self._busy:
            return True
        self._busy = True
        threading.Thread(target=self._worker, daemon=True).start()
        return True

    def _worker(self):
        try:
            snap = collect_snapshot(self._state)
        except Exception:
            snap = None
        GLib.idle_add(self._apply_snapshot, snap)

    def _apply_snapshot(self, snap):
        self._busy = False
        if not self._alive or snap is None:
            return False
        self._snapshot = snap
        try:
            self._update_performance(snap)
            self._apply_processes()
        except Exception:
            pass
        return False


class TaskManagerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.TaskManager",
                         flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or TaskManagerWindow(application=self)
        win.present()


if __name__ == "__main__":
    TaskManagerApp().run(None)
PYEOF

chmod +x /usr/local/bin/ngeos-task-manager
python3 -m py_compile /usr/local/bin/ngeos-task-manager || \
    echo "[ERROR] ngeos-task-manager syntax error"

cat > /usr/share/applications/org.ngeos.TaskManager.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Task Manager
Name[ja]=NgeOS タスクマネージャー
Comment=View and manage processes, CPU/memory usage and services
Comment[ja]=プロセス・CPU／メモリ使用率・systemd サービスを管理します
Exec=/usr/local/bin/ngeos-task-manager
Icon=utilities-system-monitor
Terminal=false
Type=Application
Categories=System;Monitor;Utility;
EOF

update-desktop-database /usr/share/applications 2>/dev/null || true

echo "=== 67-ngeos-task-manager.sh done ==="
