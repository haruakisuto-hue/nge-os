#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Bootloader & Runtime Fixes
# ============================================================================

# /usr/local/sbin がイメージに無いと systemd-tmpfiles が read-only /usr 上で
# 作成しようとして警告を出すため、ビルド時にディレクトリを作っておく
mkdir -p /usr/local/sbin /usr/local/bin

# UEFI/ESP が無い環境（VM など）では bootloader-update.service が失敗する。
# その場合は安全にスキップし、実機で ESP がある場合のみ bootupctl を実行する。
cat > /usr/local/bin/ngeos-bootloader-update << 'EOF'
#!/bin/sh
set -u

if [ ! -d /sys/firmware/efi ]; then
    echo "NgeOS: no EFI firmware detected; skipping bootloader update."
    exit 0
fi

if [ ! -d /boot/efi ] || [ -z "$(ls -A /boot/efi 2>/dev/null)" ]; then
    echo "NgeOS: no EFI system partition found; skipping bootloader update."
    exit 0
fi

exec /usr/bin/bootupctl update
EOF
chmod 0755 /usr/local/bin/ngeos-bootloader-update

mkdir -p /etc/systemd/system/bootloader-update.service.d
cat > /etc/systemd/system/bootloader-update.service.d/10-ngeos.conf << 'EOF'
[Service]
ExecStart=
ExecStart=/usr/local/bin/ngeos-bootloader-update
EOF

# 元の bootloader-update.service が VM 等で失敗して Failed unit になるのを防ぐ:
# 元ユニットを無効化し、NgeOS 独自サービスで条件付き更新を行う。
systemctl disable bootloader-update.service 2>/dev/null || true
cat > /etc/systemd/system/ngeos-bootloader-update.service << 'EOF'
[Unit]
Description=NgeOS bootloader update (conditional)
After=local-fs.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/ngeos-bootloader-update
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
systemctl enable ngeos-bootloader-update.service 2>/dev/null || true

# rpcbind / rpc.statd が /run や /var/lib/nfs 配下のディレクトリ不足で警告を出すのを防ぐ
cat > /etc/tmpfiles.d/ngeos-rpcbind.conf << 'EOF'
d /run/rpcbind 0755 root root -
d /var/lib/nfs 0755 root root -
d /var/lib/nfs/statd 0755 root root -
d /var/lib/nfs/statd/sm 0755 root root -
d /var/lib/nfs/statd/sm.bak 0755 root root -
EOF
# ビルド時にディレクトリを実作成し、tmpfiles 未適用でも警告が出ないようにする
mkdir -p /run/rpcbind /var/lib/nfs/statd/sm /var/lib/nfs/statd/sm.bak
chmod 0755 /run/rpcbind /var/lib/nfs /var/lib/nfs/statd /var/lib/nfs/statd/sm /var/lib/nfs/statd/sm.bak
# ビルド時に tmpfiles を適用
systemd-tmpfiles --create /etc/tmpfiles.d/ngeos-rpcbind.conf 2>/dev/null || true

# 画面読み上げ (orca) が無い環境での cosmic-session の失敗を避ける
dnf5 install -y --skip-broken orca 2>/dev/null || dnf install -y --skip-broken orca 2>/dev/null || true

# bootupd の更新メタデータを再生成（GRUB/shim 更新後）
if command -v bootupctl >/dev/null 2>&1; then
    bootupctl backend generate-update-metadata 2>/dev/null || true
fi

echo "[OK] Bootloader and runtime fixes applied"
echo "=== 57-bootloader-and-runtime-fixes.sh done ==="