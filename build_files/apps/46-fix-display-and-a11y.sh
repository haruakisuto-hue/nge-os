#!/bin/bash
set -euo pipefail

# ============================================================================
# 修正1: cosmic-randr をインストール（COSMIC標準CLI）
# ============================================================================
dnf5 install -y xrandr 2>/dev/null || \
    dnf5 install -y xorg-x11-server-utils 2>/dev/null || true

# ============================================================================
# 修正2: system.py の _get_outputs を cosmic-randr 対応に書き換え
#         → re.sub を使わず、文字列置換で安全に
# ============================================================================
python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/system.py"
with open(path) as f:
    content = f.read()

# 既存の _get_outputs メソッドを境界で切り出す
# def _get_outputs(self): ... から次の def までを丸ごと差し替え
start_marker = "    def _get_outputs(self):"
end_marker = "    def _set_display_mode(self, output, mode):"

start_idx = content.find(start_marker)
end_idx = content.find(end_marker)

if start_idx == -1 or end_idx == -1:
    print("[WARN] system.py: _get_outputs または _set_display_mode が見つかりません")
else:
    # 差し替え用の新メソッド
    new_func = '''    def _get_outputs(self):
        import json
        import re

        # === 1. cosmic-randr list --kdl（COSMIC ネイティブ）===
        out = run("cosmic-randr list --kdl 2>/dev/null", "")
        if out:
            try:
                result = self._parse_cosmic_randr(out)
                if result:
                    return result
            except Exception:
                pass

        # === 2. cosmic-randr list（テキスト）===
        out = run("cosmic-randr list 2>/dev/null", "")
        if out:
            try:
                result = self._parse_cosmic_randr_text(out)
                if result:
                    return result
            except Exception:
                pass

        # === 3. wlr-randr（wlroots系）===
        out = run("wlr-randr --json 2>/dev/null", "")
        if out:
            try:
                data = json.loads(out)
                result = []
                for o in data:
                    cur_mode = o.get("current_mode") or {}
                    cur_str = ""
                    if isinstance(cur_mode, dict) and cur_mode.get("width"):
                        cur_str = (str(cur_mode["width"]) + "x"
                                   + str(cur_mode["height"]) + "@"
                                   + "{:.2f}Hz".format(cur_mode.get("refresh", 0)))
                    modes = []
                    for m in o.get("modes", []):
                        if m.get("width"):
                            modes.append(
                                str(m["width"]) + "x" + str(m["height"])
                                + "@" + "{:.2f}Hz".format(m.get("refresh", 0)))
                    result.append({
                        "name": o.get("name", ""),
                        "modes": modes,
                        "current": cur_str,
                    })
                if result:
                    return result
            except Exception:
                pass

        # === 4. xrandr（XWayland）===
        out = run("xrandr --query 2>/dev/null", "")
        if out:
            result = []
            current_output = None
            for line in out.splitlines():
                if " connected" in line:
                    parts = line.split()
                    name = parts[0]
                    cur_str = ""
                    for p in parts:
                        if "x" in p and "+" in p:
                            cur_str = p.split("+")[0]
                            break
                    current_output = {
                        "name": name,
                        "modes": [],
                        "current": cur_str,
                    }
                    result.append(current_output)
                elif current_output and line.startswith(" "):
                    stripped = line.strip()
                    if not stripped:
                        continue
                    parts = stripped.split()
                    if not parts or "x" not in parts[0]:
                        continue
                    mode = parts[0]
                    if mode in current_output["modes"]:
                        continue
                    refresh = ""
                    for p in parts[1:]:
                        if p.replace(".", "").isdigit():
                            refresh = p.replace("*", "").replace("+", "")
                            break
                    if refresh:
                        try:
                            mode_str = mode + "@" + "{:.2f}Hz".format(float(refresh))
                        except ValueError:
                            mode_str = mode
                    else:
                        mode_str = mode
                    current_output["modes"].append(mode_str)
            if result:
                return result

        return []

    def _parse_cosmic_randr(self, kdl_text):
        result = []
        current = None
        for line in kdl_text.splitlines():
            stripped = line.strip()
            # output "eDP-1" { ...
            if stripped.startswith("output "):
                # "output "eDP-1" {" → eDP-1
                parts = stripped.split('"')
                if len(parts) >= 2:
                    if current:
                        result.append(current)
                    current = {"name": parts[1], "modes": [], "current": ""}
                continue
            if current:
                # mode "1821x1024@59.96" (current) ...
                if stripped.startswith("mode "):
                    parts = stripped.split('"')
                    if len(parts) >= 2:
                        mode_str = parts[1]
                        if mode_str not in current["modes"]:
                            current["modes"].append(mode_str)
                        if "current" in stripped:
                            current["current"] = mode_str
        if current:
            result.append(current)
        return result

    def _parse_cosmic_randr_text(self, text):
        result = []
        current = None
        for line in text.splitlines():
            stripped = line.strip()
            # "eDP-1 (enabled)" 形式
            if stripped.endswith("(enabled)") and " " in stripped:
                name = stripped.rsplit(" ", 1)[0].strip()
                if current:
                    result.append(current)
                current = {"name": name, "modes": [], "current": ""}
                continue
            if current:
                # "1821x1024 @  59.96 Hz (current) (preferred)"
                if "x" in stripped and "Hz" in stripped:
                    # 数値ペアを抽出
                    nums = []
                    for tok in stripped.replace("(", " ").replace(")", " ").split():
                        if tok.replace(".", "", 1).isdigit():
                            nums.append(tok)
                    if len(nums) >= 2:
                        try:
                            mode_str = nums[0] + "@" + "{:.2f}Hz".format(float(nums[1]))
                            if mode_str not in current["modes"]:
                                current["modes"].append(mode_str)
                            if "current" in stripped:
                                current["current"] = mode_str
                        except (ValueError, IndexError):
                            pass
        if current:
            result.append(current)
        return result

'''

    content = content[:start_idx] + new_func + content[end_idx:]
    print("[OK] system.py _get_outputs rewritten for cosmic-randr")

# _set_display_mode も差し替え
old_set = '''    def _set_display_mode(self, output, mode):
        run_async(["wlr-randr", "--output", output, "--mode", mode])
        self.toast(f"{output} を {mode} に変更しました")'''

new_set = '''    def _set_display_mode(self, output, mode):
        base = mode.replace("Hz", "")
        if "@" in base:
            res, rate = base.split("@", 1)
            run_async(["xrandr", "--output", output, "--mode", res,
                       "--rate", rate])
        else:
            run_async(["xrandr", "--output", output, "--mode", base])
        self.toast(f"{output} を {mode} に変更しました")'''

if old_set in content:
    content = content.replace(old_set, new_set)
    print("[OK] system.py _set_display_mode fixed")
else:
    print("[WARN] _set_display_mode が既に差し替え済みか、パターン不一致")

with open(path, "w") as f:
    f.write(content)
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/system.py || \
    echo "[ERROR] system.py 構文エラー"

# ============================================================================
# 修正3: accessibility.py を COSMIC 対応に書き換え
# ============================================================================
cat << 'PYEOF' > /usr/lib/ngeos/panel/accessibility.py
"""アクセシビリティ — 視覚・聴覚・操作（COSMIC + GTK 両対応）"""
import os
import subprocess
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, GLib

from panel.common import BasePage, IS_JA, run, run_async

COSMIC_COMP_DIR = os.path.expanduser("~/.config/cosmic/com.system76.CosmicComp/v1")


def gsettings_get(schema, key, default="false"):
    return run(f"gsettings get {schema} {key} 2>/dev/null", default)


def gsettings_set(schema, key, value):
    run_async(["gsettings", "set", schema, key, str(value)])


def cosmic_config_get(key, default="false"):
    path = os.path.join(COSMIC_COMP_DIR, key)
    try:
        with open(path) as f:
            return f.read().strip()
    except Exception:
        return default


def cosmic_config_set(key, value):
    os.makedirs(COSMIC_COMP_DIR, exist_ok=True)
    path = os.path.join(COSMIC_COMP_DIR, key)
    try:
        with open(path, "w") as f:
            f.write(value)
        return True
    except Exception:
        return False


class AccessibilityPage(BasePage):
    TITLE = "Accessibility"
    TITLE_JA = "アクセシビリティ"

    def build(self):
        self._build_vision()
        self._build_hearing()
        self._build_interaction()

    # ==================================================================
    def _build_vision(self):
        self.heading("視覚" if IS_JA else "Vision")
        grp = self.group()

        zoom_enabled = "true" in cosmic_config_get("zoom", "false")
        self.switch_row(
            grp,
            "拡大鏡" if IS_JA else "Magnifier",
            "画面を拡大表示（COSMIC）" if IS_JA else "Magnify the screen (COSMIC)",
            zoom_enabled,
            self._toggle_cosmic_zoom,
        )

        hc = "true" in gsettings_get("org.gnome.desktop.a11y.interface", "high-contrast")
        self.switch_row(
            grp,
            "ハイコントラスト" if IS_JA else "High contrast",
            "文字と背景のコントラストを強化（GTK）" if IS_JA
            else "Increase contrast (GTK)",
            hc,
            self._toggle_high_contrast,
        )

        current_scale = run("gsettings get org.gnome.desktop.interface text-scaling-factor 2>/dev/null", "1.0")
        try:
            scale_val = float(current_scale)
        except ValueError:
            scale_val = 1.0
        self.switch_row(
            grp,
            "大きな文字" if IS_JA else "Large text",
            "システムフォントを大きく表示（GTK）" if IS_JA
            else "Larger system fonts (GTK)",
            scale_val > 1.1,
            self._toggle_large_text,
        )

        cosmic_anim = cosmic_config_get("animations", "true")
        gtk_anim = "true" in gsettings_get("org.gnome.desktop.interface", "enable-animations", "true")
        reduce_anim = (cosmic_anim == "false") or (not gtk_anim)

        self.switch_row(
            grp,
            "アニメーションを減らす" if IS_JA else "Reduce animations",
            "点滅や動きを抑える（COSMIC + GTK）" if IS_JA
            else "Reduce motion (COSMIC + GTK)",
            reduce_anim,
            self._toggle_animations,
        )

        cursor_grp = self.group()
        cursor_grp.set_title("カーソルサイズ" if IS_JA else "Cursor size")

        cursor_size = run("gsettings get org.gnome.desktop.interface cursor-size 2>/dev/null", "24")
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

    def _toggle_cosmic_zoom(self, sw, _pspec):
        val = "true" if sw.get_active() else "false"
        success = cosmic_config_set("zoom", val)
        if success:
            self.toast(
                "拡大鏡を " + ("有効" if sw.get_active() else "無効") + " にしました（Super+= で起動）"
                if IS_JA else
                "Magnifier " + ("enabled" if sw.get_active() else "disabled") + " (Super+= to activate)")
        else:
            self.toast("COSMIC の拡大鏡設定を変更できませんでした" if IS_JA
                       else "Failed to change COSMIC magnifier setting")

    def _toggle_high_contrast(self, sw, _pspec):
        val = "true" if sw.get_active() else "false"
        gsettings_set("org.gnome.desktop.a11y.interface", "high-contrast", val)
        cosmic_theme_dir = os.path.expanduser(
            "~/.config/cosmic/com.system76.CosmicTheme.Mode/v1")
        os.makedirs(cosmic_theme_dir, exist_ok=True)
        if sw.get_active():
            with open(os.path.join(cosmic_theme_dir, "is_dark"), "w") as f:
                f.write("true\n")
        self.toast("ハイコントラストを変更しました" if IS_JA
                   else "High contrast changed")

    def _toggle_large_text(self, sw, _pspec):
        factor = "1.25" if sw.get_active() else "1.0"
        gsettings_set("org.gnome.desktop.interface", "text-scaling-factor", factor)
        self.toast("文字サイズを変更しました" if IS_JA
                   else "Text size changed")

    def _toggle_animations(self, sw, _pspec):
        if sw.get_active():
            cosmic_config_set("animations", "false")
            gsettings_set("org.gnome.desktop.interface", "enable-animations", "false")
            self.toast("アニメーションを削減しました（COSMIC + GTK）" if IS_JA
                       else "Animations reduced (COSMIC + GTK)")
        else:
            cosmic_config_set("animations", "true")
            gsettings_set("org.gnome.desktop.interface", "enable-animations", "true")
            self.toast("アニメーションを有効化しました" if IS_JA
                       else "Animations enabled")
        run_async(["xfce4-session", "--reload"])

    def _set_cursor_size(self, spin):
        val = int(spin.get_value())
        gsettings_set("org.gnome.desktop.interface", "cursor-size", val)

    # ==================================================================
    def _build_hearing(self):
        self.heading("聴覚" if IS_JA else "Hearing")
        grp = self.group()

        self.switch_row(
            grp,
            "視覚通知（画面フラッシュ）" if IS_JA
            else "Visual alerts (screen flash)",
            "通知時に画面が光る" if IS_JA
            else "Screen flashes on notifications",
            "true" in gsettings_get("org.gnome.desktop.wm.preferences", "visual-bell"),
            lambda sw, ps: gsettings_set(
                "org.gnome.desktop.wm.preferences", "visual-bell",
                "true" if sw.get_active() else "false"),
        )

        self.switch_row(
            grp,
            "音声通知" if IS_JA else "Sound alerts",
            "通知時に音を鳴らす" if IS_JA
            else "Play sounds on notifications",
            "true" in gsettings_get("org.gnome.desktop.sound", "event-sounds", "true"),
            lambda sw, ps: gsettings_set(
                "org.gnome.desktop.sound", "event-sounds",
                "true" if sw.get_active() else "false"),
        )

    # ==================================================================
    def _build_interaction(self):
        self.heading("操作" if IS_JA else "Interaction")
        grp = self.group()

        self.switch_row(
            grp,
            "スクリーンキーボード" if IS_JA else "Screen keyboard",
            "画面上のキーボードで入力（GTK）" if IS_JA
            else "Type with on-screen keyboard (GTK)",
            "true" in gsettings_get("org.gnome.desktop.a11y.applications", "screen-keyboard-enabled"),
            lambda sw, ps: gsettings_set(
                "org.gnome.desktop.a11y.applications", "screen-keyboard-enabled",
                "true" if sw.get_active() else "false"),
        )

        self.switch_row(
            grp,
            "マウスキー" if IS_JA else "Mouse keys",
            "テンキーでマウスを操作（GTK）" if IS_JA
            else "Control mouse with numeric keypad (GTK)",
            "true" in gsettings_get("org.gnome.desktop.a11y", "mousekeys-enable"),
            lambda sw, ps: gsettings_set(
                "org.gnome.desktop.a11y", "mousekeys-enable",
                "true" if sw.get_active() else "false"),
        )

        self.switch_row(
            grp,
            "固定キー（Sticky Keys）" if IS_JA else "Sticky keys",
            "修飾キーを押し続けずに使える（GTK）" if IS_JA
            else "Use modifier keys without holding (GTK)",
            "true" in gsettings_get("org.gnome.desktop.a11y.keyboard", "stickykeys-enable"),
            lambda sw, ps: gsettings_set(
                "org.gnome.desktop.a11y.keyboard", "stickykeys-enable",
                "true" if sw.get_active() else "false"),
        )
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/accessibility.py || \
    echo "[ERROR] accessibility.py 構文エラー"

echo "=== 46-fix-display-and-a11y.sh (v3) done ==="
