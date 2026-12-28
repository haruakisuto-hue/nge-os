#!/bin/bash
set -euo pipefail

cat > /usr/local/bin/ngeos-debian-store << 'EOF'
#!/bin/bash
xfce4-terminal -e bash -c '
echo "===================================================="
echo "  NgeOS Debian アプリストア (Synaptic)"
echo "===================================================="
if ! distrobox list 2>/dev/null | grep -q "ngeos-deb"; then
    echo "初回セットアップ：Debian 環境と Synaptic を構築中（数分）..."
    distrobox create -i debian:latest -n ngeos-deb -Y
    distrobox enter ngeos-deb -- sudo apt-get update
    distrobox enter ngeos-deb -- sudo apt-get install -y synaptic fonts-noto-cjk
fi
distrobox enter ngeos-deb -- sudo synaptic
echo "新規アプリをデスクトップ一覧へ同期中..."
distrobox enter ngeos-deb -- bash -c '\''
    for app in /usr/share/applications/*.desktop; do
        [ -e "$app" ] || continue
        base="$(basename "$app" .desktop)"
        [ "$base" = "synaptic" ] && continue
        distrobox-export --app "$base" 2>/dev/null || true
    done
'\''
echo "完了しました。"
sleep 2
'
EOF
chmod +x /usr/local/bin/ngeos-debian-store

cat > /usr/share/applications/org.ngeos.DebianStore.desktop << 'EOF'
[Desktop Entry]
Name=Debian App Store (Synaptic)
Name[ja]=Debian アプリストア (Synaptic)
Comment=Browse and install Debian apt packages via GUI
Comment[ja]=カテゴリ絞り込みや検索でDebianのaptアプリをGUI導入・自動登録します
Exec=/usr/local/bin/ngeos-debian-store
Icon=system-software-install
Terminal=false
Type=Application
Categories=System;PackageManager;
EOF
