#!/bin/bash
set -euo pipefail

cat > /usr/local/bin/ngeos-open-tweaks << 'EOF'
#!/bin/bash
if command -v cosmic-tweaks >/dev/null 2>&1; then
    exec cosmic-tweaks
fi
if command -v flatpak >/dev/null 2>&1 && \
   flatpak info com.github.cosmic_utils.cosmic_tweaks >/dev/null 2>&1; then
    exec flatpak run com.github.cosmic_utils.cosmic_tweaks
fi
if command -v cosmic-settings >/dev/null 2>&1; then
    exec cosmic-settings
fi
cosmic-term -e bash -c '
echo "COSMIC Tweaks が見つかりません。"
echo "  sudo dnf install cosmic-tweaks"
echo "  (または) Flatpak から Tweaks for COSMIC"
read -p "Enterキーで閉じます..."
'
EOF
chmod +x /usr/local/bin/ngeos-open-tweaks

cat > /usr/share/applications/org.ngeos.OpenTweaks.desktop << 'EOF'
[Desktop Entry]
Name=COSMIC Tweaks
Name[ja]=COSMIC Tweaks（外観・動作の微調整）
Comment=Launch Tweaks for COSMIC
Comment[ja]=COSMIC のパネル・フォント・アニメーション等を微調整します
Exec=/usr/local/bin/ngeos-open-tweaks
Icon=preferences-desktop-tweaks
Terminal=false
Type=Application
Categories=Settings;DesktopSettings;
EOF
