#!/bin/bash
set -euo pipefail

dnf5 install -y wine winetricks cabextract samba-winbind-clients
dnf5 install -y wine.i686 2>/dev/null || echo "[WARN] wine.i686 unavailable"

if [ -f /usr/share/doc/wine/wine.desktop ]; then
    cp /usr/share/doc/wine/wine.desktop /usr/share/applications/wine.desktop
elif [ ! -f /usr/share/applications/wine.desktop ]; then
    cat > /usr/share/applications/wine.desktop << 'EOF'
[Desktop Entry]
Name=Wine Windows Program Loader
Exec=wine start /unix %f
Type=Application
MimeType=application/x-ms-dos-executable;application/x-executable;application/x-msdownload;
NoDisplay=true
EOF
fi

cat > /usr/share/applications/winecfg.desktop << 'EOF'
[Desktop Entry]
Name=Wine Configuration
Name[ja]=Wine 設定
Comment=Configure Wine Windows compatibility environment
Comment[ja]=Windows互換環境（Wine）のバージョンやドライブ・表示設定を行います
Exec=winecfg
Icon=wine
Terminal=false
Type=Application
Categories=Settings;System;Utility;
EOF
update-desktop-database /usr/share/applications 2>/dev/null || true

mkdir -p /usr/share/wine/fonts
NOTO_REGULAR=$(find /usr/share/fonts -name "NotoSansCJK*Regular*" 2>/dev/null | head -n 1 || true)
NOTO_BOLD=$(find /usr/share/fonts -name "NotoSansCJK*Bold*" 2>/dev/null | head -n 1 || true)
[ -n "$NOTO_REGULAR" ] && ln -sf "$NOTO_REGULAR" "/usr/share/wine/fonts/$(basename "$NOTO_REGULAR")"
[ -n "$NOTO_BOLD" ] && ln -sf "$NOTO_BOLD" "/usr/share/wine/fonts/$(basename "$NOTO_BOLD")"

if [ -f /usr/share/wine/wine.inf ] && ! grep -q '^\[NgeOS.Fonts\]' /usr/share/wine/wine.inf; then
    cat >> /usr/share/wine/wine.inf << 'EOF'

[NgeOS.Fonts]
HKLM,Software\Wine\Fonts\Replacements,"MS UI Gothic",,"Noto Sans CJK JP"
HKLM,Software\Wine\Fonts\Replacements,"MS Gothic",,"Noto Sans CJK JP"
HKLM,Software\Wine\Fonts\Replacements,"ＭＳ ゴシック",,"Noto Sans CJK JP"
HKLM,Software\Wine\Fonts\Replacements,"ＭＳ Ｐゴシック",,"Noto Sans CJK JP"
HKLM,Software\Wine\Fonts\Replacements,"Meiryo",,"Noto Sans CJK JP"
HKLM,Software\Wine\Fonts\Replacements,"メイリオ",,"Noto Sans CJK JP"
EOF
fi

cat > /usr/local/bin/ngeos-wine-jp-setup << 'EOF'
#!/bin/bash
PREFIX="${WINEPREFIX:-$HOME/.wine}"
if [ ! -d "$PREFIX" ]; then
    echo "Wine プレフィックスを初期化中: $PREFIX"
    WINEPREFIX="$PREFIX" wineboot -u 2>/dev/null
fi
echo "cjkfonts をインストール中..."
WINEPREFIX="$PREFIX" winetricks -q cjkfonts 2>/dev/null || \
    echo "[WARN] cjkfonts 導入失敗（ネットワークまたは winetricks 更新が必要）"
WINEPREFIX="$PREFIX" wine reg add 'HKCU\Software\Wine\Fonts\Replacements' \
    /v 'MS Gothic' /t REG_SZ /d 'Noto Sans CJK JP' /f 2>/dev/null || true
WINEPREFIX="$PREFIX" wine reg add 'HKCU\Software\Wine\Fonts\Replacements' \
    /v 'Meiryo' /t REG_SZ /d 'Noto Sans CJK JP' /f 2>/dev/null || true
echo "完了しました。"
EOF
chmod +x /usr/local/bin/ngeos-wine-jp-setup

cat > /usr/local/bin/ngeos-wine-cmd << 'EOF'
#!/bin/bash
WINEPREFIX="${WINEPREFIX:-$HOME/.wine}" exec wine cmd
EOF
chmod +x /usr/local/bin/ngeos-wine-cmd
