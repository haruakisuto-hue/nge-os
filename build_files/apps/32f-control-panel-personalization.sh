#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/lib/ngeos/panel/personalization.py
"""個人用設定 — 背景・色・テーマ・フォント"""
import os
import subprocess
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
gi.require_version('Gdk', '4.0')
from gi.repository import Gtk, Adw, Gdk, GLib

from panel.common import (
    BasePage, IS_JA, run, run_async, read_theme_cfg, write_theme_cfg,
)

# NgeOS 壁紙ディレクトリ
WALLPAPER_DIRS = [
    "/usr/share/backgrounds/ngeos",
    "/usr/share/backgrounds",
    "/usr/share/wallpapers",
]

# アクセントカラープリセット
ACCENT_PRESETS = [
    ("#005fb8", "Blue",    "青"),
    ("#0078d4", "Sky",     "空色"),
    ("#0099bc", "Teal",    "ティール"),
    ("#00b294", "Mint",    "ミント"),
    ("#107c10", "Green",   "緑"),
    ("#498205", "Olive",   "オリーブ"),
    ("#8764b8", "Purple",  "紫"),
    ("#c239b3", "Magenta", "マゼンタ"),
    ("#e3008c", "Pink",    "ピンク"),
    ("#d13438", "Red",     "赤"),
    ("#ca5010", "Orange",  "オレンジ"),
    ("#986f0b", "Gold",    "ゴールド"),
    ("#7a7574", "Gray",    "グレー"),
    ("#69797e", "Steel",   "スチール"),
]


def gtk_theme_enabled():
    """NgeOS 独自 GTK テーマを適用するか（既定はオン）"""
    raw = str(read_theme_cfg().get("GTK_THEME", "on")).strip().lower()
    return raw not in ("off", "0", "false", "no")


def _rewrite_gtk_css(path, theme_import):
    """gtk.css の NgeOS テーマ import を付け外しする（他の設定は残す）"""
    existing = ""
    if os.path.exists(path):
        try:
            with open(path, "r", encoding="utf-8") as f:
                existing = f.read()
        except Exception:
            existing = ""
    keep = [line for line in existing.splitlines(keepends=True)
            if "NgeOS-Fluent" not in line
            and "ngeos-accent.css" not in line]
    lines = []
    if theme_import:
        lines.append(f'@import url("{theme_import}");\n')
    if os.path.exists(os.path.join(os.path.dirname(path), "ngeos-accent.css")):
        lines.append('@import url("ngeos-accent.css");\n')
    parent = os.path.dirname(path)
    if parent:
        os.makedirs(parent, exist_ok=True)
    with open(path, "w", encoding="utf-8") as f:
        f.write("".join(lines) + "".join(keep))


def apply_ngeos_gtk_theme(enabled):
    """NgeOS 独自 GTK テーマ（NgeOS-Fluent / Aurora）の適用を切り替える"""
    write_theme_cfg("GTK_THEME", "on" if enabled else "off")
    home = os.path.expanduser("~")
    gtk4_dir = os.path.join(home, ".config", "gtk-4.0")
    gtk3_dir = os.path.join(home, ".config", "gtk-3.0")

    try:
        _rewrite_gtk_css(
            os.path.join(gtk4_dir, "gtk.css"),
            "/usr/share/themes/NgeOS-Fluent/gtk-4.0/gtk.css" if enabled else None)
    except Exception:
        pass
    try:
        _rewrite_gtk_css(
            os.path.join(gtk3_dir, "gtk.css"),
            "/usr/share/themes/NgeOS-Fluent/gtk-3.0/gtk.css" if enabled else None)
    except Exception:
        pass

    # GTK3 の設定（テーマ名）
    try:
        mode = read_theme_cfg().get("MODE", "auto")
        os.makedirs(gtk3_dir, exist_ok=True)
        with open(os.path.join(gtk3_dir, "settings.ini"), "w", encoding="utf-8") as f:
            f.write("[Settings]\n")
            f.write("gtk-theme-name="
                    + ("NgeOS-Fluent" if enabled else "Adwaita") + "\n")
            f.write("gtk-application-prefer-dark-theme="
                    + ("1" if mode == "dark" else "0") + "\n")
    except Exception:
        pass

    # gsettings（GTK アプリ）
    run_async(["gsettings", "set", "org.gnome.desktop.interface",
               "gtk-theme", "NgeOS-Fluent" if enabled else "Adwaita"])

    # セッション環境変数（COSMIC/GTK アプリ全体に反映）
    env_dir = "/etc/environment.d"
    try:
        os.makedirs(env_dir, exist_ok=True)
        env_file = os.path.join(env_dir, "99-ngeos-gtk.conf")
        if enabled:
            with open(env_file, "w", encoding="utf-8") as f:
                f.write("GTK_THEME=NgeOS-Fluent\n")
        else:
            try:
                os.remove(env_file)
            except FileNotFoundError:
                pass
    except Exception:
        pass

    # COSMIC 側の GTK テーマ設定（存在する場合）
    cosmic_gtk = os.path.expanduser("~/.config/cosmic/com.system76.CosmicTheme.Gtk/v1/theme")
    try:
        os.makedirs(os.path.dirname(cosmic_gtk), exist_ok=True)
        with open(cosmic_gtk, "w", encoding="utf-8") as f:
            f.write("\"NgeOS-Fluent\"\n" if enabled else "\"Adwaita\"\n")
    except Exception:
        pass

    # Flatpak の GTK_THEME 上書き
    if enabled:
        run_async(["flatpak", "override", "--user",
                   "--env=GTK_THEME=NgeOS-Fluent"])
    else:
        run_async(["flatpak", "override", "--user",
                   "--unset-env=GTK_THEME"])


class PersonalizationPage(BasePage):
    TITLE = "Personalization"
    TITLE_JA = "個人用設定"

    def build(self):
        self._build_background()
        self._build_color()
        self._build_theme()
        self._build_fonts()

    # ==================================================================
    # テーマ
    # ==================================================================
    def _build_theme(self):
        self.heading("テーマ" if IS_JA else "Theme")
        grp = self.group(
            description=(
                "NgeOS 独自の GTK テーマ（NgeOS Aurora）を GTK アプリに適用します"
                if IS_JA else
                "Apply the NgeOS GTK theme (NgeOS Aurora) to GTK apps"))

        self.theme_switch = self.switch_row(
            grp,
            "NgeOS 独自の GTK テーマを適用" if IS_JA else "Apply NgeOS GTK theme",
            ("オフにすると標準の Adwaita テーマを使います。一部のアプリは再起動後に反映されます"
             if IS_JA else
             "Turn off to use the standard Adwaita theme. Some apps update after restart"),
            gtk_theme_enabled(),
            self._on_gtk_theme_toggled)

    def _on_gtk_theme_toggled(self, sw, _pspec):
        enabled = sw.get_active()
        apply_ngeos_gtk_theme(enabled)
        if IS_JA:
            msg = ("NgeOS 独自の GTK テーマを適用しました" if enabled
                   else "NgeOS テーマをオフにしました（Adwaita を使用します）")
        else:
            msg = ("NgeOS GTK theme applied" if enabled
                   else "NgeOS theme turned off (using Adwaita)")
        self.toast(msg)

    # ==================================================================
    # 背景
    # ==================================================================
    def _build_background(self):
        self.heading("背景" if IS_JA else "Background")

        current = read_theme_cfg().get("WALLPAPER", self._default_wallpaper())

        # 現在の壁紙プレビュー
        preview_grp = self.group()
        row = Adw.ActionRow()
        row.set_title("現在の壁紙" if IS_JA else "Current wallpaper")
        row.set_subtitle(os.path.basename(current) or "—")

        picture = Gtk.Picture()
        picture.set_size_request(320, 180)
        picture.set_content_fit(Gtk.ContentFit.COVER)
        picture.set_can_shrink(True)
        if os.path.exists(current):
            picture.set_filename(current)
        picture.set_valign(Gtk.Align.CENTER)
        picture.set_margin_top(8)
        picture.set_margin_bottom(8)
        row.add_suffix(picture)
        preview_grp.add(row)

        # ギャラリー
        self.heading("壁紙を選ぶ" if IS_JA else "Choose a wallpaper")
        gallery = self._build_gallery(current)
        if gallery:
            self.content.append(gallery)
        else:
            grp = self.group()
            row = Adw.ActionRow()
            row.set_title("壁紙が見つかりません" if IS_JA
                          else "No wallpapers found")
            row.set_subtitle("ファイルを選択してください" if IS_JA
                             else "Choose a file")
            grp.add(row)

        # ファイル選択ボタン
        btn_grp = self.group()
        file_row = Adw.ActionRow()
        file_row.set_title("ファイルから選択" if IS_JA else "Choose from file")

        btn = Gtk.Button(label="参照" if IS_JA else "Browse")
        btn.set_valign(Gtk.Align.CENTER)
        btn.add_css_class("suggested-action")
        btn.connect("clicked", lambda b: self._pick_wallpaper())
        file_row.add_suffix(btn)
        btn_grp.add(file_row)

    def _default_wallpaper(self):
        for d in WALLPAPER_DIRS:
            if os.path.isdir(d):
                for f in sorted(os.listdir(d)):
                    if f.lower().endswith((".png", ".jpg", ".jpeg", ".webp")):
                        return os.path.join(d, f)
        return ""

    def _build_gallery(self, current):
        """壁紙のサムネイル一覧（FlowBox）"""
        images = []
        for d in WALLPAPER_DIRS:
            if not os.path.isdir(d):
                continue
            for f in sorted(os.listdir(d)):
                if f.lower().endswith((".png", ".jpg", ".jpeg", ".webp")):
                    path = os.path.join(d, f)
                    if path not in images:
                        images.append(path)
                if len(images) >= 30:
                    break
            if len(images) >= 30:
                break

        if not images:
            return None

        frame = Gtk.Frame()
        frame.set_margin_top(4)
        frame.set_margin_bottom(4)

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_min_content_height(220)
        scrolled.set_policy(Gtk.PolicyType.AUTOMATIC, Gtk.PolicyType.NEVER)

        flow = Gtk.FlowBox()
        flow.set_valign(Gtk.Align.START)
        flow.set_max_children_per_line(6)
        flow.set_min_children_per_line(2)
        flow.set_selection_mode(Gtk.SelectionMode.NONE)
        flow.set_margin_top(8)
        flow.set_margin_bottom(8)
        flow.set_margin_start(8)
        flow.set_margin_end(8)
        flow.set_row_spacing(8)
        flow.set_column_spacing(8)

        for path in images:
            btn = Gtk.Button()
            btn.add_css_class("flat")
            btn.set_size_request(140, 90)

            pic = Gtk.Picture()
            pic.set_content_fit(Gtk.ContentFit.COVER)
            pic.set_can_shrink(True)
            pic.set_filename(path)
            pic.set_corner_radius(8)
            btn.set_child(pic)

            if path == current:
                btn.add_css_class("wallpaper-selected")

            btn.set_tooltip_text(os.path.basename(path))
            btn.connect("clicked", lambda b, p=path: self._set_wallpaper(p))
            flow.append(btn)

        scrolled.set_child(flow)
        frame.set_child(scrolled)
        return frame

    def _pick_wallpaper(self):
        dialog = Gtk.FileDialog()
        dialog.set_title("壁紙を選択" if IS_JA else "Select Wallpaper")
        filt = Gtk.FileFilter()
        filt.set_name("画像" if IS_JA else "Images")
        filt.add_mime_type("image/png")
        filt.add_mime_type("image/jpeg")
        filt.add_mime_type("image/webp")
        dialog.set_default_filter(filt)
        dialog.open(self.window, None, self._on_wallpaper_picked)

    def _on_wallpaper_picked(self, dialog, result):
        try:
            file = dialog.open_finish(result)
            if file:
                self._set_wallpaper(file.get_path())
        except Exception:
            pass

    def _set_wallpaper(self, path):
        write_theme_cfg("WALLPAPER", path)

        # COSMIC 背景設定（Dark/Light およびテーマバンドルを含む全ファイルに反映）
        import glob as _glob
        cosmic_dirs = [
            os.path.expanduser("~/.config/cosmic"),
        ]
        targets = []
        for base in cosmic_dirs:
            if not os.path.isdir(base):
                continue
            for root, _dirs, files in os.walk(base):
                if os.path.basename(root) == "v1" and "all" in files:
                    p = os.path.join(root, "all")
                    if ("Background" in root or "CosmicBackground" in root) and p not in targets:
                        targets.append(p)
        if not targets:
            targets.append(os.path.expanduser(
                "~/.config/cosmic/com.system76.CosmicBackground/v1/all"))
        for cosmic_bg in targets:
            try:
                os.makedirs(os.path.dirname(cosmic_bg), exist_ok=True)
                # 既存ファイルがあれば source 行だけ置換、無ければ新規作成
                if os.path.exists(cosmic_bg):
                    with open(cosmic_bg, "r", encoding="utf-8") as f:
                        content = f.read()
                    import re
                    content = re.sub(
                        r'source:\s*(Path|Color)\([^)]*\)',
                        f'source: Path("{path}")', content)
                    with open(cosmic_bg, "w", encoding="utf-8") as f:
                        f.write(content)
                else:
                    with open(cosmic_bg, "w", encoding="utf-8") as f:
                        f.write(
                            "(\n"
                            '    output: "all",\n'
                            f'    source: Path("{path}"),\n'
                            "    filter_by_theme: true,\n"
                            "    rotation_frequency: 300,\n"
                            "    filter_method: Lanczos,\n"
                            "    scaling_mode: Zoom,\n"
                            "    sampling_method: Alphanumeric,\n"
                            ")\n"
                        )
            except Exception:
                pass

        # GNOME フォールバック（GNOME アプリ用）
        run_async([
            "gsettings", "set",
            "org.gnome.desktop.background", "picture-uri", f"file://{path}",
        ])
        run_async([
            "gsettings", "set",
            "org.gnome.desktop.background", "picture-uri-dark", f"file://{path}",
        ])

        self.toast(f"壁紙を変更しました: {os.path.basename(path)}"
                   if IS_JA else
                   f"Wallpaper changed: {os.path.basename(path)}")

        # ページ再構築
        GLib.timeout_add(500, self._reload_page)

    def _reload_page(self):
        # 簡易再構築: 現ページを push し直す
        try:
            self.window.nav_view.pop()
            self.window._select_group("personalization")
        except Exception:
            pass
        return False

    # ==================================================================
    # 色
    # ==================================================================
    def _build_color(self):
        self.heading("色" if IS_JA else "Color")

        # モード選択
        mode_grp = self.group()
        mode_grp.set_title("アプリモード" if IS_JA else "App mode")

        current_mode = read_theme_cfg().get("MODE", "auto")

        mode_row = Adw.ActionRow()
        mode_row.set_title("ライト / ダーク" if IS_JA else "Light / Dark")

        box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=0)
        box.add_css_class("ngeos-segmented")
        box.set_valign(Gtk.Align.CENTER)

        modes = [
            ("light", "ライト" if IS_JA else "Light"),
            ("dark",  "ダーク" if IS_JA else "Dark"),
            ("auto",  "自動" if IS_JA else "Auto"),
        ]
        buttons = []
        for i, (key, label) in enumerate(modes):
            btn = Gtk.ToggleButton(label=label)
            btn.set_active(key == current_mode)
            btn.add_css_class("ngeos-segment")
            btn.connect("toggled",
                        lambda b, k=key, btns=buttons, i=i:
                        self._on_mode(b, k, btns, i))
            buttons.append(btn)
            box.append(btn)

        mode_row.add_suffix(box)
        mode_grp.add(mode_row)

        # アクセントカラー
        color_grp = self.group()
        color_grp.set_title("アクセントカラー" if IS_JA else "Accent color")

        current_accent = read_theme_cfg().get("ACCENT", "#005fb8")

        # プリセット色グリッド
        frame = Gtk.Frame()
        frame.set_margin_top(4)
        frame.set_margin_bottom(4)

        flow = Gtk.FlowBox()
        flow.set_valign(Gtk.Align.START)
        flow.set_max_children_per_line(7)
        flow.set_min_children_per_line(3)
        flow.set_selection_mode(Gtk.SelectionMode.NONE)
        flow.set_margin_top(8)
        flow.set_margin_bottom(8)
        flow.set_margin_start(8)
        flow.set_margin_end(8)
        flow.set_row_spacing(8)
        flow.set_column_spacing(8)

        for hex_color, name_en, name_ja in ACCENT_PRESETS:
            btn = Gtk.Button()
            btn.add_css_class("flat")
            btn.set_size_request(56, 56)
            btn.set_tooltip_text(name_ja if IS_JA else name_en)

            box_color = Gtk.Box()
            box_color.set_size_request(48, 48)
            box_color.set_halign(Gtk.Align.CENTER)
            box_color.set_valign(Gtk.Align.CENTER)

            css_provider = Gtk.CssProvider()
            css_provider.load_from_data(
                f".accent-swatch-{hex_color[1:]} {{ "
                f"background: {hex_color}; border-radius: 999px; "
                f"border: 2px solid {'white' if hex_color == current_accent else 'transparent'}; "
                f"}}".encode()
            )
            Gtk.StyleContext.add_provider_for_display(
                Gdk.Display.get_default(),
                css_provider,
                Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION,
            )
            box_color.add_css_class(f"accent-swatch-{hex_color[1:]}")

            btn.set_child(box_color)
            btn.connect("clicked",
                        lambda b, c=hex_color: self._set_accent(c))
            flow.append(btn)

        frame.set_child(flow)
        self.content.append(frame)

        # カスタムカラー
        custom_row = Adw.ActionRow()
        custom_row.set_title("カスタムカラー" if IS_JA else "Custom color")
        custom_row.set_subtitle(current_accent)

        try:
            color_dialog = Gtk.ColorDialog()
            color_btn = Gtk.ColorDialogButton(dialog=color_dialog)
            rgba = Gdk.RGBA()
            if rgba.parse(current_accent):
                color_btn.set_rgba(rgba)
            color_btn.set_valign(Gtk.Align.CENTER)
            color_btn.connect(
                "notify::rgba",
                lambda b, pspec: self._set_accent_rgba(b.get_rgba()),
            )
            custom_row.add_suffix(color_btn)
        except Exception:
            pass
        color_grp.add(custom_row)

    def _on_mode(self, btn, key, buttons, idx):
        if not btn.get_active():
            return
        for i, b in enumerate(buttons):
            if i != idx:
                b.set_active(False)

        write_theme_cfg("MODE", key)
        self._apply_mode(key)

    def _apply_mode(self, mode):
        """ライト/ダーク/自動をシステム全体に反映"""
        # gsettings (GNOME 系アプリ)
        if mode == "dark":
            run_async(["gsettings", "set",
                       "org.gnome.desktop.interface", "color-scheme", "prefer-dark"])
            scheme = "prefer-dark"
        elif mode == "light":
            run_async(["gsettings", "set",
                       "org.gnome.desktop.interface", "color-scheme", "prefer-light"])
            scheme = "prefer-light"
        else:
            run_async(["gsettings", "set",
                       "org.gnome.desktop.interface", "color-scheme", "default"])
            scheme = "default"

        # COSMIC テーマモード
        cosmic_mode = os.path.expanduser(
            "~/.config/cosmic/com.system76.CosmicTheme.Mode/v1/is_dark"
        )
        try:
            os.makedirs(os.path.dirname(cosmic_mode), exist_ok=True)
            with open(cosmic_mode, "w") as f:
                f.write("true\n" if mode == "dark" else "false\n")
        except Exception:
            pass

        # LibreOffice などの GTK 系
        run_async(["gsettings", "set",
                   "org.gnome.desktop.interface", "gtk-theme",
                   "Adwaita-dark" if mode == "dark" else "Adwaita"])

        self.toast(f"モードを {mode} に変更しました" if IS_JA
                   else f"Mode set to {mode}")

    def _set_accent(self, hex_color):
        write_theme_cfg("ACCENT", hex_color)

        # GTK4 CSS に反映（Adwaita 標準の @accent_color を上書き）
        accent_css = os.path.expanduser("~/.config/gtk-4.0/ngeos-accent.css")
        try:
            os.makedirs(os.path.dirname(accent_css), exist_ok=True)
            hover = self._lighten(hex_color, 0.1)
            tokens = (
                f"@define-color accent_color {hex_color};\n"
                f"@define-color accent_bg_color {hex_color};\n"
                f"@define-color accent_fg_color #ffffff;\n"
                f"@define-color accent_hover_color {hover};\n"
                f"@define-color ng_accent {hex_color};\n"
                f"@define-color ng_accent_hover {hover};\n"
                f"@define-color ng_accent_fg #ffffff;\n"
            )
            with open(accent_css, "w") as f:
                f.write(tokens)
            # パネル内で即時反映用のアクセント CSS も更新
            try:
                panel_accent = os.path.expanduser("~/.config/ngeos/accent.css")
                os.makedirs(os.path.dirname(panel_accent), exist_ok=True)
                with open(panel_accent, "w") as f:
                    f.write(tokens)
                if hasattr(self.window, "_apply_user_css"):
                    self.window._apply_user_css()
            except Exception:
                pass
            # 既存 gtk.css に @import を追加
            gtk_css = os.path.expanduser("~/.config/gtk-4.0/gtk.css")
            import_line = '@import url("ngeos-accent.css");\n'
            existing = ""
            if os.path.exists(gtk_css):
                with open(gtk_css) as f:
                    existing = f.read()
            if "ngeos-accent.css" not in existing:
                with open(gtk_css, "w") as f:
                    f.write(import_line + existing)
        except Exception:
            pass

        # GTK3 にも
        gtk3_dir = os.path.expanduser("~/.config/gtk-3.0")
        os.makedirs(gtk3_dir, exist_ok=True)
        try:
            with open(os.path.join(gtk3_dir, "gtk.css"), "w") as f:
                f.write(
                    f"@define-color theme_selected_bg_color {hex_color};\n"
                    f"@define-color theme_selected_fg_color #ffffff;\n"
                )
        except Exception:
            pass

        # COSMIC アクセントカラー
        cosmic_accent = os.path.expanduser(
            "~/.config/cosmic/com.system76.CosmicTheme.Dark.Builder/v1/accent"
        )
        try:
            rgba = Gdk.RGBA()
            rgba.parse(hex_color)
            for theme_dir in (
                "~/.config/cosmic/com.system76.CosmicTheme.Dark.Builder/v1",
                "~/.config/cosmic/com.system76.CosmicTheme.Light.Builder/v1",
            ):
                p = os.path.expanduser(theme_dir)
                os.makedirs(p, exist_ok=True)
                with open(os.path.join(p, "accent"), "w") as f:
                    f.write(
                        "Some(Color {\n"
                        f"    red: {rgba.red:.4f},\n"
                        f"    green: {rgba.green:.4f},\n"
                        f"    blue: {rgba.blue:.4f},\n"
                        "    alpha: 1.0,\n"
                        "})\n"
                    )
        except Exception:
            pass

        self.toast(f"アクセントカラーを {hex_color} に変更しました"
                   if IS_JA else f"Accent changed to {hex_color}")

        # ページ再構築で選択状態を更新
        GLib.timeout_add(500, self._reload_page)

    def _set_accent_rgba(self, rgba):
        hex_color = "#{:02x}{:02x}{:02x}".format(
            int(rgba.red * 255),
            int(rgba.green * 255),
            int(rgba.blue * 255),
        )
        self._set_accent(hex_color)

    def _lighten(self, hex_color, amount):
        h = hex_color.lstrip("#")
        r, g, b = int(h[0:2], 16), int(h[2:4], 16), int(h[4:6], 16)
        r = min(255, int(r + (255 - r) * amount))
        g = min(255, int(g + (255 - g) * amount))
        b = min(255, int(b + (255 - b) * amount))
        return f"#{r:02x}{g:02x}{b:02x}"

    # ==================================================================
    # フォント
    # ==================================================================
    def _build_fonts(self):
        self.heading("フォント" if IS_JA else "Fonts")
        grp = self.group()

        current_font = run(
            "gsettings get org.gnome.desktop.interface font-name 2>/dev/null",
            "'Noto Sans CJK JP 10'",
        ).strip("'")

        row = Adw.ActionRow()
        row.set_title("インターフェイスフォント" if IS_JA
                      else "Interface font")
        row.set_subtitle(current_font)
        row.set_activatable(True)
        row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
        row.connect("activated", lambda r: self._show_font_dialog())
        grp.add(row)

        # スケーリング（文字サイズ）
        scale_row = Adw.ActionRow()
        scale_row.set_title("テキストサイズ" if IS_JA else "Text size")
        self.scale_lbl = Gtk.Label(label="1.0×")
        self.scale_lbl.add_css_class("ngeos-value")

        adj = Gtk.Adjustment(value=1.0, lower=0.8, upper=2.0,
                             step_increment=0.1)
        scale = Gtk.Scale(orientation=Gtk.Orientation.HORIZONTAL, adjustment=adj)
        scale.set_size_request(180, -1)
        scale.set_valign(Gtk.Align.CENTER)
        scale.connect("value-changed", self._on_text_scale_changed)
        gesture = Gtk.GestureClick()
        gesture.set_button(1)
        gesture.connect("released",
                        lambda g, n, x, y: self._apply_text_scale(scale))
        scale.add_controller(gesture)
        focus = Gtk.EventControllerFocus()
        focus.connect("leave", lambda c: self._apply_text_scale(scale))
        scale.add_controller(focus)
        scale_row.add_suffix(scale)
        scale_row.add_suffix(self.scale_lbl)
        grp.add(scale_row)

    def _on_text_scale_changed(self, scale):
        val = round(scale.get_value(), 1)
        self.scale_lbl.set_text(f"{val:.1f}×")

    def _apply_text_scale(self, scale):
        val = round(scale.get_value(), 1)
        self.scale_lbl.set_text(f"{val:.1f}×")
        run_async(["gsettings", "set",
                   "org.gnome.desktop.interface", "text-scaling-factor",
                   str(val)])

    def _show_font_dialog(self):
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title("フォントを選択" if IS_JA else "Choose Font")
        dlg.set_default_size(520, 600)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("利用可能なフォント" if IS_JA else "Available fonts")
        page.add(grp)

        # fc-list でフォント一覧
        out = run("fc-list : family | sort -u | head -50", "")
        families = [f.strip() for f in out.splitlines() if f.strip()]

        for family in families:
            row = Adw.ActionRow()
            row.set_title(family)
            row.set_activatable(True)
            row.connect("activated",
                        lambda r, f=family: (self._set_font(f), dlg.close()))
            grp.add(row)

        dlg.present()

    def _set_font(self, family):
        run_async(["gsettings", "set",
                   "org.gnome.desktop.interface", "font-name",
                   f"{family} 10"])
        self.toast(f"フォントを {family} に変更しました" if IS_JA
                   else f"Font changed to {family}")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/personalization.py || \
    echo "[WARN] personalization.py の構文エラー"

echo "=== 32f-control-panel-personalization.sh done ==="
