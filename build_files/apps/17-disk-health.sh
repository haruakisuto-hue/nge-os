#!/bin/bash
set -euo pipefail

dnf5 install -y --skip-broken smartmontools nvme-cli 2>/dev/null || \
    echo "[WARN] smartmontools / nvme-cli を導入できません"

cat << 'PYEOF' > /usr/local/bin/ngeos-disk-health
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

def list_block_devices():
    devs = []
    for pat in ("/dev/nvme[0-9]n[0-9]", "/dev/sd[a-z]", "/dev/vd[a-z]", "/dev/mmcblk[0-9]"):
        devs.extend(sorted(glob.glob(pat)))
    return devs

class DiskHealthWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS ディスク寿命・健康診断" if IS_JA else "NgeOS Disk Health")
        self.set_default_size(780, 580)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())
        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        self.devices = list_block_devices()

        grp_dev = Adw.PreferencesGroup()
        grp_dev.set_title("対象ストレージデバイス" if IS_JA else "Target Storage")
        page.add(grp_dev)

        self.dev_combo = Adw.ComboRow()
        self.dev_combo.set_title("ドライブ選択" if IS_JA else "Select Drive")
        if self.devices:
            self.dev_combo.set_model(Gtk.StringList.new(self.devices))
        else:
            self.dev_combo.set_model(Gtk.StringList.new(["/dev/nvme0n1"]))
        self.dev_combo.set_selected(0)
        grp_dev.add(self.dev_combo)

        grp_diag = Adw.PreferencesGroup()
        grp_diag.set_title("診断メニュー" if IS_JA else "Diagnostics")
        page.add(grp_diag)

        items = [
            ("SMART 総合診断 & 寿命指標" if IS_JA else "Run SMART Health Check",
             "smartctl で健康状態・摩耗・温度を確認" if IS_JA else "Check SMART health, wear, and temperature",
             "drive-harddisk-symbolic",
             lambda d: f"echo '=== SMART ({d}) ==='; pkexec smartctl -H -A '{d}' || sudo smartctl -H -A '{d}'"),
            ("NVMe スマートログ" if IS_JA else "Show NVMe Smart Log",
             "Percentage Used / Data Units Written 等" if IS_JA else "NVMe percentage used and data written",
             "drive-optical-symbolic",
             lambda d: f"if command -v nvme >/dev/null 2>&1; then pkexec nvme smart-log '{d}' || sudo nvme smart-log '{d}'; else echo 'nvme-cli が見つかりません'; fi"),
            ("全ドライブ構成と空き容量" if IS_JA else "Show Block Devices & Usage",
             "lsblk と df -h" if IS_JA else "lsblk and df -h",
             "system-file-manager-symbolic",
             lambda d: "echo '=== ブロックデバイス ==='; lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT,MODEL; echo ''; echo '=== 空き容量 ==='; df -h"),
        ]

        for title, sub, icon_name, cmd_fn in items:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", self._on_run, cmd_fn)
            grp_diag.add(row)

    def _selected_dev(self):
        item = self.dev_combo.get_selected_item()
        return item.get_string() if item else "/dev/nvme0n1"

    def _on_run(self, row, cmd_fn):
        run_in_term(cmd_fn(self._selected_dev()))

class DiskHealthApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.DiskHealth", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or DiskHealthWindow(application=self)
        win.present()

if __name__ == "__main__":
    DiskHealthApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-disk-health

cat > /usr/share/applications/org.ngeos.DiskHealth.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Disk Health & Lifespan
Name[ja]=NgeOS ディスク寿命・健康診断
Comment=Check SSD/HDD SMART status, lifespan indicators, and disk usage
Comment[ja]=SSD/HDDのSMART状態・寿命指標・ストレージ空き容量を確認します
Exec=/usr/local/bin/ngeos-disk-health
Icon=drive-harddisk
Terminal=false
Type=Application
Categories=System;Utility;
EOF
