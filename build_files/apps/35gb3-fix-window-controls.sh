#!/bin/bash
set -euo pipefail

python3 << 'PATCH_EOF'
import re

path = "/usr/lib/ngeos/panel/common.py"
with open(path) as f:
    content = f.read()

# ============================================================
# 1. MainWindow.__init__ を差し替え（トップタイトルバー追加）
# ============================================================
old_init = '''    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS")
        self.set_default_size(1180, 820)
        self.set_size_request(900, 600)

        self.toast_overlay = Adw.ToastOverlay()
        self.set_content(self.toast_overlay)

        self.split = Adw.NavigationSplitView()
        self.split.set_min_sidebar_width(260)
        self.split.set_max_sidebar_width(320)
        self.toast_overlay.set_child(self.split)

        # サイドバー
        sidebar_page = Adw.NavigationPage()
        sidebar_page.set_title("Settings")
        sidebar_page.set_child(self._build_sidebar())
        self.split.set_sidebar(sidebar_page)

        # コンテンツ
        self.nav_view = Adw.NavigationView()
        self.nav_view.set_vexpand(True)
        content_page = Adw.NavigationPage()
        content_page.set_child(self.nav_view)
        self.split.set_content(content_page)

        self.page_classes = {}
        self._load_pages()
        self._select_group("system")'''

new_init = '''    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS")
        self.set_default_size(1180, 820)
        self.set_size_request(900, 600)

        # 外側コンテナ
        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        outer.set_vexpand(True)
        outer.set_hexpand(True)
        self.set_content(outer)

        # ===== タイトルバー（ウィンドウコントロール付き） =====
        title_bar = Adw.HeaderBar()
        title_label = Gtk.Label(label="NgeOS")
        title_label.add_css_class("title")
        title_bar.set_title_widget(title_label)
        outer.append(title_bar)

        # ===== コンテンツ（Toast + SplitView） =====
        self.toast_overlay = Adw.ToastOverlay()
        self.toast_overlay.set_vexpand(True)
        outer.append(self.toast_overlay)

        self.split = Adw.NavigationSplitView()
        self.split.set_vexpand(True)
        self.split.set_hexpand(True)
        self.split.set_min_sidebar_width(240)
        self.split.set_max_sidebar_width(320)
        try:
            self.split.set_collapsed(False)
        except Exception:
            pass
        self.toast_overlay.set_child(self.split)

        # サイドバー（HeaderBar なし）
        sidebar_page = Adw.NavigationPage()
        sidebar_page.set_child(self._build_sidebar_content())
        self.split.set_sidebar(sidebar_page)

        # コンテンツ（NavigationView）
        self.nav_view = Adw.NavigationView()
        self.nav_view.set_vexpand(True)
        content_page = Adw.NavigationPage()
        content_page.set_child(self.nav_view)
        self.split.set_content(content_page)

        self.page_classes = {}
        self._load_pages()
        self._select_group("system")'''

if old_init in content:
    content = content.replace(old_init, new_init)
    print("[OK] MainWindow.__init__ replaced")
else:
    print("[WARN] MainWindow.__init__ not matched")

# ============================================================
# 2. _build_sidebar → _build_sidebar_content に差し替え
# ============================================================
old_sidebar = '''    def _build_sidebar(self):
        header = Adw.HeaderBar()
        header.set_show_end_title_buttons(False)
        header.set_show_start_title_buttons(False)

        toolbar = Adw.ToolbarView()
        toolbar.add_top_bar(header)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        toolbar.set_content(box)

        listbox = Gtk.ListBox()
        listbox.set_selection_mode(Gtk.SelectionMode.SINGLE)
        listbox.add_css_class("navigation-sidebar")

        for group_id, group_ja, group_en in self.GROUPS:
            row = Gtk.ListBoxRow()
            row.group_id = group_id
            hbox = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
            hbox.set_margin_top(2)
            hbox.set_margin_bottom(2)

            icon = Gtk.Image.new_from_icon_name(self.ICONS.get(group_id, "preferences-system-symbolic"))
            icon.add_css_class("navigation-icon")
            hbox.append(icon)

            label = Gtk.Label(label=group_ja if IS_JA else group_en)
            label.set_halign(Gtk.Align.START)
            label.set_hexpand(True)
            hbox.append(label)

            row.set_child(hbox)
            listbox.append(row)

        listbox.connect("row-selected", self._on_row_selected)
        box.append(listbox)

        # フッター
        bottom = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        bottom.set_margin_top(8)
        bottom.set_margin_bottom(12)
        bottom.set_margin_start(12)
        bottom.set_margin_end(12)

        v = get_version_info()
        version_lbl = Gtk.Label(label=f"NgeOS {v['version']} ({v['codename']})")
        version_lbl.add_css_class("caption")
        version_lbl.add_css_class("dim-label")
        version_lbl.set_halign(Gtk.Align.START)
        bottom.append(version_lbl)
        box.append(bottom)

        return toolbar'''

new_sidebar = '''    def _build_sidebar_content(self):
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)

        listbox = Gtk.ListBox()
        listbox.set_selection_mode(Gtk.SelectionMode.SINGLE)
        listbox.add_css_class("navigation-sidebar")

        for group_id, group_ja, group_en in self.GROUPS:
            row = Gtk.ListBoxRow()
            row.group_id = group_id
            hbox = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
            hbox.set_margin_top(2)
            hbox.set_margin_bottom(2)

            icon = Gtk.Image.new_from_icon_name(self.ICONS.get(group_id, "preferences-system-symbolic"))
            icon.add_css_class("navigation-icon")
            hbox.append(icon)

            label = Gtk.Label(label=group_ja if IS_JA else group_en)
            label.set_halign(Gtk.Align.START)
            label.set_hexpand(True)
            hbox.append(label)

            row.set_child(hbox)
            listbox.append(row)

        listbox.connect("row-selected", self._on_row_selected)
        box.append(listbox)

        # フッター
        bottom = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        bottom.set_margin_top(8)
        bottom.set_margin_bottom(12)
        bottom.set_margin_start(12)
        bottom.set_margin_end(12)

        v = get_version_info()
        version_lbl = Gtk.Label(label=f"NgeOS {v['version']} ({v['codename']})")
        version_lbl.add_css_class("caption")
        version_lbl.add_css_class("dim-label")
        version_lbl.set_halign(Gtk.Align.START)
        bottom.append(version_lbl)
        box.append(bottom)

        return box'''

if old_sidebar in content:
    content = content.replace(old_sidebar, new_sidebar)
    print("[OK] _build_sidebar → _build_sidebar_content")
else:
    print("[WARN] _build_sidebar not matched")

# ============================================================
# 3. BasePage.__init__ を差し替え（HeaderBar追加）
# ============================================================
old_basepage = '''    def __init__(self, window, **kwargs):
        super().__init__(**kwargs)
        self.window = window
        self.set_title(self.TITLE_JA if IS_JA else self.TITLE)

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        scrolled.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(820)
        clamp.set_margin_top(12)
        clamp.set_margin_bottom(32)
        clamp.set_margin_start(32)
        clamp.set_margin_end(32)
        scrolled.set_child(clamp)

        self.content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        clamp.set_child(self.content)

        title = Gtk.Label()
        title.set_markup(
            f"<span size='x-large' weight='bold'>"
            f"{self.TITLE_JA if IS_JA else self.TITLE}"
            f"</span>")
        title.set_halign(Gtk.Align.START)
        title.add_css_class("ngeos-page-title")
        self.content.append(title)

        self.build()
        self.set_child(scrolled)'''

new_basepage = '''    def __init__(self, window, **kwargs):
        super().__init__(**kwargs)
        self.window = window
        self.set_title(self.TITLE_JA if IS_JA else self.TITLE)

        # ページ用 ToolbarView（HeaderBar + スクロール可能コンテンツ）
        toolbar = Adw.ToolbarView()

        header = Adw.HeaderBar()
        header.set_show_start_title_buttons(False)
        header.set_show_end_title_buttons(False)
        toolbar.add_top_bar(header)

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        scrolled.set_policy(Gtk.PolicyType.NEVER, Gtk.PolicyType.AUTOMATIC)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(820)
        clamp.set_margin_top(12)
        clamp.set_margin_bottom(32)
        clamp.set_margin_start(32)
        clamp.set_margin_end(32)
        scrolled.set_child(clamp)

        self.content = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        clamp.set_child(self.content)

        title = Gtk.Label()
        title.set_markup(
            f"<span size='x-large' weight='bold'>"
            f"{self.TITLE_JA if IS_JA else self.TITLE}"
            f"</span>")
        title.set_halign(Gtk.Align.START)
        title.add_css_class("ngeos-page-title")
        self.content.append(title)

        self.build()
        toolbar.set_content(scrolled)
        self.set_child(toolbar)'''

if old_basepage in content:
    content = content.replace(old_basepage, new_basepage)
    print("[OK] BasePage.__init__ replaced")
else:
    print("[WARN] BasePage.__init__ not matched")

with open(path, "w") as f:
    f.write(content)

print("[DONE] common.py patched")
PATCH_EOF

python3 -m py_compile /usr/lib/ngeos/panel/common.py || \
    echo "[ERROR] common.py 構文エラー"

# CSS にもタイトルバー用の調整追加
cat >> /usr/share/ngeos/css/ngeos.css << 'CSSEOF'

/* === トップタイトルバー === */
headerbar {
    background: rgba(248, 248, 250, 0.96);
    border-bottom: 1px solid rgba(0, 0, 0, 0.06);
    border-radius: 18px 18px 0 0;
}

/* サイドバーとコンテンツの境界 */
.navigation-sidebar {
    background: transparent;
    padding: 8px 4px;
}

/* ページヘッダー（戻るボタン用） */
navigationview > headerbar {
    background: rgba(248, 248, 250, 0.92);
    border-bottom: 1px solid rgba(0, 0, 0, 0.04);
    min-height: 48px;
}
CSSEOF

echo "[OK] CSS appended for title bar"
echo "=== 32b3-fix-window-controls.sh done ==="
