#!/bin/bash
set -euo pipefail

mkdir -p /usr/lib/ngeos/panel
touch /usr/lib/ngeos/panel/__init__.py

# エントリポイント
cat << 'PYEOF' > /usr/local/bin/ngeos-control-panel
#!/usr/bin/env python3
"""NgeOS Control Panel — WinUI 3 inspired settings app."""
import sys
sys.path.insert(0, "/usr/lib/ngeos")

from panel.common import NgeOSApp

if __name__ == "__main__":
    app = NgeOSApp()
    app.run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-control-panel

# .desktop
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

# 依存パッケージ（system.py 以降で使うものを全部先に入れる）
dnf5 install -y --skip-broken easyeffects pipewire-utils 2>/dev/null || true
dnf5 install -y --skip-broken \
    bluez bluez-tools \
    network-manager-applet \
    pciutils usbutils lshw dmidecode iproute util-linux \
    xdg-utils xdg-user-dirs \
    pulseaudio-utils \
    power-profiles-daemon \
    2>/dev/null || true

echo "=== 32a-control-panel-init.sh done ==="
