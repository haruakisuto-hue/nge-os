#!/bin/bash
set -euo pipefail

dnf5 install -y --skip-broken wl-clipboard brightnessctl 2>/dev/null || \
    echo "[WARN] wl-clipboard / brightnessctl を導入できません"

cat << 'PYEOF' > /usr/local/bin/ngeos-clipboard
#!/usr/bin/env python3
import os, json, subprocess, sys
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio, GLib

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA

HIST_PATH = os.path.expanduser("~/.local/share/ngeos/clipboard-history.json")
MAX_ITEMS = 40

class ClipboardWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS クリップボード履歴" if IS_JA else "NgeOS Clipboard History")
        self.set_default_size(760, 560)
        self.history = self._load_history()

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())
        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)
        self.page = page

        top_bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        top_bar.set_margin_top(10)
        top_bar.set_margin_bottom(10)
        top_bar.set_margin_start(18)
        top_bar.set_margin_end(18)

        btn_cap = Gtk.Button(label="現在のクリップボードを取り込む" if IS_JA else "Capture Current")
        btn_cap.add_css_class("suggested-action")
        btn_cap.connect("clicked", lambda b: (self._capture_current(), self._rebuild_list()))
        top_bar.append(btn_cap)

        btn_clr = Gtk.Button(label="履歴をクリア" if IS_JA else "Clear History")
        btn_clr.connect("clicked", lambda b: (self._clear_history(), self._rebuild_list()))
        top_bar.append(btn_clr)

        grp_top = Adw.PreferencesGroup()
        page.add(grp_top)
        grp_top.add(top_bar)
        self.top_group = grp_top
        self.history_group = None

        self._rebuild_list()
        GLib.timeout_add_seconds(2, self._poll_clipboard)

    def _load_history(self):
        if os.path.exists(HIST_PATH):
            try:
                with open(HIST_PATH, "r", encoding="utf-8") as f:
                    data = json.load(f)
                if isinstance(data, list):
                    return [str(x) for x in data][:MAX_ITEMS]
            except Exception:
                pass
        return []

    def _save_history(self):
        os.makedirs(os.path.dirname(HIST_PATH), exist_ok=True)
        with open(HIST_PATH, "w", encoding="utf-8") as f:
            json.dump(self.history[:MAX_ITEMS], f, ensure_ascii=False, indent=2)

    def _capture_current(self):
        try:
            res = subprocess.run(["wl-paste", "--no-newline"], capture_output=True, text=True, timeout=2)
            if res.returncode == 0 and res.stdout:
                txt = res.stdout.strip()
                if txt:
                    if txt in self.history:
                        self.history.remove(txt)
                    self.history.insert(0, txt)
                    self.history = self.history[:MAX_ITEMS]
                    self._save_history()
                    return True
        except Exception:
            pass
        return False

    def _poll_clipboard(self):
        if self._capture_current():
            self._rebuild_list()
        return True

    def _clear_history(self):
        self.history = []
        self._save_history()

    def _copy_entry(self, text):
        try:
            subprocess.run(["wl-copy"], input=text, text=True, timeout=2)
        except Exception:
            pass

    def _rebuild_list(self):
        for child in list(self.page):
            if (isinstance(child, Adw.PreferencesGroup)
                    and child is not getattr(self, "top_group", None)):
                self.page.remove(child)

        grp = Adw.PreferencesGroup()
        grp.set_title("履歴（クリックで再コピー）" if IS_JA else "History (Click to Copy)")
        self.page.add(grp)
        self.history_group = grp

        if not self.history:
            r = Adw.ActionRow()
            r.set_title("履歴なし" if IS_JA else "No entries")
            r.add_prefix(Gtk.Image.new_from_icon_name("edit-paste-symbolic"))
            grp.add(r)
            return

        for item in self.history:
            single_line = " ".join(item.splitlines())
            preview = single_line[:80] + ("..." if len(single_line) > 80 else "")
            row = Adw.ActionRow()
            row.set_title(preview)
            row.set_subtitle(f"{len(item)} chars")
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name("edit-copy-symbolic"))
            row.connect("activated", lambda r, t=item: self._copy_entry(t))
            grp.add(row)

class ClipboardApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Clipboard", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or ClipboardWindow(application=self)
        win.present()

if __name__ == "__main__":
    ClipboardApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-clipboard

cat > /usr/share/applications/org.ngeos.Clipboard.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Clipboard History
Name[ja]=NgeOS クリップボード履歴
Comment=Keep and re-copy clipboard text entries
Comment[ja]=コピーしたテキスト履歴を保持してワンクリックで再コピーします
Exec=/usr/local/bin/ngeos-clipboard
Icon=edit-paste
Terminal=false
Type=Application
Categories=Utility;
EOF
