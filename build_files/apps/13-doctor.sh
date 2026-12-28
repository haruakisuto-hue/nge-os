#!/bin/bash
set -euo pipefail

cat > /usr/local/bin/ngeos-doctor << 'EOF'
#!/bin/bash
xfce4-terminal -e bash -c '
echo "===================================================="
echo "  NgeOS システム診断レポート"
echo "===================================================="
echo ""
echo "[1] OS / カーネル情報"
grep -E "^(NAME|PRETTY_NAME|VERSION)=" /etc/os-release || true
uname -r
echo ""
echo "[2] メモリ & ディスク空き容量"
free -h | head -n 2
df -h / /var /home 2>/dev/null | awk "NR==1 || /\/$/ || /\/var$/ || /\/home$/"
echo ""
echo "[3] ネットワーク疎通確認"
if ping -c 1 -W 2 1.1.1.1 >/dev/null 2>&1; then
    echo "  インターネット接続: OK"
else
    echo "  インターネット接続: 確認不可"
fi
echo ""
echo "[4] Flatpak / Podman / Distrobox / ClamAV 状態"
echo "  Flatpak remotes: $(flatpak remotes 2>/dev/null | tr "\n" " " | xargs)"
systemctl is-active podman.socket >/dev/null 2>&1 && echo "  podman.socket: active" || echo "  podman.socket: inactive"
systemctl is-active clamav-freshclam.service >/dev/null 2>&1 && echo "  clamav-freshclam: active" || echo "  clamav-freshclam: inactive"
echo "  Distrobox containers: $(distrobox list --no-color 2>/dev/null | tail -n +2 | awk -F"|" "{print \$2}" | xargs)"
echo ""
read -p "Enterキーで閉じます..."
'
EOF
chmod +x /usr/local/bin/ngeos-doctor

cat > /usr/share/applications/org.ngeos.Doctor.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS System Doctor
Name[ja]=NgeOS システム診断
Comment=Run health and environment diagnostics for NgeOS
Comment[ja]=ネットワーク・ストレージ・コンテナ・セキュリティの状態を診断します
Exec=/usr/local/bin/ngeos-doctor
Icon=utilities-system-monitor
Terminal=false
Type=Application
Categories=System;Utility;
EOF
