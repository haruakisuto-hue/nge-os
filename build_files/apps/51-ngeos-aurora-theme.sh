#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Aurora — 洗練された独自 UI とアニメーションを全 GTK アプリへ
#  * GTK4 / libadwaita: 独自トークン + 独自モーション（light / dark 自動切替）
#  * GTK3: 独自トークン + モーション + ダークテーマ
#  * コントロールパネル専用 CSS（ngeos-panel.css）
# すべての GTK アプリが ~/.config/gtk-4.0 / gtk-3.0 と
# /usr/share/themes/NgeOS-Fluent を経由して読み込む。
# ============================================================================

mkdir -p /usr/share/ngeos/css
mkdir -p /usr/share/themes/NgeOS-Fluent/gtk-4.0
mkdir -p /usr/share/themes/NgeOS-Fluent/gtk-3.0
mkdir -p /etc/gtk-4.0 /etc/gtk-3.0

THEME4=/usr/share/themes/NgeOS-Fluent/gtk-4.0
THEME3=/usr/share/themes/NgeOS-Fluent/gtk-3.0

# ============================================================================
# 1. GTK4 / libadwaita 本体テーマ
# ============================================================================
cat > "$THEME4/ngeos.css" << 'CSSEOF'
/* ============================================================================
 * NgeOS Aurora — GTK4 / libadwaita theme
 *  Designed for NgeOS. Soft porcelain in light, deep midnight glass in dark.
 *  One motion language: rise, spring, glow.
 * ============================================================================ */

/* ---- Tokens (light) ---------------------------------------------------- */
@define-color ng_grad_start     #f9fbff;
@define-color ng_grad_mid       #f3f1fc;
@define-color ng_grad_end       #edf6fd;

@define-color ng_surface        rgba(255, 255, 255, 0.74);
@define-color ng_surface_strong rgba(255, 255, 255, 0.94);
@define-color ng_surface_hover  rgba(255, 255, 255, 1.0);
@define-color ng_sunken         rgba(15, 35, 80, 0.05);
@define-color ng_stroke         rgba(15, 35, 80, 0.085);
@define-color ng_stroke_strong  rgba(15, 35, 80, 0.16);
@define-color ng_text           #111a2e;
@define-color ng_text_dim       rgba(17, 26, 46, 0.60);
@define-color ng_text_faint     rgba(17, 26, 46, 0.38);
@define-color ng_header         rgba(251, 252, 255, 0.80);
@define-color ng_popover        rgba(253, 254, 255, 0.97);
@define-color ng_shadow         rgba(14, 28, 72, 0.16);
@define-color ng_on_glass       rgba(255, 255, 255, 0.55);

/* Accent (上書き可能: ~/.config/ngeos/accent.css) */
@define-color ng_accent         #2f6bff;
@define-color ng_accent_hover   #4b80ff;
@define-color ng_accent_fg      #ffffff;
@define-color ng_danger         #e5484d;
@define-color ng_warning        #f79009;
@define-color ng_success        #12b76a;

/* libadwaita 標準カラーも NgeOS の世界観に合わせる */
@define-color window_bg_color       @ng_grad_start;
@define-color window_fg_color       @ng_text;
@define-color view_bg_color         @ng_surface_strong;
@define-color view_fg_color         @ng_text;
@define-color headerbar_bg_color    @ng_header;
@define-color headerbar_fg_color    @ng_text;
@define-color headerbar_backdrop_color @ng_header;
@define-color headerbar_shade_color @ng_stroke;
@define-color sidebar_bg_color      transparent;
@define-color sidebar_fg_color      @ng_text;
@define-color sidebar_backdrop_color transparent;
@define-color sidebar_shade_color   @ng_stroke;
@define-color card_bg_color         @ng_surface;
@define-color card_fg_color         @ng_text;
@define-color card_shade_color      @ng_stroke;
@define-color popover_bg_color      @ng_popover;
@define-color popover_fg_color      @ng_text;
@define-color popover_shade_color   @ng_stroke;
@define-color dialog_bg_color       @ng_popover;
@define-color dialog_fg_color       @ng_text;
@define-color accent_bg_color       @ng_accent;
@define-color accent_fg_color       @ng_accent_fg;
@define-color accent_color          @ng_accent;
@define-color accent_hover_color    @ng_accent_hover;
@define-color destructive_bg_color  @ng_danger;
@define-color destructive_fg_color  #ffffff;
@define-color success_bg_color      @ng_success;
@define-color success_fg_color      #ffffff;
@define-color warning_bg_color      @ng_warning;
@define-color warning_fg_color      #1b1300;
@define-color error_bg_color        @ng_danger;
@define-color error_fg_color        #ffffff;
@define-color thumbnail_bg_color    @ng_sunken;
@define-color thumbnail_fg_color    @ng_text;

/* ---- Tokens (dark) ----------------------------------------------------- */
@media (prefers-color-scheme: dark) {
    @define-color ng_grad_start     #0b1021;
    @define-color ng_grad_mid       #10152c;
    @define-color ng_grad_end       #0b1a27;

    @define-color ng_surface        rgba(255, 255, 255, 0.055);
    @define-color ng_surface_strong rgba(255, 255, 255, 0.10);
    @define-color ng_surface_hover  rgba(255, 255, 255, 0.13);
    @define-color ng_sunken         rgba(0, 0, 0, 0.28);
    @define-color ng_stroke         rgba(255, 255, 255, 0.09);
    @define-color ng_stroke_strong  rgba(255, 255, 255, 0.20);
    @define-color ng_text           #eef2ff;
    @define-color ng_text_dim       rgba(226, 232, 255, 0.62);
    @define-color ng_text_faint     rgba(226, 232, 255, 0.36);
    @define-color ng_header         rgba(12, 16, 34, 0.78);
    @define-color ng_popover        rgba(22, 27, 48, 0.97);
    @define-color ng_shadow         rgba(0, 0, 0, 0.55);
    @define-color ng_on_glass       rgba(255, 255, 255, 0.06);

    /* アクセント色はライト/ダーク共通。ダーク側で上書きしない
       （上書きするとユーザー設定のアクセントがダークモードで効かない）。 */
    @define-color ng_danger         #ff6369;
    @define-color ng_warning        #ffb224;
    @define-color ng_success        #3dd68c;

    @define-color window_bg_color       @ng_grad_start;
    @define-color window_fg_color       @ng_text;
    @define-color view_bg_color         @ng_surface_strong;
    @define-color view_fg_color         @ng_text;
    @define-color headerbar_bg_color    @ng_header;
    @define-color headerbar_fg_color    @ng_text;
    @define-color headerbar_backdrop_color @ng_header;
    @define-color headerbar_shade_color @ng_stroke;
    @define-color sidebar_bg_color      transparent;
    @define-color sidebar_fg_color      @ng_text;
    @define-color sidebar_backdrop_color transparent;
    @define-color sidebar_shade_color   @ng_stroke;
    @define-color card_bg_color         @ng_surface;
    @define-color card_fg_color         @ng_text;
    @define-color card_shade_color      @ng_stroke;
    @define-color popover_bg_color      @ng_popover;
    @define-color popover_fg_color      @ng_text;
    @define-color popover_shade_color   @ng_stroke;
    @define-color dialog_bg_color       @ng_popover;
    @define-color dialog_fg_color       @ng_text;
    @define-color destructive_bg_color  @ng_danger;
    @define-color destructive_fg_color  #ffffff;
    @define-color success_bg_color      @ng_success;
    @define-color success_fg_color      #06210f;
    @define-color warning_bg_color      @ng_warning;
    @define-color warning_fg_color      #1b1300;
    @define-color error_bg_color        @ng_danger;
    @define-color error_fg_color        #ffffff;
    @define-color thumbnail_bg_color    @ng_sunken;
    @define-color thumbnail_fg_color    @ng_text;
}

/* ============================================================================
 * Motion — NgeOS Aurora の動き
 * ============================================================================ */
@keyframes ngeos-enter {
    from { opacity: 0; }
    to   { opacity: 1; }
}

@keyframes ngeos-rise {
    from { opacity: 0; transform: translateY(10px); }
    to   { opacity: 1; transform: translateY(0); }
}

@keyframes ngeos-pop-in {
    from { opacity: 0; transform: scale(0.95) translateY(4px); }
    to   { opacity: 1; transform: scale(1) translateY(0); }
}

@keyframes ngeos-pop {
    0%   { transform: scale(0.94); }
    55%  { transform: scale(1.03); }
    100% { transform: scale(1); }
}

@keyframes ngeos-select {
    0%   { opacity: 0.45; transform: translateX(-6px); }
    100% { opacity: 1; transform: translateX(0); }
}

@keyframes ngeos-knob {
    0%   { transform: scale(0.86); }
    60%  { transform: scale(1.10); }
    100% { transform: scale(1); }
}

@keyframes ngeos-check-pop {
    0%   { transform: scale(0.72); }
    60%  { transform: scale(1.12); }
    100% { transform: scale(1); }
}

@keyframes ngeos-focus-in {
    0%   { box-shadow: 0 0 0 0 alpha(@ng_accent, 0.45); }
    100% { box-shadow: 0 0 0 4px alpha(@ng_accent, 0.16); }
}

@keyframes ngeos-flow {
    0%, 100% { opacity: 0.72; }
    50%      { opacity: 1.0; }
}

@keyframes ngeos-toast-in {
    from { opacity: 0; transform: translateY(14px) scale(0.96); }
    to   { opacity: 1; transform: translateY(0) scale(1); }
}

@keyframes ngeos-dialog-in {
    from { opacity: 0; transform: translateY(14px) scale(0.97); }
    to   { opacity: 1; transform: translateY(0) scale(1); }
}

/* ============================================================================
 * Window / Headerbar
 * ============================================================================ */
window.background {
    background-color: @ng_grad_start;
    background-image: linear-gradient(155deg,
        @ng_grad_start 0%,
        @ng_grad_mid 52%,
        @ng_grad_end 100%);
    color: @ng_text;
    border-radius: 24px;
    animation: ngeos-enter 260ms ease-out;
}

window.csd {
    border-radius: 24px;
    box-shadow: 0 28px 70px -18px rgba(8, 18, 52, 0.38),
                0 4px 14px rgba(8, 18, 52, 0.12),
                0 0 0 1px alpha(@ng_stroke_strong, 0.55);
}

window.solid-csd {
    border-radius: 0;
}

window.maximized,
window.fullscreen,
window.tiled {
    border-radius: 0;
}

window.dialog,
window.messagedialog {
    border-radius: 24px;
    box-shadow: 0 32px 80px -20px rgba(0, 0, 0, 0.45),
                0 0 0 1px @ng_stroke;
    animation: ngeos-dialog-in 320ms cubic-bezier(0.22, 1.0, 0.36, 1);
}

headerbar {
    background-color: @ng_header;
    background-image: linear-gradient(180deg,
        alpha(@ng_on_glass, 0.55),
        alpha(@ng_on_glass, 0.0));
    border-bottom: 1px solid @ng_stroke;
    box-shadow: 0 1px 0 alpha(@ng_accent, 0.10),
                inset 0 -1px 0 alpha(@ng_on_glass, 0.35);
    min-height: 52px;
    padding: 0 12px;
    border-radius: 24px 24px 0 0;
    transition: background-color 220ms ease, box-shadow 220ms ease;
}

headerbar:backdrop {
    box-shadow: 0 1px 0 alpha(@ng_stroke, 0.6);
}

headerbar .title {
    font-weight: 700;
    font-size: 13px;
    letter-spacing: 0.3px;
    color: @ng_text;
}

headerbar .subtitle {
    font-size: 11px;
    color: @ng_text_dim;
}

headerbar windowcontrols button {
    border-radius: 999px;
    min-width: 28px;
    min-height: 28px;
    padding: 4px;
    background-color: transparent;
    border: none;
    box-shadow: none;
    color: @ng_text_dim;
    transition: background-color 160ms ease,
                color 160ms ease,
                transform 200ms cubic-bezier(0.34, 1.56, 0.64, 1);
}

headerbar windowcontrols button:hover {
    background-color: alpha(@ng_text, 0.08);
    color: @ng_text;
    transform: scale(1.10);
}

headerbar windowcontrols button:active {
    transform: scale(0.90);
}

headerbar windowcontrols button.close:hover {
    background-color: @ng_danger;
    color: #ffffff;
}

/* ============================================================================
 * Cards / Groups / Rows
 * ============================================================================ */
.card {
    background-color: @ng_surface;
    background-image: linear-gradient(160deg,
        alpha(@ng_on_glass, 0.45),
        alpha(@ng_on_glass, 0.0) 60%);
    border: 1px solid @ng_stroke;
    border-radius: 20px;
    box-shadow: 0 1px 2px alpha(@ng_shadow, 0.35),
                0 14px 34px -22px @ng_shadow;
    transition: background-color 220ms ease,
                border-color 220ms ease,
                box-shadow 240ms ease;
    animation: ngeos-rise 380ms cubic-bezier(0.22, 1.0, 0.36, 1) both;
}

.card:hover {
    background-color: @ng_surface_hover;
    border-color: @ng_stroke_strong;
    box-shadow: 0 2px 4px alpha(@ng_shadow, 0.35),
                0 18px 40px -22px @ng_shadow;
}

/* AdwPreferencesGroup: 見出しはカードの外、行は boxed-list のカード内に置く。
   グループ全体をカードにすると見出しが枠に重なり、余白が崩れる。 */
preferencesgroup {
    background-color: transparent;
    background-image: none;
    border: none;
    box-shadow: none;
    margin: 6px 0 18px 0;
    padding: 0;
    animation: ngeos-rise 380ms cubic-bezier(0.22, 1.0, 0.36, 1) both;
}

preferencesgroup > box:first-child {
    margin: 0 0 8px 6px;
}

list.boxed-list {
    background-color: @ng_surface;
    background-image: linear-gradient(160deg,
        alpha(@ng_on_glass, 0.45),
        alpha(@ng_on_glass, 0.0) 60%);
    border: 1px solid @ng_stroke;
    border-radius: 20px;
    box-shadow: 0 1px 2px alpha(@ng_shadow, 0.35),
                0 14px 34px -22px @ng_shadow;
    padding: 4px;
}

preferencesgroup row,
list.boxed-list > row,
listbox > row {
    border-radius: 14px;
    padding: 10px 14px;
    min-height: 46px;
    margin: 2px 4px;
    transition: background-color 180ms ease,
                box-shadow 200ms ease,
                color 180ms ease;
}

preferencesgroup row:hover,
list.boxed-list > row:hover,
listbox > row:hover {
    background-color: alpha(@ng_text, 0.04);
}

row:active {
    background-color: alpha(@ng_accent, 0.12);
}

row:selected,
list > row:selected {
    background-color: alpha(@ng_accent, 0.14);
}

preferencesgroup row .title,
row .title {
    font-weight: 600;
    color: @ng_text;
}

preferencesgroup row .subtitle,
row .subtitle {
    font-size: 12px;
    margin-top: 2px;
    color: @ng_text_dim;
}

.dim-label {
    color: @ng_text_dim;
    opacity: 1;
}

.caption {
    font-size: 11px;
    color: @ng_text_dim;
}

.heading {
    font-weight: 700;
    color: @ng_text;
}

/* ============================================================================
 * Buttons
 * ============================================================================ */
button {
    background-color: @ng_surface_strong;
    background-image: linear-gradient(180deg,
        alpha(@ng_on_glass, 0.65),
        alpha(@ng_on_glass, 0.0));
    color: @ng_text;
    border: 1px solid @ng_stroke;
    border-radius: 999px;
    padding: 9px 22px;
    min-height: 38px;
    font-weight: 600;
    box-shadow: 0 1px 2px alpha(@ng_shadow, 0.30);
    transition: background-color 180ms ease,
                border-color 180ms ease,
                box-shadow 220ms ease,
                color 180ms ease,
                transform 200ms cubic-bezier(0.34, 1.56, 0.64, 1);
}

button:hover {
    background-color: @ng_surface_hover;
    border-color: alpha(@ng_accent, 0.40);
    box-shadow: 0 6px 18px -8px alpha(@ng_accent, 0.55),
                0 1px 2px alpha(@ng_shadow, 0.30);
    transform: translateY(-1px);
}

button:active {
    transform: scale(0.96);
    box-shadow: inset 0 1px 3px alpha(@ng_shadow, 0.45);
}

button:focus-visible {
    outline: 2px solid alpha(@ng_accent, 0.65);
    outline-offset: 2px;
}

button:disabled {
    opacity: 0.45;
    transform: none;
}

button.suggested-action {
    background-color: @ng_accent;
    background-image: linear-gradient(135deg,
        @ng_accent 0%,
        @ng_accent_hover 100%);
    border-color: transparent;
    color: @ng_accent_fg;
    box-shadow: 0 6px 18px -6px alpha(@ng_accent, 0.65);
}

button.suggested-action:hover {
    background-image: linear-gradient(135deg,
        @ng_accent_hover 0%,
        @ng_accent_hover 100%);
    border-color: transparent;
    box-shadow: 0 10px 26px -6px alpha(@ng_accent, 0.75);
}

button.destructive-action {
    background-color: @ng_danger;
    background-image: linear-gradient(135deg,
        @ng_danger 0%,
        alpha(@ng_danger, 0.80) 100%);
    border-color: transparent;
    color: #ffffff;
    box-shadow: 0 6px 18px -6px alpha(@ng_danger, 0.55);
}

button.flat {
    background-color: transparent;
    background-image: none;
    border-color: transparent;
    box-shadow: none;
}

button.flat:hover {
    background-color: alpha(@ng_accent, 0.12);
    border-color: alpha(@ng_accent, 0.22);
    color: @ng_accent;
    box-shadow: none;
}

button.pill {
    border-radius: 999px;
    padding: 10px 28px;
}

button.circular,
button.circular-button,
button.image-button {
    border-radius: 999px;
    padding: 8px;
    min-width: 38px;
    min-height: 38px;
}

button.osd {
    background-color: alpha(@ng_text, 0.82);
    color: @ng_grad_start;
    border-color: transparent;
}

/* ============================================================================
 * Entries / Inputs
 * ============================================================================ */
entry,
spinbutton,
searchentry,
passwordentry {
    background-color: @ng_surface_strong;
    color: @ng_text;
    border: 1px solid @ng_stroke;
    border-radius: 14px;
    padding: 10px 14px;
    min-height: 40px;
    box-shadow: inset 0 1px 2px alpha(@ng_shadow, 0.20);
    transition: border-color 180ms ease,
                box-shadow 220ms ease,
                background-color 180ms ease;
}

entry:hover,
spinbutton:hover,
searchentry:hover {
    border-color: @ng_stroke_strong;
}

entry:focus-within,
entry:focus,
spinbutton:focus-within,
spinbutton:focus,
searchentry:focus-within {
    border-color: @ng_accent;
    background-color: @ng_surface_hover;
    box-shadow: 0 0 0 4px alpha(@ng_accent, 0.16);
    animation: ngeos-focus-in 320ms ease-out;
    outline: none;
}

entry selection,
textview selection,
label selection {
    background-color: alpha(@ng_accent, 0.30);
    color: @ng_text;
}

searchentry {
    border-radius: 999px;
    padding: 0 16px;
}

searchentry entry {
    border: none;
    background-color: transparent;
    box-shadow: none;
    min-height: 38px;
    padding: 0;
}

textview text {
    background-color: @ng_surface_strong;
    color: @ng_text;
    border-radius: 14px;
}

dropdown > popover.menu > contents,
dropdown > button,
menubutton > button {
    border-radius: 14px;
}

spinbutton > button {
    border-radius: 999px;
    padding: 6px;
    min-height: 28px;
    min-width: 28px;
}

/* ============================================================================
 * Switch / Check / Radio
 * ============================================================================ */
switch {
    background-color: alpha(@ng_text, 0.18);
    border: 1px solid @ng_stroke;
    border-radius: 999px;
    min-width: 54px;
    min-height: 30px;
    padding: 0;
    box-shadow: inset 0 1px 3px alpha(@ng_shadow, 0.35);
    transition: background-color 260ms cubic-bezier(0.22, 1.0, 0.36, 1),
                border-color 260ms ease,
                box-shadow 260ms ease;
}

switch:hover {
    box-shadow: inset 0 1px 3px alpha(@ng_shadow, 0.35),
                0 0 0 4px alpha(@ng_accent, 0.14);
}

switch:checked {
    background-color: @ng_accent;
    border-color: transparent;
    box-shadow: 0 4px 14px -4px alpha(@ng_accent, 0.65);
}

switch > slider {
    background-color: #ffffff;
    border-radius: 999px;
    min-width: 22px;
    min-height: 22px;
    margin: 3px;
    box-shadow: 0 1px 3px rgba(0, 0, 0, 0.30);
    transition: margin 300ms cubic-bezier(0.34, 1.56, 0.64, 1),
                background-color 200ms ease;
}

switch:checked > slider {
    margin-left: 27px;
    animation: ngeos-knob 320ms cubic-bezier(0.34, 1.56, 0.64, 1);
}

checkbutton check,
radiobutton radio {
    background-color: @ng_surface_strong;
    border: 2px solid @ng_stroke_strong;
    border-radius: 7px;
    min-width: 18px;
    min-height: 18px;
    transition: background-color 180ms ease,
                border-color 180ms ease,
                box-shadow 200ms ease;
}

radiobutton radio {
    border-radius: 999px;
}

checkbutton check:hover,
radiobutton radio:hover {
    border-color: @ng_accent;
    box-shadow: 0 0 0 4px alpha(@ng_accent, 0.14);
}

checkbutton check:checked,
radiobutton radio:checked {
    background-color: @ng_accent;
    border-color: @ng_accent;
    color: @ng_accent_fg;
    box-shadow: 0 4px 12px -4px alpha(@ng_accent, 0.65);
    animation: ngeos-check-pop 300ms cubic-bezier(0.34, 1.56, 0.64, 1);
}

/* ============================================================================
 * Scale / Progress / Level
 * ============================================================================ */
scale trough {
    background-color: alpha(@ng_text, 0.13);
    border-radius: 999px;
    min-height: 8px;
    min-width: 8px;
}

scale highlight {
    background-color: @ng_accent;
    background-image: linear-gradient(90deg,
        alpha(@ng_accent, 0.70),
        @ng_accent);
    border-radius: 999px;
    transition: background-color 180ms ease;
}

scale slider {
    background-color: #ffffff;
    border: 1px solid @ng_stroke_strong;
    border-radius: 999px;
    min-width: 20px;
    min-height: 20px;
    box-shadow: 0 2px 6px alpha(@ng_shadow, 0.45);
    transition: transform 220ms cubic-bezier(0.34, 1.56, 0.64, 1),
                border-color 200ms ease,
                box-shadow 220ms ease;
}

scale slider:hover {
    border-color: @ng_accent;
    transform: scale(1.15);
    box-shadow: 0 0 0 5px alpha(@ng_accent, 0.18),
                0 2px 6px alpha(@ng_shadow, 0.40);
}

scale slider:active {
    transform: scale(1.04);
    border-color: @ng_accent;
    box-shadow: 0 0 0 7px alpha(@ng_accent, 0.22);
}

scale marks mark {
    color: @ng_text_faint;
}

scale marks mark indicator {
    background-color: @ng_text_faint;
    min-height: 6px;
    min-width: 2px;
}

progressbar trough {
    background-color: alpha(@ng_text, 0.11);
    border-radius: 999px;
    min-height: 8px;
}

progressbar progress {
    background-color: @ng_accent;
    background-image: linear-gradient(90deg,
        alpha(@ng_accent, 0.62),
        @ng_accent 60%,
        @ng_accent_hover);
    border-radius: 999px;
    transition: background-color 260ms ease;
    animation: ngeos-flow 2.6s ease-in-out infinite;
}

levelbar trough {
    background-color: alpha(@ng_text, 0.11);
    border-radius: 999px;
    min-height: 8px;
}

levelbar block {
    border-radius: 999px;
    transition: background-color 260ms ease;
}

levelbar block.filled {
    background-color: @ng_accent;
}

levelbar block.filled.high,
levelbar block.filled.success {
    background-color: @ng_success;
}

/* ============================================================================
 * Sidebar navigation
 * ============================================================================ */
.navigation-sidebar {
    background-color: transparent;
    padding: 6px 4px;
}

.navigation-sidebar row {
    border-radius: 14px;
    margin: 3px 6px;
    padding: 10px 12px;
    border: 1px solid transparent;
    transition: background-color 200ms ease,
                border-color 200ms ease,
                box-shadow 220ms ease,
                transform 200ms cubic-bezier(0.34, 1.56, 0.64, 1);
}

.navigation-sidebar row:hover {
    background-color: alpha(@ng_text, 0.05);
}

.navigation-sidebar row:active {
    transform: scale(0.985);
}

.navigation-sidebar row:selected {
    background-color: alpha(@ng_accent, 0.14);
    background-image: linear-gradient(135deg,
        alpha(@ng_accent, 0.22),
        alpha(@ng_accent, 0.06));
    border-color: alpha(@ng_accent, 0.35);
    box-shadow: inset 3px 0 0 @ng_accent,
                0 8px 20px -14px alpha(@ng_accent, 0.70);
    animation: ngeos-select 300ms cubic-bezier(0.22, 1.0, 0.36, 1);
}

.navigation-sidebar row:selected label {
    font-weight: 700;
    color: @ng_text;
}

.navigation-sidebar image.navigation-icon {
    padding: 6px;
    border-radius: 11px;
    color: @ng_text_dim;
    background-color: alpha(@ng_text, 0.06);
    transition: background-color 200ms ease,
                color 200ms ease,
                transform 200ms cubic-bezier(0.34, 1.56, 0.64, 1);
}

.navigation-sidebar row:hover image.navigation-icon {
    color: @ng_accent;
    transform: scale(1.08);
}

.navigation-sidebar row:selected image.navigation-icon {
    color: @ng_accent_fg;
    background-color: @ng_accent;
    background-image: linear-gradient(135deg,
        @ng_accent,
        @ng_accent_hover);
    box-shadow: 0 4px 12px -4px alpha(@ng_accent, 0.65);
}

/* ============================================================================
 * Popover / Menu / Dialog
 * ============================================================================ */
popover > contents,
popover.background > contents,
menu > contents {
    background-color: @ng_popover;
    color: @ng_text;
    border: 1px solid @ng_stroke;
    border-radius: 18px;
    padding: 6px;
    box-shadow: 0 22px 52px -16px rgba(8, 18, 52, 0.42),
                0 3px 10px rgba(8, 18, 52, 0.12);
    animation: ngeos-pop-in 220ms cubic-bezier(0.22, 1.0, 0.36, 1);
}

popover > arrow {
    background-color: @ng_popover;
    border-color: @ng_stroke;
}

popover modelbutton,
popover button {
    border-radius: 12px;
    padding: 9px 14px;
    min-height: 32px;
    background-color: transparent;
    background-image: none;
    border: none;
    box-shadow: none;
    font-weight: 500;
    transition: background-color 160ms ease, color 160ms ease;
}

popover modelbutton:hover,
popover button:hover {
    background-color: alpha(@ng_accent, 0.12);
    color: @ng_accent;
    transform: none;
    box-shadow: none;
}

popover modelbutton:active,
popover button:active {
    background-color: alpha(@ng_accent, 0.20);
    transform: none;
}

/* ============================================================================
 * Tabs / Notebook / Panels
 * ============================================================================ */
tabbar tab,
notebook > header tab {
    border-radius: 12px;
    padding: 8px 14px;
    margin: 2px;
    transition: background-color 180ms ease,
                box-shadow 200ms ease,
                color 180ms ease;
}

tabbar tab:hover,
notebook > header tab:hover {
    background-color: alpha(@ng_text, 0.05);
}

tabbar tab:checked,
notebook > header tab:checked {
    background-color: alpha(@ng_accent, 0.14);
    box-shadow: inset 0 -2px 0 @ng_accent;
    color: @ng_text;
}

notebook > stack {
    background-color: transparent;
}

banner {
    background-color: alpha(@ng_accent, 0.10);
    border-bottom: 1px solid @ng_stroke;
}

expander > title:hover {
    background-color: alpha(@ng_text, 0.04);
    border-radius: 12px;
}

expander arrow {
    transition: transform 240ms cubic-bezier(0.34, 1.56, 0.64, 1);
}

frame > border {
    border: 1px solid @ng_stroke;
    border-radius: 18px;
}

separator {
    background-color: @ng_stroke;
    min-height: 1px;
    min-width: 1px;
}

/* ============================================================================
 * Scrollbar / Tooltip / Toast
 * ============================================================================ */
scrollbar slider {
    background-color: alpha(@ng_text, 0.22);
    border-radius: 999px;
    min-width: 9px;
    min-height: 9px;
    border: 2px solid transparent;
    background-clip: padding-box;
    transition: background-color 180ms ease, min-width 180ms ease;
}

scrollbar slider:hover {
    background-color: @ng_accent;
    min-width: 11px;
}

tooltip {
    background-color: alpha(@ng_text, 0.94);
    color: @ng_grad_start;
    border-radius: 10px;
    padding: 6px 10px;
    box-shadow: 0 10px 28px -10px rgba(0, 0, 0, 0.45);
}

toast {
    background-color: @ng_popover;
    color: @ng_text;
    border: 1px solid @ng_stroke;
    border-radius: 999px;
    padding: 10px 20px;
    box-shadow: 0 18px 44px -14px rgba(8, 18, 52, 0.40),
                0 0 0 1px alpha(@ng_accent, 0.18);
    animation: ngeos-toast-in 340ms cubic-bezier(0.22, 1.0, 0.36, 1);
}

toast button {
    min-height: 30px;
    padding: 4px 14px;
}

/* ============================================================================
 * Calendar / Color chooser / Misc
 * ============================================================================ */
calendar {
    border-radius: 16px;
}

calendar > header button {
    border-radius: 999px;
    min-height: 30px;
    padding: 4px 10px;
}

avatar {
    border-radius: 999px;
    box-shadow: 0 4px 14px -6px @ng_shadow;
}

.accent {
    color: @ng_accent;
}

.error {
    color: @ng_danger;
}

.warning {
    color: @ng_warning;
}

.success {
    color: @ng_success;
}

/* ============================================================================
 * Motion system v2 — ColorOS 風の軽いバネ + Apple 風の統一感
 * ============================================================================ */
@keyframes ngeos-page-in {
    from { opacity: 0; transform: translateY(14px) scale(0.992); }
    to   { opacity: 1; transform: translateY(0) scale(1); }
}

@keyframes ngeos-row-in {
    from { opacity: 0; transform: translateY(6px); }
    to   { opacity: 1; transform: translateY(0); }
}

@keyframes ngeos-tap {
    0%   { transform: scale(1); }
    40%  { transform: scale(0.965); }
    100% { transform: scale(1); }
}

/* 画面・ページの切替は柔らかく浮かび上がる */
stack > child,
navigationview > page,
.ngeos-page {
    animation: ngeos-page-in 460ms cubic-bezier(0.22, 1.0, 0.36, 1) both;
}

/* 行・カードは少しだけ弾むように現れる */
list > row,
listbox > row,
preferencesgroup row,
.card {
    animation: ngeos-row-in 340ms cubic-bezier(0.22, 1.0, 0.36, 1) both;
}

/* ライト/ダーク・アクセント切替を滑らかにつなぐ */
window.background,
headerbar,
.card,
list.boxed-list,
list.boxed-list > row,
entry,
spinbutton,
searchentry,
button,
switch,
popover > contents,
.toast,
.navigation-sidebar row {
    transition-property: background-color, color, border-color, box-shadow, transform;
    transition-duration: 280ms, 220ms, 280ms, 320ms, 220ms;
    transition-timing-function: cubic-bezier(0.22, 1.0, 0.36, 1);
}

/* Apple 風: 押し込みは小さく、離すと戻る */
button:active {
    animation: ngeos-tap 220ms cubic-bezier(0.22, 1.0, 0.36, 1);
}

button.suggested-action:hover {
    transform: translateY(-1px) scale(1.015);
}

/* 選択行はアクセントの縦バーで統一 */
list.boxed-list > row:selected,
row.selected {
    box-shadow: inset 3px 0 0 @ng_accent;
}

/* フォーカスリングを全コントロールで統一 */
button:focus-visible,
entry:focus-visible,
spinbutton:focus-visible,
searchentry:focus-visible,
switch:focus-visible,
checkbutton:focus-visible,
radiobutton:focus-visible,
scale:focus-visible,
row:focus-visible {
    outline: 2px solid alpha(@ng_accent, 0.70);
    outline-offset: 2px;
}

/* スイッチの状態変化にバネ感を追加 */
switch:checked {
    animation: ngeos-pop 260ms cubic-bezier(0.34, 1.56, 0.64, 1);
}

/* 文字組みの統一 */
.ngeos-page-title {
    letter-spacing: -0.2px;
}

.heading,
.ngeos-section-title {
    letter-spacing: 0.1px;
}

/* スクロールバーは控えめに、操作時だけ濃く */
scrollbar slider {
    opacity: 0.65;
    transition: opacity 220ms ease,
                background-color 220ms ease,
                min-width 220ms ease;
}

scrollbar slider:hover {
    opacity: 1;
}

/* トーストはアクセントの柔らかい光で統一 */
toast {
    border-radius: 999px;
    box-shadow: 0 24px 60px -18px rgba(8, 18, 52, 0.45),
                0 0 0 1px alpha(@ng_accent, 0.22),
                0 0 0 6px alpha(@ng_accent, 0.06);
}

/* ============================================================================
 * Accessibility — 動きを抑える設定を尊重する
 * ============================================================================ */
@media (prefers-reduced-motion: reduce) {
    window,
    .card,
    preferencesgroup,
    preferencesgroup row,
    list > row,
    listbox > row,
    stack > child,
    navigationview > page,
    .ngeos-page,
    popover > contents,
    menu > contents,
    toast,
    window.dialog,
    button,
    switch,
    switch:checked > slider,
    checkbutton check:checked,
    radiobutton radio:checked,
    .navigation-sidebar row:selected,
    progressbar progress,
    scrollbar slider {
        animation: none;
        transition: none;
    }
}
CSSEOF

# ============================================================================
# 2. コントロールパネル専用 CSS
# ============================================================================
cat > "$THEME4/ngeos-panel.css" << 'CSSEOF'
/* ============================================================================
 * NgeOS Aurora — Control Panel
 * ============================================================================ */

@keyframes ngeos-brand-glow {
    0%, 100% {
        box-shadow: 0 4px 14px -4px alpha(@ng_accent, 0.55);
    }
    50% {
        box-shadow: 0 6px 24px -2px alpha(@ng_accent, 0.85);
    }
}

@keyframes ngeos-title-in {
    from { opacity: 0; transform: translateY(8px); }
    to   { opacity: 1; transform: translateY(0); }
}

.ngeos-sidebar {
    background-image: linear-gradient(180deg,
        alpha(@ng_accent, 0.08) 0%,
        alpha(@ng_accent, 0.00) 42%);
    border-right: 1px solid @ng_stroke;
}

.ngeos-brand {
    padding: 2px;
}

.ngeos-brand-logo {
    color: @ng_accent_fg;
    background-color: @ng_accent;
    background-image: linear-gradient(135deg, @ng_accent, @ng_accent_hover);
    padding: 9px;
    border-radius: 15px;
    animation: ngeos-brand-glow 4.5s ease-in-out infinite;
}

.ngeos-brand-title {
    font-size: 18px;
    font-weight: 800;
    letter-spacing: 0.4px;
    color: @ng_text;
}

.ngeos-brand-sub {
    font-size: 11px;
    color: @ng_text_dim;
}

.ngeos-search {
    border-radius: 999px;
    background-color: @ng_surface_strong;
    border: 1px solid @ng_stroke;
    min-height: 38px;
    transition: border-color 180ms ease, box-shadow 220ms ease;
}

.ngeos-search:focus-within {
    border-color: @ng_accent;
    box-shadow: 0 0 0 4px alpha(@ng_accent, 0.16);
}

.ngeos-page-title {
    font-size: 26px;
    font-weight: 800;
    letter-spacing: 0.2px;
    color: @ng_text;
    margin: 10px 4px 6px 4px;
    animation: ngeos-title-in 420ms cubic-bezier(0.22, 1.0, 0.36, 1);
}

.ngeos-section-title {
    font-size: 12px;
    font-weight: 700;
    letter-spacing: 0.8px;
    color: @ng_accent;
    padding: 18px 6px 4px 6px;
    animation: ngeos-enter 320ms ease-out;
}

.ngeos-value {
    color: @ng_text_dim;
    font-weight: 600;
    font-size: 13px;
    font-variant-numeric: tabular-nums;
}

.ngeos-vol-btn {
    border-radius: 999px;
    min-width: 40px;
    min-height: 40px;
    padding: 0;
    font-size: 20px;
    font-weight: 700;
    background-color: alpha(@ng_accent, 0.12);
    border: 1px solid alpha(@ng_accent, 0.28);
    color: @ng_accent;
    box-shadow: none;
}

.ngeos-vol-btn:hover {
    background-color: @ng_accent;
    background-image: linear-gradient(135deg, @ng_accent, @ng_accent_hover);
    color: @ng_accent_fg;
    border-color: transparent;
    box-shadow: 0 6px 18px -6px alpha(@ng_accent, 0.70);
}

.ngeos-segmented {
    background-color: @ng_sunken;
    border: 1px solid @ng_stroke;
    border-radius: 999px;
    padding: 4px;
    box-shadow: inset 0 1px 3px alpha(@ng_shadow, 0.25);
}

button.ngeos-segment {
    background-color: transparent;
    background-image: none;
    border: none;
    border-radius: 999px;
    padding: 7px 18px;
    min-height: 30px;
    font-weight: 600;
    color: @ng_text_dim;
    box-shadow: none;
    transition: background-color 220ms cubic-bezier(0.22, 1.0, 0.36, 1),
                color 200ms ease,
                box-shadow 220ms ease,
                transform 200ms cubic-bezier(0.34, 1.56, 0.64, 1);
}

button.ngeos-segment:hover {
    color: @ng_text;
    transform: none;
    box-shadow: none;
}

button.ngeos-segment:checked {
    background-color: @ng_accent;
    background-image: linear-gradient(135deg, @ng_accent, @ng_accent_hover);
    color: @ng_accent_fg;
    box-shadow: 0 4px 14px -4px alpha(@ng_accent, 0.70);
    animation: ngeos-pop 280ms cubic-bezier(0.34, 1.56, 0.64, 1);
}

.wallpaper-selected {
    border: 3px solid @ng_accent;
    border-radius: 16px;
    box-shadow: 0 0 0 4px alpha(@ng_accent, 0.20),
                0 10px 26px -10px alpha(@ng_accent, 0.60);
    animation: ngeos-pop 300ms cubic-bezier(0.34, 1.56, 0.64, 1);
}

.ngeos-sidebar .navigation-sidebar row label {
    transition: color 180ms ease;
}
CSSEOF

# ============================================================================
# 3. GTK4 テーマのエントリポイント（テーマ単体で完結 → Flatpak でも動く）
# ============================================================================
cat > "$THEME4/gtk.css" << 'EOF'
@import url("ngeos.css");
EOF

# /usr/share/ngeos/css はテーマへの参照にする（上書きパッチより後に実行）
cat > /usr/share/ngeos/css/ngeos.css << 'EOF'
/* NgeOS Aurora — 実体は /usr/share/themes/NgeOS-Fluent/gtk-4.0/ngeos.css */
@import url("/usr/share/themes/NgeOS-Fluent/gtk-4.0/ngeos.css");
EOF

cat > /usr/share/ngeos/css/ngeos-panel.css << 'EOF'
@import url("/usr/share/themes/NgeOS-Fluent/gtk-4.0/ngeos-panel.css");
EOF

cat > /usr/share/ngeos/css/fluent.css << 'EOF'
@import url("/usr/share/themes/NgeOS-Fluent/gtk-4.0/ngeos.css");
@import url("/usr/share/themes/NgeOS-Fluent/gtk-4.0/ngeos-panel.css");
EOF

cat > /usr/share/ngeos/css/rounder.css << 'EOF'
/* NgeOS Aurora に統合済み */
EOF

cat > /usr/share/ngeos/css/liquid-glass.css << 'EOF'
/* 旧名称の互換ファイル — NgeOS Aurora を参照 */
@import url("/usr/share/themes/NgeOS-Fluent/gtk-4.0/ngeos.css");
EOF

# ============================================================================
# 4. GTK3 テーマ（トークンは gtk.css / gtk-dark.css 側で定義）
# ============================================================================
cat > "$THEME3/ngeos-gtk3.css" << 'CSSEOF'
/* ============================================================================
 * NgeOS Aurora — GTK3
 * ============================================================================ */

@keyframes ngeos-enter3 {
    from { opacity: 0; }
    to   { opacity: 1; }
}

@keyframes ngeos-rise3 {
    from { opacity: 0; }
    to   { opacity: 1; }
}

@keyframes ngeos-flow3 {
    0%, 100% { opacity: 0.72; }
    50%      { opacity: 1.0; }
}

window.background {
    background-color: @ng_grad_start;
    background-image: linear-gradient(155deg, @ng_grad_start, @ng_grad_mid 52%, @ng_grad_end);
    color: @ng_text;
    animation: ngeos-enter3 240ms ease-out;
}

headerbar {
    background-color: @ng_header;
    background-image: none;
    border-bottom: 1px solid @ng_stroke;
    box-shadow: none;
    min-height: 46px;
    padding: 0 10px;
}

headerbar .title {
    font-weight: 700;
    color: @ng_text;
}

headerbar button.titlebutton {
    border-radius: 999px;
    min-width: 26px;
    min-height: 26px;
    padding: 4px;
    background-color: transparent;
    border: none;
    box-shadow: none;
    transition: background-color 160ms ease, color 160ms ease;
}

headerbar button.titlebutton:hover {
    background-color: alpha(@ng_text, 0.08);
}

headerbar button.titlebutton.close:hover {
    background-color: @ng_danger;
    color: #ffffff;
}

.card,
frame > border {
    background-color: @ng_surface;
    border: 1px solid @ng_stroke;
    border-radius: 16px;
    box-shadow: 0 8px 24px -18px @ng_shadow;
    animation: ngeos-rise3 340ms ease-out;
}

row {
    border-radius: 12px;
    transition: background-color 180ms ease;
}

row:hover {
    background-color: alpha(@ng_text, 0.04);
}

button {
    background-color: @ng_surface_strong;
    background-image: none;
    color: @ng_text;
    border: 1px solid @ng_stroke;
    border-radius: 999px;
    padding: 7px 18px;
    min-height: 30px;
    font-weight: 600;
    box-shadow: 0 1px 2px alpha(@ng_shadow, 0.25);
    transition: background-color 180ms ease,
                border-color 180ms ease,
                box-shadow 200ms ease,
                color 180ms ease;
}

button:hover {
    background-color: @ng_surface_hover;
    border-color: alpha(@ng_accent, 0.40);
    box-shadow: 0 5px 16px -8px alpha(@ng_accent, 0.55);
}

button:active {
    background-color: alpha(@ng_accent, 0.16);
}

button.suggested-action {
    background-color: @ng_accent;
    border-color: transparent;
    color: @ng_accent_fg;
    box-shadow: 0 5px 16px -6px alpha(@ng_accent, 0.60);
}

button.destructive-action {
    background-color: @ng_danger;
    border-color: transparent;
    color: #ffffff;
}

button.flat {
    background-color: transparent;
    border-color: transparent;
    box-shadow: none;
}

button.flat:hover {
    background-color: alpha(@ng_accent, 0.12);
    color: @ng_accent;
}

entry,
spinbutton {
    background-color: @ng_surface_strong;
    color: @ng_text;
    border: 1px solid @ng_stroke;
    border-radius: 12px;
    padding: 8px 12px;
    min-height: 34px;
    transition: border-color 180ms ease, box-shadow 220ms ease;
}

entry:focus,
spinbutton:focus {
    border-color: @ng_accent;
    box-shadow: 0 0 0 4px alpha(@ng_accent, 0.16);
}

switch {
    background-color: alpha(@ng_text, 0.18);
    border: 1px solid @ng_stroke;
    border-radius: 999px;
    transition: background-color 260ms ease;
}

switch:checked {
    background-color: @ng_accent;
    border-color: transparent;
}

switch slider {
    background-color: #ffffff;
    border-radius: 999px;
    min-width: 20px;
    min-height: 20px;
    margin: 3px;
    box-shadow: 0 1px 3px rgba(0, 0, 0, 0.30);
    transition: margin 300ms cubic-bezier(0.34, 1.56, 0.64, 1);
}

switch:checked slider {
    margin-left: 24px;
}

checkbutton check,
radiobutton radio {
    background-color: @ng_surface_strong;
    border: 2px solid @ng_stroke_strong;
    border-radius: 6px;
    transition: background-color 180ms ease, border-color 180ms ease;
}

radiobutton radio {
    border-radius: 999px;
}

checkbutton check:checked,
radiobutton radio:checked {
    background-color: @ng_accent;
    border-color: @ng_accent;
    color: @ng_accent_fg;
}

scale trough {
    background-color: alpha(@ng_text, 0.13);
    border-radius: 999px;
    min-height: 6px;
}

scale highlight {
    background-color: @ng_accent;
    border-radius: 999px;
}

scale slider {
    background-color: #ffffff;
    border: 1px solid @ng_stroke_strong;
    border-radius: 999px;
    min-width: 18px;
    min-height: 18px;
    box-shadow: 0 2px 6px alpha(@ng_shadow, 0.40);
    transition: border-color 200ms ease, box-shadow 200ms ease;
}

scale slider:hover {
    border-color: @ng_accent;
    box-shadow: 0 0 0 5px alpha(@ng_accent, 0.18);
}

progressbar trough {
    background-color: alpha(@ng_text, 0.11);
    border-radius: 999px;
    min-height: 7px;
}

progressbar progress {
    background-color: @ng_accent;
    border-radius: 999px;
    animation: ngeos-flow3 2.6s ease-in-out infinite;
}

menu,
.menu,
popover {
    background-color: @ng_popover;
    color: @ng_text;
    border: 1px solid @ng_stroke;
    border-radius: 14px;
    padding: 4px;
    box-shadow: 0 18px 44px -14px rgba(8, 18, 52, 0.40);
}

menuitem {
    border-radius: 10px;
    padding: 8px 12px;
    transition: background-color 160ms ease, color 160ms ease;
}

menuitem:hover {
    background-color: alpha(@ng_accent, 0.12);
    color: @ng_accent;
}

scrollbar slider {
    background-color: alpha(@ng_text, 0.24);
    border-radius: 999px;
    min-width: 8px;
    min-height: 8px;
    transition: background-color 180ms ease;
}

scrollbar slider:hover {
    background-color: @ng_accent;
}

tooltip {
    background-color: alpha(@ng_text, 0.94);
    color: @ng_grad_start;
    border-radius: 10px;
    padding: 6px 10px;
}

.notebook tab {
    border-radius: 10px;
    padding: 6px 12px;
    transition: background-color 180ms ease;
}

.notebook tab:checked {
    background-color: alpha(@ng_accent, 0.14);
    box-shadow: inset 0 -2px 0 @ng_accent;
}

.pluma-menu,
.pluma-menu .menu,
.pluma-menu menuitem {
    border-radius: 10px;
}

.dim-label {
    color: @ng_text_dim;
    opacity: 1;
}

@media (prefers-reduced-motion: reduce) {
    window.background,
    .card,
    frame > border,
    progressbar progress {
        animation: none;
    }
}
CSSEOF

cat > "$THEME3/gtk.css" << 'EOF'
/* NgeOS Aurora (GTK3 / light) */
@import url("resource:///org/gtk/libgtk/theme/Adwaita/gtk-contained.css");
@define-color ng_grad_start     #f9fbff;
@define-color ng_grad_mid       #f3f1fc;
@define-color ng_grad_end       #edf6fd;
@define-color ng_surface        rgba(255, 255, 255, 0.74);
@define-color ng_surface_strong rgba(255, 255, 255, 0.94);
@define-color ng_surface_hover  rgba(255, 255, 255, 1.0);
@define-color ng_stroke         rgba(15, 35, 80, 0.085);
@define-color ng_stroke_strong  rgba(15, 35, 80, 0.16);
@define-color ng_text           #111a2e;
@define-color ng_text_dim       rgba(17, 26, 46, 0.60);
@define-color ng_header         rgba(251, 252, 255, 0.80);
@define-color ng_popover        rgba(253, 254, 255, 0.97);
@define-color ng_shadow         rgba(14, 28, 72, 0.16);
@define-color ng_accent         #2f6bff;
@define-color ng_accent_hover   #4b80ff;
@define-color ng_accent_fg      #ffffff;
@define-color ng_danger         #e5484d;
@define-color theme_selected_bg_color @ng_accent;
@define-color theme_selected_fg_color @ng_accent_fg;
@import url("ngeos-gtk3.css");
EOF

cat > "$THEME3/gtk-dark.css" << 'EOF'
/* NgeOS Aurora (GTK3 / dark) */
@import url("resource:///org/gtk/libgtk/theme/Adwaita/gtk-contained-dark.css");
@define-color ng_grad_start     #0b1021;
@define-color ng_grad_mid       #10152c;
@define-color ng_grad_end       #0b1a27;
@define-color ng_surface        rgba(255, 255, 255, 0.055);
@define-color ng_surface_strong rgba(255, 255, 255, 0.10);
@define-color ng_surface_hover  rgba(255, 255, 255, 0.13);
@define-color ng_stroke         rgba(255, 255, 255, 0.09);
@define-color ng_stroke_strong  rgba(255, 255, 255, 0.20);
@define-color ng_text           #eef2ff;
@define-color ng_text_dim       rgba(226, 232, 255, 0.62);
@define-color ng_header         rgba(12, 16, 34, 0.78);
@define-color ng_popover        rgba(22, 27, 48, 0.97);
@define-color ng_shadow         rgba(0, 0, 0, 0.55);
@define-color ng_accent         #5b8cff;
@define-color ng_accent_hover   #7aa2ff;
@define-color ng_accent_fg      #ffffff;
@define-color ng_danger         #ff6369;
@define-color theme_selected_bg_color @ng_accent;
@define-color theme_selected_fg_color @ng_accent_fg;
@import url("ngeos-gtk3.css");
EOF

# ============================================================================
# 5. メタテーマ / システム既定 / ユーザー設定
# ============================================================================
cat > /usr/share/themes/NgeOS-Fluent/index.theme << 'EOF'
[Desktop Entry]
Type=X-GNOME-Metatheme
Name=NgeOS Aurora
Name[ja]=NgeOS Aurora
Comment=NgeOS Aurora — refined animated theme for NgeOS
Comment[ja]=NgeOS Aurora — 洗練されたアニメーション付きテーマ
Encoding=UTF-8

[X-GNOME-Metatheme]
GtkTheme=NgeOS-Fluent
IconTheme=Adwaita
CursorTheme=Adwaita
ButtonLayout=:minimize,maximize,close
EOF

cat > /etc/gtk-4.0/settings.ini << 'EOF'
[Settings]
gtk-theme-name=NgeOS-Fluent
gtk-icon-theme-name=Adwaita
gtk-font-name=Noto Sans CJK JP 10
gtk-application-prefer-dark-theme=0
EOF

cat > /etc/gtk-3.0/settings.ini << 'EOF'
[Settings]
gtk-theme-name=NgeOS-Fluent
gtk-icon-theme-name=Adwaita
gtk-font-name=Noto Sans CJK JP 10
gtk-application-prefer-dark-theme=0
EOF

for d in /etc/skel /home/setup /root; do
    [ -d "$d" ] || continue
    mkdir -p "$d/.config/gtk-4.0" "$d/.config/gtk-3.0" 2>/dev/null || continue
    cat > "$d/.config/gtk-4.0/gtk.css" 2>/dev/null << 'EOF' || true
@import url("/usr/share/themes/NgeOS-Fluent/gtk-4.0/gtk.css");
EOF
    cat > "$d/.config/gtk-3.0/gtk.css" 2>/dev/null << 'EOF' || true
@import url("/usr/share/themes/NgeOS-Fluent/gtk-3.0/gtk.css");
EOF
done

# 旧テーマキャッシュを無効化
rm -rf /root/.cache/gtk-4.0 /home/setup/.cache/gtk-4.0 /etc/skel/.cache/gtk-4.0 2>/dev/null || true

echo "[OK] NgeOS Aurora theme installed (GTK4 + GTK3 + Control Panel)"
echo "=== 51-ngeos-aurora-theme.sh done ==="
