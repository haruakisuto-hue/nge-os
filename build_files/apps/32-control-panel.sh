#!/bin/bash
set -euo pipefail

dnf5 install -y --skip-broken easyeffects pipewire-utils 2>/dev/null || true
dnf5 install -y pciutils usbutils lshw dmidecode iproute util-linux

cat << 'PYEOF' > /usr/local/bin/ngeos-control-panel
#!/usr/bin/env python3
# -*- coding: utf-8 -*-
"""
NgeOS Control Panel — unified settings hub for NgeOS
All settings in one place: network, appearance, display, sound, notifications,
Wine, language, users, apps, and system.
"""
import os
import sys
import json
import shutil
import platform
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
gi.require_version('Gdk', '4.0')
from gi.repository import Gtk, Adw, Gio, Gdk, GLib

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA, safe_popen

# ============================================================================
# パス
# ============================================================================
CONFIG_DIR = os.path.expanduser("~/.config/ngeos")
THEME_CFG  = os.path.join(CONFIG_DIR, "theme.conf")
EQ_CFG     = os.path.join(CONFIG_DIR, "equalizer.json")
NOTIF_CFG  = os.path.join(CONFIG_DIR, "notifications.json")
THEME_CSS  = "/usr/share/ngeos/css/liquid-glass.css"

EQ_BANDS = [
    ("60Hz",  "60 Hz"),
    ("230Hz", "230 Hz"),
    ("910Hz", "910 Hz"),
    ("4kHz",  "4 kHz"),
    ("14kHz", "14 kHz"),
]
EQ_PRESETS = {
    "flat":   {"60Hz": 0.0, "230Hz": 0.0, "910Hz": 0.0, "4kHz": 0.0, "14kHz": 0.0},
    "bass":   {"60Hz": 6.0, "230Hz": 4.5, "910Hz": 0.0, "4kHz": -1.0, "14kHz": 1.0},
    "vocal":  {"60Hz": -2.0, "230Hz": 0.0, "910Hz": 3.5, "4kHz": 4.5, "14kHz": 1.5},
    "cinema": {"60Hz": 5.0, "230Hz": 2.0, "910Hz": -1.0, "4kHz": 2.5, "14kHz": 3.5},
}

# ============================================================================
# 汎用ヘルパー
# ============================================================================
def run(cmd, default=""):
    """同期コマンド実行（3秒タイムアウト）"""
    try:
        r = subprocess.run(cmd, shell=isinstance(cmd, str),
                           capture_output=True, text=True, timeout=3)
        out = r.stdout.strip()
        return out if out else default
    except Exception:
        return default


def run_async(cmd):
    """非同期コマンド実行"""
    try:
        return subprocess.Popen(cmd, shell=isinstance(cmd, str))
    except Exception:
        return None


def pkexec_run(cmd_list, callback=None):
    """
    pkexec経由でrootコマンドを実行する。
    戻り値: subprocess.Popen
    エラー時は Adw.Toast を出すためにcallbackを呼ぶ。
    """
    try:
        return subprocess.Popen(
            ["pkexec"] + cmd_list,
            stdout=subprocess.PIPE,
            stderr=subprocess.PIPE,
            text=True,
        )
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


# ============================================================================
# 状態取得ヘルパー
# ============================================================================
def wifi_enabled():
    return "enabled" in run("nmcli radio wifi", "")


def wifi_scan():
    """Wi-Fiネットワーク一覧を返す: [{'ssid', 'signal', 'security', 'active'}]"""
    run("nmcli device wifi rescan 2>/dev/null || true")
    out = run("nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list", "")
    nets = []
    seen = set()
    for line in out.splitlines():
        parts = line.split(":")
        if len(parts) < 4:
            continue
        active, ssid, signal, security = parts[0], parts[1], parts[2], parts[3]
        if not ssid or ssid in seen:
            continue
        seen.add(ssid)
        nets.append({
            "ssid": ssid,
            "signal": signal,
            "security": security or "Open",
            "active": active.strip() == "*",
        })
    return nets


def bt_enabled():
    return run("systemctl is-enabled bluetooth 2>/dev/null", "") == "enabled"


def bt_devices():
    out = run("bluetoothctl devices 2>/dev/null", "")
    devices = []
    for line in out.splitlines():
        # Device XX:XX:XX:XX:XX:XX Name
        parts = line.split(" ", 2)
        if len(parts) >= 3 and parts[0] == "Device":
            devices.append({"mac": parts[1], "name": parts[2]})
    return devices


def get_volume():
    out = run("wpctl get-volume @DEFAULT_AUDIO_SINK@", "")
    try:
        return int(float(out.split(":")[1].strip().split()[0]) * 100)
    except Exception:
        return 50


def set_volume(pct):
    run_async(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", f"{pct}%"])


def audio_sinks():
    out = run("pactl list short sinks 2>/dev/null", "")
    sinks = []
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) >= 2:
            sinks.append({"id": parts[0], "name": parts[1]})
    return sinks


def set_default_sink(name):
    run_async(["pactl", "set-default-sink", name])


def display_outputs():
    out = run("wlr-randr --json 2>/dev/null", "")
    try:
        data = json.loads(out)
        return [{
            "name": o.get("name", ""),
            "enabled": o.get("enabled", False),
            "current": o.get("current_mode") or {},
            "modes": [
                f"{m.get('width')}x{m.get('height')}@{m.get('refresh', 0):.2f}Hz"
                for m in o.get("modes", []) if m.get("width")
            ],
        } for o in data]
    except Exception:
        return []


def set_display_mode(output, mode):
    run_async(["wlr-randr", "--output", output, "--mode", mode])


def get_disk_usage():
    return run("df -h / | tail -1 | awk '{print $5}'", "?")


def get_battery():
    for bat in ("BAT0", "BAT1", "BAT2"):
        path = f"/sys/class/power_supply/{bat}/capacity"
        try:
            with open(path) as f:
                return f"{f.read().strip()}%"
        except Exception:
            continue
    return None


def get_auto_update():
    return run("systemctl is-enabled rpm-ostreed-automatic.timer 2>/dev/null", "") == "enabled"


def get_system_language():
    """システム言語: 'ja' または 'en'"""
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            for line in f:
                if line.startswith("LANG="):
                    lang = line.strip().split("=", 1)[1].strip('"')
                    return "ja" if lang.startswith("ja") else "en"
    except Exception:
        pass
    return "en"


def get_timezone():
    try:
        with open("/etc/timezone") as f:
            return f.read().strip() or "UTC"
    except Exception:
        return "UTC"


def list_flatpaks():
    out = run("flatpak list --app --columns=application,name", "")
    apps = []
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) >= 2:
            apps.append({"id": parts[0], "name": parts[1]})
    return apps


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


def get_version_info():
    ver = read_kv("/usr/share/ngeos/version")
    return {
        "version":  ver.get("NGEOS_VERSION", "0.1.2"),
        "codename": ver.get("NGEOS_CODENAME", "Genesis"),
        "base":     ver.get("NGEOS_BASE", "Fedora 44 (bootc)"),
        "desktop":  ver.get("NGEOS_DESKTOP", "COSMIC"),
        "kernel":   platform.release(),
        "arch":     platform.machine(),
    }


def get_system_locale_string():
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            for line in f:
                if line.startswith("LANG="):
                    return line.strip().split("=", 1)[1].strip('"')
    except Exception:
        pass
    return os.environ.get("LANG", "unknown")


def get_deployment():
    if shutil.which("rpm-ostree"):
        return run("rpm-ostree status 2>/dev/null | head -n 3", "unknown")
    if shutil.which("bootc"):
        return run("bootc status 2>/dev/null | head -n 3", "unknown")
    return "unknown"


def collect_system_info():
    ngeos_ver = "unknown"
    if os.path.exists("/etc/ngeos-version"):
        try:
            with open("/etc/ngeos-version") as f:
                ngeos_ver = f.readline().strip()
        except Exception:
            pass
    return {
        "os_name":    "NgeOS",
        "os_version": ngeos_ver,
        "kernel":     platform.release(),
        "arch":       platform.machine(),
        "hostname":   platform.node(),
        "uptime":     run("uptime -p", "unknown"),
        "boot_time":  run("uptime -s", "unknown"),
        "cpu_model":  run("grep -m1 'model name' /proc/cpuinfo | cut -d: -f2", "unknown").strip(),
        "cpu_cores":  str(os.cpu_count() or "?"),
        "mem_total":  run("free -h | awk '/^Mem:/{print $2\" total / \"$3\" used / \"$7\" available\"}'", "unknown"),
        "product":    run("cat /sys/class/dmi/id/product_name 2>/dev/null", "unknown"),
        "board":      f"{run('cat /sys/class/dmi/id/board_vendor 2>/dev/null', '')} {run('cat /sys/class/dmi/id/board_name 2>/dev/null', '')}".strip(),
        "bios":       f"{run('cat /sys/class/dmi/id/bios_vendor 2>/dev/null', '')} {run('cat /sys/class/dmi/id/bios_version 2>/dev/null', '')}".strip(),
        "gpu":        run("lspci 2>/dev/null | grep -Ei 'vga|3d|display' | cut -d: -f3 | sed 's/^ //'", "unknown"),
        "storage":    run("lsblk -d -o NAME,SIZE,MODEL 2>/dev/null | tail -n +2", ""),
        "ip":         run("ip -br addr show scope global | awk '{print $1\": \"$3}'", "unknown"),
        "gateway":    run("ip route | awk '/default/{print $3}' | head -1", "unknown"),
        "dns":        run("resolvectl status 2>/dev/null | awk '/DNS Servers/{getline; print $1; exit}'", "unknown"),
        "desktop":    os.environ.get("XDG_CURRENT_DESKTOP", "COSMIC"),
        "session":    os.environ.get("XDG_SESSION_TYPE", "wayland"),
        "locale":     get_system_locale_string(),
        "deployment": get_deployment(),
    }


# ============================================================================
# メインウィンドウ
# ============================================================================
class ControlPanelWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS")
        self.set_default_size(720, 920)

        # イコライザー状態
        eq = load_json(EQ_CFG, {})
        self.eq_values = dict(EQ_PRESETS["flat"])
        self.eq_preset = "flat"
        if eq:
            self.eq_preset = eq.get("preset", "flat")
            for k, v in eq.get("bands", {}).items():
                if k in self.eq_values:
                    self.eq_values[k] = float(v)

        # トースト用オーバーレイ
        self.overlay = Adw.ToastOverlay()
        self.set_content(self.overlay)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.overlay.set_child(root)

        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(640)
        scrolled.set_child(clamp)

        self.box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        clamp.set_child(self.box)

        self._build_ui()
        self._load_css()

    # ------------------------------------------------------------------
    def _toast(self, message):
        try:
            self.overlay.add_toast(Adw.Toast(title=message, timeout=3))
        except Exception:
            pass

    # ------------------------------------------------------------------
    def _build_ui(self):
        # ========= 接続 =========
        self._section("接続" if IS_JA else "Connection")
        grp = self._group()
        self._switch_row(grp, "Wi-Fi", wifi_enabled(), self._toggle_wifi)
        self._nav_row(grp, "Wi-Fi ネットワーク" if IS_JA else "Wi-Fi Networks",
                      self._show_wifi_dialog)
        self._switch_row(grp, "Bluetooth", bt_enabled(), self._toggle_bt)
        self._nav_row(grp, "Bluetooth デバイス" if IS_JA else "Bluetooth Devices",
                      self._show_bluetooth_dialog)

        # ========= 外観 =========
        self._section("外観" if IS_JA else "Appearance")
        grp = self._group()
        self._segmented_row(
            grp,
            "ライト/ダーク" if IS_JA else "Light/Dark",
            ["ライト" if IS_JA else "Light",
             "ダーク" if IS_JA else "Dark",
             "自動" if IS_JA else "Auto"],
            self._get_mode_index(),
            self._on_mode_changed,
        )
        self._color_row(
            grp,
            "アクセントカラー" if IS_JA else "Accent Color",
            read_theme_cfg().get("ACCENT", "#007aff"),
            self._on_accent_changed,
        )
        self._switch_row(grp, "Liquid Glass", self._glass_enabled(), self._toggle_glass)
        self._wallpaper_row(
            grp,
            "壁紙" if IS_JA else "Wallpaper",
            read_theme_cfg().get("WALLPAPER", "/usr/share/backgrounds/ngeos/default.png"),
        )
        self._nav_row(grp, "Qt アプリの外観" if IS_JA else "Qt Appearance",
                      lambda: safe_popen(["qt5ct"]))

        # ========= ディスプレイ =========
        self._section("ディスプレイ" if IS_JA else "Display")
        grp = self._group()
        outs = display_outputs()
        if outs:
            for o in outs:
                self._display_row(grp, o)
        else:
            self._info_row(grp, "ディスプレイ" if IS_JA else "Display",
                           "検出できません" if IS_JA else "Not detected")

        # ========= サウンド =========
        self._section("サウンド" if IS_JA else "Sound")
        grp = self._group()
        self._volume_row(grp)
        self._sink_selector_row(grp)
        self._nav_row(grp, "イコライザー" if IS_JA else "Equalizer",
                      self._show_equalizer_dialog)

        # ========= 通知 =========
        self._section("通知" if IS_JA else "Notifications")
        grp = self._group()
        ncfg = load_json(NOTIF_CFG, {})
        self._switch_row(
            grp,
            "集中モード" if IS_JA else "Do Not Disturb",
            ncfg.get("do_not_disturb", False),
            lambda sw, ps: self._save_notif("do_not_disturb", sw.get_active()),
        )
        self._switch_row(
            grp,
            "バナー表示" if IS_JA else "Show Banners",
            ncfg.get("show_banners", True),
            lambda sw, ps: self._save_notif("show_banners", sw.get_active()),
        )
        self._switch_row(
            grp,
            "通知音" if IS_JA else "Notification Sound",
            ncfg.get("sound", True),
            lambda sw, ps: self._save_notif("sound", sw.get_active()),
        )
        self._switch_row(
            grp,
            "ロック画面に表示" if IS_JA else "Show on Lock Screen",
            ncfg.get("show_on_lock_screen", False),
            lambda sw, ps: self._save_notif("show_on_lock_screen", sw.get_active()),
        )

        # ========= Wine =========
        self._section("Wine")
        grp = self._group()
        self._nav_row(grp, "Wine 設定（winecfg）" if IS_JA else "Wine Configuration",
                      lambda: safe_popen(["winecfg"]))
        self._nav_row(grp, "Winetricks（コンポーネント導入）" if IS_JA else "Winetricks",
                      lambda: safe_popen(["winetricks", "--gui"]))
        self._nav_row(grp, "日本語フォントをセットアップ" if IS_JA else "Setup Japanese Fonts",
                      self._run_wine_jp_setup)
        self._nav_row(grp, "Wine 内 cmd を開く" if IS_JA else "Open Wine cmd",
                      self._open_wine_cmd)

        # ========= 言語・地域 =========
        self._section("言語・地域" if IS_JA else "Language & Region")
        grp = self._group()
        self._segmented_row(
            grp,
            "システム言語" if IS_JA else "System Language",
            ["日本語", "English"],
            0 if get_system_language() == "ja" else 1,
            self._on_system_language_changed,
        )
        self._nav_row(
            grp,
            "タイムゾーン" if IS_JA else "Timezone",
            self._show_timezone_dialog,
        )

        # ========= ユーザー =========
        self._section("ユーザー" if IS_JA else "Users")
        grp = self._group()
        self._nav_row(grp, "パスワードを変更" if IS_JA else "Change Password",
                      self._show_password_dialog)

        # ========= アプリ =========
        self._section("アプリ" if IS_JA else "Applications")
        grp = self._group()
        self._nav_row(grp, "アプリ一覧と権限" if IS_JA else "Applications & Permissions",
                      self._show_apps_dialog)
        self._nav_row(grp, "デフォルトアプリ" if IS_JA else "Default Apps",
                      self._show_default_apps_dialog)

        # ========= システム =========
        self._section("システム" if IS_JA else "System")
        grp = self._group()
        self._switch_row(grp, "自動更新" if IS_JA else "Automatic Updates",
                         get_auto_update(), self._toggle_auto_update)
        self._info_row(grp, "ディスク" if IS_JA else "Disk", get_disk_usage())
        bat = get_battery()
        if bat:
            self._info_row(grp, "バッテリー" if IS_JA else "Battery", bat)
        self._nav_row(grp, "バージョン情報" if IS_JA else "About NgeOS",
                      self._show_about_dialog)
        self._nav_row(grp, "システム情報" if IS_JA else "System Information",
                      self._show_sysinfo_dialog)

    # ------------------------------------------------------------------
    # 共通UI部品
    # ------------------------------------------------------------------
    def _section(self, title):
        lbl = Gtk.Label(label=title)
        lbl.add_css_class("ngeos-section-title")
        lbl.set_halign(Gtk.Align.START)
        lbl.set_margin_start(8)
        lbl.set_margin_top(24)
        lbl.set_margin_bottom(8)
        self.box.append(lbl)

    def _group(self):
        grp = Adw.PreferencesGroup()
        grp.set_margin_start(8)
        grp.set_margin_end(8)
        self.box.append(grp)
        return grp

    def _switch_row(self, grp, title, active, callback):
        row = Adw.ActionRow()
        row.set_title(title)
        row.set_activatable(True)
        sw = Gtk.Switch()
        sw.set_active(bool(active))
        sw.set_valign(Gtk.Align.CENTER)
        sw.connect("notify::active", callback)
        row.add_suffix(sw)
        row.set_activatable_widget(sw)
        grp.add(row)
        return sw

    def _info_row(self, grp, title, value):
        row = Adw.ActionRow()
        row.set_title(title)
        lbl = Gtk.Label(label=value or "—")
        lbl.add_css_class("ngeos-value")
        row.add_suffix(lbl)
        grp.add(row)

    def _nav_row(self, grp, title, callback):
        row = Adw.ActionRow()
        row.set_title(title)
        row.set_activatable(True)
        row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
        row.connect("activated", lambda r: callback())
        grp.add(row)

    def _segmented_row(self, grp, title, options, active_idx, callback):
        row = Adw.ActionRow()
        row.set_title(title)
        box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
        box.add_css_class("ngeos-segmented")
        box.set_valign(Gtk.Align.CENTER)
        buttons = []
        for i, opt in enumerate(options):
            btn = Gtk.ToggleButton(label=opt)
            btn.set_active(i == active_idx)
            btn.add_css_class("ngeos-segment")
            btn.connect(
                "toggled",
                lambda b, idx=i, btns=buttons: self._on_seg(b, idx, btns, callback),
            )
            buttons.append(btn)
            box.append(btn)
        row.add_suffix(box)
        grp.add(row)

    def _on_seg(self, btn, idx, buttons, callback):
        if not btn.get_active():
            return
        for i, b in enumerate(buttons):
            if i != idx:
                b.set_active(False)
        try:
            callback(idx)
        except Exception as e:
            self._toast(f"エラー: {e}")

    def _color_row(self, grp, title, current, callback):
        row = Adw.ActionRow()
        row.set_title(title)
        try:
            dialog = Gtk.ColorDialog()
            button = Gtk.ColorDialogButton(dialog=dialog)
            rgba = Gdk.RGBA()
            if not rgba.parse(current):
                rgba.parse("#007aff")
            button.set_rgba(rgba)
            button.set_valign(Gtk.Align.CENTER)
            button.connect("notify::rgba", lambda b, pspec: callback(b.get_rgba()))
            row.add_suffix(button)
        except Exception:
            pass
        grp.add(row)

    def _wallpaper_row(self, grp, title, current):
        row = Adw.ActionRow()
        row.set_title(title)
        lbl = Gtk.Label(label=os.path.basename(current) or "—")
        lbl.add_css_class("ngeos-value")
        row.add_suffix(lbl)
        row.set_activatable(True)
        row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
        row.connect("activated", lambda r: self._pick_wallpaper())
        grp.add(row)

    def _display_row(self, grp, output):
        row = Adw.ActionRow()
        cur = output.get("current") or {}
        cur_str = ""
        if isinstance(cur, dict) and cur.get("width"):
            cur_str = f"{cur['width']}x{cur['height']}@{cur.get('refresh', 0):.2f}Hz"
        row.set_title(output["name"])
        row.set_subtitle(cur_str or f"{len(output.get('modes', []))} modes")
        if output.get("modes"):
            combo = Gtk.DropDown.new_from_strings(output["modes"])
            combo.set_valign(Gtk.Align.CENTER)
            combo.connect(
                "notify::selected",
                lambda c, pspec, o=output["name"]: set_display_mode(
                    o, c.get_selected_item().get_string()),
            )
            row.add_suffix(combo)
        grp.add(row)

    def _volume_row(self, grp):
        row = Adw.ActionRow()
        row.set_title("音量" if IS_JA else "Volume")
        box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        box.set_valign(Gtk.Align.CENTER)
        self.vol_lbl = Gtk.Label(label=f"{get_volume()}%")
        self.vol_lbl.add_css_class("ngeos-value")
        btn_m = Gtk.Button(label="−")
        btn_m.add_css_class("ngeos-vol-btn")
        btn_m.connect("clicked", lambda b: self._change_volume(-5))
        btn_p = Gtk.Button(label="+")
        btn_p.add_css_class("ngeos-vol-btn")
        btn_p.connect("clicked", lambda b: self._change_volume(+5))
        box.append(btn_m)
        box.append(self.vol_lbl)
        box.append(btn_p)
        row.add_suffix(box)
        grp.add(row)

    def _sink_selector_row(self, grp):
        sinks = audio_sinks()
        if not sinks:
            return
        row = Adw.ActionRow()
        row.set_title("出力デバイス" if IS_JA else "Output Device")
        combo = Gtk.DropDown.new_from_strings([s["name"] for s in sinks])
        combo.set_valign(Gtk.Align.CENTER)
        combo.connect(
            "notify::selected",
            lambda c, pspec: set_default_sink(sinks[c.get_selected()]["name"]),
        )
        row.add_suffix(combo)
        grp.add(row)

    def _change_volume(self, delta):
        cur = get_volume()
        new = max(0, min(100, cur + delta))
        set_volume(new)
        self.vol_lbl.set_text(f"{new}%")

    # ------------------------------------------------------------------
    # トグル / コールバック
    # ------------------------------------------------------------------
    def _toggle_wifi(self, sw, _pspec):
        state = "on" if sw.get_active() else "off"
        run_async(["nmcli", "radio", "wifi", state])

    def _toggle_bt(self, sw, _pspec):
        action = "enable" if sw.get_active() else "disable"
        p = pkexec_run(["systemctl", action, "--now", "bluetooth"], self._toast)
        if p:
            self._toast(
                "Bluetooth を変更しています…" if IS_JA
                else "Changing Bluetooth…"
            )

    def _toggle_glass(self, sw, _pspec):
        gtk4_dir = os.path.expanduser("~/.config/gtk-4.0")
        gtk_css = os.path.join(gtk4_dir, "gtk.css")
        os.makedirs(gtk4_dir, exist_ok=True)
        line = f'@import url("{THEME_CSS}");\n'
        try:
            if sw.get_active():
                with open(gtk_css, "w") as f:
                    f.write(line)
            else:
                if os.path.exists(gtk_css):
                    with open(gtk_css) as f:
                        lines = [l for l in f if "liquid-glass" not in l]
                    with open(gtk_css, "w") as f:
                        f.writelines(lines)
        except Exception as e:
            self._toast(f"エラー: {e}")

    def _get_mode_index(self):
        mode = read_theme_cfg().get("MODE", "auto")
        return {"light": 0, "dark": 1, "auto": 2}.get(mode, 2)

    def _on_mode_changed(self, idx):
        write_theme_cfg("MODE", ["light", "dark", "auto"][idx])

    def _on_accent_changed(self, rgba):
        hex_color = "#{:02x}{:02x}{:02x}".format(
            int(rgba.red * 255),
            int(rgba.green * 255),
            int(rgba.blue * 255),
        )
        write_theme_cfg("ACCENT", hex_color)
        gtk4_dir = os.path.expanduser("~/.config/gtk-4.0")
        os.makedirs(gtk4_dir, exist_ok=True)
        try:
            with open(os.path.join(gtk4_dir, "ngeos-accent.css"), "w") as f:
                f.write(
                    f"@define-color accent_color {hex_color};\n"
                    f"@define-color accent_bg_color {hex_color};\n"
                    f"@define-color accent_fg_color #ffffff;\n"
                )
        except Exception:
            pass

    def _glass_enabled(self):
        try:
            with open(os.path.expanduser("~/.config/gtk-4.0/gtk.css")) as f:
                return "liquid-glass" in f.read()
        except Exception:
            return False

    def _save_notif(self, key, value):
        cfg = load_json(NOTIF_CFG, {})
        cfg[key] = value
        if not save_json(NOTIF_CFG, cfg):
            self._toast("通知設定を保存できませんでした")

    def _on_system_language_changed(self, idx):
        new_lang = "ja_JP.UTF-8" if idx == 0 else "en_US.UTF-8"
        keymap = "jp106" if idx == 0 else "us"

        dlg = Adw.MessageDialog(
            transient_for=self,
            heading="システム言語を変更" if IS_JA else "Change System Language",
            body=(
                f"システム言語を「{new_lang}」に変更します。\n"
                "次回ログイン時から反映されます。"
                if IS_JA else
                f"Change system language to '{new_lang}'.\n"
                "Applied from next login."
            ),
        )
        dlg.add_response("cancel", "キャンセル" if IS_JA else "Cancel")
        dlg.add_response("ok", "変更" if IS_JA else "Change")
        dlg.set_response_appearance("ok", Adw.ResponseAppearance.SUGGESTED)
        dlg.connect(
            "response",
            lambda d, r, lang=new_lang, km=keymap:
            self._apply_system_language(r, lang, km),
        )
        dlg.present()

    def _apply_system_language(self, response, lang, keymap):
        if response != "ok":
            return
        script = (
            f"printf 'LANG={lang}\\n' > /etc/locale.conf; "
            f"printf 'KEYMAP={keymap}\\n' > /etc/vconsole.conf"
        )
        p = pkexec_run(["bash", "-c", script], self._toast)
        if p:
            self._toast(
                "システム言語を変更しました（次回ログインで反映）"
                if IS_JA else
                "System language changed (applies from next login)"
            )

    def _toggle_auto_update(self, sw, _pspec):
        if sw.get_active():
            script = r"""
if grep -q '^\[Daemon\]' /etc/rpm-ostreed.conf 2>/dev/null; then
    if grep -q '^AutomaticUpdatePolicy=' /etc/rpm-ostreed.conf; then
        sed -i 's/^AutomaticUpdatePolicy=.*/AutomaticUpdatePolicy=stage/' /etc/rpm-ostreed.conf
    else
        sed -i '/^\[Daemon\]/a AutomaticUpdatePolicy=stage' /etc/rpm-ostreed.conf
    fi
else
    printf '\n[Daemon]\nAutomaticUpdatePolicy=stage\n' >> /etc/rpm-ostreed.conf
fi
rpm-ostree reload
systemctl enable --now rpm-ostreed-automatic.timer
"""
        else:
            script = r"""
sed -i 's/^AutomaticUpdatePolicy=.*/AutomaticUpdatePolicy=none/' /etc/rpm-ostreed.conf 2>/dev/null || true
rpm-ostree reload
systemctl disable --now rpm-ostreed-automatic.timer
"""
        pkexec_run(["bash", "-c", script], self._toast)

    # ------------------------------------------------------------------
    # ダイアログ: Wi-Fi
    # ------------------------------------------------------------------
    def _show_wifi_dialog(self):
        dlg = Adw.Window(transient_for=self, modal=True)
        dlg.set_title("Wi-Fi ネットワーク" if IS_JA else "Wi-Fi Networks")
        dlg.set_default_size(520, 600)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("利用可能なネットワーク" if IS_JA else "Available Networks")
        page.add(grp)

        nets = wifi_scan()
        if not nets:
            row = Adw.ActionRow()
            row.set_title("ネットワークが見つかりません" if IS_JA else "No networks found")
            row.add_prefix(Gtk.Image.new_from_icon_name("network-wireless-offline-symbolic"))
            grp.add(row)
        else:
            for net in nets:
                row = Adw.ActionRow()
                title = net["ssid"]
                if net["active"]:
                    title = "✓ " + title
                row.set_title(title)
                row.set_subtitle(f"{net['signal']}% · {net['security']}")
                row.add_prefix(Gtk.Image.new_from_icon_name(
                    "network-wireless-signal-excellent-symbolic" if int(net["signal"]) >= 60
                    else "network-wireless-signal-good-symbolic" if int(net["signal"]) >= 40
                    else "network-wireless-signal-ok-symbolic"
                ))
                row.set_activatable(True)
                row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
                row.connect(
                    "activated",
                    lambda r, ssid=net["ssid"]: self._connect_wifi(ssid, dlg),
                )
                grp.add(row)

        dlg.present()

    def _connect_wifi(self, ssid, dialog):
        dialog.close()
        # パスワード入力（オープンネットワークの場合はそのまま接続）
        try:
            subprocess.Popen(["nmcli", "device", "wifi", "connect", ssid])
            self._toast(f"{ssid} に接続しています…")
        except Exception as e:
            self._toast(f"接続失敗: {e}")

    # ------------------------------------------------------------------
    # ダイアログ: Bluetooth
    # ------------------------------------------------------------------
    def _show_bluetooth_dialog(self):
        dlg = Adw.Window(transient_for=self, modal=True)
        dlg.set_title("Bluetooth デバイス" if IS_JA else "Bluetooth Devices")
        dlg.set_default_size(520, 520)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("既知のデバイス" if IS_JA else "Known Devices")
        page.add(grp)

        devices = bt_devices()
        if not devices:
            row = Adw.ActionRow()
            row.set_title("デバイスが見つかりません" if IS_JA else "No devices found")
            row.add_prefix(Gtk.Image.new_from_icon_name("bluetooth-disabled-symbolic"))
            grp.add(row)
        else:
            for d in devices:
                row = Adw.ActionRow()
                row.set_title(d["name"])
                row.set_subtitle(d["mac"])
                row.add_prefix(Gtk.Image.new_from_icon_name("bluetooth-symbolic"))
                row.set_activatable(True)
                row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
                row.connect(
                    "activated",
                    lambda r, mac=d["mac"]: self._connect_bt(mac),
                )
                grp.add(row)

        dlg.present()

    def _connect_bt(self, mac):
        try:
            subprocess.Popen(["bluetoothctl", "connect", mac])
            self._toast(f"Bluetooth デバイス {mac} に接続中…")
        except Exception as e:
            self._toast(f"接続失敗: {e}")

    # ------------------------------------------------------------------
    # ダイアログ: イコライザー
    # ------------------------------------------------------------------
    def _show_equalizer_dialog(self):
        dlg = Adw.Window(transient_for=self, modal=True)
        dlg.set_title("イコライザー" if IS_JA else "Equalizer")
        dlg.set_default_size(600, 680)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        # プリセット
        grp = Adw.PreferencesGroup()
        grp.set_title("プリセット" if IS_JA else "Presets")
        page.add(grp)
        for key, lbl_ja, lbl_en in [
            ("flat",   "フラット",     "Flat"),
            ("bass",   "低音ブースト", "Bass Boost"),
            ("vocal",  "ボーカル",     "Vocal"),
            ("cinema", "シネマ",       "Cinema"),
        ]:
            row = Adw.ActionRow()
            row.set_title(lbl_ja if IS_JA else lbl_en)
            row.set_subtitle(", ".join(f"{b}:{v:+.1f}dB" for b, v in EQ_PRESETS[key].items()))
            row.set_activatable(True)
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect(
                "activated",
                lambda r, k=key: self._eq_apply_preset(k, dlg),
            )
            grp.add(row)

        # 帯域スライダー
        grp = Adw.PreferencesGroup()
        grp.set_title("周波数帯域（dB）" if IS_JA else "Frequency Bands (dB)")
        page.add(grp)
        self.eq_scales = {}
        self.eq_labels = {}
        for key, label in EQ_BANDS:
            row = Adw.ActionRow()
            row.set_title(label)
            val = Gtk.Label(label=f"{self.eq_values.get(key, 0.0):+.1f}")
            val.set_width_chars(6)
            val.add_css_class("ngeos-value")
            self.eq_labels[key] = val

            adj = Gtk.Adjustment(
                value=self.eq_values.get(key, 0.0),
                lower=-12.0, upper=12.0,
                step_increment=0.5, page_increment=1.0,
            )
            scale = Gtk.Scale(orientation=Gtk.Orientation.HORIZONTAL, adjustment=adj)
            scale.set_size_request(200, -1)
            scale.set_valign(Gtk.Align.CENTER)
            scale.connect(
                "value-changed",
                lambda s, k=key: self._eq_band_changed(k, s.get_value()),
            )
            self.eq_scales[key] = scale

            row.add_suffix(scale)
            row.add_suffix(val)
            grp.add(row)

        # ボタン
        grp = Adw.PreferencesGroup()
        page.add(grp)
        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        btn_box.set_halign(Gtk.Align.END)
        btn_box.set_margin_top(8)
        btn_box.set_margin_bottom(8)
        btn_box.set_margin_start(18)
        btn_box.set_margin_end(18)

        btn_ee = Gtk.Button(label="EasyEffects")
        btn_ee.connect("clicked", lambda b: safe_popen(["easyeffects"]))
        btn_box.append(btn_ee)

        btn_save = Gtk.Button(label="保存" if IS_JA else "Save")
        btn_save.add_css_class("suggested-action")
        btn_save.add_css_class("pill")
        btn_save.connect("clicked", lambda b: (self._eq_save(), dlg.close()))
        btn_box.append(btn_save)
        grp.add(btn_box)

        dlg.present()

    def _eq_apply_preset(self, key, dialog=None):
        self.eq_preset = key
        for k, v in EQ_PRESETS[key].items():
            self.eq_values[k] = v
            if k in self.eq_scales:
                self.eq_scales[k].set_value(v)
            if k in self.eq_labels:
                self.eq_labels[k].set_label(f"{v:+.1f}")
        self._eq_save()
        if dialog:
            dialog.close()

    def _eq_band_changed(self, key, val):
        rounded = round(val * 2.0) / 2.0
        self.eq_values[key] = rounded
        self.eq_preset = "custom"
        if key in self.eq_labels:
            self.eq_labels[key].set_label(f"{rounded:+.1f}")

    def _eq_save(self):
        if not save_json(EQ_CFG, {"preset": self.eq_preset, "bands": self.eq_values}):
            self._toast("イコライザー設定を保存できませんでした")

    # ------------------------------------------------------------------
    # ダイアログ: タイムゾーン
    # ------------------------------------------------------------------
    def _show_timezone_dialog(self):
        dlg = Adw.Window(transient_for=self, modal=True)
        dlg.set_title("タイムゾーン" if IS_JA else "Timezone")
        dlg.set_default_size(520, 600)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("地域" if IS_JA else "Region")
        page.add(grp)

        timezones = [
            "UTC", "Asia/Tokyo", "Asia/Seoul", "Asia/Shanghai",
            "America/New_York", "America/Chicago", "America/Los_Angeles",
            "Europe/London", "Europe/Berlin", "Europe/Paris",
            "Australia/Sydney",
        ]
        current = get_timezone()
        for tz in timezones:
            row = Adw.ActionRow()
            row.set_title(tz)
            if tz == current:
                row.set_subtitle("現在のタイムゾーン" if IS_JA else "Current timezone")
                row.add_prefix(Gtk.Image.new_from_icon_name("emblem-ok-symbolic"))
            row.set_activatable(True)
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect(
                "activated",
                lambda r, t=tz: self._set_timezone(t, dlg),
            )
            grp.add(row)

        dlg.present()

    def _set_timezone(self, tz, dialog):
        dialog.close()
        p = pkexec_run(
            ["bash", "-c",
             f"timedatectl set-timezone '{tz}' 2>/dev/null || "
             f"(ln -sf /usr/share/zoneinfo/{tz} /etc/localtime && "
             f"echo '{tz}' > /etc/timezone)"],
            self._toast,
        )
        if p:
            self._toast(f"タイムゾーンを {tz} に設定しました")

    # ------------------------------------------------------------------
    # ダイアログ: パスワード変更
    # ------------------------------------------------------------------
    def _show_password_dialog(self):
        dlg = Adw.Window(transient_for=self, modal=True)
        dlg.set_title("パスワードを変更" if IS_JA else "Change Password")
        dlg.set_default_size(480, 380)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("新しいパスワード" if IS_JA else "New Password")
        page.add(grp)

        new_row = Adw.PasswordEntryRow()
        new_row.set_title("新しいパスワード" if IS_JA else "New Password")
        grp.add(new_row)

        confirm_row = Adw.PasswordEntryRow()
        confirm_row.set_title("パスワード（確認）" if IS_JA else "Confirm Password")
        grp.add(confirm_row)

        # ボタン
        grp_btn = Adw.PreferencesGroup()
        page.add(grp_btn)
        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        btn_box.set_halign(Gtk.Align.END)
        btn_box.set_margin_top(8)
        btn_box.set_margin_bottom(8)
        btn_box.set_margin_start(18)
        btn_box.set_margin_end(18)

        btn_cancel = Gtk.Button(label="キャンセル" if IS_JA else "Cancel")
        btn_cancel.connect("clicked", lambda b: dlg.close())
        btn_box.append(btn_cancel)

        btn_ok = Gtk.Button(label="変更" if IS_JA else "Change")
        btn_ok.add_css_class("suggested-action")
        btn_ok.add_css_class("pill")
        btn_ok.connect(
            "clicked",
            lambda b: self._change_password(
                new_row.get_text(), confirm_row.get_text(), dlg
            ),
        )
        btn_box.append(btn_ok)
        grp_btn.add(btn_box)

        dlg.present()

    def _change_password(self, new_pw, confirm_pw, dialog):
        if len(new_pw) < 8:
            self._toast("パスワードは8文字以上にしてください" if IS_JA else "Password must be 8+ chars")
            return
        if new_pw != confirm_pw:
            self._toast("パスワードが一致しません" if IS_JA else "Passwords don't match")
            return
        # chpasswd をpkexec経由で
        import getpass
        username = getpass.getuser()
        try:
            p = subprocess.Popen(
                ["pkexec", "bash", "-c",
                 f"echo '{username}:{new_pw}' | chpasswd"],
                stdout=subprocess.PIPE, stderr=subprocess.PIPE, text=True,
            )
            dialog.close()
            self._toast("パスワードを変更しました" if IS_JA else "Password changed")
        except Exception as e:
            self._toast(f"エラー: {e}")

    # ------------------------------------------------------------------
    # ダイアログ: アプリ一覧
    # ------------------------------------------------------------------
    def _show_apps_dialog(self):
        dlg = Adw.Window(transient_for=self, modal=True)
        dlg.set_title("アプリ一覧" if IS_JA else "Applications")
        dlg.set_default_size(600, 640)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("Flatpak アプリ" if IS_JA else "Flatpak Applications")
        page.add(grp)

        apps = list_flatpaks()
        if not apps:
            row = Adw.ActionRow()
            row.set_title("Flatpak アプリなし" if IS_JA else "No Flatpak apps")
            grp.add(row)
        else:
            for app in apps:
                row = Adw.ActionRow()
                row.set_title(app["name"])
                row.set_subtitle(app["id"])
                row.add_prefix(Gtk.Image.new_from_icon_name("application-x-executable-symbolic"))
                btn = Gtk.Button(label="削除" if IS_JA else "Remove")
                btn.add_css_class("destructive-action")
                btn.set_valign(Gtk.Align.CENTER)
                btn.connect(
                    "clicked",
                    lambda b, app_id=app["id"], d=dlg:
                    self._uninstall_flatpak(app_id, d),
                )
                row.add_suffix(btn)
                grp.add(row)

        dlg.present()

    def _uninstall_flatpak(self, app_id, dialog):
        dialog.close()
        try:
            subprocess.Popen(["flatpak", "uninstall", "-y", app_id])
            self._toast(f"{app_id} をアンインストール中…")
        except Exception as e:
            self._toast(f"エラー: {e}")

    # ------------------------------------------------------------------
    # ダイアログ: デフォルトアプリ
    # ------------------------------------------------------------------
    def _show_default_apps_dialog(self):
        dlg = Adw.Window(transient_for=self, modal=True)
        dlg.set_title("デフォルトアプリ" if IS_JA else "Default Apps")
        dlg.set_default_size(600, 600)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("カテゴリ" if IS_JA else "Categories")
        page.add(grp)

        mimes = [
            ("Web", "x-scheme-handler/http"),
            ("メール" if IS_JA else "Mail", "x-scheme-handler/mailto"),
            ("画像" if IS_JA else "Image", "image/png"),
            ("動画" if IS_JA else "Video", "video/mp4"),
            ("PDF", "application/pdf"),
            ("テキスト" if IS_JA else "Text", "text/plain"),
        ]
        for label, mime in mimes:
            cur = run(f"xdg-mime query default {mime}", "")
            row = Adw.ActionRow()
            row.set_title(label)
            row.set_subtitle(cur or ("未設定" if IS_JA else "Not set"))
            grp.add(row)

        dlg.present()

    # ------------------------------------------------------------------
    # ダイアログ: バージョン情報
    # ------------------------------------------------------------------
    def _show_about_dialog(self):
        v = get_version_info()
        dlg = Adw.AboutWindow(transient_for=self)
        dlg.set_application_name("NgeOS")
        dlg.set_application_icon("computer-symbolic")
        dlg.set_version(f"{v['version']} ({v['codename']})")
        dlg.set_developer_name("NgeOS Project")
        dlg.set_comments(
            "次世代のイミュータブル OS" if IS_JA
            else "Next-generation Immutable OS"
        )
        dlg.set_license_type(Gtk.License.GPL_3_0)
        dlg.add_credit_section(
            "システム" if IS_JA else "System",
            [
                f"Base: {v['base']}",
                f"Desktop: {v['desktop']}",
                f"Kernel: {v['kernel']}",
                f"Architecture: {v['arch']}",
            ],
        )
        dlg.present()

    # ------------------------------------------------------------------
    # ダイアログ: システム情報
    # ------------------------------------------------------------------
    def _show_sysinfo_dialog(self):
        info = collect_system_info()

        dlg = Adw.Window(transient_for=self, modal=True)
        dlg.set_title("システム情報" if IS_JA else "System Information")
        dlg.set_default_size(860, 820)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        sections = [
            ("OS / システム" if IS_JA else "OS / System", [
                ("OS 名", "OS Name", info["os_name"]),
                ("バージョン", "Version", info["os_version"]),
                ("カーネル", "Kernel", info["kernel"]),
                ("アーキテクチャ", "Architecture", info["arch"]),
                ("ホスト名", "Hostname", info["hostname"]),
                ("起動時刻", "Boot Time", info["boot_time"]),
                ("稼働時間", "Uptime", info["uptime"]),
                ("ロケール", "Locale", info["locale"]),
                ("デスクトップ", "Desktop", info["desktop"]),
                ("セッション", "Session", info["session"]),
            ]),
            ("プロセッサ / メモリ" if IS_JA else "Processor / Memory", [
                ("CPU", "CPU", info["cpu_model"]),
                ("コア数", "Cores", info["cpu_cores"]),
                ("メモリ", "Memory", info["mem_total"]),
            ]),
            ("マザーボード / BIOS" if IS_JA else "Motherboard / BIOS", [
                ("製品名", "Product", info["product"]),
                ("マザーボード", "Motherboard", info["board"]),
                ("BIOS", "BIOS", info["bios"]),
            ]),
            ("GPU / ストレージ" if IS_JA else "GPU / Storage", [
                ("GPU", "GPU", info["gpu"]),
                ("ストレージ", "Storage", info["storage"]),
            ]),
            ("ネットワーク" if IS_JA else "Network", [
                ("IP アドレス", "IP Address", info["ip"]),
                ("ゲートウェイ", "Gateway", info["gateway"]),
                ("DNS", "DNS", info["dns"]),
            ]),
            ("デプロイ" if IS_JA else "Deployment", [
                ("rpm-ostree / bootc", "rpm-ostree / bootc", info["deployment"]),
            ]),
        ]

        for sec_title, rows in sections:
            grp = Adw.PreferencesGroup()
            grp.set_title(sec_title)
            page.add(grp)
            for ja, en, value in rows:
                row = Adw.ActionRow()
                row.set_title(ja if IS_JA else en)
                val = Gtk.Label(label=value or "unknown")
                val.set_selectable(True)
                val.set_wrap(True)
                val.set_xalign(1.0)
                val.set_max_width_chars(60)
                val.add_css_class("ngeos-value")
                row.add_suffix(val)
                grp.add(row)

        # コピーボタン
        grp = Adw.PreferencesGroup()
        page.add(grp)
        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        btn_box.set_halign(Gtk.Align.END)
        btn_box.set_margin_top(8)
        btn_box.set_margin_bottom(8)
        btn_box.set_margin_start(18)
        btn_box.set_margin_end(18)

        def copy_all():
            lines = []
            for sec, rows in sections:
                lines.append(f"[{sec}]")
                for ja, en, value in rows:
                    lines.append(f"{ja if IS_JA else en}: {value}")
                lines.append("")
            try:
                subprocess.run(
                    ["wl-copy"],
                    input="\n".join(lines),
                    text=True, check=False, timeout=2,
                )
                self._toast("システム情報をコピーしました")
            except Exception:
                self._toast("コピーに失敗しました")

        btn_copy = Gtk.Button(label="コピー" if IS_JA else "Copy")
        btn_copy.connect("clicked", lambda b: copy_all())
        btn_box.append(btn_copy)

        btn_close = Gtk.Button(label="閉じる" if IS_JA else "Close")
        btn_close.add_css_class("suggested-action")
        btn_close.add_css_class("pill")
        btn_close.connect("clicked", lambda b: dlg.close())
        btn_box.append(btn_close)
        grp.add(btn_box)

        dlg.present()

    # ------------------------------------------------------------------
    # 壁紙選択
    # ------------------------------------------------------------------
    def _pick_wallpaper(self):
        dialog = Gtk.FileDialog()
        dialog.set_title("壁紙を選択" if IS_JA else "Select Wallpaper")
        filt = Gtk.FileFilter()
        filt.set_name("画像" if IS_JA else "Images")
        filt.add_mime_type("image/*")
        dialog.set_default_filter(filt)
        dialog.open(self, None, self._on_wallpaper_picked)

    def _on_wallpaper_picked(self, dialog, result):
        try:
            file = dialog.open_finish(result)
            if not file:
                return
            path = file.get_path()
            write_theme_cfg("WALLPAPER", path)
            cosmic_bg = os.path.expanduser(
                "~/.config/cosmic/com.system76.CosmicBackground/v1/all"
            )
            os.makedirs(os.path.dirname(cosmic_bg), exist_ok=True)
            with open(cosmic_bg, "w") as f:
                f.write(
                    "(\n"
                    '    output: "all",\n'
                    f'    source: Path("{path}"),\n'
                    "    filter_by_theme: true,\n"
                    "    rotation_frequency: 300,\n"
                    "    filter_method: Lanczos,\n"
                    "    scaling_mode: Zoom,\n"
                    "    sampling_method: Alphanumeric,\n"
                    ")\n"
                )
            self._toast("壁紙を変更しました")
        except Exception as e:
            self._toast(f"エラー: {e}")

    # ------------------------------------------------------------------
    # Wine操作
    # ------------------------------------------------------------------
    def _run_wine_jp_setup(self):
        try:
            subprocess.Popen(["/usr/local/bin/ngeos-wine-jp-setup"])
            self._toast("Wine 日本語フォントセットアップを実行中…")
        except Exception as e:
            self._toast(f"エラー: {e}")

    def _open_wine_cmd(self):
        try:
            subprocess.Popen(["cosmic-term", "-e", "wine", "cmd"])
        except Exception as e:
            self._toast(f"エラー: {e}")

    # ------------------------------------------------------------------
    # CSS
    # ------------------------------------------------------------------
    def _load_css(self):
        if not os.path.exists(THEME_CSS):
            return
        try:
            provider = Gtk.CssProvider()
            provider.load_from_path(THEME_CSS)
            Gtk.StyleContext.add_provider_for_display(
                Gdk.Display.get_default(),
                provider,
                Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
            )
        except Exception:
            pass


# ============================================================================
# App
# ============================================================================
class ControlPanelApp(Adw.Application):
    def __init__(self):
        super().__init__(
            application_id="org.ngeos.ControlPanel",
            flags=Gio.ApplicationFlags.FLAGS_NONE,
        )

    def do_activate(self):
        win = self.props.active_window or ControlPanelWindow(application=self)
        win.present()


if __name__ == "__main__":
    ControlPanelApp().run(None)
PYEOF

chmod +x /usr/local/bin/ngeos-control-panel

cat > /usr/share/applications/org.ngeos.ControlPanel.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS
Name[ja]=NgeOS
Comment=System settings for NgeOS
Comment[ja]=NgeOS のシステム設定
Exec=/usr/local/bin/ngeos-control-panel
Icon=preferences-system
Terminal=false
Type=Application
Categories=System;Settings;
EOF

update-desktop-database /usr/share/applications 2>/dev/null || true
