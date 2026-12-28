#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/lib/ngeos/panel/common.py
"""NgeOS Control Panel — shared helpers, base page, main window, app shell."""
import os
import sys
import json
import shutil
import subprocess
import platform
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
gi.require_version('Gdk', '4.0')
from gi.repository import Gtk, Adw, Gio, Gdk, GLib

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA, safe_popen

# ============================================================================
# 定数
# ============================================================================
CONFIG_DIR = os.path.expanduser("~/.config/ngeos")
THEME_CFG  = os.path.join(CONFIG_DIR, "theme.conf")
NOTIF_CFG  = os.path.join(CONFIG_DIR, "notifications.json")
FLUENT_CSS = "/usr/share/ngeos/css/fluent.css"


# ============================================================================
# 汎用ヘルパー
# ============================================================================
def run(cmd, default="", timeout=3):
    try:
        r = subprocess.run(cmd, shell=isinstance(cmd, str),
                           capture_output=True, text=True, timeout=timeout)
        return r.stdout.strip() or default
    except Exception:
        return default


def run_async(cmd):
    try:
        return subprocess.Popen(cmd, shell=isinstance(cmd, str))
    except Exception:
        return None


def pkexec_run(cmd_list, callback=None):
    try:
        return subprocess.Popen(["pkexec"] + cmd_list,
                                stdout=subprocess.PIPE,
                                stderr=subprocess.PIPE, text=True)
    except FileNotFoundError:
        if callback:
            callback("pkexec が見つかりません")
        return None


def load_json(path, default=None):
    if default is None:
        default = {}
    if os.path.exists(path):
        try:
            with open(path, "r", encoding="utf-8") as f:
                return json.load(f)
        except Exception:
            pass
    return default


def save_json(path, data):
    try:
        os.makedirs(os.path.dirname(path), exist_ok=True)
        with open(path, "w", encoding="utf-8") as f:
            json.dump(data, f, indent=2, ensure_ascii=False)
        return True
    except Exception:
        return False


def read_theme_cfg():
    cfg = {}
    if os.path.exists(THEME_CFG):
        try:
            with open(THEME_CFG, "r", encoding="utf-8") as f:
                for line in f:
                    if "=" in line:
                        k, v = line.strip().split("=", 1)
                        cfg[k] = v
        except Exception:
            pass
    return cfg


def write_theme_cfg(key, value):
    cfg = read_theme_cfg()
    cfg[key] = value
    try:
        os.makedirs(CONFIG_DIR, exist_ok=True)
        with open(THEME_CFG, "w", encoding="utf-8") as f:
            for k, v in cfg.items():
                f.write(f"{k}={v}\n")
        return True
    except Exception:
        return False


def read_kv(path):
    out = {}
    if os.path.exists(path):
        try:
            with open(path, "r", encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    if "=" in line and not line.startswith("#"):
                        k, v = line.split("=", 1)
                        out[k.strip()] = v.strip().strip('"')
        except Exception:
            pass
    return out


# ============================================================================
# システム情報
# ============================================================================
def get_version_info():
    ver = read_kv("/usr/share/ngeos/version")
    return {
        "version":  ver.get("NGEOS_VERSION", "0.2.0"),
        "codename": ver.get("NGEOS_CODENAME", "Aurora"),
        "base":     ver.get("NGEOS_BASE", "Fedora 44 (bootc)"),
        "desktop":  ver.get("NGEOS_DESKTOP", "COSMIC"),
        "kernel":   platform.release(),
        "arch":     platform.machine(),
    }


def get_system_locale():
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            for line in f:
                if line.startswith("LANG="):
                    return line.strip().split("=", 1)[1].strip('"')
    except Exception:
        pass
    return os.environ.get("LANG", "en_US.UTF-8")


def get_system_language():
    return "ja" if get_system_locale().startswith("ja") else "en"


def get_timezone():
    try:
        with open("/etc/timezone") as f:
            return f.read().strip() or "UTC"
    except Exception:
        return "UTC"


def get_deployment():
    if shutil.which("rpm-ostree"):
        return run("rpm-ostree status 2>/dev/null | head -n 3", "unknown")
    if shutil.which("bootc"):
        return run("bootc status 2>/dev/null | head -n 3", "unknown")
    return "unknown"


def get_disk_usage(path="/var"):
    """戻り値: {'percent': 45, 'used': '45G', 'total': '100G'}"""
    line = run(f"df -h {path} | tail -1", "")
    parts = line.split()
    if len(parts) >= 4:
        return {"total": parts[1], "used": parts[2],
                "percent": parts[4].replace("%", "")}
    return {"total": "?", "used": "?", "percent": "?"}


def get_battery():
    """戻り値: {'percent': 78, 'health': 92, 'status': 'Discharging'} or None"""
    for bat in ("BAT0", "BAT1", "BAT2"):
        base = f"/sys/class/power_supply/{bat}"
        if not os.path.isdir(base):
            continue
        info = {"percent": None, "health": None, "status": "Unknown"}
        for key, path, cast in (
            ("percent", "capacity", int),
            ("status", "status", str),
        ):
            try:
                with open(f"{base}/{path}") as f:
                    info[key] = cast(f.read().strip())
            except Exception:
                pass
        # 最大容量（健康度）
        for full_key, design_key in (
            ("energy_full", "energy_full_design"),
            ("charge_full", "charge_full_design"),
        ):
            try:
                full = int(open(f"{base}/{full_key}").read().strip())
                design = int(open(f"{base}/{design_key}").read().strip())
                if design > 0:
                    info["health"] = round(full / design * 100)
                break
            except Exception:
                continue
        return info
    return None


def get_volume():
    out = run("wpctl get-volume @DEFAULT_AUDIO_SINK@", "")
    try:
        return int(float(out.split(":")[1].strip().split()[0]) * 100)
    except Exception:
        return 50


def audio_sinks():
    out = run("pactl list short sinks 2>/dev/null", "")
    sinks = []
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) >= 2:
            sinks.append({"id": parts[0], "name": parts[1]})
    return sinks


def list_flatpaks():
    out = run("flatpak list --app --columns=application,name,version", "")
    apps = []
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) >= 3:
            apps.append({"id": parts[0], "name": parts[1], "version": parts[2]})
    return apps


# ============================================================================
# ベースページ
# ============================================================================
class BasePage(Adw.NavigationPage):
    """全設定ページの基底クラス。WinUI 3 風レイアウト。"""

    TITLE = "Page"
    TITLE_JA = "ページ"

    def __init__(self, window, **kwargs):
        super().__init__(**kwargs)
        self.window = window
        self.set_title(self.TITLE_JA if IS_JA else self.TITLE)

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        scrolled.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(820)
        clamp.set_margin_top(12)
        clamp.set_margin_bottom(32)
        clamp.set_margin_start(32)
        clamp.set_margin_end(32)
        scrolled.set_child(clamp)

        self.content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        clamp.set_child(self.content)

        title = Gtk.Label()
        title.set_markup(
            f"<span size='x-large' weight='bold'>"
            f"{self.TITLE_JA if IS_JA else self.TITLE}"
            f"</span>")
        title.set_halign(Gtk.Align.START)
        title.add_css_class("ngeos-page-title")
        self.content.append(title)

        self.build()
        self.set_child(scrolled)

    def build(self):
        """サブクラスで実装"""
        pass

    def toast(self, msg):
        self.window.toast(msg)

    def group(self, title=None, description=None):
        grp = Adw.PreferencesGroup()
        if title:
            grp.set_title(title)
        if description:
            grp.set_description(description)
        self.content.append(grp)
        return grp

    def heading(self, text):
        lbl = Gtk.Label(label=text)
        lbl.add_css_class("ngeos-section-title")
        lbl.set_halign(Gtk.Align.START)
        lbl.set_margin_top(16)
        self.content.append(lbl)

    def switch_row(self, grp, title, subtitle, active, callback):
        row = Adw.ActionRow()
        row.set_title(title)
        if subtitle:
            row.set_subtitle(subtitle)
        row.set_activatable(True)
        sw = Gtk.Switch()
        sw.set_active(bool(active))
        sw.set_valign(Gtk.Align.CENTER)
        sw.connect("notify::active", callback)
        row.add_suffix(sw)
        row.set_activatable_widget(sw)
        grp.add(row)
        return sw

    def action_row(self, grp, title, subtitle, on_activate):
        row = Adw.ActionRow()
        row.set_title(title)
        if subtitle:
            row.set_subtitle(subtitle)
        row.set_activatable(True)
        row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
        row.connect("activated", lambda r: on_activate())
        grp.add(row)
        return row

    def info_row(self, grp, title, value):
        row = Adw.ActionRow()
        row.set_title(title)
        lbl = Gtk.Label(label=str(value) if value is not None else "—")
        lbl.add_css_class("ngeos-value")
        row.add_suffix(lbl)
        grp.add(row)
        return row


# ============================================================================
# メインウィンドウ
# ============================================================================
class MainWindow(Adw.ApplicationWindow):
    PAGES = [
        ("system",         "system"),
        ("bluetooth",      "devices"),
        ("network",        "network"),
        ("personalization","personalization"),
        ("apps",           "apps"),
        ("accounts",       "accounts"),
        ("time_language",  "time"),
        ("gaming",         "gaming"),
        ("accessibility",  "accessibility"),
        ("privacy",        "privacy"),
        ("update",         "update"),
    ]

    GROUPS = [
        ("system",         "システム",           "System"),
        ("devices",        "Bluetooth とデバイス", "Bluetooth & devices"),
        ("network",        "ネットワークとインターネット", "Network & internet"),
        ("personalization","個人用設定",          "Personalization"),
        ("apps",           "アプリ",              "Apps"),
        ("accounts",       "アカウント",          "Accounts"),
        ("time",           "時刻と言語",          "Time & language"),
        ("gaming",         "ゲーミング",          "Gaming"),
        ("accessibility",  "アクセシビリティ",    "Accessibility"),
        ("privacy",        "プライバシーとセキュリティ", "Privacy & security"),
        ("update",         "NgeOS アップデート",  "NgeOS Update"),
    ]

    ICONS = {
        "system":         "emblem-system-symbolic",
        "devices":        "bluetooth-active-symbolic",
        "network":        "network-wireless-symbolic",
        "personalization":"preferences-desktop-wallpaper-symbolic",
        "apps":           "application-x-executable-symbolic",
        "accounts":       "avatar-default-symbolic",
        "time":           "preferences-system-time-symbolic",
        "gaming":         "applications-games-symbolic",
        "accessibility":  "preferences-desktop-accessibility-symbolic",
        "privacy":        "security-high-symbolic",
        "update":         "software-update-available-symbolic",
    }

    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS")
        self.set_default_size(1180, 820)
        self.set_size_request(900, 600)

        self.toast_overlay = Adw.ToastOverlay()
        self.set_content(self.toast_overlay)

        self.split = Adw.NavigationSplitView()
        self.split.set_min_sidebar_width(260)
        self.split.set_max_sidebar_width(320)
        self.toast_overlay.set_child(self.split)

        # サイドバー
        sidebar_page = Adw.NavigationPage()
        sidebar_page.set_title("Settings")
        sidebar_page.set_child(self._build_sidebar())
        self.split.set_sidebar(sidebar_page)

        # コンテンツ
        self.nav_view = Adw.NavigationView()
        self.nav_view.set_vexpand(True)
        content_page = Adw.NavigationPage()
        content_page.set_child(self.nav_view)
        self.split.set_content(content_page)

        self.page_classes = {}
        self._load_pages()
        self._select_group("system")

    def _build_sidebar(self):
        header = Adw.HeaderBar()
        header.set_show_end_title_buttons(False)
        header.set_show_start_title_buttons(False)

        toolbar = Adw.ToolbarView()
        toolbar.add_top_bar(header)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        toolbar.set_content(box)

        listbox = Gtk.ListBox()
        listbox.set_selection_mode(Gtk.SelectionMode.SINGLE)
        listbox.add_css_class("navigation-sidebar")

        for group_id, group_ja, group_en in self.GROUPS:
            row = Gtk.ListBoxRow()
            row.group_id = group_id
            hbox = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
            hbox.set_margin_top(2)
            hbox.set_margin_bottom(2)

            icon = Gtk.Image.new_from_icon_name(self.ICONS.get(group_id, "preferences-system-symbolic"))
            icon.add_css_class("navigation-icon")
            hbox.append(icon)

            label = Gtk.Label(label=group_ja if IS_JA else group_en)
            label.set_halign(Gtk.Align.START)
            label.set_hexpand(True)
            hbox.append(label)

            row.set_child(hbox)
            listbox.append(row)

        listbox.connect("row-selected", self._on_row_selected)
        box.append(listbox)

        # フッター
        bottom = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        bottom.set_margin_top(8)
        bottom.set_margin_bottom(12)
        bottom.set_margin_start(12)
        bottom.set_margin_end(12)

        v = get_version_info()
        version_lbl = Gtk.Label(label=f"NgeOS {v['version']} ({v['codename']})")
        version_lbl.add_css_class("caption")
        version_lbl.add_css_class("dim-label")
        version_lbl.set_halign(Gtk.Align.START)
        bottom.append(version_lbl)
        box.append(bottom)

        return toolbar

    def _load_pages(self):
        import importlib
        for page_name, group_id in self.PAGES:
            try:
                mod = importlib.import_module(f"panel.{page_name}")
                for attr in dir(mod):
                    if attr.endswith("Page") and attr not in ("BasePage",):
                        cls = getattr(mod, attr)
                        if isinstance(cls, type) and issubclass(cls, Adw.NavigationPage):
                            self.page_classes[group_id] = cls
                            break
            except Exception as e:
                print(f"[WARN] Failed to load page {page_name}: {e}", file=sys.stderr)

    def _select_group(self, group_id):
        cls = self.page_classes.get(group_id)
        if not cls:
            self.toast(f"ページ {group_id} を読み込めませんでした")
            return
        page = cls(self)
        self.nav_view.push(page)

    def _on_row_selected(self, listbox, row):
        if row is None:
            return
        group_id = getattr(row, "group_id", None)
        if group_id:
            self._select_group(group_id)

    def toast(self, message):
        try:
            self.toast_overlay.add_toast(Adw.Toast(title=message, timeout=3))
        except Exception:
            pass


# ============================================================================
# アプリケーション
# ============================================================================
class NgeOSApp(Adw.Application):
    def __init__(self):
        super().__init__(
            application_id="org.ngeos.ControlPanel",
            flags=Gio.ApplicationFlags.FLAGS_NONE,
        )

    def do_activate(self):
        if os.path.exists(FLUENT_CSS):
            provider = Gtk.CssProvider()
            try:
                provider.load_from_path(FLUENT_CSS)
                Gtk.StyleContext.add_provider_for_display(
                    Gdk.Display.get_default(),
                    provider,
                    Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
                )
            except Exception:
                pass

        win = self.props.active_window or MainWindow(application=self)
        win.present()
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/common.py || \
    echo "[WARN] common.py の構文エラー"

echo "=== 32b-control-panel-common.sh done ==="
