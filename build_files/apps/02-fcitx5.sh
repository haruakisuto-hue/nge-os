#!/bin/bash
set -euo pipefail

dnf5 install -y fcitx5 fcitx5-mozc fcitx5-configtool

mkdir -p /etc/environment.d
cat > /etc/environment.d/99-ngeos-locale.conf << 'EOF'
LANG=ja_JP.UTF-8
LANGUAGE=ja_JP:ja
EOF

mkdir -p /usr/lib/systemd/user-environment-generators
cat > /usr/lib/systemd/user-environment-generators/99-ngeos-locale << 'EOF'
#!/bin/bash
echo "LANG=ja_JP.UTF-8"
echo "LANGUAGE=ja_JP:ja"
EOF
chmod +x /usr/lib/systemd/user-environment-generators/99-ngeos-locale

mkdir -p /etc/xdg/autostart
cat > /etc/xdg/autostart/ngeos-fcitx5-jp.desktop << 'EOF'
[Desktop Entry]
Name=Fcitx5 (Japanese Locale Only)
Comment=Start fcitx5 when user locale is Japanese
Exec=/usr/local/bin/ngeos-fcitx5-autostart
Type=Application
Categories=System;Utility;
NoDisplay=true
X-GNOME-Autostart-enabled=true
EOF

cat > /usr/local/bin/ngeos-fcitx5-autostart << 'EOF'
#!/bin/bash
EFFECTIVE_LOCALE="${LC_ALL:-${LC_CTYPE:-${LANG:-}}}"
if ! echo "$EFFECTIVE_LOCALE" | grep -q '^ja'; then
    if [ -f /etc/locale.conf ]; then
        CONF_LANG=$(grep -E '^LANG=' /etc/locale.conf | cut -d= -f2 | tr -d '"')
        case "$CONF_LANG" in
            ja*) EFFECTIVE_LOCALE="$CONF_LANG" ;;
        esac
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
