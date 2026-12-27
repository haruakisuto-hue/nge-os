#!/bin/bash
set -euo pipefail

dnf5 install -y --skip-broken easyeffects pipewire-utils 2>/dev/null || true

cat << 'PYEOF' > /usr/local/bin/ngeos-equalizer
#!/usr/bin/env python3
import os, json, subprocess, sys
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA

CFG_PATH = os.path.expanduser("~/.config/ngeos-equalizer.json")

BANDS = [
    ("60Hz", "60 Hz (超低音 / Sub Bass)"),
    ("230Hz", "230 Hz (低音 / Bass)"),
    ("910Hz", "910 Hz (中低音 / Low-Mid)"),
    ("4kHz", "4 kHz (中高音・声 / Presence)"),
    ("14kHz", "14 kHz (高音 / Treble)"),
]

PRESETS = {
    "flat": {"60Hz": 0.0, "230Hz": 0.0, "910Hz": 0.0, "4kHz": 0.0, "14kHz": 0.0},
    "bass": {"60Hz": 6.0, "230Hz": 4.5, "910Hz": 0.0, "4kHz": -1.0, "14kHz": 1.0},
    "vocal": {"60Hz": -2.0, "230Hz": 0.0, "910Hz": 3.5, "4kHz": 4.5, "14kHz": 1.5},
    "cinema": {"60Hz": 5.0, "230Hz": 2.0, "910Hz": -1.0, "4kHz": 2.5, "14kHz": 3.5},
}

class EqualizerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS オーディオイコライザー" if IS_JA else "NgeOS Audio Equalizer")
        self.set_default_size(760, 640)
        self.values = dict(PRESETS["flat"])
        self.current_preset = "flat"
        self._load_config()

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())
        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp_preset = Adw.PreferencesGroup()
        grp_preset.set_title("サウンドプリセット" if IS_JA else "Sound Presets")
        page.add(grp_preset)

        for ja_lbl, en_lbl, key in [
            ("フラット", "Flat", "flat"),
            ("低音ブースト", "Bass Boost", "bass"),
            ("ボーカル強調", "Vocal", "vocal"),
            ("映画・シアター", "Cinema", "cinema"),
        ]:
            row = Adw.ActionRow()
            row.set_title(ja_lbl if IS_JA else en_lbl)
            row.set_subtitle(", ".join(f"{b}:{v:+.1f}dB" for b, v in PRESETS[key].items()))
            row.set_activatable(True)
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, k=key: self._apply_preset(k))
            grp_preset.add(row)

        grp_bands = Adw.PreferencesGroup()
        grp_bands.set_title("周波数帯域調整（dB）" if IS_JA else "Frequency Band Gain (dB)")
        page.add(grp_bands)

        self.scales = {}
        self.val_labels = {}

        for key, label_text in BANDS:
            row = Adw.ActionRow()
            row.set_title(label_text)
            val_lbl = Gtk.Label(label=f"{self.values.get(key, 0.0):+.1f} dB")
            val_lbl.set_width_chars(8)
            self.val_labels[key] = val_lbl

            adj = Gtk.Adjustment(value=self.values.get(key, 0.0), lower=-12.0, upper=12.0, step_increment=0.5, page_increment=1.0)
            scale = Gtk.Scale(orientation=Gtk.Orientation.HORIZONTAL, adjustment=adj)
            scale.set_size_request(220, -1)
            scale.set_valign(Gtk.Align.CENTER)
            scale.connect("value-changed", lambda s, k=key: self._on_scale_changed(k, s.get_value()))
            self.scales[key] = scale

            row.add_suffix(scale)
            row.add_suffix(val_lbl)
            grp_bands.add(row)

        grp_btn = Adw.PreferencesGroup()
        page.add(grp_btn)

        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        btn_box.set_margin_top(8)
        btn_box.set_margin_bottom(8)
        btn_box.set_margin_start(18)
        btn_box.set_margin_end(18)
        btn_box.set_halign(Gtk.Align.END)

        btn_ee = Gtk.Button(label="EasyEffects を開く" if IS_JA else "Open EasyEffects")
        btn_ee.connect("clicked", self._open_easyeffects)
        btn_box.append(btn_ee)

        btn_save = Gtk.Button(label="設定を保存" if IS_JA else "Save Settings")
        btn_save.add_css_class("suggested-action")
        btn_save.add_css_class("pill")
        btn_save.connect("clicked", lambda b: self._save_config())
        btn_box.append(btn_save)
        grp_btn.add(btn_box)

    def _load_config(self):
        if os.path.exists(CFG_PATH):
            try:
                with open(CFG_PATH, "r", encoding="utf-8") as f:
                    data = json.load(f)
                self.current_preset = data.get("preset", "flat")
                bands = data.get("bands", {})
                for k, _ in BANDS:
                    if k in bands:
                        self.values[k] = float(bands[k])
            except Exception:
                pass

    def _apply_preset(self, key):
        self.current_preset = key
        for b_key, val in PRESETS[key].items():
            self.values[b_key] = val
            if b_key in self.scales:
                self.scales[b_key].set_value(val)
            if b_key in self.val_labels:
                self.val_labels[b_key].set_label(f"{val:+.1f} dB")
        self._save_config()

    def _on_scale_changed(self, key, val):
        rounded = round(val * 2.0) / 2.0
        self.values[key] = rounded
        self.current_preset = "custom"
        if key in self.val_labels:
            self.val_labels[key].set_label(f"{rounded:+.1f} dB")

    def _save_config(self):
        os.makedirs(os.path.dirname(CFG_PATH), exist_ok=True)
        with open(CFG_PATH, "w", encoding="utf-8") as f:
            json.dump({"preset": self.current_preset, "bands": self.values}, f, indent=2, ensure_ascii=False)

    def _open_easyeffects(self, _btn):
        try:
            subprocess.Popen(["easyeffects"])
        except FileNotFoundError:
            pass

class EqualizerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Equalizer", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or EqualizerWindow(application=self)
        win.present()

if __name__ == "__main__":
    EqualizerApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-equalizer

cat > /usr/share/applications/org.ngeos.Equalizer.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Audio Equalizer
Name[ja]=NgeOS オーディオイコライザー
Comment=Adjust audio presets and frequency bands
Comment[ja]=サウンドプリセットや周波数帯域（dB）を調整します
Exec=/usr/local/bin/ngeos-equalizer
Icon=multimedia-volume-control
Terminal=false
Type=Application
Categories=AudioVideo;Audio;Settings;
EOF
