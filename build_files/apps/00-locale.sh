#!/bin/bash
set -euo pipefail

dnf5 install -y \
    glibc-langpack-ja glibc-langpack-en langpacks-ja \
    google-noto-sans-cjk-fonts

cat > /etc/locale.conf << 'EOF'
LANG=en_US.UTF-8
EOF

cat > /etc/vconsole.conf << 'EOF'
KEYMAP=us
EOF

ln -sf /usr/share/zoneinfo/UTC /etc/localtime
echo "UTC" > /etc/timezone

localedef --add-to-archive /usr/lib/locale/en_US.utf8 2>/dev/null || true
localedef --add-to-archive /usr/lib/locale/ja_JP.utf8 2>/dev/null || true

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
