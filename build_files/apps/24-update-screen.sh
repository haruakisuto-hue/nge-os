#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/local/bin/ngeos-update-screen
#!/usr/bin/env python3
import os, subprocess, threading, sys, json, datetime
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio, GLib

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA

DELAY_CFG = os.path.expanduser("~/.config/ngeos/update-delay")

class UpdateScreenWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS アップデート" if IS_JA else "NgeOS Updates")
        self.set_default_size(900, 720)
        self.is_running = False
        self.force_preview = False

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        # ColorOS 風ヒーロー
        hero = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        hero.set_margin_top(24)
        hero.set_margin_bottom(12)
        hero.set_halign(Gtk.Align.CENTER)
        title = Gtk.Label(label="システム更新" if IS_JA else "System Update")
        title.add_css_class("title-1")
        hero.append(title)
        self.percent_label = Gtk.Label(label="0%")
        self.percent_label.add_css_class("title-1")
        self.percent_label.set_margin_top(12)
        hero.append(self.percent_label)
        self.progress = Gtk.ProgressBar()
        self.progress.set_fraction(0.0)
        self.progress.set_size_request(320, -1)
        self.progress.set_margin_top(8)
        hero.append(self.progress)
        self.status_label = Gtk.Label(label="待機中" if IS_JA else "Ready")
        self.status_label.add_css_class("dim-label")
        self.status_label.set_margin_top(8)
        hero.append(self.status_label)
        note = Gtk.Label(label="自動で実行されたFedoraから降ってきたビルドにはFedoraベースの更新です。これらのビルドには通常安定性とセキュリティの更新が行われていますが詳細は不明です。" if IS_JA else "Builds derived from Fedora receive Fedora-based updates. They normally include stability and security updates, but details are unknown.")
        note.set_wrap(True)
        note.set_max_width_chars(72)
        note.add_css_class("dim-label")
        note.set_margin_top(12)
        hero.append(note)
        root.append(hero)

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp_targets = Adw.PreferencesGroup()
        grp_targets.set_title("更新対象" if IS_JA else "Update Targets")
        page.add(grp_targets)

        self.sw_rpm = self._add_switch_row(grp_targets,
            "NgeOS システムイメージ（sudo rpm-ostree upgrade）" if IS_JA else "NgeOS System Image (sudo rpm-ostree upgrade)",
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

        grp_preview = Adw.PreferencesGroup()
        grp_preview.set_title("プレビュー更新" if IS_JA else "Preview Updates")
        page.add(grp_preview)
        self.sw_delay = self._add_switch_row(grp_preview,
            "1週間未満のビルドを遅らせる（安定性重視）" if IS_JA else "Delay builds released less than 1 week ago (stability first)",
            "公開から1週間未満の更新をプレビュー扱いとして遅延します" if IS_JA else "Treat updates released less than 1 week ago as preview and delay them",
            self._load_delay())
        self.sw_delay.connect("notify::active", self._on_delay_toggle)

        grp_log = Adw.PreferencesGroup()
        grp_log.set_title("更新ログ" if IS_JA else "Update Log")
        page.add(grp_log)

        log_frame = Gtk.Frame()
        log_frame.set_size_request(-1, 180)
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

        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        btn_box.set_halign(Gtk.Align.END)
        btn_box.set_margin_top(8)
        btn_box.set_margin_bottom(16)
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
        root.append(btn_box)

        if self._is_preview() and self.sw_delay.get_active():
            self.btn_start.set_sensitive(False)
            self.status_label.set_text("プレビュー更新のため遅延中" if IS_JA else "Delayed (preview update)")
        else:
            self.btn_start.set_sensitive(True)
            self.status_label.set_text("待機中" if IS_JA else "Ready")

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

    def _load_delay(self):
        try:
            with open(DELAY_CFG) as f:
                return f.read().strip() == "1"
        except Exception:
            return True

    def _on_delay_toggle(self, switch, _pspec):
        os.makedirs(os.path.dirname(DELAY_CFG), exist_ok=True)
        with open(DELAY_CFG, "w") as f:
            f.write("1" if switch.get_active() else "0")
        if self._is_preview() and switch.get_active():
            self.btn_start.set_sensitive(False)
            self.status_label.set_text("プレビュー更新のため遅延中" if IS_JA else "Delayed (preview update)")
        elif not self.is_running:
            self.btn_start.set_sensitive(True)
            self.status_label.set_text("待機中" if IS_JA else "Ready")

    def _latest_release_date(self):
        try:
            data = json.load(open("/usr/share/ngeos/release-notes.json"))
            releases = data.get("releases", [])
            if releases:
                return releases[0].get("date")
        except Exception:
            return None
        return None

    def _is_preview(self):
        d = self._latest_release_date()
        if not d:
            return False
        try:
            rd = datetime.date.fromisoformat(d)
            return (datetime.date.today() - rd).days < 7
        except Exception:
            return False

    def _append_log(self, text):
        buf = self.log_view.get_buffer()
        buf.insert(buf.get_end_iter(), text + "\n")
        mark = buf.create_mark(None, buf.get_end_iter(), False)
        self.log_view.scroll_mark_onscreen(mark)

    def _set_progress(self, frac, label_txt, status_title, status_sub):
        self.progress.set_fraction(frac)
        self.percent_label.set_text(f"{int(frac * 100)}%")
        self.status_label.set_text(status_sub)
        if label_txt:
            self._append_log(label_txt)

    def _on_reboot(self, _btn):
        subprocess.Popen(["systemctl", "reboot"])

    def _on_start_update(self, _btn):
        if self.is_running:
            return
        if self._is_preview() and self.sw_delay.get_active():
            self._append_log("プレビュー更新のため遅延中です。設定をオフにしてください。" if IS_JA else "Delayed as preview update. Disable the setting to proceed.")
            return
        steps = []
        if self.sw_rpm.get_active():
            steps.append(("NgeOS システムイメージ",
                          ["bash", "-c",
                           "if command -v rpm-ostree >/dev/null 2>&1; then exec pkexec rpm-ostree upgrade; "
                           "else echo 'rpm-ostree が見つかりません'; exit 1; fi"],
                          True))
        if self.sw_flatpak.get_active():
            steps.append(("Flatpak アプリケーション", ["flatpak", "update", "-y"], False))
        if self.sw_deb.get_active():
            steps.append(("Debian コンテナ (ngeos-deb)",
                          ["bash", "-c", "if distrobox list 2>/dev/null | grep -q ngeos-deb; then distrobox enter ngeos-deb -- sudo apt-get update && distrobox enter ngeos-deb -- sudo apt-get upgrade -y; else echo 'ngeos-deb 未作成のためスキップ'; fi"],
                          False))
        if self.sw_clam.get_active():
            steps.append(("ClamAV ウイルス定義", ["freshclam"], False))

        if not steps:
            self._append_log("更新対象が選択されていません。" if IS_JA else "No update targets selected.")
            return

        self.is_running = True
        self.btn_start.set_sensitive(False)
        buf = self.log_view.get_buffer()
        buf.set_text("")

        def worker():
            total = len(steps)
            rpm_updated = False
            for idx, (label, cmd, is_rpm) in enumerate(steps):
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
                        if is_rpm:
                            rpm_updated = True
                        GLib.idle_add(self._append_log, f"完了: {label} (終了コード {rc})" if IS_JA else f"Done: {label} (exit {rc})")
                    else:
                        GLib.idle_add(self._append_log, f"注意: {label} は終了コード {rc} で終了しました" if IS_JA else f"Warning: {label} exited with code {rc}")
                except Exception as e:
                    GLib.idle_add(self._append_log, f"エラー ({label}): {e}")

            def finish_ui():
                self.is_running = False
                self.btn_start.set_sensitive(True)
                self.progress.set_fraction(1.0)
                self.percent_label.set_text("100%")
                if rpm_updated:
                    self.btn_reboot.set_sensitive(True)
                    self.status_label.set_text("アップデート完了（次回再起動で反映）" if IS_JA else "Updates Complete (Reboot to apply)")
                else:
                    self.status_label.set_text("アップデート完了" if IS_JA else "Updates Complete")
                self._append_log("=== すべての更新処理が完了しました ===" if IS_JA else "=== All update tasks finished ===")
                if self._is_preview() and self.sw_delay.get_active():
                    self.btn_start.set_sensitive(False)
                    self.status_label.set_text("プレビュー更新のため遅延中" if IS_JA else "Delayed (preview update)")
                else:
                    self.btn_start.set_sensitive(True)
                    self.status_label.set_text("待機中" if IS_JA else "Ready")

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
Comment=Visual update screen for the NgeOS system image, Flatpak, and containers
Comment[ja]=OS本体・Flatpak・コンテナ等のアップデート進捗とログを表示します
Exec=/usr/local/bin/ngeos-update-screen
Icon=system-software-update
Terminal=false
Type=Application
Categories=System;Settings;
EOF