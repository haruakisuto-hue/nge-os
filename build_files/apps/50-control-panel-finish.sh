#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Control Panel — 完成仕上げ
#  * セキュリティページをサイドバーに登録（未登録で到達不能だった）
#  * ナビゲーションを置き換え方式に統一（履歴が積み上がる不具合を修正）
#  * サイドバーに検索・ブランド表示を追加
#  * ページ再構築を reload_current_page() に統一
#  * アクセントカラー / ライト・ダークの即時反映を修正
# ============================================================================

# ----------------------------------------------------------------------------
# 1. common.py のパッチ
# ----------------------------------------------------------------------------
python3 << 'PYEOF'
import re

path = "/usr/lib/ngeos/panel/common.py"
with open(path, encoding="utf-8") as f:
    c = f.read()

# ---- (a) GROUPS に security を登録 -----------------------------------------
if '("security"' not in c.split("GROUPS = [")[1].split("]")[0]:
    start = c.index("GROUPS = [")
    end = c.index("]", start)
    block = c[start:end]
    m = re.search(r'^(\s*\("privacy"[^\n]*\n)', block, re.M)
    if m:
        insert = '        ("security",       "Ngeセキュリティ",     "Nge Security"),\n'
        block = block[:m.end()] + insert + block[m.end():]
        c = c[:start] + block + c[end:]
        print("[OK] GROUPS に security を追加")
    else:
        print("[WARN] GROUPS の privacy 行が見つかりません")
else:
    print("[SKIP] GROUPS に security は登録済み")

# ---- (b) __init__ の末尾を差し替え ----------------------------------------
old_tail = '''        self.page_classes = {}
        self._load_pages()
        self._select_group("system")'''

new_tail = '''        self.page_classes = {}
        self.current_group = None
        self._user_css_provider = None
        self._accent_monitor = None
        self._load_pages()
        self._apply_user_css()
        self._watch_accent_css()
        # 最初のグループを選択（サイドバーの行選択と同期）
        first_row = (self.sidebar_listbox.get_row_at_index(0)
                     if self.sidebar_listbox is not None else None)
        if first_row is not None:
            self.sidebar_listbox.select_row(first_row)
        # 行選択シグナルが発火しない環境でも右ペインを表示する
        if self.nav_view.get_navigation_stack().get_n_items() == 0:
            self._select_group("system")'''

if old_tail in c:
    c = c.replace(old_tail, new_tail)
    print("[OK] MainWindow.__init__ を更新")
else:
    print("[WARN] __init__ の末尾パターン不一致")

# ---- (c) サイドバー構築を差し替え ------------------------------------------
sidebar_start = c.index("    def _build_sidebar_content(self):")
load_start = c.index("    def _load_pages(self):")

new_sidebar = '''    def _build_sidebar_content(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        box.add_css_class("ngeos-sidebar")

        # ブランドヘッダー
        brand = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        brand.add_css_class("ngeos-brand")
        brand.set_margin_top(14)
        brand.set_margin_bottom(10)
        brand.set_margin_start(14)
        brand.set_margin_end(14)

        logo = Gtk.Image.new_from_icon_name("preferences-system-symbolic")
        logo.set_pixel_size(22)
        logo.add_css_class("ngeos-brand-logo")
        brand.append(logo)

        title_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        title_lbl = Gtk.Label(label="NgeOS")
        title_lbl.set_halign(Gtk.Align.START)
        title_lbl.add_css_class("ngeos-brand-title")
        v = get_version_info()
        sub_lbl = Gtk.Label(label=f"{v['codename']} · {v['version']}")
        sub_lbl.set_halign(Gtk.Align.START)
        sub_lbl.add_css_class("ngeos-brand-sub")
        title_box.append(title_lbl)
        title_box.append(sub_lbl)
        brand.append(title_box)
        box.append(brand)

        # 設定検索
        self.search_entry = Gtk.SearchEntry()
        self.search_entry.set_placeholder_text(
            "設定を検索" if IS_JA else "Search settings")
        self.search_entry.add_css_class("ngeos-search")
        self.search_entry.set_margin_start(12)
        self.search_entry.set_margin_end(12)
        self.search_entry.set_margin_bottom(8)
        self.search_entry.connect("search-changed", self._on_search_changed)
        box.append(self.search_entry)

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        scrolled.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)

        self.sidebar_listbox = Gtk.ListBox()
        self.sidebar_listbox.set_selection_mode(Gtk.SelectionMode.SINGLE)
        self.sidebar_listbox.add_css_class("navigation-sidebar")
        self.sidebar_listbox.set_margin_start(8)
        self.sidebar_listbox.set_margin_end(8)
        self.sidebar_rows = {}

        for group_id, group_ja, group_en in self.GROUPS:
            row = Gtk.ListBoxRow()
            row.group_id = group_id
            row.search_text = f"{group_ja} {group_en}".lower()
            hbox = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
            hbox.set_margin_top(4)
            hbox.set_margin_bottom(4)
            hbox.set_margin_start(2)
            hbox.set_margin_end(2)

            icon = Gtk.Image.new_from_icon_name(
                self.ICONS.get(group_id, "preferences-system-symbolic"))
            icon.add_css_class("navigation-icon")
            hbox.append(icon)

            label = Gtk.Label(label=group_ja if IS_JA else group_en)
            label.set_halign(Gtk.Align.START)
            label.set_hexpand(True)
            hbox.append(label)

            row.set_child(hbox)
            self.sidebar_listbox.append(row)
            self.sidebar_rows[group_id] = row

        self.sidebar_listbox.connect("row-selected", self._on_row_selected)
        scrolled.set_child(self.sidebar_listbox)
        box.append(scrolled)

        # フッター
        bottom = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        bottom.set_margin_top(8)
        bottom.set_margin_bottom(12)
        bottom.set_margin_start(16)
        bottom.set_margin_end(16)
        footer = Gtk.Label(label="NgeOS Aurora Settings")
        footer.add_css_class("caption")
        footer.add_css_class("dim-label")
        footer.set_halign(Gtk.Align.START)
        bottom.append(footer)
        box.append(bottom)

        return box

    def _on_search_changed(self, entry):
        q = entry.get_text().strip().lower()
        for group_id, row in getattr(self, "sidebar_rows", {}).items():
            row.set_visible((not q) or (q in row.search_text))

'''

c = c[:sidebar_start] + new_sidebar + c[load_start:]
print("[OK] サイドバーを刷新（検索・ブランド付き）")

# ---- (d) ページ選択・再構築メソッドを差し替え ------------------------------
select_start = c.index("    def _select_group(self, group_id):")
toast_start = c.index("    def toast(self, message):")

new_select = '''    def _select_group(self, group_id):
        cls = self.page_classes.get(group_id)
        if not cls:
            self.toast(f"ページ {group_id} を読み込めませんでした")
            return
        # サイドバーの選択を同期（row-selected 経由で再入）
        row = getattr(self, "sidebar_rows", {}).get(group_id)
        if (row is not None and self.sidebar_listbox is not None
                and self.sidebar_listbox.get_selected_row() is not row):
            self.sidebar_listbox.select_row(row)
            return
        self.current_group = group_id
        page = cls(self)
        if self.nav_view.get_navigation_stack().get_n_items() > 0:
            self.nav_view.replace([page])
        else:
            self.nav_view.push(page)

    def reload_current_page(self):
        """現在のページを再構築して表示する"""
        if not self.current_group:
            return
        cls = self.page_classes.get(self.current_group)
        if not cls:
            return
        page = cls(self)
        if self.nav_view.get_navigation_stack().get_n_items() > 0:
            self.nav_view.replace([page])
        else:
            self.nav_view.push(page)

    def _on_row_selected(self, listbox, row):
        if row is None:
            return
        group_id = getattr(row, "group_id", None)
        if group_id and group_id != self.current_group:
            self._select_group(group_id)

    def _watch_accent_css(self):
        """アクセント CSS の変更を監視して即時反映する"""
        try:
            os.makedirs(CONFIG_DIR, exist_ok=True)
            monitor = Gio.File.new_for_path(CONFIG_DIR).monitor_directory(
                Gio.FileMonitorFlags.NONE, None)

            def _on_changed(_mon, file, _other, _event):
                if file is not None and file.get_basename() == "accent.css":
                    GLib.idle_add(lambda: (self._apply_user_css(), False)[1])

            monitor.connect("changed", _on_changed)
            self._accent_monitor = monitor
        except Exception:
            self._accent_monitor = None

    def _apply_user_css(self):
        """ユーザーアクセント CSS を読み込み直す"""
        accent_css = os.path.join(CONFIG_DIR, "accent.css")
        display = Gdk.Display.get_default()
        if display is None:
            return
        try:
            if self._user_css_provider is not None:
                Gtk.StyleContext.remove_provider_for_display(
                    display, self._user_css_provider)
                self._user_css_provider = None
        except Exception:
            pass
        if os.path.exists(accent_css):
            try:
                provider = Gtk.CssProvider()
                provider.load_from_path(accent_css)
                Gtk.StyleContext.add_provider_for_display(
                    display, provider,
                    Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION + 5)
                self._user_css_provider = provider
            except Exception:
                pass
        # アクセント変更を全ウィジェットへ即時反映
        try:
            self.queue_draw()
        except Exception:
            pass

    def apply_color_scheme(self, mode):
        app = self.get_application()
        if app is not None and hasattr(app, "apply_color_scheme"):
            app.apply_color_scheme(mode)

'''

c = c[:select_start] + new_select + c[toast_start:]
print("[OK] ページ選択・再構築・アクセント再読み込みを追加")

# ---- (e) NgeOSApp.do_activate を差し替え ----------------------------------
app_start = c.index("    def do_activate(self):")
new_app = '''    def _load_theme_css(self):
        display = Gdk.Display.get_default()
        self._theme_providers = []
        if display is None:
            return
        for css_path in (
            "/usr/share/ngeos/css/fluent.css",
            "/usr/share/ngeos/css/ngeos-panel.css",
            "/usr/share/ngeos/css/rounder.css",
        ):
            if not os.path.exists(css_path):
                continue
            provider = Gtk.CssProvider()
            try:
                provider.load_from_path(css_path)
                Gtk.StyleContext.add_provider_for_display(
                    display, provider,
                    Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)
                self._theme_providers.append(provider)
            except Exception:
                pass

    def apply_color_scheme(self, mode):
        scheme = {
            "dark": Adw.ColorScheme.FORCE_DARK,
            "light": Adw.ColorScheme.FORCE_LIGHT,
        }.get(mode, Adw.ColorScheme.DEFAULT)
        try:
            Adw.StyleManager.get_default().set_color_scheme(scheme)
        except Exception:
            pass
        prop = {
            "dark": "DARK",
            "light": "LIGHT",
        }.get(mode)
        if prop:
            for provider in getattr(self, "_theme_providers", []):
                try:
                    provider.set_property(
                        "prefers-color-scheme",
                        getattr(Gtk.InterfaceColorScheme, prop))
                except Exception:
                    pass

    def do_activate(self):
        if not hasattr(self, "_theme_providers"):
            self._load_theme_css()

        mode = read_theme_cfg().get("MODE", "auto")
        self.apply_color_scheme(mode)

        win = self.props.active_window or MainWindow(application=self)
        if win.get_application() is None:
            win.set_application(self)
        win.present()
'''
c = c[:app_start] + new_app
with open(path, "w", encoding="utf-8") as f:
    f.write(c)
print("[OK] NgeOSApp を更新")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/common.py || \
    echo "[ERROR] common.py 構文エラー"

# ----------------------------------------------------------------------------
# 2. 各ページの再構築を reload_current_page() に統一
# ----------------------------------------------------------------------------
python3 << 'PYEOF'
import os

panel_dir = "/usr/lib/ngeos/panel"
for name in sorted(os.listdir(panel_dir)):
    if not name.endswith(".py") or name in ("common.py", "__init__.py"):
        continue
    path = os.path.join(panel_dir, name)
    with open(path, encoding="utf-8") as f:
        content = f.read()
    if "self.window.nav_view.pop()" not in content:
        continue
    content = content.replace("self.window.nav_view.pop()",
                              "self.window.reload_current_page()")
    with open(path, "w", encoding="utf-8") as f:
        f.write(content)
    print(f"[OK] {name}: reload を統一")
PYEOF

# ----------------------------------------------------------------------------
# 3. personalization.py — アクセント / モード反映の修正
# ----------------------------------------------------------------------------
python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/personalization.py"
with open(path, encoding="utf-8") as f:
    c = f.read()

# ---- (0) CONFIG_DIR を import に追加 --------------------------------------
import re as _re
m = _re.search(r'from panel\.common import \(([^)]*)\)', c, _re.S)
if m and "CONFIG_DIR" not in m.group(1):
    c = c[:m.start()] + "from panel.common import (" + m.group(1).rstrip().rstrip(",") + ",\n    CONFIG_DIR,\n)" + c[m.end():]
    print("[OK] personalization.py: CONFIG_DIR を import")

# ---- (a) _apply_mode を差し替え --------------------------------------------
start = c.index("    def _apply_mode(self, mode):")
end = c.index("    def _set_accent(self, hex_color):")

new_mode = '''    def _apply_mode(self, mode):
        """ライト/ダーク/自動をシステム全体に反映（テーマは維持）"""
        scheme = {"dark": "prefer-dark", "light": "prefer-light"}.get(mode, "default")
        run_async(["gsettings", "set",
                   "org.gnome.desktop.interface", "color-scheme", scheme])

        # このアプリ（libadwaita）へ即時反映
        self.window.apply_color_scheme(mode)

        # COSMIC テーマモード
        cosmic_mode = os.path.expanduser(
            "~/.config/cosmic/com.system76.CosmicTheme.Mode/v1/is_dark"
        )
        try:
            os.makedirs(os.path.dirname(cosmic_mode), exist_ok=True)
            with open(cosmic_mode, "w") as f:
                f.write("true\\n" if mode == "dark" else "false\\n")
        except Exception:
            pass

        # GTK3 アプリ向け（NgeOS テーマの適用設定に従う）
        gtk3_dir = os.path.expanduser("~/.config/gtk-3.0")
        try:
            os.makedirs(gtk3_dir, exist_ok=True)
            with open(os.path.join(gtk3_dir, "settings.ini"), "w") as f:
                f.write("[Settings]\\n")
                f.write("gtk-theme-name="
                        + ("NgeOS-Fluent" if gtk_theme_enabled() else "Adwaita")
                        + "\\n")
                f.write("gtk-application-prefer-dark-theme="
                        + ("1" if mode == "dark" else "0") + "\\n")
        except Exception:
            pass

        label = {"dark": "ダーク", "light": "ライト", "auto": "自動"}.get(mode, mode)
        self.toast(f"モードを {label} に変更しました" if IS_JA
                   else f"Mode set to {mode}")

'''

c = c[:start] + new_mode + c[end:]

# ---- (b) _set_accent を差し替え --------------------------------------------
start = c.index("    def _set_accent(self, hex_color):")
end = c.index("    def _set_accent_rgba(self, rgba):")

new_accent = '''    def _set_accent(self, hex_color):
        write_theme_cfg("ACCENT", hex_color)
        hover = self._lighten(hex_color, 0.12)
        tokens = (
            f"@define-color accent_color {hex_color};\\n"
            f"@define-color accent_bg_color {hex_color};\\n"
            f"@define-color accent_fg_color #ffffff;\\n"
            f"@define-color accent_hover_color {hover};\\n"
            f"@define-color ng_accent {hex_color};\\n"
            f"@define-color ng_accent_hover {hover};\\n"
            f"@define-color ng_accent_fg #ffffff;\\n"
            f"@define-color theme_selected_bg_color {hex_color};\\n"
            f"@define-color theme_selected_fg_color #ffffff;\\n"
        )

        # パネル内で即時反映
        try:
            accent_css = os.path.join(CONFIG_DIR, "accent.css")
            os.makedirs(CONFIG_DIR, exist_ok=True)
            with open(accent_css, "w") as f:
                f.write(tokens)
            self.window._apply_user_css()
        except Exception:
            pass

        # GTK4 / GTK3（NgeOS テーマの適用オン／オフを尊重）
        enabled = gtk_theme_enabled()
        try:
            gtk4_dir = os.path.expanduser("~/.config/gtk-4.0")
            os.makedirs(gtk4_dir, exist_ok=True)
            with open(os.path.join(gtk4_dir, "ngeos-accent.css"), "w") as f:
                f.write(tokens)
            _rewrite_gtk_css(
                os.path.join(gtk4_dir, "gtk.css"),
                "/usr/share/themes/NgeOS-Fluent/gtk-4.0/gtk.css" if enabled else None)
        except Exception:
            pass

        # GTK3
        try:
            gtk3_dir = os.path.expanduser("~/.config/gtk-3.0")
            os.makedirs(gtk3_dir, exist_ok=True)
            with open(os.path.join(gtk3_dir, "ngeos-accent.css"), "w") as f:
                f.write(
                    f"@define-color theme_selected_bg_color {hex_color};\\n"
                    f"@define-color theme_selected_fg_color #ffffff;\\n"
                    f"@define-color ng_accent {hex_color};\\n"
                    f"@define-color ng_accent_hover {hover};\\n"
                )
            _rewrite_gtk_css(
                os.path.join(gtk3_dir, "gtk.css"),
                "/usr/share/themes/NgeOS-Fluent/gtk-3.0/gtk.css" if enabled else None)
        except Exception:
            pass

        # COSMIC アクセントカラー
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
                        "Some(Color {\\n"
                        f"    red: {rgba.red:.4f},\\n"
                        f"    green: {rgba.green:.4f},\\n"
                        f"    blue: {rgba.blue:.4f},\\n"
                        "    alpha: 1.0,\\n"
                        "})\\n"
                    )
        except Exception:
            pass

        # GNOME / libadwaita 標準のアクセント設定にも反映（対応アプリは即時反映）
        try:
            target = hex_color.lstrip("#").upper()
            palette = {
                "blue": "#3584E4", "teal": "#2190A4", "green": "#3A944A",
                "yellow": "#C88800", "orange": "#ED5B00", "red": "#E62D42",
                "pink": "#D56199", "purple": "#9141AC", "slate": "#6F8396",
            }
            def _dist(h):
                h = h.lstrip("#")
                return sum((int(h[i:i + 2], 16) - int(target[i:i + 2], 16)) ** 2
                           for i in (0, 2, 4))
            name = min(palette, key=lambda k: _dist(palette[k]))
            run_async(["gsettings", "set", "org.gnome.desktop.interface",
                       "accent-color", name])
        except Exception:
            pass

        self.toast(f"アクセントカラーを {hex_color} に変更しました"
                   if IS_JA else f"Accent changed to {hex_color}")

        # ページ再構築で選択状態を更新
        GLib.timeout_add(500, self._reload_page)

'''

c = c[:start] + new_accent + c[end:]

with open(path, "w", encoding="utf-8") as f:
    f.write(c)
print("[OK] personalization.py を更新")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/personalization.py || \
    echo "[ERROR] personalization.py 構文エラー"

# 全モジュールの構文チェック
for py in /usr/lib/ngeos/panel/*.py; do
    python3 -m py_compile "$py" || echo "[ERROR] $py"
done

echo "=== 50-control-panel-finish.sh done ==="
