#!/bin/bash
set -euo pipefail

dnf5 install -y glibc-langpack-ja langpacks-ja google-noto-sans-cjk-fonts

cat > /etc/locale.conf << 'EOF'
LANG=ja_JP.UTF-8
LC_CTYPE=ja_JP.UTF-8
LC_NUMERIC=ja_JP.UTF-8
LC_TIME=ja_JP.UTF-8
LC_COLLATE=ja_JP.UTF-8
LC_MONETARY=ja_JP.UTF-8
LC_MESSAGES=ja_JP.UTF-8
LC_PAPER=ja_JP.UTF-8
LC_NAME=ja_JP.UTF-8
LC_ADDRESS=ja_JP.UTF-8
LC_TELEPHONE=ja_JP.UTF-8
LC_MEASUREMENT=ja_JP.UTF-8
LC_IDENTIFICATION=ja_JP.UTF-8
EOF

cat > /etc/vconsole.conf << 'EOF'
KEYMAP=jp106
EOF

ln -sf /usr/share/zoneinfo/Asia/Tokyo /etc/localtime
echo "Asia/Tokyo" > /etc/timezone

# OS 表示名・バージョン
sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="NgeOS 0.1.2"/' /usr/lib/os-release
sed -i 's/^NAME=.*/NAME="NgeOS"/' /usr/lib/os-release
sed -i 's/^VERSION=.*/VERSION="0.1.2 (Genesis)"/' /usr/lib/os-release
grep -q '^VARIANT=' /usr/lib/os-release && \
    sed -i 's/^VARIANT=.*/VARIANT="NgeOS"/' /usr/lib/os-release || \
    echo 'VARIANT="NgeOS"' >> /usr/lib/os-release
grep -q '^VARIANT_ID=' /usr/lib/os-release && \
    sed -i 's/^VARIANT_ID=.*/VARIANT_ID=ngeos/' /usr/lib/os-release || \
    echo 'VARIANT_ID=ngeos' >> /usr/lib/os-release

if [ -f /etc/os-release ] && [ ! -L /etc/os-release ]; then
    cp /usr/lib/os-release /etc/os-release
fi

echo "NgeOS 0.1.2" > /etc/ngeos-version
mkdir -p /usr/share/ngeos
cat > /usr/share/ngeos/version << 'EOF'
NGEOS_VERSION=0.1.2
NGEOS_CODENAME=Genesis
NGEOS_BASE=Fedora 44 (bootc)
NGEOS_DESKTOP=COSMIC
EOF
