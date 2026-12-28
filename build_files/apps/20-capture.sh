#!/bin/bash
set -euo pipefail

dnf5 install -y --skip-broken grim slurp wl-clipboard 2>/dev/null || \
    echo "[WARN] grim / slurp / wl-clipboard を導入できません"
dnf5 install -y --skip-broken wf-recorder 2>/dev/null || true

cat << 'PYEOF' > /usr/local/bin/ngeos-capture
#!/usr/bin/env python3
import os, subprocess, sys
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA

CAP_DIR = os.path.expanduser("~/Pictures/NgeOS-Captures")

def run_in_term(cmd_str):
    subprocess.Popen(["xfce4-terminal", "-e", "bash", "-c",
                      f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"])

class CaptureWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS スクリーンショット & 録画" if IS_JA else "NgeOS Screen Capture")
        self.set_default_size(760, 520)
        os.makedirs(CAP_DIR, exist_ok=True)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())
        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("キャプチャ操作" if IS_JA else "Capture Actions")
        page.add(grp)

        items = [
            ("全画面スクリーンショット" if IS_JA else "Capture Full Screen",
             f"保存先: {CAP_DIR}" if IS_JA else f"Saved to: {CAP_DIR}",
             "camera-photo-symbolic",
             f"mkdir -p '{CAP_DIR}' && F='{CAP_DIR}/screen-$(date +%Y%m%d-%H%M%S).png' && if command -v grim >/dev/null 2>&1; then grim \"$F\" && (wl-copy < \"$F\" 2>/dev/null || true) && echo \"保存: $F\"; else echo 'grim 未導入'; fi"),
            ("選択範囲スクリーンショット" if IS_JA else "Capture Selected Region",
             "ドラッグで範囲を指定" if IS_JA else "Select a screen region",
             "insert-image-symbolic",
             f"mkdir -p '{CAP_DIR}' && F='{CAP_DIR}/region-$(date +%Y%m%d-%H%M%S).png' && if command -v grim >/dev/null 2>&1 && command -v slurp >/dev/null 2>&1; then REG=$(slurp) && [ -n \"$REG\" ] && grim -g \"$REG\" \"$F\" && (wl-copy < \"$F\" 2>/dev/null || true) && echo \"保存: $F\"; else echo 'grim/slurp 未導入'; fi"),
            ("画面録画（Ctrl+C で停止）" if IS_JA else "Screen Recording (Ctrl+C to Stop)",
             "wf-recorder が利用可能な場合に mp4 へ録画" if IS_JA else "Record to mp4 if wf-recorder is installed",
             "media-record-symbolic",
             f"mkdir -p '{CAP_DIR}' && V='{CAP_DIR}/record-$(date +%Y%m%d-%H%M%S).mp4' && if command -v wf-recorder >/dev/null 2>&1; then echo \"録画中... Ctrl+C で停止 (保存先: $V)\"; wf-recorder -f \"$V\"; else echo 'wf-recorder が未導入'; fi"),
            ("キャプチャ保存フォルダを開く" if IS_JA else "Open Captures Folder",
             CAP_DIR,
             "folder-open-symbolic",
             f"xdg-open '{CAP_DIR}' >/dev/null 2>&1 || ls -la '{CAP_DIR}'"),
        ]

        for title, sub, icon_name, cmd in items:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, c=cmd: run_in_term(c))
            grp.add(row)

class CaptureApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Capture", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or CaptureWindow(application=self)
        win.present()

if __name__ == "__main__":
    CaptureApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-capture

cat > /usr/share/applications/org.ngeos.Capture.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Screen Capture
Name[ja]=NgeOS スクリーンショット & 録画
Comment=Take full/region screenshots and start screen recordings
Comment[ja]=全画面・範囲指定スクリーンショットや画面録画を行います
Exec=/usr/local/bin/ngeos-capture
Icon=camera-photo
Terminal=false
Type=Application
Categories=Graphics;Utility;
EOF
