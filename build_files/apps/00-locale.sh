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

NGEOS_BASE_VERSION="${NGEOS_VERSION:-0.2.3}"
if [ "${NGEOS_FEDORA_DERIVED:-0}" = "1" ]; then
    NGEOS_VERSION_FULL="${NGEOS_BASE_VERSION}.1"
else
    NGEOS_VERSION_FULL="${NGEOS_BASE_VERSION}"
fi
sed -i "s/^PRETTY_NAME=.*/PRETTY_NAME=\"NgeOS ${NGEOS_VERSION_FULL}\"/" /usr/lib/os-release
sed -i 's/^NAME=.*/NAME="NgeOS"/' /usr/lib/os-release
sed -i "s/^VERSION=.*/VERSION=\"${NGEOS_VERSION_FULL} (Aurora)\"/" /usr/lib/os-release
grep -q '^VARIANT=' /usr/lib/os-release && \
    sed -i 's/^VARIANT=.*/VARIANT="NgeOS"/' /usr/lib/os-release || \
    echo 'VARIANT="NgeOS"' >> /usr/lib/os-release
grep -q '^VARIANT_ID=' /usr/lib/os-release && \
    sed -i 's/^VARIANT_ID=.*/VARIANT_ID=ngeos/' /usr/lib/os-release || \
    echo 'VARIANT_ID=ngeos' >> /usr/lib/os-release

if [ -f /etc/os-release ] && [ ! -L /etc/os-release ]; then
    cp /usr/lib/os-release /etc/os-release
fi

echo "NgeOS ${NGEOS_VERSION_FULL}" > /etc/ngeos-version
mkdir -p /usr/share/ngeos
cat > /usr/share/ngeos/version << EOF
NGEOS_VERSION=${NGEOS_VERSION_FULL}
NGEOS_CODENAME=Aurora
NGEOS_BASE=Fedora 44 (bootc)
NGEOS_DESKTOP=COSMIC
EOF

# リリースノートに現在バージョンのエントリが無ければ自動生成（Fedora 由来更新向け）
python3 - "$NGEOS_VERSION_FULL" << 'PYEOF'
import json
import datetime
import sys

version = sys.argv[1]
path = "/usr/share/ngeos/release-notes.json"

try:
    with open(path, encoding="utf-8") as f:
        data = json.load(f)
except Exception:
    data = {"schema": 1, "releases": []}

releases = data.setdefault("releases", [])
if not any(str(r.get("version")) == version for r in releases):
    entry = {
        "version": version,
        "codename": "Aurora",
        "date": datetime.date.today().isoformat(),
        "title": {
            "ja": f"NgeOS {version} Aurora",
            "en": f"NgeOS {version} Aurora",
        },
        "summary": {
            "ja": "この更新は Fedora から自動的にビルドされた更新です。Fedora ベースの安定性・セキュリティ更新を含みますが、詳細は不明です。",
            "en": "This update is automatically built from Fedora. It includes Fedora-based stability and security updates, but details are unknown.",
        },
        "changes": [
            {
                "ja": "Fedora 由来 — Fedora ベースの更新を自動ビルドで取り込みました",
                "en": "Fedora-derived — Fedora-based updates imported via automatic build",
            }
        ],
    }
    releases.insert(0, entry)
    with open(path, "w", encoding="utf-8") as f:
        json.dump(data, f, ensure_ascii=False, indent=2)
        f.write("\n")
PYEOF
