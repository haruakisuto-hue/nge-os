#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/lib/ngeos/panel/performance.py
"""パフォーマンス — 電源プロファイル・CPU・温度・負荷"""
import os
import shutil
import subprocess
import threading
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, GLib

from panel.common import BasePage, IS_JA, run, run_async, pkexec_run


def _dbus_get_power_profile():
    """power-profiles-daemon / tuned-ppd から D-Bus で現在のプロファイルを取得"""
    commands = (
        ["busctl", "get-property", "net.hadess.PowerProfiles",
         "/net/hadess/PowerProfiles", "net.hadess.PowerProfiles",
         "ActiveProfile"],
        ["gdbus", "call", "--system", "--dest", "net.hadess.PowerProfiles",
         "--object-path", "/net/hadess/PowerProfiles",
         "--method", "org.freedesktop.DBus.Properties.Get",
         "net.hadess.PowerProfiles", "ActiveProfile"],
    )
    for cmd in commands:
        if not shutil.which(cmd[0]):
            continue
        try:
            r = subprocess.run(cmd, capture_output=True, text=True, timeout=5)
        except Exception:
            continue
        if r.returncode != 0:
            continue
        out = (r.stdout or "").strip()
        for name in ("power-saver", "balanced", "performance"):
            if name in out:
                return name
    return None


def get_power_profile():
    """現在の電源プロファイル"""
    if shutil.which("powerprofilesctl"):
        out = run("powerprofilesctl get 2>/dev/null", "").strip()
        if out:
            return out
    dbus = _dbus_get_power_profile()
    if dbus:
        return dbus
    if shutil.which("tuned-adm"):
        out = run("tuned-adm active 2>/dev/null", "")
        if "powersave" in out:
            return "power-saver"
        if "throughput-performance" in out or "performance" in out:
            return "performance"
        if "balanced" in out:
            return "balanced"
    return "balanced"


def power_profiles_available():
    """電源プロファイルを操作できるサービスがあるか"""
    if shutil.which("powerprofilesctl") or shutil.which("tuned-adm"):
        return True
    if _dbus_get_power_profile():
        return True
    for path in (
        "/usr/lib/systemd/system/tuned-ppd.service",
        "/usr/lib/systemd/system/power-profiles-daemon.service",
        "/etc/systemd/system/tuned-ppd.service",
        "/etc/systemd/system/power-profiles-daemon.service",
    ):
        if os.path.exists(path):
            return True
    return False


def list_power_profiles():
    """利用可能な電源プロファイル"""
    if shutil.which("powerprofilesctl"):
        out = run("powerprofilesctl list 2>/dev/null", "")
        profiles = []
        for line in out.splitlines():
            stripped = line.strip()
            if stripped.endswith(":") and not stripped.startswith("*"):
                profiles.append(stripped[:-1].strip())
            elif stripped.startswith("*") and stripped.endswith(":"):
                profiles.append(stripped[1:].strip()[:-1].strip())
        if profiles:
            return profiles
    return ["power-saver", "balanced", "performance"]


def get_cpu_info():
    """CPU 情報"""
    model = run("grep -m1 'model name' /proc/cpuinfo | cut -d: -f2", "unknown").strip()
    cores = run("nproc", "?")
    freq = run("lscpu | awk -F: '/CPU MHz/{print $2; exit}'", "").strip()
    governor = run("cat /sys/devices/system/cpu/cpu0/cpufreq/scaling_governor 2>/dev/null", "unknown")
    return {
        "model": model,
        "cores": cores,
        "freq": freq,
        "governor": governor,
    }


def get_cpu_usage():
    """CPU 使用率（1秒サンプリング）"""
    try:
        with open("/proc/stat") as f:
            line = f.readline()
        parts = line.split()[1:]
        total1 = sum(int(p) for p in parts)
        idle1 = int(parts[3])
        import time
        time.sleep(0.5)
        with open("/proc/stat") as f:
            line = f.readline()
        parts = line.split()[1:]
        total2 = sum(int(p) for p in parts)
        idle2 = int(parts[3])
        dt = total2 - total1
        di = idle2 - idle1
        if dt > 0:
            return round((1 - di / dt) * 100, 1)
    except Exception:
        pass
    return 0.0


def get_memory_info():
    """メモリ情報"""
    out = run("free -b | awk '/^Mem:/{print $2, $3, $7}'", "")
    parts = out.split()
    if len(parts) >= 3:
        total = int(parts[0])
        used = int(parts[1])
        avail = int(parts[2])
        return {
            "total_gb": round(total / (1024**3), 1),
            "used_gb": round(used / (1024**3), 1),
            "avail_gb": round(avail / (1024**3), 1),
            "percent": round(used / total * 100, 1) if total else 0,
        }
    return {"total_gb": 0, "used_gb": 0, "avail_gb": 0, "percent": 0}


def get_temperatures():
    """温度情報（hwmon + thermal_zone）"""
    temps = []
    # thermal_zone
    for zone in sorted(os.listdir("/sys/class/thermal") if os.path.isdir("/sys/class/thermal") else []):
        if not zone.startswith("thermal_zone"):
            continue
        try:
            with open(f"/sys/class/thermal/{zone}/temp") as f:
                temp = int(f.read().strip()) / 1000.0
            with open(f"/sys/class/thermal/{zone}/type") as f:
                zone_type = f.read().strip()
            temps.append({"name": zone_type, "temp": temp})
        except Exception:
            pass
    # hwmon（CPU温度）
    if os.path.isdir("/sys/class/hwmon"):
        for hw in sorted(os.listdir("/sys/class/hwmon")):
            base = f"/sys/class/hwmon/{hw}"
            try:
                with open(f"{base}/name") as f:
                    name = f.read().strip()
                if name in ("coretemp", "k10temp", "zenpower"):
                    for f_file in os.listdir(base):
                        if f_file.startswith("temp") and f_file.endswith("_input"):
                            try:
                                with open(f"{base}/{f_file}") as tf:
                                    temp = int(tf.read().strip()) / 1000.0
                                label_path = f"{base}/{f_file.replace('_input', '_label')}"
                                label = name
                                if os.path.exists(label_path):
                                    with open(label_path) as lf:
                                        label = lf.read().strip()
                                temps.append({"name": label, "temp": temp})
                            except Exception:
                                pass
            except Exception:
                pass
    return temps[:4]


def get_gpu_info():
    """GPU 情報"""
    out = run("lspci 2>/dev/null | grep -Ei 'vga|3d|display' | cut -d: -f3 | sed 's/^ //'", "")
    return out or "unknown"


class PerformancePage(BasePage):
    TITLE = "Performance"
    TITLE_JA = "パフォーマンス"

    def build(self):
        self._build_power()
        self._build_cpu()
        self._build_memory()
        self._build_temperature()
        self._build_gpu()

        # ライブ更新
        GLib.timeout_add_seconds(3, self._refresh_live_values)

    # ==================================================================
    # 電源プロファイル
    # ==================================================================
    def _build_power(self):
        self.heading("電源プロファイル" if IS_JA else "Power profile")
        grp = self.group()
        grp.set_description(
            "パフォーマンス / バランス / 省電力" if IS_JA
            else "Performance / Balanced / Power saver"
        )

        current = get_power_profile()

        if not power_profiles_available():
            row = Adw.ActionRow()
            row.set_title("電源管理サービスが見つかりません" if IS_JA
                          else "Power management service not found")
            row.set_subtitle("sudo dnf install tuned-ppd" if IS_JA
                             else "sudo dnf install tuned-ppd")
            row.add_prefix(Gtk.Image.new_from_icon_name("dialog-warning-symbolic"))
            grp.add(row)
            return

        profiles = [
            ("power-saver", "省電力" if IS_JA else "Power saver"),
            ("balanced",    "バランス" if IS_JA else "Balanced"),
            ("performance", "パフォーマンス" if IS_JA else "Performance"),
        ]

        for key, label in profiles:
            row = Adw.ActionRow()
            row.set_title(label)
            row.set_subtitle(key)
            if key == current:
                row.add_suffix(Gtk.Image.new_from_icon_name("emblem-ok-symbolic"))
                row.add_prefix(Gtk.Image.new_from_icon_name("emblem-ok-symbolic"))
            row.set_activatable(True)
            row.connect("activated", lambda r, k=key: self._set_power(k))
            grp.add(row)

    def _set_power(self, profile):
        commands = []
        ppdctl = shutil.which("powerprofilesctl")
        if ppdctl:
            commands.append(["pkexec", ppdctl, "set", profile])
        # power-profiles-daemon と tuned-ppd の両方が使える D-Bus API
        set_args = ["busctl", "set-property", "net.hadess.PowerProfiles",
                    "/net/hadess/PowerProfiles", "net.hadess.PowerProfiles",
                    "ActiveProfile", "s", profile]
        commands.append(set_args)
        commands.append(["pkexec"] + set_args)

        err = ""
        for cmd in commands:
            if not shutil.which(cmd[0]):
                continue
            try:
                r = subprocess.run(cmd, capture_output=True, text=True, timeout=20)
            except Exception as e:
                err = str(e)
                continue
            if r.returncode == 0:
                self.toast(f"電源プロファイルを {profile} に変更" if IS_JA
                           else f"Power profile set to {profile}")
                GLib.timeout_add(500, self._reload_page)
                return
            err = (r.stderr or r.stdout or "").strip()[:80]

        # TuneD 直接操作へのフォールバック
        tuned = shutil.which("tuned-adm")
        if tuned:
            tuned_profile = {
                "power-saver": "powersave",
                "balanced": "balanced",
                "performance": "throughput-performance",
            }.get(profile, profile)
            try:
                r = subprocess.run(["pkexec", tuned, "profile", tuned_profile],
                                   capture_output=True, text=True, timeout=20)
                if r.returncode == 0:
                    self.toast(f"電源プロファイルを {profile} に変更" if IS_JA
                               else f"Power profile set to {profile}")
                    GLib.timeout_add(500, self._reload_page)
                    return
                err = (r.stderr or r.stdout or "").strip()[:80]
            except Exception as e:
                err = str(e)

        self.toast(f"エラー: {err}" if err
                   else ("電源プロファイルを変更できません" if IS_JA
                         else "Could not change power profile"))

    # ==================================================================
    # CPU
    # ==================================================================
    def _build_cpu(self):
        self.heading("CPU")
        grp = self.group()

        info = get_cpu_info()
        self.info_row(grp, "モデル" if IS_JA else "Model", info["model"])
        self.info_row(grp, "コア数" if IS_JA else "Cores", info["cores"])
        self.info_row(grp, "ガバナ" if IS_JA else "Governor", info["governor"])

        # 使用率（ライブ）
        usage_row = Adw.ActionRow()
        usage_row.set_title("使用率" if IS_JA else "Usage")
        self.cpu_usage_lbl = Gtk.Label(label="—")
        self.cpu_usage_lbl.add_css_class("ngeos-value")
        usage_row.add_suffix(self.cpu_usage_lbl)
        grp.add(usage_row)

        # 進捗バー
        self.cpu_bar = Gtk.ProgressBar()
        self.cpu_bar.set_margin_top(4)
        self.cpu_bar.set_margin_bottom(4)
        self.cpu_bar.set_margin_start(18)
        self.cpu_bar.set_margin_end(18)
        self.cpu_bar.set_show_text(True)
        self.cpu_bar.set_text("—")
        grp.add(self.cpu_bar)

    # ==================================================================
    # メモリ
    # ==================================================================
    def _build_memory(self):
        self.heading("メモリ" if IS_JA else "Memory")
        grp = self.group()

        mem = get_memory_info()
        self.info_row(grp, "合計" if IS_JA else "Total", f"{mem['total_gb']} GB")
        self.info_row(grp, "使用中" if IS_JA else "Used", f"{mem['used_gb']} GB")
        self.info_row(grp, "空き" if IS_JA else "Available", f"{mem['avail_gb']} GB")

        mem_row = Adw.ActionRow()
        mem_row.set_title("使用率" if IS_JA else "Usage")
        self.mem_lbl = Gtk.Label(label=f"{mem['percent']}%")
        self.mem_lbl.add_css_class("ngeos-value")
        mem_row.add_suffix(self.mem_lbl)
        grp.add(mem_row)

        self.mem_bar = Gtk.ProgressBar()
        self.mem_bar.set_margin_top(4)
        self.mem_bar.set_margin_bottom(4)
        self.mem_bar.set_margin_start(18)
        self.mem_bar.set_margin_end(18)
        self.mem_bar.set_fraction(mem["percent"] / 100)
        self.mem_bar.set_show_text(True)
        self.mem_bar.set_text(f"{mem['percent']}%")
        grp.add(self.mem_bar)

    # ==================================================================
    # 温度
    # ==================================================================
    def _build_temperature(self):
        self.heading("温度" if IS_JA else "Temperature")
        self.temp_grp = self.group()

        self.temp_rows = {}
        self._populate_temperatures()

    def _populate_temperatures(self):
        for child in list(self.temp_grp):
            self.temp_grp.remove(child)

        temps = get_temperatures()
        if not temps:
            row = Adw.ActionRow()
            row.set_title("温度センサー未検出" if IS_JA
                          else "No temperature sensors")
            self.temp_grp.add(row)
            return

        for t in temps:
            row = Adw.ActionRow()
            row.set_title(t["name"])
            lbl = Gtk.Label(label=f"{t['temp']:.1f}°C")
            lbl.add_css_class("ngeos-value")
            row.add_suffix(lbl)
            self.temp_grp.add(row)
            self.temp_rows[t["name"]] = lbl

    # ==================================================================
    # GPU
    # ==================================================================
    def _build_gpu(self):
        self.heading("GPU")
        grp = self.group()

        gpu = get_gpu_info()
        self.info_row(grp, "GPU", gpu)

    # ==================================================================
    # ライブ更新
    # ==================================================================
    def _refresh_live_values(self):
        try:
            # CPU
            def cpu_worker():
                usage = get_cpu_usage()
                GLib.idle_add(self._set_cpu_usage, usage)
            threading.Thread(target=cpu_worker, daemon=True).start()

            # メモリ
            mem = get_memory_info()
            self.mem_lbl.set_text(f"{mem['percent']}%")
            self.mem_bar.set_fraction(mem["percent"] / 100)
            self.mem_bar.set_text(f"{mem['percent']}%")

            # 温度
            temps = get_temperatures()
            for t in temps:
                if t["name"] in self.temp_rows:
                    self.temp_rows[t["name"]].set_text(f"{t['temp']:.1f}°C")
        except Exception:
            pass
        return True

    def _set_cpu_usage(self, usage):
        self.cpu_usage_lbl.set_text(f"{usage}%")
        self.cpu_bar.set_fraction(usage / 100)
        self.cpu_bar.set_text(f"{usage}%")

    def _reload_page(self):
        try:
            self.window.nav_view.pop()
            self.window._select_group("performance")
        except Exception:
            pass
        return False
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/performance.py || \
    echo "[ERROR] performance.py 構文エラー"

# common.py に performance が登録されていなければ追加
python3 << 'PATCH_EOF'
path = "/usr/lib/ngeos/panel/common.py"
with open(path) as f:
    content = f.read()

# PAGES に追加
if '("performance",' not in content:
    content = content.replace(
        '("system",         "system"),',
        '("system",         "system"),\n        ("performance",    "performance"),'
    )

# GROUPS に追加
if '("performance",' not in content.split("GROUPS = [")[1].split("]")[0]:
    content = content.replace(
        '("system",         "システム",           "System"),',
        '("system",         "システム",           "System"),\n        ("performance",    "パフォーマンス",      "Performance"),'
    )

# ICONS に追加
if '"performance":' not in content.split("ICONS = {")[1].split("}")[0]:
    content = content.replace(
        '"system":         "emblem-system-symbolic",',
        '"system":         "emblem-system-symbolic",\n        "performance":    "utilities-system-monitor-symbolic",'
    )

with open(path, "w") as f:
    f.write(content)
print("[OK] performance page registered")
PATCH_EOF

python3 -m py_compile /usr/lib/ngeos/panel/common.py || \
    echo "[ERROR] common.py 構文エラー"

# power-profiles-daemon が入っていなければ tuned-ppd を入れる
dnf5 install -y --skip-broken tuned-ppd 2>/dev/null || true

echo "=== 47-performance-page.sh done ==="
