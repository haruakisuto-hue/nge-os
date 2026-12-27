#!/bin/bash
set -euo pipefail

dnf5 install -y --skip-broken pciutils usbutils lshw dmidecode iproute util-linux 2>/dev/null || \
    echo "[WARN] システム情報ツールの一部を導入できません"

cat << 'PYEOF' > /usr/local/bin/ngeos-msinfo
#!/usr/bin/env python3
import os, shutil, subprocess, platform, sys
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA

def read_first(path, default=""):
    try:
        with open(path, "r", encoding="utf-8", errors="ignore") as f:
            return f.readline().strip()
    except Exception:
        return default

def run(cmd, default=""):
    try:
        r = subprocess.run(cmd, shell=True, capture_output=True, text=True, timeout=3)
        out = r.stdout.strip()
        return out if out else default
    except Exception:
        return default

def get_system_locale():
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            for line in f:
                if line.startswith("LANG="):
                    return line.strip().split("=", 1)[1].strip('"')
    except Exception:
        pass
    return os.environ.get("LANG", "unknown")

def get_deployment_info():
    if shutil.which("rpm-ostree"):
        return run("rpm-ostree status 2>/dev/null | head -n 5", "unknown")
    if shutil.which("bootc"):
        return run("bootc status 2>/dev/null | head -n 5", "unknown")
    return "unknown"

def collect_info():
    info = {}
    ngeos_ver = "unknown"
    if os.path.exists("/etc/ngeos-version"):
        ngeos_ver = read_first("/etc/ngeos-version")
    info["os_name"] = "NgeOS"
    info["os_version"] = ngeos_ver
    info["kernel"] = platform.release()
    info["arch"] = platform.machine()
    info["hostname"] = platform.node()
    info["uptime"] = run("uptime -p", "unknown")
    info["boot_time"] = run("uptime -s", "unknown")
    info["cpu_model"] = run("grep -m1 'model name' /proc/cpuinfo | cut -d: -f2", "unknown").strip()
    info["cpu_cores"] = str(os.cpu_count() or "?")
    info["mem_total"] = run("free -h | awk '/^Mem:/{print $2\" total / \"$3\" used / \"$7\" available\"}'", "unknown")
    info["product"] = run("cat /sys/class/dmi/id/product_name 2>/dev/null", "unknown")
    info["board_vendor"] = run("cat /sys/class/dmi/id/board_vendor 2>/dev/null", "unknown")
    info["board_name"] = run("cat /sys/class/dmi/id/board_name 2>/dev/null", "unknown")
    info["bios_vendor"] = run("cat /sys/class/dmi/id/bios_vendor 2>/dev/null", "unknown")
    info["bios_version"] = run("cat /sys/class/dmi/id/bios_version 2>/dev/null", "unknown")
    info["gpu"] = run("lspci 2>/dev/null | grep -Ei 'vga|3d|display' | cut -d: -f3 | sed 's/^ //'", "unknown")
    info["storage"] = run("lsblk -d -o NAME,SIZE,MODEL 2>/dev/null | tail -n +2", "")
    info["ip"] = run("ip -br addr show scope global | awk '{print $1\": \"$3}'", "unknown")
    info["gateway"] = run("ip route | awk '/default/{print $3}' | head -1", "unknown")
    info["dns"] = run("resolvectl status 2>/dev/null | awk '/DNS Servers/{getline; print $1; exit}'", "unknown")
    info["desktop"] = os.environ.get("XDG_CURRENT_DESKTOP", "COSMIC")
    info["session_type"] = os.environ.get("XDG_SESSION_TYPE", "wayland")
    info["locale"] = get_system_locale()
    info["deployment"] = get_deployment_info()
    return info

class MsinfoWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS システム情報" if IS_JA else "NgeOS System Information")
        self.set_default_size(900, 720)
        info = collect_info()

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())
        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        # バナー
        banner_grp = Adw.PreferencesGroup()
        page.add(banner_grp)
        banner = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        banner.set_margin_top(14)
        banner.set_margin_bottom(14)
        banner.set_margin_start(18)
        banner.set_margin_end(18)
        title = Gtk.Label()
        title.set_markup(f"<span size='xx-large' weight='bold'>{info['os_name']}</span>")
        title.set_halign(Gtk.Align.START)
        banner.append(title)
        sub = Gtk.Label(label=f"{info['os_version']}  •  {info['kernel']}  •  {info['arch']}")
        sub.add_css_class("dim-label")
        sub.set_halign(Gtk.Align.START)
        banner.append(sub)
        banner_grp.add(banner)

        sections = [
            ("OS / システム" if IS_JA else "OS / System", [
                ("OS 名", "OS Name", info["os_name"]),
                ("NgeOS バージョン", "NgeOS Version", info["os_version"]),
                ("カーネル", "Kernel", info["kernel"]),
                ("アーキテクチャ", "Architecture", info["arch"]),
                ("ホスト名", "Hostname", info["hostname"]),
                ("起動時刻", "Boot Time", info["boot_time"]),
                ("稼働時間", "Uptime", info["uptime"]),
                ("ロケール", "Locale", info["locale"]),
                ("デスクトップ", "Desktop", info["desktop"]),
                ("セッション種別", "Session Type", info["session_type"]),
            ]),
            ("プロセッサ / メモリ" if IS_JA else "Processor / Memory", [
                ("CPU", "CPU", info["cpu_model"]),
                ("コア数", "Cores", info["cpu_cores"]),
                ("メモリ", "Memory", info["mem_total"]),
            ]),
            ("マザーボード / BIOS" if IS_JA else "Motherboard / BIOS", [
                ("製品名", "Product", info["product"]),
                ("マザーボード", "Motherboard", f"{info['board_vendor']} {info['board_name']}".strip()),
                ("BIOS ベンダ", "BIOS Vendor", info["bios_vendor"]),
                ("BIOS バージョン", "BIOS Version", info["bios_version"]),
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
            for ja_lbl, en_lbl, value in rows:
                row = Adw.ActionRow()
                row.set_title(ja_lbl if IS_JA else en_lbl)
                val_lbl = Gtk.Label(label=value or "unknown")
                val_lbl.set_selectable(True)
                val_lbl.set_wrap(True)
                val_lbl.set_xalign(1.0)
                val_lbl.set_max_width_chars(60)
                val_lbl.add_css_class("dim-label")
                row.add_suffix(val_lbl)
                grp.add(row)

        # ボタン
        btn_grp = Adw.PreferencesGroup()
        page.add(btn_grp)
        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        btn_box.set_halign(Gtk.Align.END)
        btn_box.set_margin_top(8)
        btn_box.set_margin_bottom(8)
        btn_box.set_margin_start(18)
        btn_box.set_margin_end(18)

        def copy_all():
            lines = []
            for sec_title, rows in sections:
                lines.append(f"[{sec_title}]")
                for ja_lbl, en_lbl, value in rows:
                    lines.append(f"{ja_lbl if IS_JA else en_lbl}: {value}")
                lines.append("")
            try:
                subprocess.run(["wl-copy"], input="\n".join(lines), text=True, check=False, timeout=2)
            except Exception:
                pass

        btn_copy = Gtk.Button(label="すべてコピー" if IS_JA else "Copy All")
        btn_copy.connect("clicked", lambda b: copy_all())
        btn_box.append(btn_copy)

        btn_close = Gtk.Button(label="閉じる" if IS_JA else "Close")
        btn_close.add_css_class("suggested-action")
        btn_close.add_css_class("pill")
        btn_close.connect("clicked", lambda b: self.close())
        btn_box.append(btn_close)
        btn_grp.add(btn_box)

class MsinfoApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Msinfo", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or MsinfoWindow(application=self)
        win.present()

if __name__ == "__main__":
    MsinfoApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-msinfo

cat > /usr/share/applications/org.ngeos.Msinfo.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS System Information
Name[ja]=NgeOS システム情報 (msinfo32)
Comment=Detailed system information (msinfo32 equivalent)
Comment[ja]=OS・CPU・メモリ・ストレージ・ネットワークの詳細情報を表示します（msinfo32相当）
Exec=/usr/local/bin/ngeos-msinfo
Icon=dialog-information
Terminal=false
Type=Application
Categories=System;Utility;
EOF
