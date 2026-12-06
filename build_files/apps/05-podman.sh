#!/bin/bash
set -euo pipefail

dnf5 install -y podman-docker distrobox git
systemctl enable podman.socket 2>/dev/null || true
