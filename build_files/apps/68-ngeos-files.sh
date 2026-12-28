#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Files — 独自のファイルマネージャー
#  * フォルダ移動（戻る／進む／上へ、場所サイドバー、パンくず住所）
#  * リスト表示／グリッド表示、並び替え、隠しファイル表示
#  * 名前検索（現在のフォルダから再帰検索）
#  * 新しいフォルダ、名前変更、コピー／切り取り／貼り付け、ゴミ箱、完全削除
#  * ゴミ箱の表示・元に戻す・空にする
#  * 「…で開く」、プロパティ、パスのコピー、ここでターミナルを開く
# 追加パッケージは不要です（GTK4 / libadwaita のみ）。
# ============================================================================

cat << 'PYEOF' > /usr/local/bin/ngeos-files
#!/usr/bin/env python3
"""NgeOS Files — 独自のファイルマネージャー"""
import os
import pwd
import shlex
import shutil
import stat as stat_mod
import subprocess
import sys
import threading
import time
import urllib.parse

import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
gi.require_version('Gdk', '4.0')
gi.require_version('Pango', '1.0')
from gi.repository import Gtk, Adw, Gio, GObject, GLib, Gdk, Pango

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA

TRASH_FILES = os.path.expanduser("~/.local/share/Trash/files")
TRASH_INFO = os.path.expanduser("~/.local/share/Trash/info")
CONF_DIR = os.path.expanduser("~/.config/ngeos")
CONF_FILE = os.path.join(CONF_DIR, "files.conf")
MAX_ENTRIES = 20000
MAX_SEARCH = 500
SEARCH_TIME_LIMIT = 8.0


def tr(ja, en):
    return ja if IS_JA else en


def home_dir():
    return os.path.expanduser("~")


def fmt_size(value):
    try:
        value = float(value)
    except Exception:
        return "—"
    for unit in ("B", "KB", "MB", "GB", "TB"):
        if value < 1024 or unit == "TB":
            if unit == "B":
                return f"{int(value)} B"
            return f"{value:.1f} {unit}"
        value /= 1024.0
    return "—"


def fmt_time(ts):
    try:
        lt = time.localtime(ts)
        now = time.localtime()
        if lt.tm_year == now.tm_year and lt.tm_yday == now.tm_yday:
            return time.strftime("%H:%M", lt)
        return time.strftime("%Y/%m/%d %H:%M", lt)
    except Exception:
        return "—"


def load_conf():
    conf = {"hidden": "false", "view": "list", "sort": "name", "asc": "true"}
    try:
        with open(CONF_FILE, "r", encoding="utf-8") as f:
            for line in f:
                if "=" in line:
                    key, value = line.strip().split("=", 1)
                    conf[key] = value
    except Exception:
        pass
    return conf


def save_conf(conf):
    try:
        os.makedirs(CONF_DIR, exist_ok=True)
        with open(CONF_FILE, "w", encoding="utf-8") as f:
            for key, value in conf.items():
                f.write(f"{key}={value}\n")
    except Exception:
        pass


def xdg_dir(key, fallback):
    try:
        result = subprocess.run(["xdg-user-dir", key],
                                capture_output=True, text=True, timeout=3)
        path = result.stdout.strip()
        if result.returncode == 0 and path and path != home_dir():
            return path
    except Exception:
        pass
    return os.path.join(home_dir(), fallback)


def unique_dest(dirpath, name):
    dest = os.path.join(dirpath, name)
    if not os.path.lexists(dest):
        return dest
    if os.path.isdir(dest) and not os.path.islink(dest):
        base, ext = name, ""
    else:
        base, ext = os.path.splitext(name)
        if not base:
            base, ext = name, ""
    for i in range(1, 10000):
        cand = os.path.join(dirpath, f"{base} ({i}){ext}")
        if not os.path.lexists(cand):
            return cand
    return os.path.join(dirpath, f"{name}.{int(time.time())}")


def is_in_trash(path):
    try:
        p = os.path.abspath(path)
    except Exception:
        return False
    base = TRASH_FILES.rstrip("/")
    return p == base or p.startswith(base + "/")


def move_to_trash(path):
    os.makedirs(TRASH_FILES, exist_ok=True)
    os.makedirs(TRASH_INFO, exist_ok=True)
    name = os.path.basename(path.rstrip("/")) or "item"
    dest = unique_dest(TRASH_FILES, name)
    info_path = os.path.join(TRASH_INFO, os.path.basename(dest) + ".trashinfo")
    when = time.strftime("%Y-%m-%dT%H:%M:%S", time.localtime())
    quoted = urllib.parse.quote(os.path.abspath(path))
    try:
        with open(info_path, "w", encoding="utf-8") as f:
            f.write("[Trash Info]\n")
            f.write(f"Path={quoted}\n")
            f.write(f"DeletionDate={when}\n")
        shutil.move(path, dest)
    except Exception:
        try:
            os.remove(info_path)
        except Exception:
            pass
        raise
    return dest


def restore_from_trash(path):
    name = os.path.basename(path.rstrip("/"))
    info_path = os.path.join(TRASH_INFO, name + ".trashinfo")
    original = None
    try:
        with open(info_path, "r", encoding="utf-8", errors="replace") as f:
            for line in f:
                if line.startswith("Path="):
                    original = urllib.parse.unquote(line.strip().split("=", 1)[1])
                    break
    except Exception:
        original = None
    if not original or not os.path.isabs(original):
        original = os.path.join(home_dir(), name)
    parent = os.path.dirname(original)
    try:
        os.makedirs(parent, exist_ok=True)
    except Exception:
        pass
    if os.path.lexists(original):
        dest = unique_dest(parent, os.path.basename(original))
    else:
        dest = original
    shutil.move(path, dest)
    try:
        os.remove(info_path)
    except Exception:
        pass
    return dest


def remove_path(path):
    if os.path.isdir(path) and not os.path.islink(path):
        shutil.rmtree(path)
    else:
        os.unlink(path)


def entry_dict(name, path, is_dir, is_link, st, ctype):
    return {
        "name": name,
        "path": path,
        "is_dir": is_dir,
        "is_link": is_link,
        "size": 0 if is_dir else getattr(st, "st_size", 0),
        "mtime": getattr(st, "st_mtime", 0.0),
        "ctype": ctype,
        "hidden": name.startswith("."),
    }


def sort_entries(entries, sort_key, asc):
    def key_of(e):
        if sort_key == "size":
            return e["size"]
        if sort_key == "mtime":
            return e["mtime"]
        if sort_key == "type":
            return (e["ctype"], e["name"].lower())
        return e["name"].lower()

    dirs = [e for e in entries if e["is_dir"]]
    files = [e for e in entries if not e["is_dir"]]
    dirs.sort(key=key_of, reverse=not asc)
    files.sort(key=key_of, reverse=not asc)
    return dirs + files


def list_directory(path, show_hidden, sort_key, asc):
    entries = []
    try:
        with os.scandir(path) as it:
            for i, de in enumerate(it):
                if i >= MAX_ENTRIES:
                    break
                name = de.name
                if not show_hidden and name.startswith("."):
                    continue
                try:
                    is_link = de.is_symlink()
                    is_dir = de.is_dir(follow_symlinks=True)
                    st = de.stat(follow_symlinks=False)
                except Exception:
                    continue
                if is_dir:
                    ctype = "inode/directory"
                else:
                    try:
                        ctype = Gio.content_type_guess(name, None)[0] or "application/octet-stream"
                    except Exception:
                        ctype = "application/octet-stream"
                entries.append(entry_dict(name, os.path.join(path, name),
                                          is_dir, is_link, st, ctype))
    except Exception:
        pass
    return sort_entries(entries, sort_key, asc)


def search_directory(root, query, show_hidden, sort_key, asc, alive_check):
    q = query.lower()
    results = []
    if not os.path.isdir(root):
        return results
    started = time.time()
    visited = 0
    for cur, dirs, files in os.walk(root, followlinks=False):
        if alive_check and not alive_check():
            return []
        if time.time() - started > SEARCH_TIME_LIMIT or visited > 5000:
            break
        visited += 1
        if not show_hidden:
            dirs[:] = [d for d in dirs if not d.startswith(".")]
        for name in dirs + files:
            if not show_hidden and name.startswith("."):
                continue
            if q in name.lower():
                p = os.path.join(cur, name)
                try:
                    st = os.lstat(p)
                    is_link = os.path.islink(p)
                    is_dir = os.path.isdir(p)
                except Exception:
                    continue
                if is_dir:
                    ctype = "inode/directory"
                else:
                    try:
                        ctype = Gio.content_type_guess(name, None)[0] or "application/octet-stream"
                    except Exception:
                        ctype = "application/octet-stream"
                results.append(entry_dict(name, p, is_dir, is_link, st, ctype))
                if len(results) >= MAX_SEARCH:
                    return sort_entries(results, sort_key, asc)
    return sort_entries(results, sort_key, asc)


# ============================================================================
# 一覧の項目
# ============================================================================
class FileItem(GObject.Object):
    __gtype_name__ = "NgeOSFileItem"

    def __init__(self, data):
        super().__init__()
        self.name = data["name"]
        self.path = data["path"]
        self.is_dir = data["is_dir"]
        self.is_link = data["is_link"]
        self.size = data["size"]
        self.mtime = data["mtime"]
        self.ctype = data["ctype"]
        self.hidden = data["hidden"]
        self.size_text = "" if self.is_dir else fmt_size(self.size)
        self.time_text = fmt_time(self.mtime)
        self._type_text = None
        self._icon = None

    @property
    def type_text(self):
        if self._type_text is None:
            if self.is_dir:
                self._type_text = tr("フォルダ", "Folder")
            else:
                try:
                    self._type_text = (Gio.content_type_get_description(self.ctype)
                                       or tr("ファイル", "File"))
                except Exception:
                    self._type_text = tr("ファイル", "File")
        return self._type_text

    def get_icon(self):
        if self._icon is None:
            if self.is_dir:
                self._icon = Gio.ThemedIcon.new("folder")
            else:
                try:
                    self._icon = Gio.content_type_get_icon(self.ctype)
                except Exception:
                    self._icon = None
            if self._icon is None:
                self._icon = Gio.ThemedIcon.new("text-x-generic")
        return self._icon


# ============================================================================
# ウィンドウ
# ============================================================================
class FilesWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self._conf = load_conf()
        self._show_hidden = self._conf.get("hidden") == "true"
        self._view_mode = self._conf.get("view", "list")
        self._sort_key = self._conf.get("sort", "name")
        self._sort_asc = self._conf.get("asc", "true") == "true"
        if self._view_mode not in ("list", "grid"):
            self._view_mode = "list"
        if self._sort_key not in ("name", "size", "mtime", "type"):
            self._sort_key = "name"
        self._current = home_dir()
        self._entries = []
        self._store = Gio.ListStore.new(FileItem)
        self._selection = Gtk.MultiSelection(model=self._store)
        self._clipboard = {"mode": None, "paths": []}
        self._history = [self._current]
        self._hist_idx = 0
        self._alive = True
        self._load_gen = 0
        self._search_text = ""
        self._search_timer = None
        self._reload_timer = None
        self._monitor = None
        self._place_rows = []
        self._activate_ok = True
        self._ctx_popover = None

        self.set_default_size(1100, 720)
        self.set_title(tr("NgeOS ファイル", "NgeOS Files"))

        self._toast_overlay = Adw.ToastOverlay()
        self.set_content(self._toast_overlay)
        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self._toast_overlay.set_child(root)
        self._root = root

        self._build_header(root)
        self._build_search_bar(root)
        self._build_content(root)
        self._build_footer(root)
        self._build_actions()
        self._build_key_controller()

        try:
            self._selection.connect("selection-changed",
                                    self._on_selection_changed)
        except Exception:
            try:
                self._selection.connect("notify::selection",
                                        self._on_selection_changed)
            except Exception:
                pass

        self.connect("close-request", self._on_close)
        self._set_view(self._view_mode, save=False)
        self.navigate(self._current, history=False)

    # ------------------------------------------------------------------
    # UI 構築
    # ------------------------------------------------------------------
    def _build_header(self, root):
        header = Adw.HeaderBar()

        self._back_btn = Gtk.Button.new_from_icon_name("go-previous-symbolic")
        self._back_btn.set_tooltip_text(tr("戻る (Alt+←)", "Back (Alt+Left)"))
        self._back_btn.connect("clicked", lambda b: self._go_back())
        header.pack_start(self._back_btn)

        self._fwd_btn = Gtk.Button.new_from_icon_name("go-next-symbolic")
        self._fwd_btn.set_tooltip_text(tr("進む (Alt+→)", "Forward (Alt+Right)"))
        self._fwd_btn.connect("clicked", lambda b: self._go_forward())
        header.pack_start(self._fwd_btn)

        self._up_btn = Gtk.Button.new_from_icon_name("go-up-symbolic")
        self._up_btn.set_tooltip_text(tr("上のフォルダへ (Alt+↑)", "Up one folder (Alt+Up)"))
        self._up_btn.connect("clicked", lambda b: self._go_up())
        header.pack_start(self._up_btn)

        self._loc_stack = Gtk.Stack()
        self._loc_stack.set_hexpand(True)
        try:
            self._loc_stack.set_hhomogeneous(False)
            self._loc_stack.set_vhomogeneous(False)
        except Exception:
            pass

        self._crumb_scroll = Gtk.ScrolledWindow()
        self._crumb_scroll.set_policy(Gtk.PolicyType.EXTERNAL,
                                      Gtk.PolicyType.NEVER)
        self._crumb_scroll.set_hexpand(True)
        self._crumb_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=2)
        self._crumb_box.set_valign(Gtk.Align.CENTER)
        self._crumb_scroll.set_child(self._crumb_box)
        self._loc_stack.add_named(self._crumb_scroll, "crumbs")

        self._loc_entry = Gtk.Entry()
        self._loc_entry.set_placeholder_text(
            tr("パスを入力 (file:// も可)", "Enter a path (file:// works too)"))
        self._loc_entry.set_hexpand(True)
        self._loc_entry.connect("activate", self._on_location_enter)
        self._loc_stack.add_named(self._loc_entry, "entry")
        header.set_title_widget(self._loc_stack)

        self._search_toggle = Gtk.ToggleButton(
            icon_name="system-search-symbolic")
        self._search_toggle.set_tooltip_text(tr("検索 (Ctrl+F)", "Search (Ctrl+F)"))
        self._search_toggle.connect("toggled", self._on_search_toggled)
        header.pack_end(self._search_toggle)

        self._view_btn = Gtk.Button.new_from_icon_name("view-grid-symbolic")
        self._view_btn.set_tooltip_text(tr("グリッド表示", "Grid view"))
        self._view_btn.connect("clicked", lambda b: self._toggle_view())
        header.pack_end(self._view_btn)

        menu = Gio.Menu()
        menu.append(tr("新しいフォルダ", "New Folder"), "win.new_folder")
        menu.append(tr("すべて選択", "Select All"), "win.select_all")
        menu.append(tr("隠しファイルを表示", "Show Hidden Files"),
                    "win.toggle_hidden")
        sort_menu = Gio.Menu()
        sort_menu.append(tr("名前", "Name"), "win.sort_name")
        sort_menu.append(tr("サイズ", "Size"), "win.sort_size")
        sort_menu.append(tr("更新日時", "Modified"), "win.sort_mtime")
        sort_menu.append(tr("種類", "Type"), "win.sort_type")
        sort_menu.append(tr("並び順を反転", "Reverse Order"), "win.sort_asc")
        menu.append_submenu(tr("並び替え", "Sort By"), sort_menu)
        menu.append(tr("ここでターミナルを開く", "Open Terminal Here"),
                    "win.open_terminal")
        menu.append(tr("更新", "Refresh"), "win.refresh")

        self._menu_btn = Gtk.MenuButton()
        self._menu_btn.set_icon_name("open-menu-symbolic")
        self._menu_btn.set_tooltip_text(tr("メニュー", "Menu"))
        self._menu_btn.set_popover(Gtk.PopoverMenu.new_from_model(menu))
        header.pack_end(self._menu_btn)

        root.append(header)

    def _build_search_bar(self, root):
        self._search_revealer = Gtk.Revealer()
        self._search_revealer.set_reveal_child(False)
        try:
            self._search_revealer.set_transition_type(
                Gtk.RevealerTransitionType.SLIDE_DOWN)
        except Exception:
            pass
        box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        box.set_margin_top(6)
        box.set_margin_bottom(6)
        box.set_margin_start(12)
        box.set_margin_end(12)

        self._search = Gtk.SearchEntry()
        self._search.set_placeholder_text(
            tr("このフォルダの中を名前で検索", "Search this folder by name"))
        self._search.set_hexpand(True)
        self._search.connect("search-changed", self._on_search_changed)
        box.append(self._search)
        self._search_revealer.set_child(box)
        root.append(self._search_revealer)

    def _build_content(self, root):
        content = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
        content.set_vexpand(True)

        # サイドバー
        sidebar = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        sidebar.set_size_request(260, -1)
        side_title = Gtk.Label(label=tr("場所", "Places"), xalign=0.0)
        side_title.add_css_class("dim-label")
        side_title.add_css_class("caption-heading")
        side_title.set_margin_top(10)
        side_title.set_margin_bottom(4)
        side_title.set_margin_start(14)
        sidebar.append(side_title)

        self._places_list = Gtk.ListBox()
        self._places_list.set_selection_mode(Gtk.SelectionMode.SINGLE)
        try:
            self._places_list.add_css_class("navigation-sidebar")
        except Exception:
            pass
        self._places_list.connect("row-activated", self._on_place_activated)
        self._build_places()

        side_scroll = Gtk.ScrolledWindow()
        side_scroll.set_vexpand(True)
        side_scroll.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)
        side_scroll.set_child(self._places_list)
        sidebar.append(side_scroll)
        content.append(sidebar)
        content.append(Gtk.Separator(orientation=Gtk.Orientation.VERTICAL))

        # 一覧
        right = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        right.set_hexpand(True)

        self._view_stack = Gtk.Stack()
        self._view_stack.set_vexpand(True)
        self._view_stack.set_hexpand(True)

        # リスト表示
        self._column_view = Gtk.ColumnView(model=self._selection)
        self._column_view.set_vexpand(True)
        self._column_view.set_hexpand(True)
        self._column_view.set_show_column_separators(False)
        self._column_view.set_show_row_separators(True)
        try:
            self._column_view.set_column_spacing(16)
            self._column_view.set_row_spacing(2)
        except Exception:
            pass
        try:
            self._column_view.set_single_click_activate(False)
        except Exception:
            pass
        self._add_name_column()
        self._add_text_column(tr("サイズ", "Size"),
                              lambda o: o.size_text, width=120, xalign=1.0)
        self._add_text_column(tr("更新日時", "Modified"),
                              lambda o: o.time_text, width=180, xalign=0.0)
        self._add_text_column(tr("種類", "Type"),
                              lambda o: o.type_text, width=150, xalign=0.0)
        list_scroll = Gtk.ScrolledWindow()
        list_scroll.set_vexpand(True)
        list_scroll.set_hexpand(True)
        list_scroll.set_child(self._column_view)
        self._view_stack.add_named(list_scroll, "list")

        # グリッド表示
        self._grid_view = Gtk.GridView(model=self._selection)
        self._grid_view.set_vexpand(True)
        self._grid_view.set_hexpand(True)
        try:
            self._grid_view.set_min_columns(2)
            self._grid_view.set_max_columns(8)
            self._grid_view.set_single_click_activate(False)
        except Exception:
            pass
        grid_factory = Gtk.SignalListItemFactory()

        def grid_setup(_f, li):
            box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
            box.set_margin_top(8)
            box.set_margin_bottom(8)
            box.set_margin_start(8)
            box.set_margin_end(8)
            box.set_halign(Gtk.Align.CENTER)
            img = Gtk.Image()
            img.set_pixel_size(48)
            lbl = Gtk.Label()
            lbl.set_ellipsize(Pango.EllipsizeMode.END)
            lbl.set_max_width_chars(16)
            lbl.set_justify(Gtk.Justification.CENTER)
            box.append(img)
            box.append(lbl)
            li.set_child(box)

        def grid_bind(_f, li):
            obj = li.get_item()
            box = li.get_child()
            if obj is None or box is None:
                return
            img = box.get_first_child()
            lbl = img.get_next_sibling()
            img.set_from_gicon(obj.get_icon())
            lbl.set_text(obj.name)
            if obj.hidden:
                lbl.add_css_class("dim-label")
            else:
                lbl.remove_css_class("dim-label")

        grid_factory.connect("setup", grid_setup)
        grid_factory.connect("bind", grid_bind)
        self._grid_view.set_factory(grid_factory)
        grid_scroll = Gtk.ScrolledWindow()
        grid_scroll.set_vexpand(True)
        grid_scroll.set_hexpand(True)
        grid_scroll.set_child(self._grid_view)
        self._view_stack.add_named(grid_scroll, "grid")

        # 空の表示
        self._empty_label = Gtk.Label()
        self._empty_label.set_halign(Gtk.Align.CENTER)
        self._empty_label.set_valign(Gtk.Align.CENTER)
        self._empty_label.set_justify(Gtk.Justification.CENTER)
        self._empty_label.set_visible(False)

        overlay = Gtk.Overlay()
        overlay.set_vexpand(True)
        overlay.set_hexpand(True)
        overlay.set_child(self._view_stack)
        overlay.add_overlay(self._empty_label)
        right.append(overlay)

        # 右クリックメニュー
        for view in (self._column_view, self._grid_view):
            try:
                view.connect("activate", self._on_view_activate)
            except Exception:
                self._activate_ok = False
            click = Gtk.GestureClick()
            click.set_button(3)
            click.connect("pressed", self._on_right_click)
            view.add_controller(click)
        if not self._activate_ok:
            for view in (self._column_view, self._grid_view):
                dbl = Gtk.GestureClick()
                dbl.set_button(1)
                dbl.connect("pressed", self._on_double_click)
                view.add_controller(dbl)

        # ドラッグ＆ドロップでファイルを取り込めるようにする
        for view in (self._column_view, self._grid_view):
            try:
                drop = Gtk.DropTarget.new(Gdk.FileList, Gdk.DragAction.COPY | Gdk.DragAction.MOVE)
                drop.connect("drop", self._on_drop_files)
                view.add_controller(drop)
            except Exception:
                try:
                    drop = Gtk.DropTarget.new(str, Gdk.DragAction.COPY | Gdk.DragAction.MOVE)
                    drop.connect("drop", self._on_drop_files)
                    view.add_controller(drop)
                except Exception:
                    pass

        content.append(right)
        root.append(content)

    def _build_footer(self, root):
        footer = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        footer.set_margin_top(6)
        footer.set_margin_bottom(8)
        footer.set_margin_start(12)
        footer.set_margin_end(12)
        self._status = Gtk.Label(xalign=0.0)
        self._status.add_css_class("dim-label")
        self._status.set_hexpand(True)
        footer.append(self._status)
        root.append(footer)

    def _add_name_column(self):
        factory = Gtk.SignalListItemFactory()

        def setup(_f, li):
            box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
            box.set_margin_top(4)
            box.set_margin_bottom(4)
            img = Gtk.Image()
            img.set_pixel_size(18)
            lbl = Gtk.Label(xalign=0.0)
            lbl.set_ellipsize(Pango.EllipsizeMode.END)
            lbl.set_hexpand(True)
            box.append(img)
            box.append(lbl)
            li.set_child(box)

        def bind(_f, li):
            obj = li.get_item()
            box = li.get_child()
            if obj is None or box is None:
                return
            img = box.get_first_child()
            lbl = img.get_next_sibling()
            try:
                img.set_from_gicon(obj.get_icon())
            except Exception:
                pass
            lbl.set_text(obj.name)
            if obj.hidden:
                lbl.add_css_class("dim-label")
            else:
                lbl.remove_css_class("dim-label")

        factory.connect("setup", setup)
        factory.connect("bind", bind)
        col = Gtk.ColumnViewColumn(title=tr("名前", "Name"), factory=factory)
        col.set_expand(True)
        col.set_resizable(True)
        self._column_view.append_column(col)

    def _add_text_column(self, title, text_func, width=-1, xalign=0.0):
        factory = Gtk.SignalListItemFactory()

        def setup(_f, li):
            lbl = Gtk.Label(xalign=xalign)
            lbl.set_ellipsize(Pango.EllipsizeMode.END)
            if width > 0:
                lbl.set_size_request(width, -1)
            li.set_child(lbl)

        def bind(_f, li):
            obj = li.get_item()
            lbl = li.get_child()
            if obj is None or lbl is None:
                return
            try:
                lbl.set_text(str(text_func(obj)))
            except Exception:
                lbl.set_text("")

        factory.connect("setup", setup)
        factory.connect("bind", bind)
        col = Gtk.ColumnViewColumn(title=title, factory=factory)
        col.set_resizable(True)
        self._column_view.append_column(col)

    # ------------------------------------------------------------------
    # 場所
    # ------------------------------------------------------------------
    def _places(self):
        places = [
            ("user-home-symbolic", tr("ホーム", "Home"), home_dir()),
            ("user-desktop-symbolic", tr("デスクトップ", "Desktop"),
             xdg_dir("DESKTOP", "Desktop")),
            ("folder-documents-symbolic", tr("ドキュメント", "Documents"),
             xdg_dir("DOCUMENTS", "Documents")),
            ("folder-download-symbolic", tr("ダウンロード", "Downloads"),
             xdg_dir("DOWNLOAD", "Downloads")),
            ("folder-pictures-symbolic", tr("ピクチャ", "Pictures"),
             xdg_dir("PICTURES", "Pictures")),
            ("folder-videos-symbolic", tr("ビデオ", "Videos"),
             xdg_dir("VIDEOS", "Videos")),
            ("folder-music-symbolic", tr("ミュージック", "Music"),
             xdg_dir("MUSIC", "Music")),
            ("user-trash-symbolic", tr("ゴミ箱", "Trash"), TRASH_FILES),
            ("drive-harddisk-symbolic", tr("ファイルシステム", "File System"), "/"),
        ]
        user = os.environ.get("USER") or os.path.basename(home_dir())
        seen = set()
        for base in (f"/run/media/{user}", f"/media/{user}", "/mnt"):
            if not os.path.isdir(base):
                continue
            try:
                for name in sorted(os.listdir(base)):
                    p = os.path.join(base, name)
                    if os.path.isdir(p) and p not in seen:
                        seen.add(p)
                        places.append(("drive-removable-media-symbolic", name, p))
            except Exception:
                pass
        # Wine プレフィックスの C: ドライブ
        wine_prefixes = []
        default_prefix = os.path.expanduser("~/.wine")
        if os.path.isdir(default_prefix):
            wine_prefixes.append((default_prefix, "default"))
        ngeos_dir = os.path.expanduser("~/.local/share/ngeos-wine-prefixes")
        if os.path.isdir(ngeos_dir):
            try:
                for entry in sorted(os.listdir(ngeos_dir)):
                    p = os.path.join(ngeos_dir, entry)
                    if os.path.isdir(p):
                        wine_prefixes.append((p, entry))
            except Exception:
                pass
        for base in (os.path.expanduser("~/Games"),
                     os.path.expanduser("~/Wine"),
                     os.path.expanduser("~/wine-prefixes")):
            if not os.path.isdir(base):
                continue
            try:
                for entry in sorted(os.listdir(base)):
                    p = os.path.join(base, entry)
                    if os.path.isdir(os.path.join(p, "drive_c")):
                        wine_prefixes.append((p, entry))
            except Exception:
                pass
        seen_wine = set()
        for prefix, name in wine_prefixes:
            drive = os.path.join(prefix, "drive_c")
            if not os.path.isdir(drive):
                continue
            label = f"Wine: {name} (C:)"
            if label in seen_wine:
                continue
            seen_wine.add(label)
            places.append(("application-x-executable-symbolic", label, drive))

        # コンテナ（Podman / Distrobox）のファイルシステム
        container_names = []
        try:
            if shutil.which("podman"):
                r = subprocess.run(
                    ["podman", "ps", "-a", "--format", "{{.Names}}"],
                    capture_output=True, text=True, timeout=5)
                container_names = [n.strip() for n in r.stdout.splitlines()
                                   if n.strip()]
            elif shutil.which("distrobox"):
                r = subprocess.run(
                    ["distrobox", "list", "--no-color"],
                    capture_output=True, text=True, timeout=5)
                for line in r.stdout.splitlines():
                    parts = line.split()
                    if (parts and parts[0] not in ("ID", "NAME")
                            and not line.lstrip().startswith("ID")):
                        container_names.append(parts[0])
        except Exception:
            container_names = []
        seen_containers = set()
        for name in container_names:
            merged = ""
            try:
                if shutil.which("podman"):
                    r = subprocess.run(
                        ["podman", "inspect", "--format",
                         "{{.GraphDriver.Data.MergedDir}}", name],
                        capture_output=True, text=True, timeout=5)
                    merged = r.stdout.strip()
            except Exception:
                merged = ""
            if merged and os.path.isdir(merged) and merged not in seen_containers:
                seen_containers.add(merged)
                places.append(("application-x-executable-symbolic",
                               f"Container: {name}", merged))

        for p, label in ((os.path.expanduser("~/.local/share/containers"),
                          "Podman (user)"),
                         ("/var/lib/containers/storage", "Podman (system)")):
            if os.path.isdir(p):
                places.append(("application-x-executable-symbolic", label, p))

        result = []
        for icon_name, label, path in places:
            if path == TRASH_FILES or os.path.isdir(path):
                result.append((icon_name, label, path))
        return result

    def _build_places(self):
        for icon_name, label, path in self._places():
            row = Gtk.ListBoxRow()
            row._path = path
            box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
            box.set_margin_top(8)
            box.set_margin_bottom(8)
            box.set_margin_start(12)
            box.set_margin_end(12)
            img = Gtk.Image.new_from_icon_name(icon_name)
            img.set_pixel_size(16)
            lbl = Gtk.Label(label=label, xalign=0.0)
            lbl.set_ellipsize(Pango.EllipsizeMode.END)
            lbl.set_hexpand(True)
            box.append(img)
            box.append(lbl)
            row.set_child(box)
            row.set_tooltip_text(path)
            self._places_list.append(row)
            self._place_rows.append((row, path))

    def _on_place_activated(self, _listbox, row):
        path = getattr(row, "_path", None)
        if not path:
            return
        if path == TRASH_FILES:
            try:
                os.makedirs(TRASH_FILES, exist_ok=True)
            except Exception:
                pass
        self.navigate(path)

    def _highlight_place(self):
        cur = os.path.abspath(self._current)
        for row, path in self._place_rows:
            if os.path.abspath(path) == cur:
                try:
                    self._places_list.select_row(row)
                except Exception:
                    pass
                return
        try:
            self._places_list.unselect_all()
        except Exception:
            pass

    # ------------------------------------------------------------------
    # パンくず・住所
    # ------------------------------------------------------------------
    def _update_crumbs(self):
        child = self._crumb_box.get_first_child()
        while child is not None:
            nxt = child.get_next_sibling()
            self._crumb_box.remove(child)
            child = nxt

        def crumb_button(text, path):
            btn = Gtk.Button(label=text)
            btn.add_css_class("flat")
            btn.set_valign(Gtk.Align.CENTER)
            btn.connect("clicked", lambda b, p=path: self.navigate(p))
            return btn

        def chevron():
            lbl = Gtk.Label(label="›")
            lbl.add_css_class("dim-label")
            lbl.set_valign(Gtk.Align.CENTER)
            return lbl

        self._crumb_box.append(crumb_button("/", "/"))
        acc = ""
        for part in [p for p in self._current.split(os.sep) if p]:
            acc = acc + "/" + part
            self._crumb_box.append(chevron())
            self._crumb_box.append(crumb_button(part, acc))

    def _enter_location_mode(self):
        self._loc_entry.set_text(self._current)
        self._loc_stack.set_visible_child_name("entry")
        self._loc_entry.grab_focus()
        try:
            self._loc_entry.select_region(0, -1)
        except Exception:
            pass

    def _on_location_enter(self, entry):
        text = entry.get_text().strip()
        if not text:
            return
        if text.startswith("file://"):
            text = urllib.parse.unquote(text[7:])
        text = os.path.expanduser(text)
        if not os.path.isabs(text):
            text = os.path.join(self._current, text)
        self._loc_stack.set_visible_child_name("crumbs")
        self.navigate(text)

    # ------------------------------------------------------------------
    # 移動
    # ------------------------------------------------------------------
    def navigate(self, path, history=True, select_name=None):
        if not path:
            path = home_dir()
        path = os.path.abspath(os.path.expanduser(str(path)))
        if not os.path.isdir(path):
            if os.path.exists(path):
                select_name = os.path.basename(path)
                path = os.path.dirname(path)
            else:
                self._toast(tr("フォルダが見つかりません", "Folder not found"))
                return
        self._current = path
        if history:
            if self._hist_idx < len(self._history) - 1:
                self._history = self._history[:self._hist_idx + 1]
            if not self._history or self._history[-1] != path:
                self._history.append(path)
            self._hist_idx = len(self._history) - 1
        else:
            if not self._history:
                self._history = [path]
                self._hist_idx = 0
            elif self._history[self._hist_idx] != path:
                self._history[self._hist_idx] = path

        # 検索を閉じる
        self._search_text = ""
        try:
            self._search_toggle.set_active(False)
            if self._search.get_text():
                self._search.set_text("")
        except Exception:
            pass

        self._sync_chrome()
        self._reload(select_name=select_name)

    def _sync_chrome(self):
        self._back_btn.set_sensitive(self._hist_idx > 0)
        self._fwd_btn.set_sensitive(self._hist_idx < len(self._history) - 1)
        self._up_btn.set_sensitive(self._current != "/")
        self._update_crumbs()
        self._loc_entry.set_text(self._current)
        base = os.path.basename(self._current.rstrip("/")) or "/"
        self.set_title(f"{base} — {tr('NgeOS ファイル', 'NgeOS Files')}")
        self._highlight_place()
        self._setup_monitor()

    def _go_back(self):
        if self._hist_idx <= 0:
            return
        self._hist_idx -= 1
        self._goto_history(self._history[self._hist_idx])

    def _go_forward(self):
        if self._hist_idx >= len(self._history) - 1:
            return
        self._hist_idx += 1
        self._goto_history(self._history[self._hist_idx])

    def _goto_history(self, path):
        self._current = path
        self._search_text = ""
        try:
            self._search_toggle.set_active(False)
            if self._search.get_text():
                self._search.set_text("")
        except Exception:
            pass
        self._sync_chrome()
        self._reload()

    def _go_up(self):
        if self._current == "/":
            return
        parent = os.path.dirname(self._current) or "/"
        if parent != self._current:
            self.navigate(parent)

    # ------------------------------------------------------------------
    # 読み込み
    # ------------------------------------------------------------------
    def _reload(self, select_name=None):
        self._load_gen += 1
        gen = self._load_gen
        path = self._current
        query = self._search_text.strip()
        show_hidden = self._show_hidden
        sort_key = self._sort_key
        asc = self._sort_asc

        def alive():
            return self._alive and gen == self._load_gen

        def worker():
            try:
                if query:
                    entries = search_directory(path, query, show_hidden,
                                               sort_key, asc, alive)
                else:
                    entries = list_directory(path, show_hidden, sort_key, asc)
            except Exception:
                entries = []
            GLib.idle_add(self._apply_entries, gen, entries, select_name)

        threading.Thread(target=worker, daemon=True).start()

    def _apply_entries(self, gen, entries, select_name):
        if not self._alive or gen != self._load_gen:
            return False
        self._entries = entries
        self._store.remove_all()
        for data in entries:
            self._store.append(FileItem(data))
        if select_name:
            for i, data in enumerate(entries):
                if data["name"] == select_name:
                    try:
                        self._selection.select_item(i, True)
                    except Exception:
                        pass
                    break
        self._update_empty()
        self._update_status()
        self._update_actions()
        return False

    def _update_empty(self):
        count = self._store.get_n_items()
        if count > 0:
            self._empty_label.set_visible(False)
            return
        if self._search_text.strip():
            title = tr("見つかりませんでした", "No results found")
            sub = tr("名前を変えて検索してください",
                     "Try a different search")
        else:
            title = tr("このフォルダは空です", "This folder is empty")
            sub = tr("Ctrl+Shift+N で新しいフォルダを作れます",
                     "Press Ctrl+Shift+N to create a folder")
        self._empty_label.set_markup(
            f"<span size='large' weight='bold'>{GLib.markup_escape_text(title)}</span>\n"
            f"<span fgalpha='60%'>{GLib.markup_escape_text(sub)}</span>")
        self._empty_label.set_visible(True)

    def _update_status(self):
        count = self._store.get_n_items()
        if self._search_text.strip():
            base = tr(f"検索結果 {count} 件", f"{count} results")
        else:
            base = tr(f"{count} 項目", f"{count} items")
        selected = len(self.selected_items())
        if selected:
            base += tr(f" · {selected} 件選択中", f" · {selected} selected")
        if self._clipboard["paths"]:
            if self._clipboard["mode"] == "cut":
                base += tr(f" · 切り取り中 {len(self._clipboard['paths'])} 件",
                           f" · {len(self._clipboard['paths'])} cut")
            else:
                base += tr(f" · コピー中 {len(self._clipboard['paths'])} 件",
                           f" · {len(self._clipboard['paths'])} copied")
        self._status.set_text(base)

    def _on_selection_changed(self, *_args):
        self._update_status()
        self._update_actions()

    # ------------------------------------------------------------------
    # 監視
    # ------------------------------------------------------------------
    def _setup_monitor(self):
        if self._monitor is not None:
            try:
                self._monitor.cancel()
            except Exception:
                pass
            self._monitor = None
        try:
            mon = Gio.File.new_for_path(self._current).monitor_directory(
                Gio.FileMonitorFlags.NONE, None)

            def on_changed(*_args):
                if self._alive and not self._search_text.strip():
                    if self._reload_timer is None:
                        self._reload_timer = GLib.timeout_add(
                            500, self._monitor_reload)

            mon.connect("changed", on_changed)
            self._monitor = mon
        except Exception:
            pass

    def _monitor_reload(self):
        self._reload_timer = None
        if self._alive and not self._search_text.strip():
            self._reload()
        return False

    # ------------------------------------------------------------------
    # 選択・項目操作
    # ------------------------------------------------------------------
    def selected_items(self):
        items = []
        n = self._store.get_n_items()
        try:
            bitset = self._selection.get_selection()
            size = bitset.get_size()
            for k in range(size):
                idx = bitset.get_nth(k)
                if idx is not None and 0 <= idx < n:
                    items.append(self._store.get_item(idx))
            return items
        except Exception:
            pass
        try:
            for i in range(n):
                if self._selection.is_selected(i):
                    items.append(self._store.get_item(i))
        except Exception:
            pass
        return items

    def _on_view_activate(self, _view, position):
        try:
            item = self._store.get_item(position)
        except Exception:
            item = None
        if item is not None:
            self._open_item(item)

    def _on_double_click(self, _gesture, n_press, _x, _y):
        if n_press == 2:
            items = self.selected_items()
            if len(items) == 1:
                self._open_item(items[0])

    def _open_item(self, item):
        if item.is_dir:
            self.navigate(item.path)
            return
        try:
            uri = Gio.File.new_for_path(item.path).get_uri()
            Gio.AppInfo.launch_default_for_uri(uri, None)
        except Exception:
            try:
                subprocess.Popen(["xdg-open", item.path])
            except Exception:
                self._toast(tr("開けませんでした", "Could not open the file"))

    def _open_selected(self):
        items = self.selected_items()
        if len(items) == 1:
            self._open_item(items[0])
        elif items:
            self._open_item(items[0])

    def _open_with(self):
        items = self.selected_items()
        if len(items) != 1:
            return
        item = items[0]
        if item.is_dir:
            self._toast(tr("フォルダは「…で開く」に対応していません",
                           "Folders do not use Open With"))
            return
        apps = []
        try:
            found = Gio.AppInfo.get_all_for_type(item.ctype) or []
            seen = set()
            for info in found:
                try:
                    if not info.should_show():
                        continue
                    app_id = info.get_id() or info.get_name()
                    if app_id in seen:
                        continue
                    seen.add(app_id)
                    apps.append(info)
                except Exception:
                    continue
        except Exception:
            apps = []

        dlg = Adw.Window(transient_for=self, modal=True)
        dlg.set_title(tr("…で開く", "Open With"))
        dlg.set_default_size(520, 560)
        dlg_root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg_root.append(Adw.HeaderBar())
        dlg.set_content(dlg_root)

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        dlg_root.append(page)
        grp = Adw.PreferencesGroup()
        grp.set_title(tr(f"「{item.name}」を開くアプリ",
                         f"Open {item.name} with"))
        page.add(grp)

        if not apps:
            row = Adw.ActionRow()
            row.set_title(tr("利用できるアプリが見つかりません",
                             "No apps available"))
            grp.add(row)
        else:
            def launch(info, d=dlg, path=item.path):
                try:
                    info.launch([Gio.File.new_for_path(path)], None)
                    d.close()
                except Exception:
                    try:
                        subprocess.Popen(["gtk-launch", info.get_id(), path])
                        d.close()
                    except Exception:
                        self._toast(tr("開けませんでした", "Could not open the file"))
            for info in apps:
                row = Adw.ActionRow()
                row.set_title(info.get_display_name() or info.get_name()
                              or tr("アプリ", "App"))
                row.set_subtitle(info.get_id() or "")
                row.set_activatable(True)
                row.add_prefix(Gtk.Image.new_from_icon_name(
                    "application-x-executable-symbolic"))
                row.add_suffix(Gtk.Image.new_from_icon_name(
                    "go-next-symbolic"))
                row.connect("activated", lambda r, i=info: launch(i))
                grp.add(row)

        dlg.present()

    def _copy(self, cut=False):
        items = self.selected_items()
        if not items:
            return
        if cut and is_in_trash(self._current):
            self._toast(tr("ゴミ箱からは切り取れません",
                           "You cannot cut items from Trash"))
            return
        self._clipboard = {
            "mode": "cut" if cut else "copy",
            "paths": [it.path for it in items],
        }
        self._update_status()
        self._update_actions()
        if cut:
            self._toast(tr(f"{len(items)} 項目を切り取りました",
                           f"Cut {len(items)} items"))
        else:
            self._toast(tr(f"{len(items)} 項目をコピーしました",
                           f"Copied {len(items)} items"))

    def _paste(self):
        paths = list(self._clipboard["paths"])
        mode = self._clipboard["mode"]
        if not paths:
            return
        dest_dir = self._current
        if is_in_trash(dest_dir):
            self._toast(tr("ゴミ箱には貼り付けできません",
                           "You cannot paste into Trash"))
            return
        self._toast(tr("貼り付けています…", "Pasting…"))

        def worker():
            ok = 0
            err = 0
            for src in paths:
                if not os.path.lexists(src):
                    continue
                try:
                    src_abs = os.path.abspath(src)
                    if mode == "cut" and os.path.dirname(src_abs) == os.path.abspath(dest_dir):
                        ok += 1
                        continue
                    base = os.path.basename(src.rstrip("/"))
                    dest = unique_dest(dest_dir, base)
                    if mode == "cut":
                        shutil.move(src, dest)
                    elif os.path.isdir(src) and not os.path.islink(src):
                        shutil.copytree(src, dest, symlinks=True)
                    else:
                        shutil.copy2(src, dest, follow_symlinks=False)
                    ok += 1
                except Exception:
                    err += 1
            GLib.idle_add(self._finish_paste, ok, err, mode)

        threading.Thread(target=worker, daemon=True).start()

    def _finish_paste(self, ok, err, mode):
        if not self._alive:
            return False
        if mode == "cut":
            self._clipboard = {"mode": None, "paths": []}
        if err:
            self._toast(tr(f"{ok} 項目を完了、{err} 項目は失敗しました",
                           f"{ok} done, {err} failed"))
        else:
            self._toast(tr(f"{ok} 項目を貼り付けました",
                           f"Pasted {ok} items"))
        self._update_actions()
        self._reload()
        return False

    def _on_drop_files(self, target, value, x, y):
        try:
            gfiles = value.get_files()
        except Exception:
            gfiles = []
        paths = []
        for gf in gfiles or []:
            try:
                p = gf.get_path()
            except Exception:
                p = None
            if p:
                paths.append(p)
        if not paths:
            return False
        if is_in_trash(self._current):
            self._toast(tr("ゴミ箱にはドロップできません",
                           "You cannot drop items into Trash"))
            return False
        # 同じファイルシステムなら移動、そうでなければコピー
        try:
            dest_dev = os.stat(self._current).st_dev
            move = all(os.path.exists(p) and os.stat(p).st_dev == dest_dev
                       for p in paths)
        except Exception:
            move = False
        self._clipboard = {
            "mode": "cut" if move else "copy",
            "paths": paths,
        }
        self._paste()
        return True

    def _new_folder(self):
        if is_in_trash(self._current):
            self._toast(tr("ゴミ箱では作成できません",
                           "You cannot create folders in Trash"))
            return

        def on_ok(name):
            dest = unique_dest(self._current, name)
            try:
                os.makedirs(dest)
                self._toast(tr(f"「{name}」を作成しました", f"Created {name}"))
                self._reload(select_name=os.path.basename(dest))
            except Exception:
                self._toast(tr("作成できませんでした",
                               "Could not create the folder"))

        self._entry_dialog(tr("新しいフォルダ", "New Folder"), "",
                           tr("フォルダ名", "Folder name"),
                           tr("作成", "Create"), on_ok)

    def _rename(self):
        items = self.selected_items()
        if len(items) != 1:
            return
        if is_in_trash(self._current):
            self._toast(tr("ゴミ箱では名前を変更できません",
                           "You cannot rename items in Trash"))
            return
        item = items[0]

        def on_ok(name):
            if name == item.name:
                return
            parent = os.path.dirname(item.path)
            dest = os.path.join(parent, name)
            if os.path.lexists(dest):
                self._toast(tr("同じ名前の項目が既にあります",
                               "An item with that name already exists"))
                return
            try:
                os.rename(item.path, dest)
                self._toast(tr("名前を変更しました", "Renamed"))
                self._reload(select_name=name)
            except Exception:
                self._toast(tr("名前を変更できませんでした",
                               "Could not rename the item"))

        self._entry_dialog(tr("名前を変更", "Rename"), item.name,
                           tr("新しい名前", "New name"),
                           tr("変更", "Rename"), on_ok)

    def _trash_selected(self):
        items = self.selected_items()
        if not items:
            return
        paths = [it.path for it in items]
        normal = [p for p in paths if not is_in_trash(p)]
        if not normal:
            self._confirm_delete(paths)
            return
        self._toast(tr("ゴミ箱へ移動中…", "Moving to Trash…"))

        def worker():
            ok = 0
            err = 0
            for p in normal:
                try:
                    move_to_trash(p)
                    ok += 1
                except Exception:
                    err += 1
            GLib.idle_add(self._finish_trash, ok, err)

        threading.Thread(target=worker, daemon=True).start()

    def _finish_trash(self, ok, err):
        if not self._alive:
            return False
        if err:
            self._toast(tr(f"{ok} 項目を移動、{err} 項目は失敗しました",
                           f"Moved {ok} items, {err} failed"))
        else:
            self._toast(tr(f"{ok} 項目をゴミ箱へ移動しました",
                           f"Moved {ok} items to Trash"))
        self._reload()
        return False

    def _delete_selected(self):
        items = self.selected_items()
        if not items:
            return
        paths = [it.path for it in items]
        self._confirm_delete(paths)

    def _confirm_delete(self, paths):
        body = tr(f"{len(paths)} 項目を完全に削除します。元に戻せません。",
                  f"{len(paths)} items will be deleted permanently. "
                  "This cannot be undone.")
        dlg = Adw.MessageDialog.new(
            self, tr("完全に削除しますか？", "Delete permanently?"), body)
        dlg.add_response("cancel", tr("キャンセル", "Cancel"))
        dlg.add_response("delete", tr("削除", "Delete"))
        dlg.set_response_appearance("delete",
                                    Adw.ResponseAppearance.DESTRUCTIVE)
        dlg.set_default_response("cancel")
        dlg.set_close_response("cancel")

        def on_response(d, response):
            d.close()
            if response == "delete":
                self._delete_paths(paths)

        dlg.connect("response", on_response)
        dlg.present()

    def _delete_paths(self, paths):
        self._toast(tr("削除中…", "Deleting…"))

        def worker():
            ok = 0
            err = 0
            for p in paths:
                try:
                    was_trash = is_in_trash(p)
                    remove_path(p)
                    if was_trash:
                        try:
                            os.remove(os.path.join(
                                TRASH_INFO,
                                os.path.basename(p.rstrip("/")) + ".trashinfo"))
                        except Exception:
                            pass
                    ok += 1
                except Exception:
                    err += 1
            GLib.idle_add(self._finish_delete, ok, err)

        threading.Thread(target=worker, daemon=True).start()

    def _finish_delete(self, ok, err):
        if not self._alive:
            return False
        if err:
            self._toast(tr(f"{ok} 項目を削除、{err} 項目は失敗しました",
                           f"Deleted {ok} items, {err} failed"))
        else:
            self._toast(tr(f"{ok} 項目を削除しました",
                           f"Deleted {ok} items"))
        self._reload()
        return False

    def _restore_selected(self):
        items = self.selected_items()
        paths = [it.path for it in items if is_in_trash(it.path)]
        if not paths:
            self._toast(tr("戻せる項目がありません", "Nothing to restore"))
            return
        self._toast(tr("元の場所へ戻しています…", "Restoring…"))

        def worker():
            ok = 0
            err = 0
            for p in paths:
                try:
                    restore_from_trash(p)
                    ok += 1
                except Exception:
                    err += 1
            GLib.idle_add(self._finish_restore, ok, err)

        threading.Thread(target=worker, daemon=True).start()

    def _finish_restore(self, ok, err):
        if not self._alive:
            return False
        if err:
            self._toast(tr(f"{ok} 項目を復元、{err} 項目は失敗しました",
                           f"Restored {ok} items, {err} failed"))
        else:
            self._toast(tr(f"{ok} 項目を元の場所へ戻しました",
                           f"Restored {ok} items"))
        self._reload()
        return False

    def _empty_trash(self):
        entries = []
        if os.path.isdir(TRASH_FILES):
            try:
                entries = [os.path.join(TRASH_FILES, n)
                           for n in os.listdir(TRASH_FILES)]
            except Exception:
                entries = []
        if not entries:
            self._toast(tr("ゴミ箱は空です", "Trash is already empty"))
            return
        body = tr(f"ゴミ箱の {len(entries)} 項目を完全に削除します。元に戻せません。",
                  f"All {len(entries)} items in Trash will be deleted permanently.")
        dlg = Adw.MessageDialog.new(
            self, tr("ゴミ箱を空にしますか？", "Empty Trash?"), body)
        dlg.add_response("cancel", tr("キャンセル", "Cancel"))
        dlg.add_response("empty", tr("空にする", "Empty"))
        dlg.set_response_appearance("empty",
                                    Adw.ResponseAppearance.DESTRUCTIVE)
        dlg.set_default_response("cancel")
        dlg.set_close_response("cancel")

        def on_response(d, response):
            d.close()
            if response == "empty":
                self._delete_paths(entries)

        dlg.connect("response", on_response)
        dlg.present()

    def _properties(self):
        items = self.selected_items()
        if len(items) != 1:
            return
        item = items[0]
        dlg = Adw.Window(transient_for=self, modal=True)
        dlg.set_title(tr("プロパティ", "Properties"))
        dlg.set_default_size(500, 500)
        dlg_root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg_root.append(Adw.HeaderBar())
        dlg.set_content(dlg_root)
        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        dlg_root.append(page)
        grp = Adw.PreferencesGroup()
        grp.set_title(item.name)
        page.add(grp)

        def prop_row(title, value):
            row = Adw.ActionRow()
            row.set_title(title)
            lbl = Gtk.Label(label=str(value))
            lbl.add_css_class("dim-label")
            lbl.set_ellipsize(Pango.EllipsizeMode.END)
            lbl.set_max_width_chars(36)
            lbl.set_selectable(True)
            row.add_suffix(lbl)
            grp.add(row)
            return lbl

        prop_row(tr("名前", "Name"), item.name)
        prop_row(tr("場所", "Location"), os.path.dirname(item.path))
        prop_row(tr("種類", "Type"), item.type_text)
        if item.is_dir:
            size_lbl = prop_row(tr("サイズ", "Size"),
                                tr("計算中…", "Calculating…"))
        else:
            size_lbl = prop_row(tr("サイズ", "Size"), fmt_size(item.size))
        prop_row(tr("更新日時", "Modified"), fmt_time(item.mtime))
        try:
            st = os.lstat(item.path)
            prop_row(tr("権限", "Permissions"), stat_mod.filemode(st.st_mode))
            try:
                owner = pwd.getpwuid(st.st_uid).pw_name
                prop_row(tr("所有者", "Owner"), owner)
            except Exception:
                pass
        except Exception:
            pass
        if item.is_link:
            try:
                prop_row(tr("リンク先", "Link target"), os.readlink(item.path))
            except Exception:
                pass

        if item.is_dir and not item.is_link:
            path = item.path

            def worker():
                total = 0
                count = 0
                try:
                    for cur, _dirs, files in os.walk(path, followlinks=False):
                        for f in files:
                            try:
                                total += os.lstat(os.path.join(cur, f)).st_size
                            except Exception:
                                pass
                            count += 1
                            if count > 50000:
                                break
                        if count > 50000:
                            break
                except Exception:
                    pass
                if IS_JA:
                    text = f"{fmt_size(total)}（{count} 項目）"
                else:
                    text = f"{fmt_size(total)} ({count} items)"

                def update():
                    try:
                        size_lbl.set_text(text)
                    except Exception:
                        pass
                    return False

                GLib.idle_add(update)

            threading.Thread(target=worker, daemon=True).start()

        dlg.present()

    def _copy_path(self):
        items = self.selected_items()
        if not items:
            return
        text = "\n".join(it.path for it in items)
        try:
            clipboard = Gdk.Display.get_default().get_clipboard()
            clipboard.set(text)
            self._toast(tr("パスをコピーしました", "Path copied"))
        except Exception:
            try:
                subprocess.run(["wl-copy"], input=text, text=True,
                               timeout=2, check=False)
                self._toast(tr("パスをコピーしました", "Path copied"))
            except Exception:
                self._toast(tr("コピーできませんでした", "Could not copy"))

    def _open_terminal(self):
        path = self._current
        if shutil.which("xfce4-terminal"):
            cmd = ["xfce4-terminal", "-e", "bash", "-c",
                   f"cd {shlex.quote(path)} && exec bash"]
        elif shutil.which("x-terminal-emulator"):
            cmd = ["x-terminal-emulator"]
        else:
            self._toast(tr("ターミナルが見つかりません", "No terminal found"))
            return
        try:
            subprocess.Popen(cmd)
        except Exception:
            self._toast(tr("ターミナルを開けませんでした",
                           "Could not open the terminal"))

    def _select_all(self):
        try:
            self._selection.select_all()
        except Exception:
            pass

    def _toast(self, message):
        try:
            self._toast_overlay.add_toast(Adw.Toast(title=message, timeout=2))
        except Exception:
            pass

    def _entry_dialog(self, title, initial, placeholder, action_label, on_ok):
        dlg = Adw.Window(transient_for=self, modal=True)
        dlg.set_title(title)
        dlg.set_default_size(440, 190)
        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        root.append(Adw.HeaderBar())
        dlg.set_content(root)

        entry = Gtk.Entry()
        entry.set_text(initial or "")
        entry.set_placeholder_text(placeholder)
        entry.set_hexpand(True)
        entry.set_margin_top(12)
        entry.set_margin_start(20)
        entry.set_margin_end(20)
        root.append(entry)

        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        btn_box.set_halign(Gtk.Align.END)
        btn_box.set_margin_bottom(14)
        btn_box.set_margin_end(20)
        btn_box.set_vexpand(True)

        def submit(*_args):
            name = entry.get_text().strip()
            if not name:
                return
            if "/" in name or name in (".", ".."):
                self._toast(tr("この名前は使えません", "This name is not allowed"))
                return
            dlg.close()
            on_ok(name)

        cancel = Gtk.Button(label=tr("キャンセル", "Cancel"))
        cancel.connect("clicked", lambda b: dlg.close())
        ok_btn = Gtk.Button(label=action_label)
        ok_btn.add_css_class("suggested-action")
        ok_btn.add_css_class("pill")
        ok_btn.connect("clicked", submit)
        entry.connect("activate", submit)
        btn_box.append(cancel)
        btn_box.append(ok_btn)
        root.append(btn_box)

        dlg.present()

        def focus():
            try:
                entry.grab_focus()
                if initial:
                    entry.select_region(0, -1)
            except Exception:
                pass
            return False

        GLib.idle_add(focus)

    # ------------------------------------------------------------------
    # 検索・表示切替
    # ------------------------------------------------------------------
    def _on_search_toggled(self, button):
        active = button.get_active()
        self._search_revealer.set_reveal_child(active)
        if active:
            self._search.grab_focus()
        elif self._search_text:
            self._search.set_text("")

    def _on_search_changed(self, entry):
        self._search_text = entry.get_text() or ""
        if self._search_timer is not None:
            try:
                GLib.source_remove(self._search_timer)
            except Exception:
                pass
        self._search_timer = GLib.timeout_add(280, self._run_search_timer)

    def _run_search_timer(self):
        self._search_timer = None
        self._reload()
        return False

    def _toggle_view(self):
        self._set_view("grid" if self._view_mode == "list" else "list")

    def _set_view(self, mode, save=True):
        if mode not in ("list", "grid"):
            mode = "list"
        self._view_mode = mode
        try:
            self._view_stack.set_visible_child_name(mode)
        except Exception:
            pass
        if mode == "grid":
            self._view_btn.set_icon_name("view-list-symbolic")
            self._view_btn.set_tooltip_text(tr("リスト表示", "List view"))
        else:
            self._view_btn.set_icon_name("view-grid-symbolic")
            self._view_btn.set_tooltip_text(tr("グリッド表示", "Grid view"))
        if save:
            self._conf["view"] = mode
            save_conf(self._conf)

    def _set_sort(self, key, asc=None):
        if key not in ("name", "size", "mtime", "type"):
            return
        self._sort_key = key
        if asc is not None:
            self._sort_asc = asc
        self._conf["sort"] = self._sort_key
        self._conf["asc"] = "true" if self._sort_asc else "false"
        save_conf(self._conf)
        self._reload()

    def _toggle_hidden(self):
        self._show_hidden = not self._show_hidden
        self._conf["hidden"] = "true" if self._show_hidden else "false"
        save_conf(self._conf)
        self._reload()

    def _on_hidden_state(self, action, value):
        action.set_state(value)
        show = bool(value.unpack())
        if show != self._show_hidden:
            self._show_hidden = show
            self._conf["hidden"] = "true" if show else "false"
            save_conf(self._conf)
            self._reload()

    # ------------------------------------------------------------------
    # アクション・メニュー・キー
    # ------------------------------------------------------------------
    def _build_actions(self):
        def add(name, callback):
            action = Gio.SimpleAction.new(name, None)
            action.connect("activate", lambda a, p: callback())
            self.add_action(action)
            return action

        self._act_open = add("open", self._open_selected)
        self._act_open_with = add("open_with", self._open_with)
        self._act_copy = add("copy", lambda: self._copy(False))
        self._act_cut = add("cut", lambda: self._copy(True))
        self._act_paste = add("paste", self._paste)
        self._act_rename = add("rename", self._rename)
        self._act_copy_path = add("copy_path", self._copy_path)
        self._act_trash = add("trash", self._trash_selected)
        self._act_delete = add("delete", self._delete_selected)
        self._act_restore = add("restore", self._restore_selected)
        self._act_empty_trash = add("empty_trash", self._empty_trash)
        self._act_new = add("new_folder", self._new_folder)
        self._act_properties = add("properties", self._properties)
        self._act_select_all = add("select_all", self._select_all)
        self._act_terminal = add("open_terminal", self._open_terminal)
        self._act_refresh = add("refresh", lambda: self._reload())
        add("sort_name", lambda: self._set_sort("name"))
        add("sort_size", lambda: self._set_sort("size"))
        add("sort_mtime", lambda: self._set_sort("mtime"))
        add("sort_type", lambda: self._set_sort("type"))
        add("sort_asc", lambda: self._set_sort(self._sort_key,
                                               asc=not self._sort_asc))
        hidden_action = Gio.SimpleAction.new_stateful(
            "toggle_hidden", None, GLib.Variant.new_boolean(self._show_hidden))
        hidden_action.connect("change-state", self._on_hidden_state)
        self.add_action(hidden_action)
        self._update_actions()

    def _update_actions(self):
        if not hasattr(self, "_act_open"):
            return
        items = self.selected_items()
        has_sel = bool(items)
        single = len(items) == 1
        in_trash = is_in_trash(self._current)
        self._act_open.set_enabled(single)
        self._act_open_with.set_enabled(single and not items[0].is_dir)
        self._act_copy.set_enabled(has_sel)
        self._act_cut.set_enabled(has_sel and not in_trash)
        self._act_rename.set_enabled(single and not in_trash)
        self._act_copy_path.set_enabled(has_sel)
        self._act_trash.set_enabled(has_sel)
        self._act_delete.set_enabled(has_sel)
        self._act_restore.set_enabled(has_sel and in_trash)
        self._act_properties.set_enabled(single)
        self._act_paste.set_enabled(bool(self._clipboard["paths"])
                                    and not in_trash)
        self._act_new.set_enabled(not in_trash)
        self._act_empty_trash.set_enabled(in_trash)

    def _on_right_click(self, gesture, _n_press, x, y):
        view = gesture.get_widget()
        self._show_context_menu(view, x, y)

    def _show_context_menu(self, view, x, y):
        in_trash = is_in_trash(self._current)
        menu = Gio.Menu()

        sec_open = Gio.Menu()
        sec_open.append(tr("開く", "Open"), "win.open")
        sec_open.append(tr("…で開く", "Open With…"), "win.open_with")
        menu.append_section(None, sec_open)

        sec_edit = Gio.Menu()
        sec_edit.append(tr("コピー", "Copy"), "win.copy")
        sec_edit.append(tr("切り取り", "Cut"), "win.cut")
        sec_edit.append(tr("貼り付け", "Paste"), "win.paste")
        sec_edit.append(tr("名前を変更", "Rename"), "win.rename")
        sec_edit.append(tr("パスをコピー", "Copy Path"), "win.copy_path")
        menu.append_section(None, sec_edit)

        sec_del = Gio.Menu()
        if in_trash:
            sec_del.append(tr("元の場所へ戻す", "Restore"), "win.restore")
            sec_del.append(tr("完全に削除", "Delete Permanently"), "win.delete")
            sec_del.append(tr("ゴミ箱を空にする", "Empty Trash"),
                           "win.empty_trash")
        else:
            sec_del.append(tr("ゴミ箱へ移動", "Move to Trash"), "win.trash")
            sec_del.append(tr("完全に削除", "Delete Permanently"), "win.delete")
        menu.append_section(None, sec_del)

        sec_misc = Gio.Menu()
        sec_misc.append(tr("新しいフォルダ", "New Folder"), "win.new_folder")
        sec_misc.append(tr("プロパティ", "Properties"), "win.properties")
        menu.append_section(None, sec_misc)

        pop = Gtk.PopoverMenu.new_from_model(menu)
        try:
            pop.set_size_request(260, -1)
        except Exception:
            pass
        try:
            pop.set_parent(view)
            pop.set_has_arrow(False)
            rect = Gdk.Rectangle()
            rect.x = int(x)
            rect.y = int(y)
            rect.width = 1
            rect.height = 1
            pop.set_pointing_to(rect)

            def on_closed(p):
                def unparent():
                    try:
                        p.unparent()
                    except Exception:
                        pass
                    return False
                GLib.idle_add(unparent)

            pop.connect("closed", on_closed)
            pop.popup()
        except Exception:
            pass

    def _build_key_controller(self):
        controller = Gtk.EventControllerKey()
        controller.connect("key-pressed", self._on_key_pressed)
        self.add_controller(controller)

    def _on_key_pressed(self, _controller, keyval, _keycode, state):
        focus = self.get_focus()
        editable = isinstance(focus, (Gtk.Entry, Gtk.SearchEntry, Gtk.TextView))
        if editable:
            if keyval == Gdk.KEY_Escape:
                if isinstance(focus, Gtk.SearchEntry):
                    self._search_toggle.set_active(False)
                elif focus is self._loc_entry:
                    self._loc_stack.set_visible_child_name("crumbs")
                return True
            return False

        ctrl = bool(state & Gdk.ModifierType.CONTROL_MASK)
        shift = bool(state & Gdk.ModifierType.SHIFT_MASK)
        alt = bool(state & Gdk.ModifierType.ALT_MASK)

        if ctrl and keyval == Gdk.KEY_c:
            self._copy(False)
            return True
        if ctrl and keyval == Gdk.KEY_x:
            self._copy(True)
            return True
        if ctrl and keyval == Gdk.KEY_v:
            self._paste()
            return True
        if ctrl and shift and keyval in (Gdk.KEY_n, Gdk.KEY_N):
            self._new_folder()
            return True
        if ctrl and keyval == Gdk.KEY_l:
            self._enter_location_mode()
            return True
        if ctrl and keyval == Gdk.KEY_f:
            self._search_toggle.set_active(True)
            return True
        if ctrl and keyval == Gdk.KEY_h:
            self._toggle_hidden()
            return True
        if ctrl and keyval == Gdk.KEY_a:
            self._select_all()
            return True
        if alt and keyval == Gdk.KEY_Left:
            self._go_back()
            return True
        if alt and keyval == Gdk.KEY_Right:
            self._go_forward()
            return True
        if alt and keyval == Gdk.KEY_Up:
            self._go_up()
            return True
        if keyval == Gdk.KEY_F2:
            self._rename()
            return True
        if keyval == Gdk.KEY_F5:
            self._reload()
            return True
        if keyval in (Gdk.KEY_Delete, Gdk.KEY_KP_Delete):
            if shift:
                self._delete_selected()
            else:
                self._trash_selected()
            return True
        if keyval in (Gdk.KEY_Return, Gdk.KEY_KP_Enter):
            self._open_selected()
            return True
        if keyval == Gdk.KEY_BackSpace:
            self._go_up()
            return True
        if keyval == Gdk.KEY_Escape:
            if self._search_toggle.get_active():
                self._search_toggle.set_active(False)
            return True
        return False

    # ------------------------------------------------------------------
    # 終了
    # ------------------------------------------------------------------
    def _on_close(self, *_args):
        self._alive = False
        self._load_gen += 1
        if self._monitor is not None:
            try:
                self._monitor.cancel()
            except Exception:
                pass
            self._monitor = None
        if self._search_timer is not None:
            try:
                GLib.source_remove(self._search_timer)
            except Exception:
                pass
            self._search_timer = None
        if self._reload_timer is not None:
            try:
                GLib.source_remove(self._reload_timer)
            except Exception:
                pass
            self._reload_timer = None
        return False


class FilesApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Files",
                         flags=Gio.ApplicationFlags.HANDLES_OPEN)

    def _get_window(self):
        win = self.props.active_window
        if win is None:
            win = FilesWindow(application=self)
        return win

    def do_activate(self):
        win = self._get_window()
        win.present()

    def do_open(self, files, _n_files, _hint):
        win = self._get_window()
        win.present()
        if not files:
            return
        target = files[0]
        uri = target.get_uri() or ""
        if uri.startswith("trash:"):
            try:
                os.makedirs(TRASH_FILES, exist_ok=True)
            except Exception:
                pass
            win.navigate(TRASH_FILES)
            return
        path = target.get_path()
        if not path and uri.startswith("file://"):
            path = urllib.parse.unquote(uri[7:])
        if path:
            win.navigate(path)


if __name__ == "__main__":
    FilesApp().run(None)
PYEOF

chmod +x /usr/local/bin/ngeos-files
python3 -m py_compile /usr/local/bin/ngeos-files || \
    echo "[ERROR] ngeos-files syntax error"

cat > /usr/share/applications/org.ngeos.Files.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Files
Name[ja]=NgeOS ファイル
Comment=Browse, search and manage files and folders
Comment[ja]=ファイルやフォルダの閲覧・検索・管理を行います
Exec=/usr/local/bin/ngeos-files %U
Icon=system-file-manager
Terminal=false
Type=Application
StartupNotify=true
Categories=System;FileTools;FileManager;Utility;
MimeType=inode/directory;
EOF

# 標準のファイルマネージャーとして登録（フォルダを開く既定アプリ）
python3 << 'PYEOF'
import os

path = "/usr/share/applications/mimeapps.list"
lines = []
if os.path.exists(path):
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            lines = f.read().splitlines()
    except Exception:
        lines = []

entry = "inode/directory=org.ngeos.Files.desktop;"
sec_idx = None
for i, line in enumerate(lines):
    if line.strip() == "[Default Applications]":
        sec_idx = i
        break

if sec_idx is None:
    if lines and lines[-1].strip():
        lines.append("")
    lines.append("[Default Applications]")
    lines.append(entry)
else:
    end = len(lines)
    for j in range(sec_idx + 1, len(lines)):
        if lines[j].strip().startswith("["):
            end = j
            break
    entry_idx = None
    for j in range(sec_idx + 1, end):
        if lines[j].startswith("inode/directory="):
            entry_idx = j
            break
    if entry_idx is not None:
        value = lines[entry_idx].split("=", 1)[1]
        apps = [a for a in value.split(";") if a]
        if "org.ngeos.Files.desktop" not in apps:
            lines[entry_idx] = "inode/directory=" + \
                ";".join(["org.ngeos.Files.desktop"] + apps) + ";"
    else:
        lines.insert(sec_idx + 1, entry)

with open(path, "w", encoding="utf-8") as f:
    f.write("\n".join(lines) + "\n")
print("[OK] mimeapps.list: org.ngeos.Files set as default file manager")
PYEOF

update-desktop-database /usr/share/applications 2>/dev/null || true

echo "=== 68-ngeos-files.sh done ==="
