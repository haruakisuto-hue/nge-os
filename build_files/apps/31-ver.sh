#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/local/bin/ngeos-ver
#!/usr/bin/env python3
import os, subprocess, sys
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA

def read_kv(path):
    out = {}
    if os.path.exists(path):
        try:
            with open(path, "r", encoding="utf-8") as f:
                for line in f:
                    line = line.strip()
                    if "=" in line and not line.startswith("#"):
                        k, v = line.split("=", 1)
                        out[k.strip()] = v.strip().strip('"')
        except Exception:
            pass
    return out

def collect_version_info():
    ver = read_kv("/usr/share/ngeos/version")
    osrel = read_kv("/etc/os-release")
    return {
        "ngeos_version": ver.get("NGEOS_VERSION", "0.1.2"),
        "ngeos_codename": ver.get("NGEOS_CODENAME", "Genesis"),
        "ngeos_base": ver.get("NGEOS_BASE", "Fedora 44 (bootc)"),
        "ngeos_desktop": ver.get("NGEOS_DESKTOP", "COSMIC"),
        "pretty_name": osrel.get("PRETTY_NAME", "NgeOS"),
        "kernel": os.uname().release,
        "arch": os.uname().machine,
    }

class VerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS について" if IS_JA else "About NgeOS")
        self.set_default_size(600, 520)
        self.set_resizable(False)
        v = collect_version_info()

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        outer = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=10)
        outer.set_valign(Gtk.Align.CENTER)
        outer.set_halign(Gtk.Align.CENTER)
        outer.set_margin_top(20)
        outer.set_margin_bottom(28)
        outer.set_margin_start(32)
        outer.set_margin_end(32)
        root.append(outer)

        logo = Gtk.Image.new_from_icon_name("computer-symbolic")
        logo.set_pixel_size(96)
        outer.append(logo)

        title = Gtk.Label()
        title.set_markup("<span size='xx-large' weight='bold'>NgeOS</span>")
        outer.append(title)

        version = Gtk.Label()
        version.set_markup(f"<span size='x-large'>ver {v['ngeos_version']} ({v['ngeos_codename']})</span>")
        outer.append(version)

        card = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=4)
        card.add_css_class("card")
        card.set_margin_top(12)
        inner = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=2)
        inner.set_margin_top(14)
        inner.set_margin_bottom(14)
        inner.set_margin_start(28)
        inner.set_margin_end(28)
        card.append(inner)

        details = [
            (("ベース", "Base"), v["ngeos_base"]),
            (("デスクトップ", "Desktop"), v["ngeos_desktop"]),
            (("カーネル", "Kernel"), v["kernel"]),
            (("アーキテクチャ", "Architecture"), v["arch"]),
            (("PRETTY_NAME", "PRETTY_NAME"), v["pretty_name"]),
        ]
        for (ja, en), value in details:
            lbl = Gtk.Label()
            lbl.set_markup(f"<b>{ja if IS_JA else en}:</b> {value}")
            lbl.set_halign(Gtk.Align.START)
            lbl.set_xalign(0.0)
            inner.append(lbl)
        outer.append(card)

        desc = Gtk.Label()
        desc.set_markup(
            "<span size='small' weight='bold'>次世代のイミュータブル OS</span>\n"
            "<span size='small'>COSMIC デスクトップと堅牢な設計で、壊れにくく安全に使えます。</span>"
            if IS_JA else
            "<span size='small' weight='bold'>Next-generation Immutable OS</span>\n"
            "<span size='small'>COSMIC desktop with a robust immutable design.</span>")
        desc.set_justify(Gtk.Justification.CENTER)
        desc.set_margin_top(12)
        desc.add_css_class("dim-label")
        outer.append(desc)

        update_hint = Gtk.Label()
        update_hint.set_markup(
            "<span size='small'>更新方法：<tt>sudo rpm-ostree upgrade</tt> → 再起動</span>"
            if IS_JA else
            "<span size='small'>Update: <tt>sudo rpm-ostree upgrade</tt> → reboot</span>")
        update_hint.add_css_class("dim-label")
        update_hint.set_margin_top(8)
        outer.append(update_hint)

        btn_close = Gtk.Button(label="閉じる" if IS_JA else "Close")
        btn_close.add_css_class("suggested-action")
        btn_close.add_css_class("pill")
        btn_close.set_halign(Gtk.Align.CENTER)
        btn_close.set_margin_top(16)
        btn_close.connect("clicked", lambda b: self.close())
        outer.append(btn_close)

class VerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Ver", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or VerWindow(application=self)
        win.present()

if __name__ == "__main__":
    VerApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-ver
ln -sf /usr/local/bin/ngeos-ver /usr/local/bin/ngever

cat > /usr/share/applications/org.ngeos.Ver.desktop << 'EOF'
[Desktop Entry]
Name=About NgeOS (ngever)
Name[ja]=NgeOS について (ngever)
Comment=Show NgeOS version information (winver equivalent)
Comment[ja]=NgeOS のバージョン情報を表示します（winver 相当）
Exec=/usr/local/bin/ngeos-ver
Icon=help-about
Terminal=false
Type=Application
Categories=System;Utility;
EOF
