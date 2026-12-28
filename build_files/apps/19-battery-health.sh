#!/bin/bash
set -euo pipefail

dnf5 install -y --skip-broken upower 2>/dev/null || \
    echo "[WARN] upower を導入できません"

cat << 'PYEOF' > /usr/local/bin/ngeos-battery-health
#!/usr/bin/env python3
import os, glob, subprocess, sys
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA

def run_in_term(cmd_str):
    subprocess.Popen(["xfce4-terminal", "-e", "bash", "-c",
                      f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"])

def read_sys_float(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return float(f.read().strip())
    except Exception:
        return None

def read_sys_str(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return f.read().strip()
    except Exception:
        return None

def collect_batteries():
    results = []
    for bat_dir in sorted(glob.glob("/sys/class/power_supply/BAT*")):
        name = os.path.basename(bat_dir)
        status = read_sys_str(os.path.join(bat_dir, "status")) or "Unknown"
        cap_now = read_sys_float(os.path.join(bat_dir, "capacity"))
        cycle_cnt = read_sys_float(os.path.join(bat_dir, "cycle_count"))
        health_pct = None
        full = read_sys_float(os.path.join(bat_dir, "charge_full"))
        design = read_sys_float(os.path.join(bat_dir, "charge_full_design"))
        if not (full and design and design > 0):
            full = read_sys_float(os.path.join(bat_dir, "energy_full"))
            design = read_sys_float(os.path.join(bat_dir, "energy_full_design"))
        if full and design and design > 0:
            health_pct = (full / design) * 100.0
        results.append({
            "name": name, "status": status, "cap_now": cap_now,
            "health_pct": health_pct,
            "cycle_count": int(cycle_cnt) if cycle_cnt is not None else None,
        })
    return results

class BatteryHealthWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS バッテリー健康診断" if IS_JA else "NgeOS Battery Health")
        self.set_default_size(780, 580)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())
        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        bats = collect_batteries()
        grp_bat = Adw.PreferencesGroup()
        grp_bat.set_title("バッテリー健康度" if IS_JA else "Battery Health")
        page.add(grp_bat)

        if not bats:
            row = Adw.ActionRow()
            row.set_title("バッテリーが検出されませんでした" if IS_JA else "No Battery Detected")
            row.set_subtitle("デスクトップPC / VM の可能性があります" if IS_JA else "This may be a desktop PC or VM")
            row.add_prefix(Gtk.Image.new_from_icon_name("battery-missing-symbolic"))
            grp_bat.add(row)
        else:
            for b in bats:
                row = Adw.ActionRow()
                health_str = f"{b['health_pct']:.1f}%" if b["health_pct"] is not None else "N/A"
                cap_str = f"{b['cap_now']:.0f}%" if b["cap_now"] is not None else "N/A"
                cyc_str = str(b["cycle_count"]) if b["cycle_count"] is not None else "N/A"
                row.set_title(f"{b['name']} — 健康度: {health_str}" if IS_JA else f"{b['name']} — Health: {health_str}")
                row.set_subtitle(
                    f"残量: {cap_str} / 状態: {b['status']} / サイクル数: {cyc_str}"
                    if IS_JA else f"Charge: {cap_str} / Status: {b['status']} / Cycles: {cyc_str}")
                row.add_prefix(Gtk.Image.new_from_icon_name("battery-full-symbolic"))
                grp_bat.add(row)

        grp_tools = Adw.PreferencesGroup()
        grp_tools.set_title("詳細診断" if IS_JA else "Detailed Diagnostics")
        page.add(grp_tools)

        row_up = Adw.ActionRow()
        row_up.set_title("UPower 詳細レポートを表示" if IS_JA else "Show UPower Details")
        row_up.set_activatable(True)
        row_up.add_prefix(Gtk.Image.new_from_icon_name("dialog-information-symbolic"))
        row_up.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
        row_up.connect("activated", lambda r: run_in_term(
            "if command -v upower >/dev/null 2>&1; then upower -e | xargs -r -I{} upower -i '{}'; else echo 'upower が見つかりません'; fi"))
        grp_tools.add(row_up)

class BatteryHealthApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.BatteryHealth", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or BatteryHealthWindow(application=self)
        win.present()

if __name__ == "__main__":
    BatteryHealthApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-battery-health

cat > /usr/share/applications/org.ngeos.BatteryHealth.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Battery Health & Lifespan
Name[ja]=NgeOS バッテリー寿命・健康診断
Comment=Check battery health percentage, cycle count, and UPower details
Comment[ja]=バッテリーの健康度（寿命目安）・サイクル数・詳細情報を確認します
Exec=/usr/local/bin/ngeos-battery-health
Icon=battery
Terminal=false
Type=Application
Categories=System;Utility;
EOF
