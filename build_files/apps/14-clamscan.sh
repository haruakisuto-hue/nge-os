#!/bin/bash
set -euo pipefail

cat > /usr/local/bin/ngeos-scheduled-scan << 'EOF'
#!/bin/bash
LOG_DIR="/var/log/ngeos-clamav"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/scan-$(date +%Y%m%d).log"
{
    echo "=== NgeOS Scheduled ClamAV Scan ($(date)) ==="
    clamscan -r -i /home --exclude-dir='^/home/[^/]+/\.cache' || true
} >> "$LOG_FILE" 2>&1
find "$LOG_DIR" -name "scan-*.log" -mtime +30 -delete 2>/dev/null || true
EOF
chmod +x /usr/local/bin/ngeos-scheduled-scan

cat > /etc/systemd/system/ngeos-clamscan.service << 'EOF'
[Unit]
Description=NgeOS Scheduled ClamAV Home Scan
After=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/ngeos-scheduled-scan
EOF

cat > /etc/systemd/system/ngeos-clamscan.timer << 'EOF'
[Unit]
Description=Run NgeOS ClamAV Scan Daily

[Timer]
OnCalendar=daily
RandomizedDelaySec=30m
Persistent=true

[Install]
WantedBy=timers.target
EOF
systemctl enable ngeos-clamscan.timer 2>/dev/null || true
