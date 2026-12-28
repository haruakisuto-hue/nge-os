#!/bin/bash
set -euo pipefail

dnf5 install -y --skip-broken wlr-randr 2>/dev/null || true

cat << 'PYEOF' > /usr/local/bin/ngeos-window-helper
#!/usr/bin/env python3
import os, json, shutil, subprocess, sys
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA

PROFILES_PATH = os.path.expanduser("~/.config/ngeos/workspace-profiles.json")

DEFAULT_PROFILES = [
    {"id": "dev", "name_ja": "開発セット（エディタ + ターミナル）", "name_en": "Development (Editor + Terminal)",
     "commands": ["cosmic-edit", "xfce4-terminal"]},
    {"id": "office", "name_ja": "オフィスセット（ファイル + ターミナル）", "name_en": "Office (Files + Terminal)",
     "commands": ["thunar", "xfce4-terminal"]},
    {"id": "wine", "name_ja": "Wine 環境セット（設定 + ターミナル）", "name_en": "Wine Kit (winecfg + Terminal)",
     "commands": ["winecfg", "xfce4-terminal"]},
    {"id": "monitor", "name_ja": "監視セット（システム診断 + ディスク健康診断）", "name_en": "Monitor (Doctor + Disk Health)",
     "commands": ["/usr/local/bin/ngeos-doctor", "/usr/local/bin/ngeos-disk-health"]},
]

def run_in_term(cmd_str):
    subprocess.Popen(["xfce4-terminal", "-e", "bash", "-c",
                      f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"])

def load_profiles():
    if os.path.exists(PROFILES_PATH):
        try:
            with open(PROFILES_PATH, "r", encoding="utf-8") as f:
                data = json.load(f)
            if isinstance(data, list) and data:
                return data
        except Exception:
            pass
    return DEFAULT_PROFILES

def save_profiles(profiles):
    os.makedirs(os.path.dirname(PROFILES_PATH), exist_ok=True)
    with open(PROFILES_PATH, "w", encoding="utf-8") as f:
        json.dump(profiles, f, ensure_ascii=False, indent=2)

def list_outputs():
    if shutil.which("wlr-randr"):
        try:
            res = subprocess.run(["wlr-randr", "--json"], capture_output=True, text=True, timeout=3)
            if res.returncode == 0 and res.stdout.strip():
                data = json.loads(res.stdout)
                out = []
                for item in data:
                    name = item.get("name", "")
                    enabled = item.get("enabled", False)
                    current = item.get("current_mode")
                    modes = item.get("modes", []) or []
                    out.append({
                        "name": name, "enabled": enabled, "current": current,
                        "modes": [f"{m.get('width')}x{m.get('height')}@{m.get('refresh', 0):.2f}Hz"
                                  for m in modes if m.get("width")],
                    })
                return out
        except Exception:
            pass

    if shutil.which("xrandr"):
        try:
            res = subprocess.run(["xrandr", "--query"], capture_output=True, text=True, timeout=3)
            if res.returncode == 0:
                out = []
                for line in res.stdout.splitlines():
                    parts = line.split()
                    if parts and " connected" in line:
                        name = parts[0]
                        modes = [p for p in parts if "x" in p and not p.startswith("+")]
                        out.append({"name": name, "enabled": True, "current": None, "modes": modes})
                return out
        except Exception:
            pass
    return []

class WindowHelperWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS 作業セット & ディスプレイ" if IS_JA else "NgeOS Workspace & Display")
        self.set_default_size(820, 680)

        self.profiles = load_profiles()
        self.outputs = list_outputs()
        self.selected_output = self.outputs[0]["name"] if self.outputs else None

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())
        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp_prof = Adw.PreferencesGroup()
        grp_prof.set_title("作業セット（一括起動）" if IS_JA else "Workspace Sets (Batch Launch)")
        page.add(grp_prof)

        for prof in self.profiles:
            row = Adw.ActionRow()
            row.set_title(prof.get("name_ja") if IS_JA else prof.get("name_en"))
            cmds = prof.get("commands", [])
            row.set_subtitle(" / ".join(cmds) if cmds else "-")
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name("applications-system-symbolic"))
            row.add_suffix(Gtk.Image.new_from_icon_name("media-playback-start-symbolic"))
            row.connect("activated", self._launch_profile, prof)
            grp_prof.add(row)

        row_reset = Adw.ActionRow()
        row_reset.set_title("プリセットにリセット" if IS_JA else "Reset to Defaults")
        row_reset.set_activatable(True)
        row_reset.add_prefix(Gtk.Image.new_from_icon_name("edit-undo-symbolic"))
        row_reset.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
        row_reset.connect("activated", self._reset_profiles)
        grp_prof.add(row_reset)

        grp_disp = Adw.PreferencesGroup()
        grp_disp.set_title("ディスプレイ情報＆モード変更" if IS_JA else "Display Info & Mode Switch")
        page.add(grp_disp)

        if not self.outputs:
            r = Adw.ActionRow()
            r.set_title("出力を検出できませんでした" if IS_JA else "No outputs detected")
            r.set_subtitle("wlr-randr / xrandr 非対応環境の可能性" if IS_JA else "wlr-randr / xrandr unavailable")
            r.add_prefix(Gtk.Image.new_from_icon_name("video-display-symbolic"))
            grp_disp.add(r)
        else:
            combo = Adw.ComboRow()
            combo.set_title("対象ディスプレイ" if IS_JA else "Target Display")
            combo.set_model(Gtk.StringList.new([o["name"] for o in self.outputs]))
            combo.set_selected(0)
            combo.connect("notify::selected", self._on_output_changed)
            grp_disp.add(combo)
            self.combo = combo

            self.mode_combo = Adw.ComboRow()
            self.mode_combo.set_title("解像度 / リフレッシュレート" if IS_JA else "Resolution / Refresh Rate")
            self._refresh_mode_model()
            grp_disp.add(self.mode_combo)

            for o in self.outputs:
                info = Adw.ActionRow()
                cur = o.get("current") or {}
                cur_str = ""
                if isinstance(cur, dict) and cur.get("width"):
                    cur_str = f"{cur['width']}x{cur['height']}@{cur.get('refresh', 0):.2f}Hz"
                info.set_title(f"{o['name']} — {'ON' if o['enabled'] else 'OFF'}")
                info.set_subtitle(f"現在: {cur_str}" if cur_str else f"モード数: {len(o['modes'])}")
                info.add_prefix(Gtk.Image.new_from_icon_name("video-display-symbolic"))
                grp_disp.add(info)

        grp_btn = Adw.PreferencesGroup()
        page.add(grp_btn)
        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        btn_box.set_halign(Gtk.Align.END)
        btn_box.set_margin_top(8)
        btn_box.set_margin_bottom(8)
        btn_box.set_margin_start(18)
        btn_box.set_margin_end(18)
        btn_apply = Gtk.Button(label="選択モードを適用" if IS_JA else "Apply Selected Mode")
        btn_apply.add_css_class("suggested-action")
        btn_apply.add_css_class("pill")
        btn_apply.connect("clicked", lambda b: self._apply_mode())
        btn_box.append(btn_apply)
        grp_btn.add(btn_box)

        self.status = Gtk.Label(label="")
        self.status.add_css_class("dim-label")
        self.status.set_halign(Gtk.Align.START)
        self.status.set_margin_start(18)
        page.add(self.status)

    def _launch_profile(self, _row, prof):
        cmds = prof.get("commands", [])
        launched = 0
        for c in cmds:
            try:
                subprocess.Popen(c if isinstance(c, list) else [c])
                launched += 1
            except Exception:
                pass
        self.status.set_text(
            f"「{prof.get('name_ja')}」起動 ({launched}/{len(cmds)})"
            if IS_JA else f"Launched '{prof.get('name_en')}' ({launched}/{len(cmds)})")

    def _reset_profiles(self, _row):
        self.profiles = list(DEFAULT_PROFILES)
        save_profiles(self.profiles)
        self.status.set_text("リセットしました（再起動で反映）" if IS_JA else "Reset (restart to apply)")

    def _on_output_changed(self, row, _pspec):
        idx = row.get_selected()
        if 0 <= idx < len(self.outputs):
            self.selected_output = self.outputs[idx]["name"]
            self._refresh_mode_model()

    def _refresh_mode_model(self):
        if not hasattr(self, "mode_combo"):
            return
        current = next((o for o in self.outputs if o["name"] == self.selected_output), None)
        modes = current["modes"] if current else []
        if not modes:
            modes = ["(モード情報なし)" if IS_JA else "(no mode info)"]
        self.mode_combo.set_model(Gtk.StringList.new(modes))
        self.mode_combo.set_selected(0)

    def _apply_mode(self):
        if not self.selected_output:
            return
        sel = self.mode_combo.get_selected_item()
        if not sel:
            return
        mode_str = sel.get_string()
        try:
            res = subprocess.run(
                ["wlr-randr", "--output", self.selected_output, "--mode", mode_str],
                capture_output=True, text=True, timeout=8)
            if res.returncode == 0:
                self.status.set_text(
                    f"{self.selected_output} を {mode_str} に切り替えました"
                    if IS_JA else f"Switched {self.selected_output} to {mode_str}")
                return
        except FileNotFoundError:
            pass
        if shutil.which("xrandr"):
            mode_base = mode_str.split("@")[0]
            try:
                res2 = subprocess.run(
                    ["xrandr", "--output", self.selected_output, "--mode", mode_base],
                    capture_output=True, text=True, timeout=8)
                if res2.returncode == 0:
                    self.status.set_text(
                        f"{self.selected_output} を {mode_base} に切り替えました (xrandr)"
                        if IS_JA else f"Switched {self.selected_output} to {mode_base} (xrandr)")
                    return
            except Exception:
                pass
        self.status.set_text("切替失敗" if IS_JA else "Switch failed")

class WindowHelperApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.WindowHelper", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or WindowHelperWindow(application=self)
        win.present()

if __name__ == "__main__":
    WindowHelperApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-window-helper

cat > /usr/share/applications/org.ngeos.WindowHelper.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Workspace & Display Helper
Name[ja]=NgeOS 作業セット & ディスプレイ確認
Comment=Launch workspace app sets and inspect/switch display modes
Comment[ja]=作業セットの一括起動とディスプレイ解像度・リフレッシュレートの確認/変更を行います
Exec=/usr/local/bin/ngeos-window-helper
Icon=video-display
Terminal=false
Type=Application
Categories=Utility;Settings;
EOF
