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
dnf5 install -y --skip-broken clamav clamav-update clamav-freshclam clamd 2>/dev/null || \
    dnf install -y --skip-broken clamav clamav-update clamav-freshclam clamd 2>/dev/null || true
mkdir -p /var/lib/clamav /var/log/clamav /etc/clamd.d /var/lib/ngeos/quarantine

# clamd 用の設定（Fedora 同梱のサンプルに依存せず、常に有効な設定を書き込む）
cat > /etc/clamd.d/scan.conf << 'EOF'
# NgeOS ClamAV daemon configuration (scan profile)
Foreground yes
LogFile /var/log/clamav/clamd.log
LogTime yes
LogFileMaxSize 10M
PidFile /run/clamd.scan/clamd.pid
DatabaseDirectory /var/lib/clamav
LocalSocket /run/clamd.scan/clamd.sock
LocalSocketGroup clamscan
LocalSocketMode 660
FixStaleSocket yes
User clamscan
MaxThreads 4
ExcludePath ^/proc/
ExcludePath ^/sys/
ExcludePath ^/dev/
OnAccessIncludePath /home
OnAccessIncludePath /tmp
OnAccessExcludePath /proc
OnAccessExcludePath /sys
OnAccessExcludePath /dev
OnAccessExcludeUname clamscan
OnAccessPrevention yes
OnAccessExtraScanning yes
EOF
chmod 0644 /etc/clamd.d/scan.conf

# clamd は clamscan ユーザーで動くため、ログディレクトリの所有者を合わせる
if id clamscan >/dev/null 2>&1; then
    chown clamscan:clamscan /var/log/clamav 2>/dev/null || true
fi
chmod 0755 /var/log/clamav 2>/dev/null || true

# 実行時ディレクトリを確実に作る（Fedora 同梱の virusgroup 依存を上書き）
cat > /etc/tmpfiles.d/ngeos-clamav.conf << 'EOF'
d /var/log/clamav 0755 clamscan clamscan -
EOF
cat > /etc/tmpfiles.d/clamd.scan.conf << 'EOF'
d /run/clamd.scan 0750 clamscan clamscan -
EOF

# clamd@scan は Foreground yes で動かすため Type=simple に固定
mkdir -p /etc/systemd/system/clamd@scan.service.d
cat > /etc/systemd/system/clamd@scan.service.d/ngeos.conf << 'EOF'
[Service]
Type=simple
PIDFile=
EOF

if [ -f /usr/lib/systemd/system/clamd@.service ]; then
    systemctl enable "clamd@scan.service" 2>/dev/null || true
fi

CLAMONACC_BIN="$(command -v clamonacc || echo /usr/sbin/clamonacc)"
cat > /etc/systemd/system/clamonacc.service << EOF
[Unit]
Description=ClamAV on-access scanner (NgeOS realtime protection)
Documentation=man:clamonacc(8) man:clamd.conf(5)
After=clamd@scan.service network-online.target
Requires=clamd@scan.service

[Service]
Type=simple
ExecStart=$CLAMONACC_BIN -F --fdpass --config-file=/etc/clamd.d/scan.conf --move=/var/lib/ngeos/quarantine
Restart=on-failure
RestartSec=5

[Install]
WantedBy=multi-user.target
EOF
chmod 0750 /var/lib/ngeos/quarantine 2>/dev/null || true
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
