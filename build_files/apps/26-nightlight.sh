#!/bin/bash
set -euo pipefail

dnf5 install -y --skip-broken wlsunset 2>/dev/null || true

cat << 'PYEOF' > /usr/local/bin/ngeos-nightlight
#!/usr/bin/env python3
import os, subprocess, sys
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA

class NightLightWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS ナイトライト" if IS_JA else "NgeOS Night Light")
        self.set_default_size(760, 540)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())
        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp_p = Adw.PreferencesGroup()
        grp_p.set_title("色温度プリセット" if IS_JA else "Color Temperature Presets")
        page.add(grp_p)

        for ja_t, en_t, kelvin in [
            ("標準昼光 (6500K)", "Standard Daylight (6500K)", 6500),
            ("夕方リラックス (4500K)", "Evening Relax (4500K)", 4500),
            ("深夜ナイトライト (3200K)", "Late Night Warm (3200K)", 3200),
        ]:
            row = Adw.ActionRow()
            row.set_title(ja_t if IS_JA else en_t)
            row.set_subtitle(f"{kelvin}K")
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name("weather-clear-night-symbolic"))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, k=kelvin: self._apply_temp(k))
            grp_p.add(row)

        grp_c = Adw.PreferencesGroup()
        grp_c.set_title("カスタム色温度 (2000K-6500K)" if IS_JA else "Custom (2000K-6500K)")
        page.add(grp_c)

        row_s = Adw.ActionRow()
        row_s.set_title("温度" if IS_JA else "Temperature")
        self.lbl_k = Gtk.Label(label="4500K")
        adj = Gtk.Adjustment(value=4500, lower=2000, upper=6500, step_increment=100, page_increment=250)
        self.scale = Gtk.Scale(orientation=Gtk.Orientation.HORIZONTAL, adjustment=adj)
        self.scale.set_size_request(220, -1)
        self.scale.set_valign(Gtk.Align.CENTER)
        self.scale.connect("value-changed", lambda s: self.lbl_k.set_label(f"{int(s.get_value())}K"))
        row_s.add_suffix(self.scale)
        row_s.add_suffix(self.lbl_k)
        grp_c.add(row_s)

        grp_btn = Adw.PreferencesGroup()
        page.add(grp_btn)
        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        btn_box.set_halign(Gtk.Align.END)
        btn_box.set_margin_top(8)
        btn_box.set_margin_bottom(8)
        btn_box.set_margin_start(18)
        btn_box.set_margin_end(18)

        btn_off = Gtk.Button(label="停止 / リセット" if IS_JA else "Stop")
        btn_off.connect("clicked", lambda b: self._stop_temp())
        btn_box.append(btn_off)

        btn_apply = Gtk.Button(label="適用" if IS_JA else "Apply")
        btn_apply.add_css_class("suggested-action")
        btn_apply.add_css_class("pill")
        btn_apply.connect("clicked", lambda b: self._apply_temp(int(self.scale.get_value())))
        btn_box.append(btn_apply)
        grp_btn.add(btn_box)

        self.status = Gtk.Label(label="")
        self.status.add_css_class("dim-label")
        self.status.set_halign(Gtk.Align.START)
        self.status.set_margin_start(18)
        page.add(self.status)

    def _stop_temp(self):
        subprocess.run(["pkill", "-x", "wlsunset"], check=False)
        self.status.set_text("色温度フィルターを停止しました" if IS_JA else "Stopped")

    def _apply_temp(self, kelvin):
        self.scale.set_value(kelvin)
        self.lbl_k.set_label(f"{kelvin}K")
        subprocess.run(["pkill", "-x", "wlsunset"], check=False)
        try:
            subprocess.Popen(["wlsunset", "-t", str(kelvin), "-T", str(max(kelvin, 6500))])
            self.status.set_text(f"色温度を {kelvin}K に設定しました" if IS_JA else f"Set to {kelvin}K")
        except FileNotFoundError:
            self.status.set_text("wlsunset 未インストール" if IS_JA else "wlsunset not found")

class NightLightApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.NightLight", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or NightLightWindow(application=self)
        win.present()

if __name__ == "__main__":
    NightLightApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-nightlight

cat > /usr/share/applications/org.ngeos.NightLight.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Night Light & Color Temp
Name[ja]=NgeOS ナイトライト & 色温度
Comment=Adjust screen color temperature for evening and night use
Comment[ja]=時間帯や好みに合わせて画面の色温度（ブルーライト軽減）を調整します
Exec=/usr/local/bin/ngeos-nightlight
Icon=weather-clear-night
Terminal=false
Type=Application
Categories=Settings;Utility;
EOF
