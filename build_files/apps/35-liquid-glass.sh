#!/bin/bash
set -euo pipefail

mkdir -p /usr/share/ngeos/css

cat > /usr/share/ngeos/css/liquid-glass.css << 'CSSEOF'
/* ============================================================
 * NgeOS Liquid Glass Theme (GTK4)
 * 半透明 + 内側ハイライト + 影 + グラデーションの重ね合わせ
 * backdrop-filter は GTK4 非対応のため、重ね合わせで質感を表現
 * ============================================================ */

@define-color lg_glass_bg        rgba(255, 255, 255, 0.10);
@define-color lg_glass_bg_alt    rgba(255, 255, 255, 0.06);
@define-color lg_glass_border    rgba(255, 255, 255, 0.28);
@define-color lg_glass_highlight rgba(255, 255, 255, 0.45);
@define-color lg_glass_shadow    rgba(0, 0, 0, 0.35);
@define-color lg_accent          #7aa2f7;
@define-color lg_accent_glow     rgba(122, 162, 247, 0.55);
@define-color lg_text            #e6e9f0;
@define-color lg_text_dim        rgba(230, 233, 240, 0.65);

/* ---- ウィンドウ ---- */
window.background {
    background: linear-gradient(135deg,
        rgba(28, 30, 40, 0.94) 0%,
        rgba(18, 20, 28, 0.90) 100%);
    color: @lg_text;
}

window.csd {
    border-radius: 18px;
    box-shadow: 0 24px 60px rgba(0, 0, 0, 0.55);
}

/* ---- ヘッダーバー ---- */
headerbar {
    background: linear-gradient(180deg,
        rgba(255, 255, 255, 0.10) 0%,
        rgba(255, 255, 255, 0.02) 100%);
    border-bottom: 1px solid @lg_glass_border;
    border-radius: 18px 18px 0 0;
    box-shadow: inset 0 1px 0 @lg_glass_highlight;
    min-height: 52px;
    padding: 0 12px;
}

headerbar .title {
    font-weight: 700;
    letter-spacing: 0.3px;
}

/* ---- カード ---- */
.card,
preferencesgroup {
    background: linear-gradient(135deg,
        rgba(255, 255, 255, 0.08) 0%,
        rgba(255, 255, 255, 0.03) 100%);
    border: 1px solid @lg_glass_border;
    border-radius: 16px;
    box-shadow: inset 0 1px 0 @lg_glass_highlight,
                0 4px 20px rgba(0, 0, 0, 0.25);
    margin: 12px 8px;
    padding: 8px;
}

/* ---- ボタン ---- */
button {
    background: linear-gradient(180deg,
        rgba(255, 255, 255, 0.16) 0%,
        rgba(255, 255, 255, 0.06) 100%);
    border: 1px solid rgba(255, 255, 255, 0.24);
    border-radius: 999px;
    box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.45),
                0 2px 6px rgba(0, 0, 0, 0.20);
    color: @lg_text;
    font-weight: 600;
    padding: 8px 20px;
    min-height: 32px;
    transition: all 200ms ease;
}

button:hover {
    background: linear-gradient(180deg,
        rgba(255, 255, 255, 0.24) 0%,
        rgba(255, 255, 255, 0.10) 100%);
    border-color: rgba(255, 255, 255, 0.40);
    box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.60),
                0 4px 12px rgba(0, 0, 0, 0.28);
}

button:active {
    background: rgba(255, 255, 255, 0.04);
    box-shadow: inset 0 2px 4px rgba(0, 0, 0, 0.30);
    transform: scale(0.98);
}

button.suggested-action {
    background: linear-gradient(180deg,
        rgba(122, 162, 247, 0.85) 0%,
        rgba(90, 130, 220, 0.95) 100%);
    border-color: rgba(180, 200, 255, 0.60);
    color: #ffffff;
    box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.50),
                0 4px 16px @lg_accent_glow;
}

/* ---- トグル ---- */
switch {
    background: rgba(255, 255, 255, 0.12);
    border: 1px solid rgba(255, 255, 255, 0.20);
    border-radius: 999px;
    box-shadow: inset 0 1px 3px rgba(0, 0, 0, 0.30);
    min-width: 48px;
    min-height: 26px;
    transition: all 250ms cubic-bezier(0.4, 0.0, 0.2, 1);
}

switch:checked {
    background: linear-gradient(135deg,
        rgba(122, 162, 247, 0.85) 0%,
        rgba(90, 130, 220, 0.95) 100%);
    border-color: rgba(180, 200, 255, 0.60);
    box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.40),
                0 0 16px @lg_accent_glow;
}

switch > slider {
    background: linear-gradient(180deg, #ffffff 0%, #e0e4ec 100%);
    border-radius: 999px;
    box-shadow: 0 2px 6px rgba(0, 0, 0, 0.35),
                inset 0 1px 0 rgba(255, 255, 255, 0.90);
    min-width: 22px;
    min-height: 22px;
    margin: 2px;
    transition: all 250ms cubic-bezier(0.4, 0.0, 0.2, 1);
}

/* ---- 行 ---- */
row.activatable {
    border-radius: 12px;
    padding: 10px 14px;
    transition: all 200ms ease;
}

row.activatable:hover {
    background: rgba(255, 255, 255, 0.08);
    box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.20);
}

/* ---- 入力 ---- */
entry, spinbutton, textview text {
    background: rgba(0, 0, 0, 0.20);
    border: 1px solid rgba(255, 255, 255, 0.18);
    border-radius: 10px;
    box-shadow: inset 0 1px 2px rgba(0, 0, 0, 0.30);
    color: @lg_text;
    padding: 8px 12px;
    transition: all 200ms ease;
}

entry:focus, spinbutton:focus {
    border-color: @lg_accent;
    box-shadow: inset 0 1px 2px rgba(0, 0, 0, 0.30),
                0 0 0 3px alpha(@lg_accent, 0.25);
    outline: none;
}

/* ---- リスト ---- */
list > row:selected {
    background: linear-gradient(135deg,
        rgba(122, 162, 247, 0.35) 0%,
        rgba(90, 130, 220, 0.45) 100%);
    box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.30);
}

/* ---- ポップオーバー / メニュー ---- */
popover, popover.background, menu {
    background: linear-gradient(135deg,
        rgba(40, 44, 56, 0.96) 0%,
        rgba(28, 30, 40, 0.94) 100%);
    border: 1px solid rgba(255, 255, 255, 0.20);
    border-radius: 14px;
    box-shadow: inset 0 1px 0 rgba(255, 255, 255, 0.30),
                0 12px 40px rgba(0, 0, 0, 0.55);
    padding: 6px;
}

/* ---- ツールチップ ---- */
tooltip {
    background: rgba(20, 22, 30, 0.96);
    border: 1px solid rgba(255, 255, 255, 0.20);
    border-radius: 8px;
    color: @lg_text;
    padding: 4px 10px;
}

/* ---- スクロールバー ---- */
scrollbar slider {
    background: rgba(255, 255, 255, 0.20);
    border-radius: 999px;
    min-width: 6px;
    min-height: 6px;
}

scrollbar slider:hover {
    background: rgba(255, 255, 255, 0.35);
}

/* ---- NgeOS 独自クラス ---- */
.ngeos-section-title {
    font-size: 12px;
    font-weight: 700;
    text-transform: uppercase;
    letter-spacing: 0.6px;
    color: alpha(currentColor, 0.55);
}

.ngeos-value {
    color: alpha(currentColor, 0.55);
    font-variant-numeric: tabular-nums;
    font-size: 15px;
}

.ngeos-segmented {
    background: alpha(currentColor, 0.08);
    border-radius: 9px;
    padding: 2px;
}

button.ngeos-segment {
    border-radius: 7px;
    padding: 6px 14px;
    font-size: 13px;
    font-weight: 500;
    background: transparent;
    border: none;
    box-shadow: none;
    min-height: 0;
}

button.ngeos-segment:checked {
    background: alpha(currentColor, 0.16);
    box-shadow: 0 1px 3px alpha(black, 0.15);
}

.ngeos-vol-btn {
    min-width: 32px;
    min-height: 32px;
    padding: 0;
    border-radius: 999px;
    font-size: 18px;
    font-weight: 400;
}
CSSEOF

# 全 NgeOS アプリに自動適用するための GTK CSS
cat > /usr/local/bin/ngeos-apply-liquid-glass << 'EOF'
#!/bin/bash
GTK4_DIR="$HOME/.config/gtk-4.0"
mkdir -p "$GTK4_DIR"
cat > "$GTK4_DIR/gtk.css" << 'INNER'
@import url("/usr/share/ngeos/css/liquid-glass.css");
INNER
echo "Liquid Glass テーマを適用しました。アプリを再起動してください。"
EOF
chmod +x /usr/local/bin/ngeos-apply-liquid-glass

echo "=== Liquid Glass CSS 配置完了 ==="
