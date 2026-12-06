#!/bin/bash
set -euo pipefail

dnf5 install -y clamav clamav-freshclam
systemctl enable clamav-freshclam.service 2>/dev/null || true
