#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Fluent GTK Theme
# WinUI 3 inspired + 丸っこい + マイカ
# ============================================================================

mkdir -p /usr/share/ngeos/css
mkdir -p /usr/share/themes/NgeOS-Fluent/gtk-4.0
mkdir -p /usr/share/themes/NgeOS-Fluent/gtk-3.0
mkdir -p /etc/gtk-4.0 /etc/gtk-3.0
mkdir -p /etc/skel/.config/gtk-4.0

# ============================================================================
# 1. 本体 CSS
# ============================================================================
cat > /usr/share/ngeos/css/ngeos.css << 'CSSEOF'
/* ============================================================================
 * NgeOS Fluent — WinUI 3 inspired, rounded, soft
 * ============================================================================ */

@define-color ng_bg_mica        rgba(248, 248, 250, 0.94);
@define-color ng_bg_alt         rgba(242, 242, 246, 0.92);
@define-color ng_stroke         rgba(0, 0, 0, 0.06);
@define-color ng_stroke_strong  rgba(0, 0, 0, 0.14);
@define-color ng_text           #1a1a1a;
@define-color ng_text_dim       rgba(26, 26, 26, 0.58);
@define-color ng_accent         #005fb8;
@define-color ng_accent_hover   #1a6fc4;
@define-color ng_danger         #c42b1c;
@define-color ng_card_bg        rgba(255, 255, 255, 0.72);
@define-color ng_card_bg_hover  rgba(255, 255, 255, 0.88);

/* ---- ウィンドウ（丸っこく） ---- */
window.background {
    background: @ng_bg_mica;
    color: @ng_text;
    border-radius: 18px;
}

window.csd {
    border-radius: 18px;
    box-shadow: 0 8px 32px rgba(0, 0, 0, 0.14),
                0 0 0 1px rgba(0, 0, 0, 0.04);
}

/* ---- ヘッダーバー ---- */
headerbar {
    background: transparent;
    border-bottom: 1px solid @ng_stroke;
    border-radius: 18px 18px 0 0;
    min-height: 52px;
    padding: 0 16px;
}

headerbar .title {
    font-weight: 600;
    font-size: 12px;
    color: @ng_text_dim;
    letter-spacing: 0.1px;
}

headerbar windowcontrols button {
    border-radius: 999px;
    min-width: 28px;
    min-height: 28px;
    padding: 4px;
    background: transparent;
    transition: background 100ms ease-out;
}

headerbar windowcontrols button:hover { background: rgba(0,0,0,0.06); }
headerbar windowcontrols button.close:hover { background: @ng_danger; color: white; }

/* ---- カード（丸く、影は柔らかく） ---- */
.card, preferencesgroup {
    background: @ng_card_bg;
    border: 1px solid @ng_stroke;
    border-radius: 14px;
    box-shadow: 0 1px 4px rgba(0,0,0,0.05);
    margin: 8px 4px;
    padding: 0;
}

.card:hover, preferencesgroup:hover {
    background: @ng_card_bg_hover;
}

preferencesgroup row {
    padding: 16px 20px;
    border-radius: 14px;
    margin: 2px 6px;
    transition: background 120ms ease-out;
}

preferencesgroup row:hover {
    background: rgba(0, 0, 0, 0.03);
}

preferencesgroup row .title {
    font-weight: 400;
    font-size: 14px;
    color: @ng_text;
}

preferencesgroup row .subtitle {
    font-size: 12px;
    color: @ng_text_dim;
}

/* ---- ボタン（丸っこく） ---- */
button {
    background: rgba(255, 255, 255, 0.9);
    border: 1px solid rgba(0, 0, 0, 0.08);
    border-radius: 10px;
    padding: 8px 20px;
    min-height: 36px;
    font-weight: 500;
    color: @ng_text;
    box-shadow: 0 1px 2px rgba(0,0,0,0.04);
    transition: background 120ms ease-out,
                border-color 120ms ease-out,
                transform 100ms ease-out,
                box-shadow 120ms ease-out;
}

button:hover {
    box-shadow: 0 2px 6px rgba(0,0,0,0.08);
    border-color: rgba(0,0,0,0.12);
}

button:active {
    transform: scale(0.97);
}

button.suggested-action {
    background: @ng_accent;
    border-color: @ng_accent;
    color: white;
}

button.suggested-action:hover { background: @ng_accent_hover; }

button.destructive-action { background: @ng_danger; border-color: @ng_danger; color: white; }

button.flat { background: transparent; border-color: transparent; box-shadow: none; }
button.flat:hover { background: rgba(0,0,0,0.05); }

button.pill {
    border-radius: 999px;
    padding: 8px 24px;
}

/* ---- 入力欄（丸っこく） ---- */
entry, spinbutton, textview text {
    background: rgba(255, 255, 255, 0.9);
    border: 1px solid rgba(0, 0, 0, 0.08);
    border-radius: 10px;
    padding: 10px 14px;
    min-height: 36px;
    color: @ng_text;
    transition: border-color 140ms ease-out, box-shadow 140ms ease-out;
}

entry:focus, spinbutton:focus {
    border-color: @ng_accent;
    box-shadow: 0 0 0 3px alpha(@ng_accent, 0.18);
    outline: none;
}

/* ---- スイッチ（丸っこく） ---- */
switch {
    background: rgba(0, 0, 0, 0.25);
    border-radius: 999px;
    min-width: 48px;
    min-height: 26px;
    transition: background 200ms cubic-bezier(0.2, 0.0, 0, 1);
}

switch:checked { background: @ng_accent; }

switch > slider {
    background: white;
    border-radius: 999px;
    min-width: 20px;
    min-height: 20px;
    margin: 3px;
    box-shadow: 0 1px 2px rgba(0,0,0,0.25);
    transition: margin 200ms cubic-bezier(0.2, 0.0, 0, 1);
}

switch:checked > slider { margin-left: 25px; }

/* ---- セグメント ---- */
.ngeos-segmented {
    background: rgba(0, 0, 0, 0.05);
    border-radius: 12px;
    padding: 3px;
}

button.ngeos-segment {
    background: transparent;
    border: none;
    border-radius: 9px;
    padding: 8px 18px;
    min-height: 30px;
    box-shadow: none;
    font-weight: 400;
    transition: background 160ms ease-out, box-shadow 160ms ease-out;
}

button.ngeos-segment:checked {
    background: white;
    box-shadow: 0 1px 3px rgba(0,0,0,0.10);
    font-weight: 600;
}

/* ---- ポップオーバー ---- */
popover, menu {
    background: rgba(250, 250, 252, 0.98);
    border: 1px solid @ng_stroke;
    border-radius: 14px;
    box-shadow: 0 8px 28px rgba(0,0,0,0.14);
    padding: 4px;
}

popover modelbutton {
    border-radius: 8px;
    padding: 10px 14px;
    transition: background 100ms ease-out;
}

popover modelbutton:hover { background: rgba(0,0,0,0.05); }

/* ---- ダイアログ ---- */
window.dialog {
    border-radius: 18px;
    box-shadow: 0 16px 48px rgba(0,0,0,0.20);
}

/* ---- サイドバー ---- */
.navigation-sidebar row {
    border-radius: 10px;
    padding: 10px 14px;
    margin: 2px 4px;
    transition: background 120ms ease-out;
}

.navigation-sidebar row:hover { background: rgba(0,0,0,0.04); }
.navigation-sidebar row:selected { background: rgba(0,0,0,0.06); }
.navigation-sidebar row:selected .navigation-icon { color: @ng_accent; }
.navigation-sidebar row:selected label { font-weight: 600; }

/* ---- スクロールバー ---- */
scrollbar slider {
    background: rgba(0,0,0,0.20);
    border-radius: 999px;
    min-width: 8px;
    min-height: 8px;
}

scrollbar slider:hover { background: rgba(0,0,0,0.40); }

/* ---- 値・見出し ---- */
.ngeos-value {
    color: @ng_text_dim;
    font-variant-numeric: tabular-nums;
    font-size: 14px;
}

.ngeos-page-title {
    margin: 8px 4px 16px 4px;
}

.ngeos-section-title {
    font-size: 13px;
    font-weight: 600;
    padding: 16px 4px 4px 4px;
}

.ngeos-vol-btn {
    border-radius: 999px;
    min-width: 36px;
    min-height: 36px;
    font-size: 18px;
}

/* ---- アニメーション（ほんのり） ---- */
@keyframes ngeos-rise {
    from { opacity: 0; transform: translateY(6px); }
    to   { opacity: 1; transform: translateY(0); }
}

.card, preferencesgroup {
    animation: ngeos-rise 240ms cubic-bezier(0.2, 0.0, 0, 1);
}
CSSEOF

# ============================================================================
# 2. GTK テーマとして登録
# ============================================================================
cat > /usr/share/themes/NgeOS-Fluent/index.theme << 'EOF'
[Desktop Entry]
Type=X-GNOME-Metatheme
Name=NgeOS Fluent
Comment=WinUI 3 inspired theme for NgeOS
Encoding=UTF-8

[X-GNOME-Metatheme]
GtkTheme=NgeOS-Fluent
IconTheme=Adwaita
CursorTheme=Adwaita
ButtonLayout=:minimize,maximize,close
EOF

cat > /usr/share/themes/NgeOS-Fluent/gtk-4.0/gtk.css << 'EOF'
@import url("/usr/share/ngeos/css/ngeos.css");
EOF

cat > /usr/share/themes/NgeOS-Fluent/gtk-3.0/gtk.css << 'EOF'
@import url("/usr/share/ngeos/css/ngeos.css");
EOF

# ============================================================================
# 3. システムデフォルト
# ============================================================================
cat > /etc/gtk-4.0/settings.ini << 'EOF'
[Settings]
gtk-theme-name=NgeOS-Fluent
gtk-icon-theme-name=Adwaita
gtk-font-name=Noto Sans CJK JP 10
EOF

# GTK アプリ全体で Aurora(NgeOS-Fluent) テーマを確実に使うための環境変数
mkdir -p /etc/environment.d
cat > /etc/environment.d/99-ngeos-gtk-theme.conf << 'EOF'
GTK_THEME=NgeOS-Fluent
EOF

cat > /etc/gtk-3.0/settings.ini << 'EOF'
[Settings]
gtk-theme-name=NgeOS-Fluent
gtk-icon-theme-name=Adwaita
gtk-font-name=Noto Sans CJK JP 10
EOF

# ============================================================================
# 4. skel + 既存ユーザーへ即時適用
# ============================================================================
for d in /etc/skel /home/setup /root; do
    [ -d "$d" ] || continue
    mkdir -p "$d/.config/gtk-4.0" "$d/.config/gtk-3.0"
    cat > "$d/.config/gtk-4.0/gtk.css" << 'EOF'
@import url("/usr/share/themes/NgeOS-Fluent/gtk-4.0/gtk.css");
EOF
    cat > "$d/.config/gtk-3.0/gtk.css" << 'EOF'
@import url("/usr/share/themes/NgeOS-Fluent/gtk-3.0/gtk.css");
EOF
done

# ============================================================================
# 5. 旧 liquid-glass.css 参照を削除（互換のため空ファイル）
# ============================================================================
cat > /usr/share/ngeos/css/fluent.css << 'EOF'
@import url("/usr/share/ngeos/css/ngeos.css");
EOF

cat > /usr/share/ngeos/css/rounder.css << 'EOF'
/* Merged into ngeos.css */
EOF

echo "[OK] NgeOS-Fluent GTK theme installed"
echo "=== 35-theme.sh done ==="
