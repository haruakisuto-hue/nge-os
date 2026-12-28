#!/bin/bash
set -euo pipefail

cat > /usr/local/bin/ngeos-open-tweaks << 'EOF'
#!/bin/bash
if command -v xfce4-settings-manager >/dev/null 2>&1; then
    exec xfce4-settings-manager
fi
if command -v flatpak >/dev/null 2>&1 && \
   false >/dev/null 2>&1; then
    true
fi
if command -v xfce4-settings-manager >/dev/null 2>&1; then
    exec xfce4-settings-manager
fi
xfce4-terminal -e bash -c '
echo "XFCE 設定 が見つかりません。"
echo "  sudo dnf install xfce4-settings-manager"
echo "  (または) xfce4-settings パッケージ"
read -p "Enterキーで閉じます..."
'
EOF
chmod +x /usr/local/bin/ngeos-open-tweaks

cat > /usr/share/applications/org.ngeos.OpenTweaks.desktop << 'EOF'
[Desktop Entry]
Name=XFCE 設定
Name[ja]=XFCE 設定（外観・動作の微調整）
Comment=Launch XFCE settings
Comment[ja]=XFCE のパネル・フォント・アニメーション等を微調整します
Exec=/usr/local/bin/ngeos-open-tweaks
Icon=preferences-desktop-tweaks
Terminal=false
Type=Application
Categories=Settings;DesktopSettings;
EOF
