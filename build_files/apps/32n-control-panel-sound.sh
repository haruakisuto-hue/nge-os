#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/lib/ngeos/panel/sound.py
"""サウンド — 音量・入出力デバイス・イコライザー"""
import os
import json
import subprocess
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, GLib

from panel.common import (
    BasePage, IS_JA, run, run_async, load_json, save_json,
    get_volume, audio_sinks, CONFIG_DIR,
)

EQ_CFG = os.path.join(CONFIG_DIR, "equalizer.json")
EQ_BANDS = [("60Hz","60 Hz"),("230Hz","230 Hz"),("910Hz","910 Hz"),
            ("4kHz","4 kHz"),("14kHz","14 kHz")]
EQ_PRESETS = {
    "flat":   {"60Hz":0.0,"230Hz":0.0,"910Hz":0.0,"4kHz":0.0,"14kHz":0.0},
    "bass":   {"60Hz":6.0,"230Hz":4.5,"910Hz":0.0,"4kHz":-1.0,"14kHz":1.0},
    "vocal":  {"60Hz":-2.0,"230Hz":0.0,"910Hz":3.5,"4kHz":4.5,"14kHz":1.5},
    "cinema": {"60Hz":5.0,"230Hz":2.0,"910Hz":-1.0,"4kHz":2.5,"14kHz":3.5},
}


def audio_sources():
    out = run("pactl list short sources 2>/dev/null", "")
    result = []
    for line in out.splitlines():
        parts = line.split("\t")
        if len(parts) >= 2 and "monitor" not in parts[1]:
            result.append({"id": parts[0], "name": parts[1]})
    return result


def get_default_sink():
    return run("pactl get-default-sink 2>/dev/null", "")


def get_default_source():
    return run("pactl get-default-source 2>/dev/null", "")


class SoundPage(BasePage):
    TITLE = "Sound"
    TITLE_JA = "サウンド"

    def build(self):
        self._build_volume()
        self._build_output()
        self._build_input()
        self._build_equalizer()

    # ----------------------------------------------------------------
    def _build_volume(self):
        self.heading("音量" if IS_JA else "Volume")
        grp = self.group()

        row = Adw.ActionRow()
        row.set_title("マスター音量" if IS_JA else "Master volume")

        box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        box.set_valign(Gtk.Align.CENTER)

        self.vol_lbl = Gtk.Label(label=f"{get_volume()}%")
        self.vol_lbl.add_css_class("ngeos-value")
        self.vol_lbl.set_width_chars(4)

        btn_m = Gtk.Button(label="−")
        btn_m.add_css_class("ngeos-vol-btn")
        btn_m.connect("clicked", lambda b: self._change_volume(-5))

        btn_p = Gtk.Button(label="+")
        btn_p.add_css_class("ngeos-vol-btn")
        btn_p.connect("clicked", lambda b: self._change_volume(+5))

        box.append(btn_m)
        box.append(self.vol_lbl)
        box.append(btn_p)
        row.add_suffix(box)
        grp.add(row)

        # ミュート
        muted = "yes" in run(
            "wpctl get-volume @DEFAULT_AUDIO_SINK@ 2>/dev/null | grep -i mute",
            "no")
        self.switch_row(
            grp, "ミュート" if IS_JA else "Mute",
            None, muted,
            lambda sw, ps: run_async(
                ["wpctl", "set-mute", "@DEFAULT_AUDIO_SINK@",
                 "1" if sw.get_active() else "0"]),
        )

        # 通知音
        notif_path = os.path.join(CONFIG_DIR, "notifications.json")
        notif = load_json(notif_path, {})
        def toggle_notif_sound(sw, ps):
            notif["sound"] = sw.get_active()
            save_json(notif_path, notif)
        self.switch_row(
            grp, "通知音" if IS_JA else "Notification sounds",
            "通知時に音を鳴らす" if IS_JA else "Play sound on notification",
            notif.get("sound", True), toggle_notif_sound,
        )

    def _change_volume(self, delta):
        cur = get_volume()
        new = max(0, min(100, cur + delta))
        run_async(["wpctl", "set-volume", "@DEFAULT_AUDIO_SINK@", f"{new}%"])
        self.vol_lbl.set_text(f"{new}%")

    # ----------------------------------------------------------------
    def _build_output(self):
        self.heading("出力" if IS_JA else "Output")
        grp = self.group()

        sinks = audio_sinks()
        default_sink = get_default_sink()

        if not sinks:
            row = Adw.ActionRow()
            row.set_title("出力デバイスなし" if IS_JA else "No output devices")
            grp.add(row)
            return

        for s in sinks:
            row = Adw.ActionRow()
            name = s["name"]
            row.set_title(self._friendly(name))
            row.set_subtitle(name)
            if name == default_sink:
                row.set_subtitle(f"✓ {name}")
                row.add_prefix(Gtk.Image.new_from_icon_name("emblem-ok-symbolic"))

            btn = Gtk.Button(label="選択" if IS_JA else "Use")
            btn.set_valign(Gtk.Align.CENTER)
            btn.add_css_class("flat")
            btn.connect("clicked",
                        lambda b, n=name: self._set_default_sink(n))
            row.add_suffix(btn)
            grp.add(row)

        # テスト音
        test_row = Adw.ActionRow()
        test_row.set_title("サウンドをテスト" if IS_JA else "Test sound")
        test_btn = Gtk.Button(label="再生" if IS_JA else "Play")
        test_btn.set_valign(Gtk.Align.CENTER)
        test_btn.connect("clicked", lambda b: self._play_test_sound())
        test_row.add_suffix(test_btn)
        grp.add(test_row)

    def _friendly(self, name):
        # "alsa_output.pci-0000_00_1f.3.analog-stereo" → "内蔵オーディオ"
        if "pci" in name or "analog" in name:
            return "内蔵オーディオ" if IS_JA else "Built-in Audio"
        if "usb" in name:
            return "USB オーディオ" if IS_JA else "USB Audio"
        if "hdmi" in name:
            return "HDMI" if IS_JA else "HDMI"
        if "bluez" in name:
            return "Bluetooth オーディオ" if IS_JA else "Bluetooth Audio"
        return name.split(".")[0]

    def _set_default_sink(self, name):
        run_async(["pactl", "set-default-sink", name])
        self.toast(f"出力を {self._friendly(name)} に変更" if IS_JA
                   else f"Output set to {self._friendly(name)}")
        GLib.timeout_add(500, self._reload)

    def _play_test_sound(self):
        for path in ("/usr/share/sounds/freedesktop/stereo/bell.oga",
                     "/usr/share/sounds/freedesktop/stereo/complete.oga"):
            if os.path.exists(path):
                subprocess.Popen(["paplay", path])
                return
        self.toast("テスト音が見つかりません" if IS_JA else "No test sound")

    # ----------------------------------------------------------------
    def _build_input(self):
        self.heading("入力" if IS_JA else "Input")
        grp = self.group()

        sources = audio_sources()
        default_source = get_default_source()

        if not sources:
            row = Adw.ActionRow()
            row.set_title("入力デバイスなし" if IS_JA else "No input devices")
            grp.add(row)
            return

        for s in sources:
            row = Adw.ActionRow()
            row.set_title(self._friendly(s["name"]))
            row.set_subtitle(s["name"])
            if s["name"] == default_source:
                row.add_prefix(Gtk.Image.new_from_icon_name("emblem-ok-symbolic"))
            btn = Gtk.Button(label="選択" if IS_JA else "Use")
            btn.set_valign(Gtk.Align.CENTER)
            btn.add_css_class("flat")
            btn.connect("clicked",
                        lambda b, n=s["name"]: run_async(
                            ["pactl", "set-default-source", n]))
            row.add_suffix(btn)
            grp.add(row)

    # ----------------------------------------------------------------
    def _build_equalizer(self):
        self.heading("イコライザー" if IS_JA else "Equalizer")
        grp = self.group()

        self.action_row(
            grp,
            "イコライザー設定を開く" if IS_JA else "Open equalizer",
            "プリセット・帯域別 dB 調整" if IS_JA
            else "Presets and frequency band adjustment",
            self._show_equalizer_dialog,
        )

    def _show_equalizer_dialog(self):
        eq = load_json(EQ_CFG, {})
        values = dict(EQ_PRESETS["flat"])
        preset = "flat"
        if eq:
            preset = eq.get("preset", "flat")
            for k, v in eq.get("bands", {}).items():
                if k in values:
                    values[k] = float(v)

        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title("イコライザー" if IS_JA else "Equalizer")
        dlg.set_default_size(600, 680)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        # プリセット
        grp = Adw.PreferencesGroup()
        grp.set_title("プリセット" if IS_JA else "Presets")
        page.add(grp)

        state = {"preset": preset, "bands": values}
        scales = {}
        labels = {}

        for key, lbl_ja, lbl_en in [
            ("flat","フラット","Flat"),
            ("bass","低音ブースト","Bass Boost"),
            ("vocal","ボーカル","Vocal"),
            ("cinema","シネマ","Cinema"),
        ]:
            row = Adw.ActionRow()
            row.set_title(lbl_ja if IS_JA else lbl_en)
            row.set_subtitle(", ".join(
                f"{b}:{v:+.1f}dB" for b, v in EQ_PRESETS[key].items()))
            row.set_activatable(True)
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated",
                lambda r, k=key: apply_preset(k, dlg))
            grp.add(row)

        # 帯域
        grp = Adw.PreferencesGroup()
        grp.set_title("周波数帯域（dB）" if IS_JA else "Frequency Bands (dB)")
        page.add(grp)

        for key, label in EQ_BANDS:
            row = Adw.ActionRow()
            row.set_title(label)
            val = Gtk.Label(label=f"{values.get(key, 0.0):+.1f}")
            val.set_width_chars(6)
            val.add_css_class("ngeos-value")
            labels[key] = val
            adj = Gtk.Adjustment(value=values.get(key, 0.0),
                                 lower=-12.0, upper=12.0,
                                 step_increment=0.5)
            scale = Gtk.Scale(orientation=Gtk.Orientation.HORIZONTAL,
                              adjustment=adj)
            scale.set_size_request(200, -1)
            scale.set_valign(Gtk.Align.CENTER)
            def on_change(s, k=key):
                v = round(s.get_value() * 2) / 2
                state["bands"][k] = v
                state["preset"] = "custom"
                if k in labels:
                    labels[k].set_text(f"{v:+.1f}")
            scale.connect("value-changed", on_change)
            scales[key] = scale
            row.add_suffix(scale)
            row.add_suffix(val)
            grp.add(row)

        def apply_preset(key, dialog):
            state["preset"] = key
            for k, v in EQ_PRESETS[key].items():
                state["bands"][k] = v
                if k in scales:
                    scales[k].set_value(v)
                if k in labels:
                    labels[k].set_text(f"{v:+.1f}")
            save_json(EQ_CFG, state)
            dialog.close()
            self.toast("プリセット適用: " + key if IS_JA else f"Preset: {key}")

        # 保存
        grp = Adw.PreferencesGroup()
        page.add(grp)
        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        btn_box.set_halign(Gtk.Align.END)
        btn_box.set_margin_top(8)
        btn_box.set_margin_bottom(8)
        btn_box.set_margin_start(18)
        btn_box.set_margin_end(18)

        ee_btn = Gtk.Button(label="EasyEffects")
        ee_btn.connect("clicked", lambda b: subprocess.Popen(["easyeffects"]))
        btn_box.append(ee_btn)

        save_btn = Gtk.Button(label="保存" if IS_JA else "Save")
        save_btn.add_css_class("suggested-action")
        save_btn.add_css_class("pill")
        save_btn.connect("clicked",
            lambda b: (save_json(EQ_CFG, state), dlg.close()))
        btn_box.append(save_btn)
        grp.add(btn_box)

        dlg.present()

    def _reload(self):
        try:
            self.window.nav_view.pop()
            self.window._select_group("sound")
        except Exception:
            pass
        return False
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/sound.py || \
    echo "[WARN] sound.py 構文エラー"

echo "=== 32n-control-panel-sound.sh done ==="
