#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS System Services — 時刻同期・ファイアウォール・リアルタイム保護・多言語
# ============================================================================

# ----------------------------------------------------------------------------
# 1. 時刻の自動同期（起動直後に NTP を有効化）
# ----------------------------------------------------------------------------
dnf5 install -y --skip-broken chrony 2>/dev/null || dnf install -y --skip-broken chrony 2>/dev/null || true
if [ -f /usr/lib/systemd/system/chronyd.service ]; then
    systemctl enable chronyd.service 2>/dev/null || true
fi
mkdir -p /etc/systemd/system/multi-user.target.wants
ln -sf /usr/lib/systemd/system/chronyd.service \
    /etc/systemd/system/multi-user.target.wants/chronyd.service 2>/dev/null || true
timedatectl set-ntp true 2>/dev/null || true
cat > /etc/systemd/system/ngeos-timesync.service << 'EOF'
[Unit]
Description=NgeOS time synchronization (one-shot on boot)
After=network-online.target
Wants=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/bin/timedatectl set-ntp true
ExecStart=/usr/bin/chronyc makestep
RemainAfterExit=yes

[Install]
WantedBy=multi-user.target
EOF
systemctl enable ngeos-timesync.service 2>/dev/null || true

# ----------------------------------------------------------------------------
# 2. ファイアウォール（firewalld）を有効化
# ----------------------------------------------------------------------------
dnf5 install -y --skip-broken firewalld 2>/dev/null || dnf install -y --skip-broken firewalld 2>/dev/null || true
if [ -f /usr/lib/systemd/system/firewalld.service ]; then
    systemctl enable firewalld.service 2>/dev/null || true
fi

# ----------------------------------------------------------------------------
# 3. ClamAV リアルタイム保護（clamd + clamonacc）
# ----------------------------------------------------------------------------
dnf5 install -y --skip-broken clamav clamav-update clamd 2>/dev/null || \
    dnf install -y --skip-broken clamav clamav-update clamd 2>/dev/null || true
mkdir -p /var/lib/clamav /var/log/clamav /etc/clamd.d
if [ ! -f /etc/clamd.d/scan.conf ]; then
    cat > /etc/clamd.d/scan.conf << 'EOF'
LogFile /var/log/clamav/clamd.log
LogTime yes
LocalSocket /run/clamd.scan/clamd.sock
FixStaleSocket yes
TCPSocket 3310
TCPAddr 127.0.0.1
User clamscan
ScanOnAccess yes
OnAccessIncludePath /home
OnAccessIncludePath /tmp
OnAccessExcludePath /proc
OnAccessExcludePath /sys
OnAccessPrevention yes
OnAccessExtraScanning yes
EOF
fi
if [ -f /usr/lib/systemd/system/clamd@.service ]; then
    systemctl enable "clamd@scan.service" 2>/dev/null || true
fi
cat > /etc/systemd/system/clamonacc.service << 'EOF'
[Unit]
Description=ClamAV on-access scanner (NgeOS realtime protection)
After=clamd@scan.service
Requires=clamd@scan.service

[Service]
Type=simple
ExecStart=/usr/bin/clamonacc -F --fdpass --move=/var/lib/ngeos/quarantine
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
mkdir -p /var/lib/ngeos/quarantine
chmod 750 /var/lib/ngeos/quarantine 2>/dev/null || true
systemctl enable clamonacc.service 2>/dev/null || true
systemctl enable clamav-freshclam.service 2>/dev/null || true

# ----------------------------------------------------------------------------
# 4. 多言語サポート（主要言語のロケールと言語パック）
# ----------------------------------------------------------------------------
for lp in glibc-langpack-en glibc-langpack-ja glibc-langpack-zh \
          glibc-langpack-ko glibc-langpack-es glibc-langpack-fr \
          glibc-langpack-de glibc-langpack-pt glibc-langpack-ru \
          glibc-langpack-it; do
    dnf5 install -y --skip-broken "$lp" 2>/dev/null || \
        dnf install -y --skip-broken "$lp" 2>/dev/null || true
done
for lp in langpacks-en langpacks-ja langpacks-zh_CN langpacks-ko \
          langpacks-es langpacks-fr langpacks-de langpacks-pt_BR \
          langpacks-ru langpacks-it; do
    dnf5 install -y --skip-broken "$lp" 2>/dev/null || \
        dnf install -y --skip-broken "$lp" 2>/dev/null || true
done
# ロケールアーカイブを生成（存在しない場合のみ）
for loc in en_US.UTF-8 ja_JP.UTF-8 zh_CN.UTF-8 ko_KR.UTF-8 \
           es_ES.UTF-8 fr_FR.UTF-8 de_DE.UTF-8 pt_BR.UTF-8 ru_RU.UTF-8 it_IT.UTF-8; do
    if ! locale -a 2>/dev/null | grep -qi "${loc%%.*}"; then
        localedef -i "${loc%%.*}" -f UTF-8 "$loc" 2>/dev/null || true
    fi
done

echo "[OK] System services, firewall, realtime protection and multilingual support installed"
echo "=== 56-ngeos-system-services.sh done ==="
