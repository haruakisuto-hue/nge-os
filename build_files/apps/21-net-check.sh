#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/local/bin/ngeos-net-check
#!/usr/bin/env python3
import os, subprocess, sys
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA

def run_in_term(cmd_str):
    subprocess.Popen(["xfce4-terminal", "-e", "bash", "-c",
                      f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"])

class NetCheckWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS ネットワーク診断" if IS_JA else "NgeOS Network Check")
        self.set_default_size(760, 500)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())
        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("ネットワーク確認" if IS_JA else "Network Diagnostics")
        page.add(grp)

        items = [
            ("IPアドレス・DNS状態を確認" if IS_JA else "Show IP & DNS",
             "ip addr / ip route / resolvectl" if IS_JA else "IP addresses, routes, DNS",
             "network-workgroup-symbolic",
             "echo '=== IP ==='; ip -br addr; echo ''; echo '=== ルート ==='; ip route; echo ''; echo '=== DNS ==='; resolvectl status 2>/dev/null || cat /etc/resolv.conf 2>/dev/null || true"),
            ("インターネット疎通テスト（Ping）" if IS_JA else "Connectivity Test (Ping)",
             "1.1.1.1 と flathub.org への疎通確認" if IS_JA else "Reachability to 1.1.1.1 and flathub.org",
             "network-transmit-receive-symbolic",
             "echo '--- 1.1.1.1 ---'; ping -c 4 1.1.1.1 || true; echo ''; echo '--- flathub.org ---'; ping -c 4 flathub.org || true"),
            ("NetworkManager 接続一覧" if IS_JA else "NetworkManager Connections",
             "nmcli で接続状態を確認" if IS_JA else "Inspect connections via nmcli",
             "network-wireless-symbolic",
             "nmcli device status; echo ''; nmcli connection show"),
        ]

        for title, sub, icon_name, cmd in items:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, c=cmd: run_in_term(c))
            grp.add(row)

class NetCheckApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.NetCheck", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or NetCheckWindow(application=self)
        win.present()

if __name__ == "__main__":
    NetCheckApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-net-check

cat > /usr/share/applications/org.ngeos.NetCheck.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Network Check
Name[ja]=NgeOS ネットワーク診断
Comment=Check IP address, DNS, ping connectivity, and NetworkManager status
Comment[ja]=IPアドレス・DNS・インターネット疎通・接続状態を確認します
Exec=/usr/local/bin/ngeos-net-check
Icon=network-workgroup
Terminal=false
Type=Application
Categories=System;Network;Utility;
EOF
