#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/lib/ngeos/panel/security.py
"""セキュリティ — ClamAVスキャン・リアルタイム保護・検疫・通知"""
import os
import re
import threading
import subprocess
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, GLib

from panel.common import BasePage, IS_JA, run, run_async

QUARANTINE_DIR = "/var/lib/ngeos/quarantine"
CLAM_LOG_DIR = "/var/log/ngeos-clamav"


def get_clamav_version():
    return run("clamscan --version 2>/dev/null | awk '{print $2}'", "not installed")


def get_freshclam_status():
    active = run("systemctl is-active clamav-freshclam 2>/dev/null", "inactive")
    return active == "active"


def get_definition_date():
    out = run("ls -lt /var/lib/clamav/*.cvd /var/lib/clamav/*.cld 2>/dev/null | head -1 | awk '{print $6, $7, $8}'", "")
    return out or "unknown"


def get_last_scan():
    out = run(f"ls -lt {CLAM_LOG_DIR}/scan-*.log 2>/dev/null | head -1 | awk '{{print $6, $7, $8}}'", "")
    return out or "—"


def get_quarantine_files():
    if not os.path.isdir(QUARANTINE_DIR):
        return []
    files = []
    for f in os.listdir(QUARANTINE_DIR):
        path = os.path.join(QUARANTINE_DIR, f)
        if os.path.isfile(path):
            size = os.path.getsize(path)
            mtime = os.path.getmtime(path)
            import datetime
            dt = datetime.datetime.fromtimestamp(mtime).strftime("%Y-%m-%d %H:%M")
            files.append({"name": f, "path": path, "size": size, "time": dt})
    return sorted(files, key=lambda x: x["time"], reverse=True)


def get_hardware_protection():
    """ハードウェア保護状態"""
    info = {
        "secure_boot": "unknown",
        "tpm": "unknown",
        "selinux": "unknown",
        "firewall": "unknown",
        "disk_encryption": "unknown",
    }

    # Secure Boot
    out = run("mokutil --sb-state 2>/dev/null", "")
    if "enabled" in out.lower():
        info["secure_boot"] = "有効" if IS_JA else "Enabled"
    elif "disabled" in out.lower():
        info["secure_boot"] = "無効" if IS_JA else "Disabled"
    else:
        sb = run("cat /sys/firmware/efi/efivars/SecureBoot-* 2>/dev/null | od -An -tu1 | awk '{print $5}'", "")
        info["secure_boot"] = ("有効" if IS_JA else "Enabled") if sb.strip() == "1" else ("無効" if IS_JA else "Disabled")

    # TPM
    if os.path.exists("/sys/class/tpm/tpm0"):
        info["tpm"] = "検出" if IS_JA else "Detected"
    else:
        info["tpm"] = "未検出" if IS_JA else "Not detected"

    # SELinux
    se = run("getenforce 2>/dev/null", "")
    info["selinux"] = se or "unknown"

    # Firewall
    fw = run("systemctl is-active firewalld 2>/dev/null", "inactive")
    info["firewall"] = ("有効" if IS_JA else "Active") if fw == "active" else ("無効" if IS_JA else "Inactive")

    # ディスク暗号化
    luks = run("lsblk -o NAME,FSTYPE 2>/dev/null | grep -i crypto", "")
    info["disk_encryption"] = ("有効" if IS_JA else "Enabled") if luks else ("未設定" if IS_JA else "Not configured")

    return info


class SecurityPage(BasePage):
    TITLE = "Nge Security"
    TITLE_JA = "Ngeセキュリティ"

    def __init__(self, window, **kwargs):
        self._scanning = False
        super().__init__(window, **kwargs)

    def build(self):
        self._build_overview()
        self._build_scan()
        self._build_realtime()
        self._build_hardware()
        self._build_firewall()
        self._build_quarantine()
        self._build_notifications()

    # ==================================================================
    def _build_overview(self):
        self.heading("セキュリティ状態" if IS_JA else "Security status")
        grp = self.group()

        # ClamAV バージョン
        version = get_clamav_version()
        self.info_row(grp, "ClamAV バージョン" if IS_JA else "ClamAV version", version)

        # 定義ファイル更新状態
        fresh = get_freshclam_status()
        self.info_row(grp, "定義ファイル自動更新" if IS_JA
                      else "Definition auto-update",
                      "有効" if fresh else "無効" if IS_JA
                      else ("Active" if fresh else "Inactive"))

        # 定義ファイル日付
        self.info_row(grp, "定義ファイル更新日" if IS_JA
                      else "Definition date", get_definition_date())

        # 最終スキャン
        self.info_row(grp, "最終スキャン" if IS_JA else "Last scan", get_last_scan())

    # ==================================================================
    def _build_scan(self):
        self.heading("ウイルススキャン" if IS_JA else "Virus scan")
        grp = self.group()

        # クイックスキャン
        row = Adw.ActionRow()
        row.set_title("クイック スキャン" if IS_JA else "Quick scan")
        row.set_subtitle("ダウンロード・デスクトップ・ドキュメントを検査" if IS_JA
                         else "Scan Downloads, Desktop, Documents")

        self.scan_spinner = Gtk.Spinner()
        self.scan_spinner.set_valign(Gtk.Align.CENTER)
        row.add_suffix(self.scan_spinner)

        btn = Gtk.Button(label="実行" if IS_JA else "Run")
        btn.set_valign(Gtk.Align.CENTER)
        btn.add_css_class("suggested-action")
        btn.connect("clicked", lambda b: self._start_scan("quick"))
        row.add_suffix(btn)
        grp.add(row)

        # フルスキャン
        row = Adw.ActionRow()
        row.set_title("フル スキャン" if IS_JA else "Full scan")
        row.set_subtitle("ホームディレクトリ全体を検査（時間がかかります）" if IS_JA
                         else "Scan entire home directory (slow)")
        btn = Gtk.Button(label="実行" if IS_JA else "Run")
        btn.set_valign(Gtk.Align.CENTER)
        btn.connect("clicked", lambda b: self._start_scan("full"))
        row.add_suffix(btn)
        grp.add(row)

        # カスタムスキャン
        row = Adw.ActionRow()
        row.set_title("カスタム スキャン" if IS_JA else "Custom scan")
        row.set_subtitle("フォルダ・ファイルを指定して検査" if IS_JA
                         else "Scan a specific folder or file")
        btn = Gtk.Button(label="選択" if IS_JA else "Select")
        btn.set_valign(Gtk.Align.CENTER)
        btn.connect("clicked", lambda b: self._start_scan("custom"))
        row.add_suffix(btn)
        grp.add(row)

        # スキャン状態表示
        self.scan_status_row = Adw.ActionRow()
        self.scan_status_row.set_title("待機中" if IS_JA else "Ready")
        self.scan_status_row.set_subtitle("スキャンを開始してください" if IS_JA
                                           else "Start a scan")
        grp.add(self.scan_status_row)

        # プログレスバー
        prog_grp = self.group()
        self.scan_progress = Gtk.ProgressBar()
        self.scan_progress.set_fraction(0.0)
        self.scan_progress.set_show_text(True)
        self.scan_progress.set_text("0%")
        self.scan_progress.set_margin_top(8)
        self.scan_progress.set_margin_bottom(8)
        self.scan_progress.set_margin_start(18)
        self.scan_progress.set_margin_end(18)
        prog_grp.add(self.scan_progress)

    def _start_scan(self, mode):
        if self._scanning:
            return
        self._scanning = True
        self.scan_spinner.start()

        targets = []
        if mode == "quick":
            home = os.path.expanduser("~")
            for d in ("Downloads", "Desktop", "Documents", "Pictures"):
                p = os.path.join(home, d)
                if os.path.isdir(p):
                    targets.append(p)
            if not targets:
                targets.append(home)
            label = "クイック スキャン" if IS_JA else "Quick scan"
        elif mode == "full":
            targets = [os.path.expanduser("~")]
            label = "フル スキャン" if IS_JA else "Full scan"
        else:
            # カスタム: ファイルダイアログ
            self._scanning = False
            self.scan_spinner.stop()
            self._pick_custom_scan()
            return

        self.scan_status_row.set_title(f"{label} 実行中…" if IS_JA
                                        else f"{label} running…")
        self.scan_status_row.set_subtitle("")

        def worker():
            try:
                cmd = ["clamscan", "-r", "--infected", "--no-summary"] + targets
                proc = subprocess.Popen(cmd, stdout=subprocess.PIPE,
                                         stderr=subprocess.STDOUT, text=True)
                infected = []
                for line in proc.stdout:
                    line = line.strip()
                    if line and ":" in line and "FOUND" in line:
                        infected.append(line)
                        GLib.idle_add(self._add_threat, line)
                rc = proc.wait()
                GLib.idle_add(self._finish_scan, label, infected, rc)
            except Exception as e:
                GLib.idle_add(self._finish_scan, label, [], 1, str(e))

        threading.Thread(target=worker, daemon=True).start()

    def _pick_custom_scan(self):
        dialog = Gtk.FileDialog()
        dialog.set_title("スキャン対象を選択" if IS_JA else "Select target")
        dialog.select_folder(self.window, None, self._on_custom_folder_picked)

    def _on_custom_folder_picked(self, dialog, result):
        try:
            folder = dialog.select_folder_finish(result)
            if not folder:
                return
            path = folder.get_path()
            self._scanning = True
            self.scan_spinner.start()
            self.scan_status_row.set_title(f"カスタム スキャン実行中…" if IS_JA
                                            else f"Custom scan running…")
            self.scan_status_row.set_subtitle(path)

            def worker():
                try:
                    cmd = ["clamscan", "-r", "--infected", "--no-summary", path]
                    proc = subprocess.Popen(cmd, stdout=subprocess.PIPE,
                                             stderr=subprocess.STDOUT, text=True)
                    infected = []
                    for line in proc.stdout:
                        line = line.strip()
                        if line and ":" in line and "FOUND" in line:
                            infected.append(line)
                    rc = proc.wait()
                    GLib.idle_add(self._finish_scan, "Custom", infected, rc)
                except Exception as e:
                    GLib.idle_add(self._finish_scan, "Custom", [], 1, str(e))

            threading.Thread(target=worker, daemon=True).start()
        except Exception:
            self._scanning = False
            self.scan_spinner.stop()

    def _add_threat(self, line):
        # 検出した脅威を記録（後で検疫リストに）
        pass

    def _finish_scan(self, label, infected, rc, error=""):
        self._scanning = False
        self.scan_spinner.stop()
        self.scan_progress.set_fraction(1.0)
        self.scan_progress.set_text("100%")

        if error:
            self.scan_status_row.set_title("エラー" if IS_JA else "Error")
            self.scan_status_row.set_subtitle(error[:100])
            return

        if infected:
            self.scan_status_row.set_title(
                f"{len(infected)} 件の脅威を検出" if IS_JA
                else f"{len(infected)} threats found")
            self.scan_status_row.set_subtitle(
                "検疫タブを確認してください" if IS_JA
                else "Check quarantine tab")
        else:
            self.scan_status_row.set_title("スキャン完了" if IS_JA
                                            else "Scan complete")
            self.scan_status_row.set_subtitle(
                "脅威は検出されませんでした" if IS_JA
                else "No threats detected")

    # ==================================================================
    def _build_realtime(self):
        self.heading("リアルタイム保護" if IS_JA else "Real-time protection")
        grp = self.group()

        # ClamAV には on-access スキャン機能があるが、NgeOS では定期スキャン + 手動
        # ここでは「定期スキャン有効」トグルとして実装
        timer_active = run("systemctl is-enabled ngeos-clamscan.timer 2>/dev/null",
                           "disabled") == "enabled"
        self.switch_row(
            grp,
            "定期スキャン（毎日）" if IS_JA else "Scheduled scan (daily)",
            "ホームディレクトリを毎日自動スキャン" if IS_JA
            else "Scan home directory daily",
            timer_active,
            self._toggle_scheduled_scan,
        )

        # ダウンロード時の自動スキャン（将来拡張）
        self.switch_row(
            grp,
            "ダウンロード時の自動スキャン" if IS_JA
            else "Scan on download",
            "新規ファイルを自動検査（ベータ）" if IS_JA
            else "Auto-scan new files (beta)",
            False,
            lambda sw, ps: None,
        )

    def _toggle_scheduled_scan(self, sw, _pspec):
        if sw.get_active():
            subprocess.Popen(["pkexec", "systemctl", "enable", "--now",
                              "ngeos-clamscan.timer"])
        else:
            subprocess.Popen(["pkexec", "systemctl", "disable", "--now",
                              "ngeos-clamscan.timer"])
        self.toast("定期スキャンを変更しました" if IS_JA
                   else "Scheduled scan updated")

    # ==================================================================
    def _build_hardware(self):
        self.heading("ハードウェア保護" if IS_JA else "Hardware protection")
        grp = self.group()

        info = get_hardware_protection()

        for key, label_ja, label_en in [
            ("secure_boot", "Secure Boot", "Secure Boot"),
            ("tpm", "TPM 2.0", "TPM 2.0"),
            ("selinux", "SELinux", "SELinux"),
            ("firewall", "ファイアウォール状態" if IS_JA else "Firewall status",
                         "Firewall status" if not IS_JA else "Firewall status"),
            ("disk_encryption", "ディスク暗号化" if IS_JA else "Disk encryption",
                                "Disk encryption"),
        ]:
            value = info.get(key, "unknown")
            is_ok = value in ("有効", "検出", "Enforcing", "Enabled", "Detected")
            icon = ("security-high-symbolic" if is_ok
                    else "dialog-warning-symbolic")
            row = Adw.ActionRow()
            row.set_title(label_ja if IS_JA else label_en)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon))
            lbl = Gtk.Label(label=value)
            lbl.add_css_class("ngeos-value")
            row.add_suffix(lbl)
            grp.add(row)

    # ==================================================================
    def _build_firewall(self):
        self.heading("ファイアウォール" if IS_JA else "Firewall")
        grp = self.group()

        active = run("systemctl is-active firewalld 2>/dev/null", "inactive") == "active"
        self.switch_row(
            grp,
            "ファイアウォールを有効にする" if IS_JA else "Enable firewall",
            "firewalld でネットワークを保護します" if IS_JA
            else "Protect the network with firewalld",
            active,
            self._toggle_firewall,
        )

    def _toggle_firewall(self, sw, _pspec):
        if sw.get_active():
            subprocess.Popen(["pkexec", "systemctl", "enable", "--now",
                              "firewalld"])
        else:
            subprocess.Popen(["pkexec", "systemctl", "disable", "--now",
                              "firewalld"])
        self.toast("ファイアウォール設定を変更しました" if IS_JA
                   else "Firewall setting updated")

    # ==================================================================
    def _build_quarantine(self):
        self.heading("検疫" if IS_JA else "Quarantine")
        grp = self.group()

        files = get_quarantine_files()
        if not files:
            row = Adw.ActionRow()
            row.set_title("検疫ファイルなし" if IS_JA
                          else "No quarantined files")
            row.set_subtitle("検出された脅威はここに隔離されます" if IS_JA
                             else "Detected threats will be isolated here")
            row.add_prefix(Gtk.Image.new_from_icon_name("security-high-symbolic"))
            grp.add(row)
        else:
            for f in files:
                row = Adw.ActionRow()
                row.set_title(f["name"])
                row.set_subtitle(f"{f['size']} bytes · {f['time']}")
                row.add_prefix(Gtk.Image.new_from_icon_name("dialog-warning-symbolic"))

                btn = Gtk.Button(label="削除" if IS_JA else "Delete")
                btn.set_valign(Gtk.Align.CENTER)
                btn.add_css_class("destructive-action")
                btn.connect("clicked",
                            lambda b, p=f["path"]: self._delete_quarantine(p))
                row.add_suffix(btn)
                grp.add(row)

    def _delete_quarantine(self, path):
        try:
            subprocess.run(["pkexec", "rm", "-f", path], timeout=10)
            self.toast("削除しました" if IS_JA else "Deleted")
            self._rebuild_quarantine()
        except Exception as e:
            self.toast(f"エラー: {e}")

    def _rebuild_quarantine(self):
        try:
            self.window.nav_view.pop()
            self.window._select_group("security")
        except Exception:
            pass
        return False

    # ==================================================================
    def _build_notifications(self):
        self.heading("セキュリティ通知" if IS_JA else "Security notifications")
        grp = self.group()

        notif_grp = self.group()
        notif_row = Adw.ActionRow()
        notif_row.set_title("最近のセキュリティイベント" if IS_JA
                             else "Recent security events")
        notif_row.set_subtitle("スキャン結果・検出・更新の履歴" if IS_JA
                                else "Scan results, detections, updates")

        self.action_row(
            grp,
            "セキュリティイベントログを開く" if IS_JA
            else "Open security event log",
            "最後のスキャンログを表示" if IS_JA
            else "View last scan log",
            self._open_log,
        )

    def _open_log(self):
        try:
            subprocess.Popen(["xfce4-terminal", "-e", "bash", "-c",
                              f"ls -la {CLAM_LOG_DIR}/ 2>/dev/null; echo ''; "
                              f"tail -50 $(ls -t {CLAM_LOG_DIR}/scan-*.log 2>/dev/null | head -1) 2>/dev/null; "
                              "read -p 'Enterキーで閉じます...'"])
        except Exception as e:
            self.toast(f"エラー: {e}")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/security.py || \
    echo "[ERROR] security.py 構文エラー"

# common.py に security ページを登録
python3 << 'PATCH_EOF'
path = "/usr/lib/ngeos/panel/common.py"
with open(path) as f:
    content = f.read()

if '("security",' not in content:
    content = content.replace(
        '("privacy",        "privacy"),',
        '("privacy",        "privacy"),\n        ("security",       "security"),'
    )
    content = content.replace(
        '("privacy",       "プライバシーとセキュリティ", "Privacy & security"),',
        '("privacy",       "プライバシーとセキュリティ", "Privacy & security"),\n        ("security",      "Ngeセキュリティ",     "Nge Security"),'
    )
    content = content.replace(
        '"privacy":        "security-high-symbolic",',
        '"privacy":        "security-high-symbolic",\n        "security":       "security-high-symbolic",'
    )
    print("[OK] security page registered")

with open(path, "w") as f:
    f.write(content)
PATCH_EOF

python3 -m py_compile /usr/lib/ngeos/panel/common.py || \
    echo "[ERROR] common.py 構文エラー"

echo "=== 43-security-page.sh done ==="
