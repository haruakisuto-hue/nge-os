#!/bin/bash
set -euo pipefail

# ISO インストーラ（Calamares）設定
mkdir -p /etc/calamares/branding/ngeos
cat > /etc/calamares/branding/ngeos/branding.desc << 'EOF'
---
componentName: ngeos
productName: NgeOS
shortProductName: NgeOS
version: "0.1.2"
shortVersion: "0.1.2"
versionedName: "NgeOS 0.1.2 (Genesis)"
shortVersionedName: "NgeOS 0.1.2"
bootloaderEntryName: NgeOS
productLogo: "logo.png"
productIcon: "logo.png"
productWelcome: "welcome.png"
slideshow: "show.qml"
style:
   sidebarBackground: "#1a1b26"
   sidebarText: "#c0caf5"
   sidebarTextSelect: "#7aa2f7"
   sidebarTextHighlight: "#bb9af7"
strings:
    welcomeStyleCalamares: "Welcome to NgeOS"
    welcome: "NgeOS へようこそ"
    bootsplash: "NgeOS を起動しています..."
    translating: "翻訳中..."
    debug: "デバッグ"
    fc: "ファイルシステム"
    options: "オプション"
    part: "パーティション"
    disk: "ディスク"
    device: "デバイス"
    size: "サイズ"
    mount: "マウント"
EOF

mkdir -p /etc/calamares/modules
cat > /etc/calamares/modules/ngeos-install.conf << 'EOF'
---
dontChroot: true
timeout: 3600
script:
    - "/usr/local/bin/ngeos-installer-run.sh"
EOF

cat > /usr/local/bin/ngeos-installer-run.sh << 'EOF'
#!/bin/bash
set -euo pipefail
DISK="${DISK:-/dev/nvme0n1}"
echo "NgeOS を ${DISK} にインストールしています..."
bootc install to-disk \
    --bootloader=grub \
    --wipe \
    --generic-image \
    --filesystem=ext4 \
    "${DISK}"
EOF
chmod +x /usr/local/bin/ngeos-installer-run.sh

# デスクトップデータベース再構築
update-desktop-database /usr/share/applications 2>/dev/null || true

# クリーンアップ
dnf5 clean all

echo "=== NgeOS ver0.1.2 (Genesis) build 完了 ==="
echo "=== 全 24 アプリ統合 ==="
