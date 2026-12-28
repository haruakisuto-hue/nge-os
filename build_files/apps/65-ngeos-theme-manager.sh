#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Theme Manager — ダーク／ライト基調とアクセントカラーを、どのアプリからでも
# 変更できる独立ツール（README に載っていた ngeos-theme-manager を実装）。
# 設定アプリの個人用設定ページと同じ場所へ書き込むので、両方から変更しても
# 設定が食い違いません。
# ============================================================================

cat << 'PYEOF' > /usr/local/bin/ngeos-theme-manager
#!/usr/bin/env python3
"""NgeOS テーマカラー設定 — ダーク／ライト基調とアクセントカラー"""
import os
import sys
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
gi.require_version('Gdk', '4.0')
from gi.repository import Gtk, Adw, Gio, Gdk

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA

CONFIG_DIR = os.path.expanduser("~/.config/ngeos")
THEME_CFG = os.path.join(CONFIG_DIR, "theme.conf")
DEFAULT_ACCENT = "#2563EB"

PRESETS = [
    ("NgeOS Blue", "NgeOS ブルー", "#2563EB"),
    ("Emerald Green", "エメラルドグリーン", "#10B981"),
    ("Amber Gold", "アンバーゴールド", "#F59E0B"),
    ("Rose Crimson", "ローズクリムゾン", "#E11D48"),
    ("Cosmic Violet", "バイオレット", "#8B5CF6"),
    ("Nordic Teal", "ティール", "#0D9488"),
]

MODE_KEYS = ["dark", "light", "auto"]


def normalize_hex(raw):
    h = (raw or "").strip().lstrip("#")
    if len(h) == 3:
        h = "".join(ch * 2 for ch in h)
    if len(h) != 6:
        return None
    try:
        int(h, 16)
    except ValueError:
        return None
    return "#" + h.upper()


def lighten(hex_color, amount=0.12):
    h = hex_color.lstrip("#")
    r, g, b = (int(h[i:i + 2], 16) / 255.0 for i in (0, 2, 4))
    r = r + (1.0 - r) * amount
    g = g + (1.0 - g) * amount
    b = b + (1.0 - b) * amount
    return "#{:02X}{:02X}{:02X}".format(
        int(round(r * 255)), int(round(g * 255)), int(round(b * 255)))


def load_config():
    cfg = {"MODE": "auto", "ACCENT": DEFAULT_ACCENT}
    try:
        with open(THEME_CFG, "r", encoding="utf-8") as f:
            for line in f:
                if "=" in line:
                    key, value = line.strip().split("=", 1)
                    cfg[key] = value
    except Exception:
        pass
    return cfg


def save_config(cfg):
    os.makedirs(CONFIG_DIR, exist_ok=True)
    with open(THEME_CFG, "w", encoding="utf-8") as f:
        for key, value in cfg.items():
            f.write(f"{key}={value}\n")


def gtk_theme_enabled(cfg=None):
    """NgeOS 独自 GTK テーマを適用するか（既定はオン）"""
    if cfg is None:
        cfg = load_config()
    raw = str(cfg.get("GTK_THEME", "on")).strip().lower()
    return raw not in ("off", "0", "false", "no")


def apply_theme(mode, accent, gtk_theme=None):
    accent = normalize_hex(accent) or DEFAULT_ACCENT
    hover = lighten(accent)

    # 1. 設定ファイル（設定アプリと同じ形式）
    cfg = load_config()
    cfg["MODE"] = mode
    cfg["ACCENT"] = accent
    if gtk_theme is not None:
        cfg["GTK_THEME"] = "on" if gtk_theme else "off"
    save_config(cfg)
    enabled = gtk_theme_enabled(cfg)

    # 2. 設定アプリ内の即時反映用アクセント CSS
    tokens = (
        f"@define-color accent_color {accent};\n"
        f"@define-color accent_bg_color {accent};\n"
        f"@define-color accent_fg_color #ffffff;\n"
        f"@define-color accent_hover_color {hover};\n"
        f"@define-color ng_accent {accent};\n"
        f"@define-color ng_accent_hover {hover};\n"
        f"@define-color ng_accent_fg #ffffff;\n"
        f"@define-color theme_selected_bg_color {accent};\n"
        f"@define-color theme_selected_fg_color #ffffff;\n"
    )
    try:
        with open(os.path.join(CONFIG_DIR, "accent.css"), "w", encoding="utf-8") as f:
            f.write(tokens)
    except Exception:
        pass

    # 3. GTK4（Aurora テーマのあとにアクセントを読み込む）
    try:
        gtk4_dir = os.path.expanduser("~/.config/gtk-4.0")
        os.makedirs(gtk4_dir, exist_ok=True)
        with open(os.path.join(gtk4_dir, "ngeos-accent.css"), "w", encoding="utf-8") as f:
            f.write(tokens)
        gtk_css = os.path.join(gtk4_dir, "gtk.css")
        existing = ""
        if os.path.exists(gtk_css):
            with open(gtk_css, "r", encoding="utf-8") as f:
                existing = f.read()
        keep = [line for line in existing.splitlines(keepends=True)
                if "ngeos-accent.css" not in line
                and "NgeOS-Fluent" not in line]
        with open(gtk_css, "w", encoding="utf-8") as f:
            if enabled:
                f.write('@import url("/usr/share/themes/NgeOS-Fluent/gtk-4.0/gtk.css");\n')
            f.write('@import url("ngeos-accent.css");\n')
            f.write("".join(keep))
    except Exception:
        pass

    # 4. GTK3
    try:
        gtk3_dir = os.path.expanduser("~/.config/gtk-3.0")
        os.makedirs(gtk3_dir, exist_ok=True)
        with open(os.path.join(gtk3_dir, "ngeos-accent.css"), "w", encoding="utf-8") as f:
            f.write(
                f"@define-color theme_selected_bg_color {accent};\n"
                f"@define-color theme_selected_fg_color #ffffff;\n"
                f"@define-color ng_accent {accent};\n"
                f"@define-color ng_accent_hover {hover};\n")
        with open(os.path.join(gtk3_dir, "gtk.css"), "w", encoding="utf-8") as f:
            if enabled:
                f.write('@import url("/usr/share/themes/NgeOS-Fluent/gtk-3.0/gtk.css");\n')
            f.write('@import url("ngeos-accent.css");\n')
        with open(os.path.join(gtk3_dir, "settings.ini"), "w", encoding="utf-8") as f:
            f.write("[Settings]\n")
            f.write("gtk-theme-name="
                    + ("NgeOS-Fluent" if enabled else "Adwaita") + "\n")
            f.write("gtk-application-prefer-dark-theme="
                    + ("1" if mode == "dark" else "0") + "\n")
    except Exception:
        pass

    # 5. 基調モード（libadwaita / gsettings / COSMIC）
    scheme = {"dark": "prefer-dark", "light": "prefer-light"}.get(mode, "default")
    try:
        subprocess.Popen(["gsettings", "set", "org.gnome.desktop.interface",
                          "color-scheme", scheme])
        subprocess.Popen(["gsettings", "set", "org.gnome.desktop.interface",
                          "gtk-theme",
                          "NgeOS-Fluent" if enabled else "Adwaita"])
        target = accent.lstrip("#").upper()
        palette = {
            "blue": "#3584E4", "teal": "#2190A4", "green": "#3A944A",
            "yellow": "#C88800", "orange": "#ED5B00", "red": "#E62D42",
            "pink": "#D56199", "purple": "#9141AC", "slate": "#6F8396",
        }
        def _dist(h):
            h = h.lstrip("#")
            return sum((int(h[i:i + 2], 16) - int(target[i:i + 2], 16)) ** 2
                       for i in (0, 2, 4))
        accent_name = min(palette, key=lambda k: _dist(palette[k]))
        subprocess.Popen(["gsettings", "set", "org.gnome.desktop.interface",
                          "accent-color", accent_name])
        if enabled:
            subprocess.Popen(["flatpak", "override", "--user",
                              "--env=GTK_THEME=NgeOS-Fluent"])
        else:
            subprocess.Popen(["flatpak", "override", "--user",
                              "--unset-env=GTK_THEME"])
    except Exception:
        pass
    try:
        Adw.StyleManager.get_default().set_color_scheme({
            "dark": Adw.ColorScheme.FORCE_DARK,
            "light": Adw.ColorScheme.FORCE_LIGHT,
        }.get(mode, Adw.ColorScheme.DEFAULT))
    except Exception:
        pass
    if mode in ("dark", "light"):
        try:
            cosmic_mode = os.path.expanduser(
                "~/.config/cosmic/com.system76.CosmicTheme.Mode/v1/is_dark")
            os.makedirs(os.path.dirname(cosmic_mode), exist_ok=True)
            with open(cosmic_mode, "w", encoding="utf-8") as f:
                f.write("true\n" if mode == "dark" else "false\n")
        except Exception:
            pass

    # 6. COSMIC アクセントカラー（ダーク／ライト両テーマ）
    try:
        rgba = Gdk.RGBA()
        rgba.parse(accent)
        for theme_dir in (
            "~/.config/cosmic/com.system76.CosmicTheme.Dark.Builder/v1",
            "~/.config/cosmic/com.system76.CosmicTheme.Light.Builder/v1",
        ):
            path = os.path.expanduser(theme_dir)
            os.makedirs(path, exist_ok=True)
            with open(os.path.join(path, "accent"), "w", encoding="utf-8") as f:
                f.write(
                    "Some(Color {\n"
                    f"    red: {rgba.red:.4f},\n"
                    f"    green: {rgba.green:.4f},\n"
                    f"    blue: {rgba.blue:.4f},\n"
                    "    alpha: 1.0,\n"
                    "})\n")
    except Exception:
        pass

    return accent


class ThemeManagerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS テーマカラー設定" if IS_JA else "NgeOS Theme Color Settings")
        self.set_default_size(760, 640)

        cfg = load_config()
        mode = cfg.get("MODE", "auto")
        if mode not in MODE_KEYS:
            mode = "auto"
        self.selected_mode = mode
        self.current_hex = normalize_hex(cfg.get("ACCENT")) or DEFAULT_ACCENT
        self._accent_provider = None

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        # 表示モード
        grp_mode = Adw.PreferencesGroup()
        grp_mode.set_title("カラーモード" if IS_JA else "Color Mode")
        page.add(grp_mode)

        self.mode_row = Adw.ComboRow()
        self.mode_row.set_title("表示モード" if IS_JA else "Appearance Mode")
        labels = (["ダーク", "ライト", "自動（システムに合わせる）"] if IS_JA
                  else ["Dark", "Light", "Automatic (follow system)"])
        self.mode_row.set_model(Gtk.StringList.new(labels))
        self.mode_row.set_selected(MODE_KEYS.index(self.selected_mode))
        self.mode_row.connect("notify::selected", self._on_mode_changed)
        grp_mode.add(self.mode_row)

        # NgeOS 独自 GTK テーマの適用
        grp_gtk = Adw.PreferencesGroup()
        grp_gtk.set_title("GTK テーマ" if IS_JA else "GTK Theme")
        page.add(grp_gtk)

        gtk_row = Adw.ActionRow()
        gtk_row.set_title("NgeOS 独自の GTK テーマを適用" if IS_JA
                          else "Apply NgeOS GTK theme")
        gtk_row.set_subtitle(
            "オフにすると標準の Adwaita テーマを使います" if IS_JA
            else "Turn off to use the standard Adwaita theme")
        gtk_row.set_activatable(True)
        self.gtk_switch = Gtk.Switch()
        self.gtk_switch.set_active(gtk_theme_enabled(cfg))
        self.gtk_switch.set_valign(Gtk.Align.CENTER)
        self.gtk_switch.connect("notify::active", self._on_gtk_theme_toggled)
        gtk_row.add_suffix(self.gtk_switch)
        gtk_row.set_activatable_widget(self.gtk_switch)
        grp_gtk.add(gtk_row)

        # プリセット
        grp_presets = Adw.PreferencesGroup()
        grp_presets.set_title("プリセットカラー" if IS_JA else "Preset Colors")
        page.add(grp_presets)

        for en_name, ja_name, hex_val in PRESETS:
            row = Adw.ActionRow()
            row.set_title(ja_name if IS_JA else en_name)
            row.set_subtitle(hex_val)
            row.set_activatable(True)

            swatch = Gtk.DrawingArea()
            swatch.set_size_request(28, 28)
            swatch.set_valign(Gtk.Align.CENTER)
            rgba = Gdk.RGBA()
            rgba.parse(hex_val)

            def draw(_area, cr, w, h, c=rgba):
                cr.set_source_rgba(c.red, c.green, c.blue, 1.0)
                cr.rectangle(0, 0, w, h)
                cr.fill()

            swatch.set_draw_func(draw)
            row.add_prefix(swatch)

            btn_apply = Gtk.Button(label="適用" if IS_JA else "Apply")
            btn_apply.set_valign(Gtk.Align.CENTER)
            btn_apply.connect("clicked", lambda b, hv=hex_val: self._apply_hex(hv))
            row.add_suffix(btn_apply)
            row.connect("activated", lambda r, hv=hex_val: self._apply_hex(hv))
            grp_presets.add(row)

        # カスタムカラー
        grp_custom = Adw.PreferencesGroup()
        grp_custom.set_title("カスタムカラー" if IS_JA else "Custom Color")
        page.add(grp_custom)

        self.hex_entry = Adw.EntryRow()
        self.hex_entry.set_title("16進カラーコード（例: #2563EB）" if IS_JA
                                 else "HEX color code (e.g. #2563EB)")
        self.hex_entry.set_text(self.current_hex)
        self.hex_entry.connect("apply", lambda e: self._apply_hex(e.get_text()))
        grp_custom.add(self.hex_entry)

        btn_custom = Gtk.Button(label="カスタムカラーを適用" if IS_JA
                                else "Apply Custom Color")
        btn_custom.add_css_class("suggested-action")
        btn_custom.add_css_class("pill")
        btn_custom.set_halign(Gtk.Align.END)
        btn_custom.set_margin_top(8)
        btn_custom.connect("clicked", lambda b: self._apply_hex(self.hex_entry.get_text()))
        page.add(btn_custom)

        self.status_lbl = Gtk.Label(
            label=(f"現在の設定: {self.selected_mode} / {self.current_hex}" if IS_JA
                   else f"Current: {self.selected_mode} / {self.current_hex}"))
        self.status_lbl.add_css_class("dim-label")
        self.status_lbl.set_halign(Gtk.Align.START)
        self.status_lbl.set_margin_start(18)
        self.status_lbl.set_margin_top(6)
        page.add(self.status_lbl)
        self._apply_live_accent()

    def _apply_live_accent(self):
        """アクセント CSS をこのウィンドウへ即時再読み込みする"""
        display = Gdk.Display.get_default()
        if display is None:
            return
        try:
            if self._accent_provider is not None:
                Gtk.StyleContext.remove_provider_for_display(
                    display, self._accent_provider)
                self._accent_provider = None
        except Exception:
            pass
        css = os.path.join(CONFIG_DIR, "accent.css")
        if not os.path.exists(css):
            return
        try:
            provider = Gtk.CssProvider()
            provider.load_from_path(css)
            Gtk.StyleContext.add_provider_for_display(
                display, provider,
                Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 5)
            self._accent_provider = provider
            self.queue_draw()
        except Exception:
            pass

    def _on_mode_changed(self, row, _pspec):
        idx = row.get_selected()
        if 0 <= idx < len(MODE_KEYS):
            self.selected_mode = MODE_KEYS[idx]
            self._apply_hex(self.current_hex)

    def _on_gtk_theme_toggled(self, sw, _pspec):
        enabled = sw.get_active()
        apply_theme(self.selected_mode, self.current_hex, gtk_theme=enabled)
        self._apply_live_accent()
        if IS_JA:
            msg = ("NgeOS 独自の GTK テーマを適用しました" if enabled
                   else "NgeOS テーマをオフにしました（Adwaita を使用します）")
        else:
            msg = ("NgeOS GTK theme applied" if enabled
                   else "NgeOS theme turned off (using Adwaita)")
        self.status_lbl.set_text(msg)

    def _apply_hex(self, raw_hex):
        clean = normalize_hex(raw_hex)
        if not clean:
            self.status_lbl.set_text(
                "無効なカラーコードです（#RRGGBB 形式で入力してください）" if IS_JA
                else "Invalid color code (use #RRGGBB)")
            return
        applied = apply_theme(self.selected_mode, clean)
        self.current_hex = applied
        self._apply_live_accent()
        self.hex_entry.set_text(applied)
        self.status_lbl.set_text(
            f"適用しました: {self.selected_mode} / {applied}（一部のアプリは再起動後に反映されます）"
            if IS_JA else
            f"Applied: {self.selected_mode} / {applied} (some apps update after restart)")


class ThemeManagerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.ThemeManager",
                         flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or ThemeManagerWindow(application=self)
        win.present()


if __name__ == "__main__":
    ThemeManagerApp().run(None)
PYEOF

chmod +x /usr/local/bin/ngeos-theme-manager
python3 -m py_compile /usr/local/bin/ngeos-theme-manager || \
    echo "[ERROR] ngeos-theme-manager syntax error"

cat > /usr/share/applications/org.ngeos.ThemeManager.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Theme Color Settings
Name[ja]=NgeOS テーマカラー設定
Comment=Configure dark/light mode and theme accent colors
Comment[ja]=ダーク／ライト基調とテーマカラー（アクセントカラー）を設定します
Exec=/usr/local/bin/ngeos-theme-manager
Icon=preferences-desktop-theme
Terminal=false
Type=Application
Categories=Settings;DesktopSettings;Utility;
EOF

update-desktop-database /usr/share/applications 2>/dev/null || true

echo "=== 65-ngeos-theme-manager.sh done ==="
