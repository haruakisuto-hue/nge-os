#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/lib/ngeos/panel/accessibility.py
"""アクセシビリティ — 視覚・聴覚・操作"""
import subprocess
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw

from panel.common import BasePage, IS_JA, run, run_async


def gsettings_get(schema, key, default="false"):
    return run(f"gsettings get {schema} {key} 2>/dev/null", default)


def gsettings_set(schema, key, value):
    run_async(["gsettings", "set", schema, key, str(value)])


class AccessibilityPage(BasePage):
    TITLE = "Accessibility"
    TITLE_JA = "アクセシビリティ"

    def build(self):
        self._build_vision()
        self._build_hearing()
        self._build_interaction()

    # ==================================================================
    # 視覚
    # ==================================================================
    def _build_vision(self):
        self.heading("視覚" if IS_JA else "Vision")
        grp = self.group()

        # 拡大鏡
        self.switch_row(
            grp,
            "拡大鏡" if IS_JA else "Magnifier",
            "画面を拡大表示" if IS_JA else "Magnify the screen",
            "true" in gsettings_get(
                "org.gnome.desktop.a11y.applications",
                "screen-magnifier-enabled"),
            lambda sw, ps: gsettings_set(
                "org.gnome.desktop.a11y.applications",
                "screen-magnifier-enabled",
                "true" if sw.get_active() else "false"),
        )

        # ハイコントラスト
        self.switch_row(
            grp,
            "ハイコントラスト" if IS_JA else "High contrast",
            "文字と背景のコントラストを強化" if IS_JA
            else "Increase text/background contrast",
            "true" in gsettings_get(
                "org.gnome.desktop.a11y.interface",
                "high-contrast"),
            lambda sw, ps: gsettings_set(
                "org.gnome.desktop.a11y.interface",
                "high-contrast",
                "true" if sw.get_active() else "false"),
        )

        # 大きな文字
        self.switch_row(
            grp,
            "大きな文字" if IS_JA else "Large text",
            "システムフォントを大きく表示" if IS_JA
            else "Larger system fonts",
            "true" in gsettings_get(
                "org.gnome.desktop.interface",
                "text-scaling-factor").replace("1.0", "false").replace("1.", "true") if False else False,
            self._toggle_large_text,
        )

        # 点滅を減らす
        self.switch_row(
            grp,
            "アニメーションを減らす" if IS_JA else "Reduce animations",
            "点滅や動きを抑える" if IS_JA
            else "Reduce flashing and motion",
            "true" in gsettings_get(
                "org.gnome.desktop.interface",
                "enable-animations", "true") == "false",
            self._toggle_animations,
        )

        # カーソルサイズ
        cursor_grp = self.group()
        cursor_grp.set_title("カーソルサイズ" if IS_JA else "Cursor size")

        cursor_size = run("gsettings get org.gnome.desktop.interface cursor-size 2>/dev/null",
                          "24")
        try:
            cursor_size = int(cursor_size)
        except ValueError:
            cursor_size = 24

        row = Adw.ActionRow()
        row.set_title("サイズ" if IS_JA else "Size")
        spin = Gtk.SpinButton.new_with_range(16, 96, 4)
        spin.set_value(cursor_size)
        spin.set_valign(Gtk.Align.CENTER)
        spin.connect("value-changed", self._set_cursor_size)
        row.add_suffix(spin)
        cursor_grp.add(row)

    def _toggle_large_text(self, sw, ps):
        factor = "1.25" if sw.get_active() else "1.0"
        gsettings_set("org.gnome.desktop.interface", "text-scaling-factor", factor)

    def _toggle_animations(self, sw, ps):
        # reduce animations = enable_animations false
        val = "false" if sw.get_active() else "true"
        gsettings_set("org.gnome.desktop.interface", "enable-animations", val)

    def _set_cursor_size(self, spin):
        val = int(spin.get_value())
        gsettings_set("org.gnome.desktop.interface", "cursor-size", val)

    # ==================================================================
    # 聴覚
    # ==================================================================
    def _build_hearing(self):
        self.heading("聴覚" if IS_JA else "Hearing")
        grp = self.group()

        # 視覚通知（画面フラッシュ）
        self.switch_row(
            grp,
            "視覚通知（画面フラッシュ）" if IS_JA
            else "Visual alerts (screen flash)",
            "通知時に画面が光る" if IS_JA
            else "Screen flashes on notifications",
            "true" in gsettings_get(
                "org.gnome.desktop.wm.preferences",
                "visual-bell"),
            lambda sw, ps: gsettings_set(
                "org.gnome.desktop.wm.preferences",
                "visual-bell",
                "true" if sw.get_active() else "false"),
        )

        # 音声通知
        self.switch_row(
            grp,
            "音声通知" if IS_JA else "Sound alerts",
            "通知時に音を鳴らす" if IS_JA
            else "Play sounds on notifications",
            "true" in gsettings_get(
                "org.gnome.desktop.sound",
                "event-sounds", "true"),
            lambda sw, ps: gsettings_set(
                "org.gnome.desktop.sound",
                "event-sounds",
                "true" if sw.get_active() else "false"),
        )

    # ==================================================================
    # 操作
    # ==================================================================
    def _build_interaction(self):
        self.heading("操作" if IS_JA else "Interaction")
        grp = self.group()

        # スクリーンキーボード
        self.switch_row(
            grp,
            "スクリーンキーボード" if IS_JA else "Screen keyboard",
            "画面上のキーボードで入力" if IS_JA
            else "Type with on-screen keyboard",
            "true" in gsettings_get(
                "org.gnome.desktop.a11y.applications",
                "screen-keyboard-enabled"),
            lambda sw, ps: gsettings_set(
                "org.gnome.desktop.a11y.applications",
                "screen-keyboard-enabled",
                "true" if sw.get_active() else "false"),
        )

        # マウスキー
        self.switch_row(
            grp,
            "マウスキー" if IS_JA else "Mouse keys",
            "テンキーでマウスを操作" if IS_JA
            else "Control mouse with numeric keypad",
            "true" in gsettings_get(
                "org.gnome.desktop.a11y",
                "mousekeys-enable"),
            lambda sw, ps: gsettings_set(
                "org.gnome.desktop.a11y",
                "mousekeys-enable",
                "true" if sw.get_active() else "false"),
        )

        # 固定キー
        self.switch_row(
            grp,
            "固定キー（Sticky Keys）" if IS_JA else "Sticky keys",
            "修飾キーを押し続けずに使える" if IS_JA
            else "Use modifier keys without holding",
            "true" in gsettings_get(
                "org.gnome.desktop.a11y.keyboard",
                "stickykeys-enable"),
            lambda sw, ps: gsettings_set(
                "org.gnome.desktop.a11y.keyboard",
                "stickykeys-enable",
                "true" if sw.get_active() else "false"),
        )

        # スロウキー
        self.switch_row(
            grp,
            "スロウキー（Slow Keys）" if IS_JA else "Slow keys",
            "キーを一定時間押し続けると入力" if IS_JA
            else "Key must be held before activation",
            "true" in gsettings_get(
                "org.gnome.desktop.a11y.keyboard",
                "slowkeys-enable"),
            lambda sw, ps: gsettings_set(
                "org.gnome.desktop.a11y.keyboard",
                "slowkeys-enable",
                "true" if sw.get_active() else "false"),
        )

        # バウンスキー
        self.switch_row(
            grp,
            "バウンスキー（Bounce Keys）" if IS_JA else "Bounce keys",
            "連続入力を無視する" if IS_JA
            else "Ignore repeated keystrokes",
            "true" in gsettings_get(
                "org.gnome.desktop.a11y.keyboard",
                "bouncekeys-enable"),
            lambda sw, ps: gsettings_set(
                "org.gnome.desktop.a11y.keyboard",
                "bouncekeys-enable",
                "true" if sw.get_active() else "false"),
        )

        # クリックで押す（マウスキー）
        mouse_grp = self.group()
        mouse_grp.set_title("マウス" if IS_JA else "Mouse")

        self.switch_row(
            mouse_grp,
            "ホバーでクリック" if IS_JA else "Click on hover",
            "マウスを乗せただけでクリック" if IS_JA
            else "Activate on mouse hover",
            False,
            lambda sw, ps: None,
        )
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/accessibility.py || \
    echo "[WARN] accessibility.py の構文エラー"

echo "=== 32k-control-panel-accessibility.sh done ==="
