#!/bin/bash
set -euo pipefail

dnf5 install -y fcitx5 fcitx5-mozc fcitx5-configtool

mkdir -p /etc/xdg/autostart
cat > /etc/xdg/autostart/ngeos-fcitx5-jp.desktop << 'EOF'
[Desktop Entry]
Name=Fcitx5 (Japanese Locale Only)
Exec=/usr/local/bin/ngeos-fcitx5-autostart
Type=Application
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF

cat > /usr/local/bin/ngeos-fcitx5-autostart << 'EOF'
#!/bin/bash
EFFECTIVE_LOCALE="${LC_ALL:-${LC_CTYPE:-${LANG:-}}}"

if ! echo "$EFFECTIVE_LOCALE" | grep -q '^ja'; then
    if [ -f "$HOME/.config/environment.d/50-locale.conf" ]; then
        CONF=$(grep -E '^LANG=' "$HOME/.config/environment.d/50-locale.conf" 2>/dev/null | cut -d= -f2 | tr -d '"')
        case "$CONF" in ja*) EFFECTIVE_LOCALE="$CONF" ;; esac
    fi
fi

if ! echo "$EFFECTIVE_LOCALE" | grep -q '^ja'; then
    if [ -f /etc/locale.conf ]; then
        CONF=$(grep -E '^LANG=' /etc/locale.conf 2>/dev/null | cut -d= -f2 | tr -d '"')
        case "$CONF" in ja*) EFFECTIVE_LOCALE="$CONF" ;; esac
    fi
fi

case "$EFFECTIVE_LOCALE" in
    ja*) pgrep -x fcitx5 >/dev/null 2>&1 || exec fcitx5 -d --replace ;;
esac
EOF
chmod +x /usr/local/bin/ngeos-fcitx5-autostart

cat > /etc/environment << 'EOF'
GTK_IM_MODULE=fcitx
QT_IM_MODULE=fcitx
XMODIFIERS=@im=fcitx
SDL_IM_MODULE=fcitx
INPUT_METHOD=fcitx
WINEDLLOVERRIDES=winemenubuilder.exe=d
EOF

mkdir -p /etc/X11/xinit
cat > /etc/X11/xinit/xinputrc << 'EOF'
#!/bin/sh
export XMODIFIERS="@im=fcitx"
export GTK_IM_MODULE=fcitx
export QT_IM_MODULE=fcitx
export SDL_IM_MODULE=fcitx
EOF
chmod +x /etc/X11/xinit/xinputrc

cat > /usr/local/bin/ngeos-fix-flatpak-fonts << 'EOF'
#!/bin/bash
MARKER="$HOME/.config/ngeos/flatpak-fonts-fixed-v1"
[ -f "$MARKER" ] && exit 0
rm -rf "$HOME/.cache/fontconfig" 2>/dev/null || true
for app_cache in "$HOME"/.var/app/*/cache/fontconfig; do
    [ -d "$app_cache" ] || continue
    rm -rf "$app_cache"
done
mkdir -p "$HOME/.config/ngeos"
touch "$MARKER"
EOF
chmod +x /usr/local/bin/ngeos-fix-flatpak-fonts
