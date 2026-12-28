#!/bin/bash
set -euo pipefail

export LANG=C.UTF-8
export LC_ALL=C.UTF-8

# 共通ヘルパー（全 Python アプリで使用）
mkdir -p /usr/lib/ngeos
cat << 'HELPER_EOF' > /usr/lib/ngeos/ngeos_ui.py
"""NgeOS 共通 UI ヘルパー"""
import os
import locale
import subprocess

def detect_ja():
    for key in ("LC_ALL", "LC_CTYPE", "LANG"):
        if os.environ.get(key, "").startswith("ja"):
            return True
    try:
        with open("/etc/locale.conf", "r", encoding="utf-8") as f:
            if any(line.startswith("LANG=ja") for line in f):
                return True
    except Exception:
        pass
    try:
        if (locale.getlocale()[0] or "").startswith("ja"):
            return True
    except Exception:
        pass
    return False

IS_JA = detect_ja()

def safe_popen(cmd):
    try:
        subprocess.Popen(cmd)
    except FileNotFoundError:
        subprocess.Popen([
            "xfce4-terminal", "-e", "bash", "-c",
            f"echo 'コマンドが見つかりません: {cmd[0]}'; read -p 'Enterキーで閉じます...'"
        ])
    except Exception as e:
        print(f"Error launching {cmd}: {e}")
HELPER_EOF

# 各モジュールを順に実行
for script in /ctx/apps/*.sh; do
    echo "=== Running: $script ==="
    bash "$script"
done

echo "=== All modules completed ==="
