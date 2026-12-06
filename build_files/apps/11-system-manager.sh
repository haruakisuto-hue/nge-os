#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/local/bin/ngeos-system-manager
#!/usr/bin/env python3
import os, subprocess, sys
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA, safe_popen

def run_in_term(cmd_str):
    subprocess.Popen(["cosmic-term", "-e", "bash", "-c",
                      f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"])

class SystemManagerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS システム更新 & 状態管理" if IS_JA else "NgeOS System & Update Manager")
        self.set_default_size(760, 640)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())
        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        # 自動更新
        grp_auto = Adw.PreferencesGroup()
        grp_auto.set_title("自動更新" if IS_JA else "Automatic Updates")
        page.add(grp_auto)

        def get_auto_state():
            try:
                r = subprocess.run(["systemctl", "is-enabled", "rpm-ostreed-automatic.timer"],
                                   capture_output=True, text=True, timeout=3)
                return r.stdout.strip() == "enabled"
            except Exception:
                return False

        auto_row = Adw.ActionRow()
        auto_row.set_title("バックグラウンドで OS 更新を自動取得" if IS_JA else "Auto-stage OS updates in background")
        auto_row.set_subtitle("rpm-ostreed-automatic.timer が stage ポリシーで更新を取得" if IS_JA
                              else "rpm-ostreed-automatic.timer stages updates")
        auto_row.add_prefix(Gtk.Image.new_from_icon_name("software-update-available-symbolic"))
        sw_auto = Gtk.Switch()
        sw_auto.set_active(get_auto_state())
        sw_auto.set_valign(Gtk.Align.CENTER)
        auto_row.add_suffix(sw_auto)
        auto_row.set_activatable_widget(sw_auto)

        def on_auto_toggle(switch, _pspec):
            enabled = switch.get_active()
            if enabled:
                cmd = '''pkexec bash -c '
if grep -q "^\\[Daemon\\]" /etc/rpm-ostreed.conf; then
    if grep -q "^AutomaticUpdatePolicy=" /etc/rpm-ostreed.conf; then
        sed -i "s/^AutomaticUpdatePolicy=.*/AutomaticUpdatePolicy=stage/" /etc/rpm-ostreed.conf
    else
        sed -i "/^\\[Daemon\\]/a AutomaticUpdatePolicy=stage" /etc/rpm-ostreed.conf
    fi
else
    printf "\\n[Daemon]\\nAutomaticUpdatePolicy=stage\\n" >> /etc/rpm-ostreed.conf
fi
rpm-ostree reload
systemctl enable --now rpm-ostreed-automatic.timer
' '''
            else:
                cmd = '''pkexec bash -c '
sed -i "s/^AutomaticUpdatePolicy=.*/AutomaticUpdatePolicy=none/" /etc/rpm-ostreed.conf 2>/dev/null || true
rpm-ostree reload
systemctl disable --now rpm-ostreed-automatic.timer
' '''
            run_in_term(cmd)

        sw_auto.connect("notify::active", on_auto_toggle)
        grp_auto.add(auto_row)

        # 手動操作
        grp_ops = Adw.PreferencesGroup()
        grp_ops.set_title("手動システム操作" if IS_JA else "Manual System Operations")
        page.add(grp_ops)

        items = [
            ("デプロイ状態を表示" if IS_JA else "Show Deployment Status",
             "rpm-ostree status で確認" if IS_JA else "Inspect via rpm-ostree status",
             "dialog-information-symbolic",
             "if command -v rpm-ostree >/dev/null 2>&1; then rpm-ostree status; else bootc status 2>/dev/null || echo '未検出'; fi"),
            ("システムアップデート（sudo rpm-ostree upgrade）" if IS_JA else "System Update (sudo rpm-ostree upgrade)",
             "新しいOSイメージを取得（次回再起動で反映）" if IS_JA else "Fetch latest OS image",
             "software-update-available-symbolic",
             "if command -v rpm-ostree >/dev/null 2>&1; then pkexec rpm-ostree upgrade; else pkexec bootc upgrade; fi"),
            ("ロールバック" if IS_JA else "Rollback",
             "前のデプロイに戻す" if IS_JA else "Revert to previous deployment",
             "edit-undo-symbolic",
             "if command -v rpm-ostree >/dev/null 2>&1; then rpm-ostree status; echo ''; echo '--- ロールバック ---'; echo 'sudo rpm-ostree rollback を実行後、再起動。'; else bootc status; echo ''; echo '--- ロールバック ---'; echo 'sudo bootc rollback を実行後、再起動。'; fi"),
            ("Flatpak アプリを一括更新" if IS_JA else "Update All Flatpak Apps",
             "Flathub 等からインストールしたアプリを最新化" if IS_JA else "Update all installed Flatpak apps",
             "system-software-update-symbolic", "flatpak update -y"),
        ]

        for title, sub, icon_name, cmd in items:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, c=cmd: run_in_term(c))
            grp_ops.add(row)

class SystemManagerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.SystemManager", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or SystemManagerWindow(application=self)
        win.present()

if __name__ == "__main__":
    SystemManagerApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-system-manager

cat > /usr/share/applications/org.ngeos.SystemManager.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS System & Update Manager
Name[ja]=NgeOS システム更新 & 状態管理
Comment=Check rpm-ostree status, apply system updates, and update Flatpaks
Comment[ja]=rpm-ostree状態確認・システム更新・Flatpak一括更新を行います
Exec=/usr/local/bin/ngeos-system-manager
Icon=system-software-update
Terminal=false
Type=Application
Categories=System;Settings;
EOF
