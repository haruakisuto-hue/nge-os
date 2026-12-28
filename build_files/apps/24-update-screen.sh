#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/local/bin/ngeos-update-screen
#!/usr/bin/env python3
import os, subprocess, threading, sys
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio, GLib

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA

class UpdateScreenWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS アップデート" if IS_JA else "NgeOS Updates")
        self.set_default_size(840, 660)
        self.is_running = False

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())
        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp_btn = Adw.PreferencesGroup()
        page.add(grp_btn)
        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        btn_box.set_halign(Gtk.Align.END)
        btn_box.set_margin_top(8)
        btn_box.set_margin_bottom(8)
        btn_box.set_margin_start(18)
        btn_box.set_margin_end(18)

        self.btn_reboot = Gtk.Button(label="今すぐ再起動" if IS_JA else "Reboot Now")
        self.btn_reboot.set_sensitive(False)
        self.btn_reboot.connect("clicked", self._on_reboot)
        btn_box.append(self.btn_reboot)

        self.btn_start = Gtk.Button(label="アップデート開始" if IS_JA else "Start Update")
        self.btn_start.add_css_class("suggested-action")
        self.btn_start.add_css_class("pill")
        self.btn_start.connect("clicked", self._on_start_update)
        btn_box.append(self.btn_start)
        grp_btn.add(btn_box)

                grp_status = Adw.PreferencesGroup()
        grp_status.set_title("更新ステータス" if IS_JA else "Update Status")
        page.add(grp_status)

        self.status_row = Adw.ActionRow()
        self.status_row.set_title("待機中" if IS_JA else "Ready")
        self.status_row.set_subtitle("更新したい項目を選択して「アップデート開始」を押してください" if IS_JA else "Select targets and click Start Update")
        self.status_row.add_prefix(Gtk.Image.new_from_icon_name("software-update-available-symbolic"))
        grp_status.add(self.status_row)

        grp_prog = Adw.PreferencesGroup()
        page.add(grp_prog)
        self.progress = Gtk.ProgressBar()
        self.progress.set_fraction(0.0)
        self.progress.set_show_text(True)
        self.progress.set_text("0%")
        self.progress.set_margin_top(8)
        self.progress.set_margin_bottom(8)
        self.progress.set_margin_start(18)
        self.progress.set_margin_end(18)
        grp_prog.add(self.progress)

        grp_targets = Adw.PreferencesGroup()
        grp_targets.set_title("更新対象" if IS_JA else "Update Targets")
        page.add(grp_targets)

        self.sw_bootc = self._add_switch_row(grp_targets,
            "NgeOS システムイメージ（sudo bootc upgrade）" if IS_JA else "NgeOS System Image (sudo bootc upgrade)",
            "OS本体の最新イメージを取得（反映には再起動が必要）" if IS_JA else "Fetch latest OS image",
            True)
        self.sw_flatpak = self._add_switch_row(grp_targets,
            "Flatpak アプリケーション" if IS_JA else "Flatpak Applications",
            "Flathub 等から導入したアプリを更新" if IS_JA else "Update installed Flatpak apps",
            True)
        self.sw_deb = self._add_switch_row(grp_targets,
            "Debian コンテナ (ngeos-deb)" if IS_JA else "Debian Container (ngeos-deb)",
            "存在する場合のみ apt パッケージを更新" if IS_JA else "Update apt packages if ngeos-deb exists",
            True)
        self.sw_clam = self._add_switch_row(grp_targets,
            "ClamAV ウイルス定義" if IS_JA else "ClamAV Virus Definitions",
            "最新のマルウェア定義データベースを取得" if IS_JA else "Update ClamAV signature database",
            False)

        grp_log = Adw.PreferencesGroup()
        grp_log.set_title("更新ログ" if IS_JA else "Update Log")
        page.add(grp_log)

        log_frame = Gtk.Frame()
        log_frame.set_size_request(-1, 200)
        log_frame.set_margin_top(8)
        log_frame.set_margin_bottom(8)
        log_frame.set_margin_start(18)
        log_frame.set_margin_end(18)
        self.log_view = Gtk.TextView()
        self.log_view.set_editable(False)
        self.log_view.set_monospace(True)
        self.log_view.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
        log_frame.set_child(self.log_view)
        grp_log.add(log_frame)

    def _add_switch_row(self, group, title, subtitle, active_default):
        row = Adw.ActionRow()
        row.set_title(title)
        row.set_subtitle(subtitle)
        sw = Gtk.Switch()
        sw.set_active(active_default)
        sw.set_valign(Gtk.Align.CENTER)
        row.add_suffix(sw)
        row.set_activatable_widget(sw)
        group.add(row)
        return sw

    def _append_log(self, text):
        buf = self.log_view.get_buffer()
        buf.insert(buf.get_end_iter(), text + "\n")
        mark = buf.create_mark(None, buf.get_end_iter(), False)
        self.log_view.scroll_mark_onscreen(mark)

    def _set_progress(self, frac, label_txt, status_title, status_sub):
        self.progress.set_fraction(frac)
        self.progress.set_text(f"{int(frac * 100)}%")
        self.status_row.set_title(status_title)
        self.status_row.set_subtitle(status_sub)
        if label_txt:
            self._append_log(label_txt)

    def _on_reboot(self, _btn):
        subprocess.Popen(["systemctl", "reboot"])

    def _on_start_update(self, _btn):
        if self.is_running:
            return
        steps = []
        if self.sw_bootc.get_active():
            steps.append(("NgeOS システムイメージ",
                          ["bash", "-c",
                           "if command -v bootc >/dev/null 2>&1; then exec pkexec bootc upgrade; "
                           "elif command -v rpm-ostree >/dev/null 2>&1; then exec pkexec rpm-ostree upgrade; "
                           "else echo 'bootc も rpm-ostree も見つかりません'; exit 1; fi"],
                          True))
        if self.sw_flatpak.get_active():
            steps.append(("Flatpak アプリケーション", ["flatpak", "update", "-y"], False))
        if self.sw_deb.get_active():
            steps.append(("Debian コンテナ (ngeos-deb)",
                          ["bash", "-c", "if distrobox list 2>/dev/null | grep -q ngeos-deb; then distrobox enter ngeos-deb -- sudo apt-get update && distrobox enter ngeos-deb -- sudo apt-get upgrade -y; else echo 'ngeos-deb 未作成のためスキップ'; fi"],
                          False))
        if self.sw_clam.get_active():
            steps.append(("ClamAV ウイルス定義", ["pkexec", "freshclam"], False))

        if not steps:
            self._append_log("更新対象が選択されていません。")
            return

        self.is_running = True
        self.btn_start.set_sensitive(False)
        buf = self.log_view.get_buffer()
        buf.set_text("")

        def worker():
            total = len(steps)
            bootc_updated = False
            for idx, (label, cmd, is_bootc) in enumerate(steps):
                base_frac = idx / total
                GLib.idle_add(self._set_progress, base_frac,
                    f"--- [{idx + 1}/{total}] {label} を更新中... ---",
                    f"更新中: {label}" if IS_JA else f"Updating: {label}",
                    f"ステップ {idx + 1} / {total}" if IS_JA else f"Step {idx + 1} of {total}")
                try:
                    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
                    for line in proc.stdout:
                        GLib.idle_add(self._append_log, line.rstrip())
                    rc = proc.wait()
                    if rc == 0:
                        if is_bootc:
                            bootc_updated = True
                        GLib.idle_add(self._append_log, f"完了: {label} (終了コード {rc})")
                    else:
                        GLib.idle_add(self._append_log, f"注意: {label} は終了コード {rc} で終了しました")
                except Exception as e:
                    GLib.idle_add(self._append_log, f"エラー ({label}): {e}")

            def finish_ui():
                self.is_running = False
                self.btn_start.set_sensitive(True)
                self.progress.set_fraction(1.0)
                self.progress.set_text("100%")
                if bootc_updated:
                    self.btn_reboot.set_sensitive(True)
                    self.status_row.set_title("アップデート完了（次回再起動で反映）" if IS_JA else "Updates Complete (Reboot to apply)")
                    self.status_row.set_subtitle("「今すぐ再起動」を押すか後ほど再起動してください" if IS_JA else "Click Reboot Now or restart later")
                else:
                    self.status_row.set_title("アップデート完了" if IS_JA else "Updates Complete")
                    self.status_row.set_subtitle("すべての処理が終了しました" if IS_JA else "All tasks finished")
                self._append_log("=== すべての更新処理が完了しました ===")

            GLib.idle_add(finish_ui)

        threading.Thread(target=worker, daemon=True).start()

class UpdateScreenApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.UpdateScreen", flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or UpdateScreenWindow(application=self)
        win.present()

if __name__ == "__main__":
    UpdateScreenApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-update-screen

cat > /usr/share/applications/org.ngeos.UpdateScreen.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Update Screen
Name[ja]=NgeOS アップデート画面
Comment=Visual update screen for the NgeOS system image (bootc), Flatpak, and containers
Comment[ja]=OS本体・Flatpak・コンテナ等のアップデート進捗とログを表示します
Exec=/usr/local/bin/ngeos-update-screen
Icon=system-software-update
Terminal=false
Type=Application
Categories=System;Settings;
EOF
