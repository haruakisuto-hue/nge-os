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

# ==============================================================================
# Flatpak サンドボックス向け fontconfig 設定
# ==============================================================================
# Flatpak はホストの /etc/fonts/conf.d を継承しないため、
# 日本語フォント選択ルールをサンドボックス内にコピーする
mkdir -p /etc/skel/.var/app
# すべての Flatpak アプリに適用されるわけではないが、
# ユーザー作成時のテンプレートとして配置
# （実際の適用は初回ログイン時のスクリプトで行う）

# 日本語フォント選択設定を明示的に作成
cat > /usr/share/fontconfig/conf.avail/99-ngeos-ja.conf << 'EOF'
<?xml version="1.0"?>
<!DOCTYPE fontconfig SYSTEM "fonts.dtd">
<fontconfig>
    <!-- 日本語優先フォント設定 -->
    <alias>
        <family>sans-serif</family>
        <prefer>
            <family>Noto Sans CJK JP</family>
            <family>Noto Sans CJK SC</family>
            <family>Noto Sans CJK KR</family>
        </prefer>
    </alias>
    <alias>
        <family>serif</family>
        <prefer>
            <family>Noto Serif CJK JP</family>
        </prefer>
    </alias>
    <alias>
        <family>monospace</family>
        <prefer>
            <family>Noto Sans Mono CJK JP</family>
        </prefer>
    </alias>
    <!-- 日本語ロケール時のフォールバック -->
    <match target="pattern">
        <test name="lang" compare="contains">
            <string>ja</string>
        </test>
        <edit name="family" mode="prepend" binding="strong">
            <string>Noto Sans CJK JP</string>
        </edit>
    </match>
</fontconfig>
EOF

# システム全体に有効化
ln -sf /usr/share/fontconfig/conf.avail/99-ngeos-ja.conf \
    /etc/fonts/conf.d/99-ngeos-ja.conf 2>/dev/null || \
    mkdir -p /etc/fonts/conf.d && \
    ln -sf /usr/share/fontconfig/conf.avail/99-ngeos-ja.conf \
    /etc/fonts/conf.d/99-ngeos-ja.conf
