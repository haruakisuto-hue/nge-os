#!/bin/bash
set -euo pipefail

cat > /usr/local/bin/ngeos-box-setup << 'EOF'
#!/bin/bash
xfce4-terminal -e bash -c '
echo "===================================================="
echo "  NgeOS Distrobox 環境プリセット作成ツール"
echo "===================================================="
echo "1) Ubuntu LTS (ngeos-ubuntu)"
echo "2) Fedora (ngeos-fedora)"
echo "3) Arch Linux (ngeos-arch)"
echo "4) 既存コンテナ一覧を表示"
echo "0) 終了"
read -p "番号を選択: " choice
case "$choice" in
    1) distrobox create -i docker.io/library/ubuntu:latest -n ngeos-ubuntu -Y ;;
    2) distrobox create -i registry.fedoraproject.org/fedora:latest -n ngeos-fedora -Y ;;
    3) distrobox create -i docker.io/library/archlinux:latest -n ngeos-arch -Y ;;
    4) distrobox list ;;
    *) exit 0 ;;
esac
read -p "Enterキーで閉じます..."
'
EOF
chmod +x /usr/local/bin/ngeos-box-setup

cat > /usr/share/applications/org.ngeos.BoxSetup.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Distrobox Presets
Name[ja]=NgeOS コンテナ環境作成
Comment=Create Ubuntu, Fedora, or Arch Distrobox environments
Comment[ja]=Ubuntu・Fedora・Arch などの開発/検証コンテナを簡単に作成します
Exec=/usr/local/bin/ngeos-box-setup
Icon=utilities-terminal
Terminal=false
Type=Application
Categories=Development;System;
EOF
