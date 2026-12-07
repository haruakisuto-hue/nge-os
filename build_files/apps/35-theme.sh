#!/bin/bash
set -euo pipefail

mkdir -p /usr/share/ngeos/css
mkdir -p /usr/share/ngeos/animations

# ============================================================================
# NgeOS Fluent CSS (WinUI 3 風)
# - Mica (薄い色付き背景)
# - 丸角 (12px)
# - アニメーション (ease-out, spring相当)
# - Liquid Glass は廃止
# ============================================================================
cat > /usr/share/ngeos/css/fluent.css << 'CSSEOF'
/* ============================================================================
 * NgeOS Fluent — WinUI 3 inspired theme for GTK4 / Adwaita
 * ============================================================================ */

/* ---- カラーパレット (Light) ---- */
@define-color ng_bg_layer           rgba(243, 243, 243, 0.88);
@define-color ng_bg_alt             rgba(232, 232, 232, 0.92);
@define-color ng_bg_mica            rgba(243, 243, 243, 0.72);
@define-color ng_stroke             rgba(0, 0, 0, 0.06);
@define-color ng_stroke_strong      rgba(0, 0, 0, 0.16);
@define-color ng_text_primary       #1a1a1a;
@define-color ng_text_secondary     rgba(26, 26, 26, 0.62);
@define-color ng_text_disabled      rgba(26, 26, 26, 0.36);
@define-color ng_accent             #005fb8;
@define-color ng_accent_hover       #1a6fc4;
@define-color ng_accent_pressed     #004f99;
@define-color ng_accent_text        #ffffff;
@define-color ng_success            #0f7b0f;
@define-color ng_danger             #c42b1c;
@define-color ng_card_bg            rgba(255, 255, 255, 0.70);
@define-color ng_card_bg_hover      rgba(255, 255, 255, 0.85);
@define-color ng_shadow             rgba(0, 0, 0, 0.10);

/* ---- 角丸定数 ---- */
/* 4: small, 8: medium, 12: large, 16: xlarge */

/* ============================================================================
 * ウィンドウ
 * ============================================================================ */
window.background {
    background: @ng_bg_mica;
    color: @ng_text_primary;
    border-radius: 12px;
}

window.csd {
    border-radius: 12px;
    box-shadow: 0 8px 32px rgba(0, 0, 0, 0.18),
                0 0 0 1px @ng_stroke;
}

/* ============================================================================
 * タイトルバー (WinUI のタイトルバー風)
 * ============================================================================ */
headerbar {
    background: transparent;
    border-bottom: 1px solid @ng_stroke;
    border-radius: 12px 12px 0 0;
    min-height: 48px;
    padding: 0 12px;
}

headerbar .title {
    font-weight: 600;
    font-size: 12px;
    color: @ng_text_secondary;
    letter-spacing: 0.1px;
}

/* ウィンドウコントロールボタン */
headerbar windowcontrols button {
    border-radius: 6px;
    min-width: 24px;
    min-height: 24px;
    padding: 4px;
    background: transparent;
    transition: background 100ms ease-out;
}

headerbar windowcontrols button:hover {
    background: rgba(0, 0, 0, 0.06);
}

headerbar windowcontrols button.close:hover {
    background: @ng_danger;
    color: white;
}

/* ============================================================================
 * ナビゲーションビュー (左サイドバー)
 * ============================================================================ */
.navigation-sidebar,
navigationview > .sidebar {
    background: @ng_bg_alt;
    border-right: 1px solid @ng_stroke;
    border-radius: 0 0 0 12px;
    padding: 8px;
}

.navigation-sidebar row {
    border-radius: 6px;
    padding: 8px 12px;
    margin: 1px 0;
    transition: background 120ms ease-out, color 120ms ease-out;
}

.navigation-sidebar row:hover {
    background: rgba(0, 0, 0, 0.04);
}

.navigation-sidebar row:selected {
    background: rgba(0, 0, 0, 0.06);
}

.navigation-sidebar row:selected .navigation-icon {
    color: @ng_accent;
}

.navigation-sidebar row:selected label {
    font-weight: 600;
}

/* サイドバー下部のアクセントバー (WinUI 3 の left rail) */
.navigation-sidebar row:selected::before {
    content: "";
    position: absolute;
    left: 0;
    top: 25%;
    height: 50%;
    width: 3px;
    background: @ng_accent;
    border-radius: 2px;
}

/* ============================================================================
 * カード (WinUI の SettingsCard 風)
 * ============================================================================ */
.card,
preferencesgroup {
    background: @ng_card_bg;
    border: 1px solid @ng_stroke;
    border-radius: 8px;
    box-shadow: 0 1px 2px @ng_shadow;
    margin: 6px 0;
    padding: 0;
    transition: background 140ms ease-out, border-color 140ms ease-out;
}

.card:hover {
    background: @ng_card_bg_hover;
}

/* カード内の行 */
preferencesgroup row {
    padding: 14px 16px;
    border-radius: 0;
    transition: background 120ms ease-out;
}

preferencesgroup row:first-child {
    border-radius: 8px 8px 0 0;
}

preferencesgroup row:last-child {
    border-radius: 0 0 8px 8px;
}

preferencesgroup row:hover {
    background: rgba(0, 0, 0, 0.03);
}

preferencesgroup row .title {
    font-weight: 400;
    font-size: 14px;
    color: @ng_text_primary;
}

preferencesgroup row .subtitle {
    font-size: 12px;
    color: @ng_text_secondary;
}

/* ============================================================================
 * ボタン
 * ============================================================================ */
button {
    background: rgba(255, 255, 255, 0.9);
    border: 1px solid @ng_stroke_strong;
    border-radius: 4px;
    padding: 6px 14px;
    min-height: 32px;
    font-weight: 500;
    color: @ng_text_primary;
    transition: background 100ms ease-out,
                border-color 100ms ease-out,
                transform 80ms ease-out;
}

button:hover {
    background: rgba(249, 249, 249, 1);
    border-color: rgba(0, 0, 0, 0.22);
}

button:active {
    background: rgba(240, 240, 240, 1);
    transform: scale(0.98);
}

button:disabled {
    color: @ng_text_disabled;
    background: rgba(249, 249, 249, 0.5);
    border-color: rgba(0, 0, 0, 0.06);
}

button.suggested-action {
    background: @ng_accent;
    border-color: @ng_accent;
    color: @ng_accent_text;
}

button.suggested-action:hover {
    background: @ng_accent_hover;
    border-color: @ng_accent_hover;
}

button.suggested-action:active {
    background: @ng_accent_pressed;
    border-color: @ng_accent_pressed;
}

button.destructive-action {
    background: @ng_danger;
    border-color: @ng_danger;
    color: white;
}

button.flat {
    background: transparent;
    border-color: transparent;
}

button.flat:hover {
    background: rgba(0, 0, 0, 0.05);
}

/* 丸ボタン (WinUI の pill button) */
button.pill {
    border-radius: 16px;
    padding: 6px 20px;
}

/* ============================================================================
 * スイッチ (WinUI ToggleSwitch)
 * ============================================================================ */
switch {
    background: rgba(0, 0, 0, 0.30);
    border: 1px solid rgba(0, 0, 0, 0.05);
    border-radius: 12px;
    min-width: 40px;
    min-height: 20px;
    transition: background 180ms cubic-bezier(0.2, 0.0, 0, 1);
}

switch:checked {
    background: @ng_accent;
    border-color: @ng_accent;
}

switch > slider {
    background: white;
    border-radius: 999px;
    min-width: 12px;
    min-height: 12px;
    margin: 3px;
    box-shadow: 0 1px 2px rgba(0, 0, 0, 0.30);
    transition: margin 180ms cubic-bezier(0.2, 0.0, 0, 1);
}

switch:checked > slider {
    margin-left: 23px;
}

/* ============================================================================
 * セグメントコントロール (WinUI Segmented)
 * ============================================================================ */
.ngeos-segmented {
    background: rgba(0, 0, 0, 0.04);
    border: 1px solid @ng_stroke;
    border-radius: 6px;
    padding: 2px;
}

button.ngeos-segment {
    background: transparent;
    border: none;
    border-radius: 4px;
    padding: 6px 16px;
    font-weight: 400;
    min-height: 28px;
    transition: background 140ms ease-out, transform 100ms ease-out;
}

button.ngeos-segment:hover {
    background: rgba(0, 0, 0, 0.04);
}

button.ngeos-segment:checked {
    background: white;
    box-shadow: 0 1px 2px rgba(0, 0, 0, 0.10);
    font-weight: 600;
}

/* ============================================================================
 * 入力欄
 * ============================================================================ */
entry, spinbutton, textview text {
    background: rgba(255, 255, 255, 0.9);
    border: 1px solid @ng_stroke_strong;
    border-bottom: 2px solid @ng_stroke_strong;
    border-radius: 4px;
    padding: 6px 10px;
    min-height: 32px;
    color: @ng_text_primary;
    transition: border-color 120ms ease-out, background 120ms ease-out;
}

entry:focus, spinbutton:focus {
    border-bottom-color: @ng_accent;
    background: white;
    outline: none;
}

/* ============================================================================
 * スクロールバー
 * ============================================================================ */
scrollbar slider {
    background: rgba(0, 0, 0, 0.20);
    border-radius: 999px;
    min-width: 6px;
    min-height: 6px;
    transition: background 120ms ease-out;
}

scrollbar slider:hover {
    background: rgba(0, 0, 0, 0.40);
}

/* ============================================================================
 * ポップオーバー / メニュー
 * ============================================================================ */
popover, menu {
    background: rgba(249, 249, 249, 0.98);
    border: 1px solid @ng_stroke;
    border-radius: 8px;
    box-shadow: 0 8px 24px rgba(0, 0, 0, 0.12);
    padding: 4px;
}

popover modelbutton {
    border-radius: 4px;
    padding: 8px 12px;
    transition: background 100ms ease-out;
}

popover modelbutton:hover {
    background: rgba(0, 0, 0, 0.05);
}

/* ============================================================================
 * ダイアログ
 * ============================================================================ */
window.dialog {
    border-radius: 8px;
    box-shadow: 0 16px 48px rgba(0, 0, 0, 0.24);
}

/* ============================================================================
 * アニメーション: ページ遷移
 * ============================================================================ */
navigationview stack {
    transition: opacity 200ms ease-out, transform 200ms cubic-bezier(0.2, 0.0, 0, 1);
}

/* ============================================================================
 * セクション見出し
 * ============================================================================ */
.ngeos-section-title {
    font-size: 14px;
    font-weight: 600;
    color: @ng_text_primary;
    padding: 12px 4px 4px 4px;
    letter-spacing: 0.1px;
}

.ngeos-page-title {
    font-size: 28px;
    font-weight: 600;
    color: @ng_text_primary;
    letter-spacing: -0.2px;
    padding: 8px 0 16px 0;
}

.ngeos-value {
    color: @ng_text_secondary;
    font-variant-numeric: tabular-nums;
    font-size: 14px;
}

/* ============================================================================
 * Mica 効果 (CSS で模擬)
 * ============================================================================ */
.mica-background {
    background: linear-gradient(135deg,
        rgba(243, 243, 243, 0.95) 0%,
        rgba(232, 232, 232, 0.92) 100%);
}

/* ============================================================================
 * ダークモード
 * ============================================================================ */
window.background.dark,
@media (prefers-color-scheme: dark) {
    /* ダークモードは gsettings の prefer-dark で切り替わる */
}

/* ============================================================================
 * アニメーション定数 (必要に応じて)
 * ============================================================================ */
@keyframes ngeos-fade-in {
    from { opacity: 0; }
    to   { opacity: 1; }
}

@keyframes ngeos-slide-up {
    from { opacity: 0; transform: translateY(8px); }
    to   { opacity: 1; transform: translateY(0); }
}

.animate-fade-in {
    animation: ngeos-fade-in 200ms ease-out;
}

.animate-slide-up {
    animation: ngeos-slide-up 240ms cubic-bezier(0.2, 0.0, 0, 1);
}
CSSEOF

# シンボリックリンク (旧 liquid-glass.css を参照しているアプリのため)
ln -sf /usr/share/ngeos/css/fluent.css /usr/share/ngeos/css/liquid-glass.css

cat > /usr/local/bin/ngeos-apply-fluent << 'EOF'
#!/bin/bash
GTK4_DIR="$HOME/.config/gtk-4.0"
mkdir -p "$GTK4_DIR"
echo '@import url("/usr/share/ngeos/css/fluent.css");' > "$GTK4_DIR/gtk.css"
echo "Fluent テーマを適用しました。アプリを再起動してください。"
EOF
chmod +x /usr/local/bin/ngeos-apply-fluent
