#!/bin/bash
set -euo pipefail

cat > /etc/profile.d/99-ngeos-exec.sh << 'EOF'
command_not_found_handle() {
    if command -v distrobox >/dev/null 2>&1 && \
       distrobox list 2>/dev/null | grep -q "ngeos-deb"; then
        echo "ngeos: ホストに '$1' がないため、コンテナ内で実行します..." >&2
        distrobox enter ngeos-deb -- "$@"
        return $?
    fi
    echo "bash: $1: command not found" >&2
    return 127
}
EOF

cat > /usr/local/bin/ngeos-exec << 'EOF'
#!/bin/bash
CMD="$1"
shift
if command -v "$CMD" >/dev/null 2>&1; then
    exec "$CMD" "$@"
elif distrobox list 2>/dev/null | grep -q "ngeos-deb"; then
    exec distrobox enter ngeos-deb -- "$CMD" "$@"
else
    echo "ngeos-exec: '$CMD' が見つかりません" >&2
    exit 127
fi
EOF
chmod +x /usr/local/bin/ngeos-exec
