#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Extras — 設定メニューにない機能を追加する「便利ツール」ページ
#  * ホスト名の変更
#  * 起動時アプリ（自動起動）の管理
#  * デフォルトアプリ（Web ブラウザ / ファイルマネージャー）
#  * ホームフォルダのバックアップ（tar.zst）と一覧
#  * クイック操作（ロック・ログアウト・再起動・シャットダウン）
# 既存ページには手を入れず、新規ページとして追加するだけにしている。
# ============================================================================

cat << 'PYEOF' > /usr/lib/ngeos/panel/extras.py
"""便利ツール — ホスト名・起動時アプリ・既定アプリ・バックアップ・クイック操作"""
import os
import re
import glob
import time
import socket
import shutil
import threading
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, GLib

from panel.common import BasePage, IS_JA, run, run_async

AUTOSTART_DIR = os.path.expanduser("~/.config/autostart")
SYSTEM_AUTOSTART_DIR = "/etc/xdg/autostart"
APPLICATIONS_DIR = "/usr/share/applications"
BACKUP_DIR = os.path.expanduser("~/NgeOS-Backups")
BACKUP_TARGETS = (
    "Documents", "Downloads", "Desktop",
    "Pictures", "Videos", "Music",
)
BACKUP_EXTRA = os.path.expanduser("~/.config/ngeos")


# ============================================================================
# ヘルパー
# ============================================================================
def _read_desktop_entry(path):
    """desktop ファイルの [Desktop Entry] から Name / Exec / Hidden を読む"""
    info = {"name": "", "exec": "", "hidden": False, "nodisplay": False}
    try:
        with open(path, "r", encoding="utf-8", errors="replace") as f:
            in_entry = False
            for line in f:
                line = line.rstrip("\n")
                if line.startswith("["):
                    in_entry = (line.strip() == "[Desktop Entry]")
                    continue
                if not in_entry or "=" not in line:
                    continue
                key, value = line.split("=", 1)
                key = key.strip()
                value = value.strip()
                if key == "Name" and not info["name"]:
                    info["name"] = value
                elif key == "Exec":
                    info["exec"] = value
                elif key == "Hidden":
                    info["hidden"] = value.lower() == "true"
                elif key == "NoDisplay":
                    info["nodisplay"] = value.lower() == "true"
    except Exception:
        pass
    return info


def _clean_exec(exec_line):
    """Exec 行からフィールドコードと引数を整理してコマンドだけ取り出す"""
    line = re.sub(r"%[fFuUdDnNickvm]", "", exec_line or "")
    return re.sub(r"\s+", " ", line).strip()


def _autostart_entries():
    """自動起動アプリの一覧: [(file_id, name, exec, enabled)]"""
    entries = {}
    if os.path.isdir(SYSTEM_AUTOSTART_DIR):
        for name in sorted(os.listdir(SYSTEM_AUTOSTART_DIR)):
            if not name.endswith(".desktop"):
                continue
            info = _read_desktop_entry(os.path.join(SYSTEM_AUTOSTART_DIR, name))
            if info["nodisplay"]:
                continue
            user_file = os.path.join(AUTOSTART_DIR, name)
            enabled = not info["hidden"]
            if os.path.exists(user_file):
                user_info = _read_desktop_entry(user_file)
                enabled = not user_info["hidden"]
            entries[name] = {
                "name": info["name"] or name[:-8],
                "exec": _clean_exec(info["exec"]),
                "enabled": enabled,
                "system": True,
            }
    if os.path.isdir(AUTOSTART_DIR):
        for name in sorted(os.listdir(AUTOSTART_DIR)):
            if not name.endswith(".desktop"):
                continue
            user_file = os.path.join(AUTOSTART_DIR, name)
            user_info = _read_desktop_entry(user_file)
            base = entries.get(name, {}).get("name", "")
            entries[name] = {
                "name": user_info["name"] or base or name[:-8],
                "exec": _clean_exec(user_info["exec"])
                or entries.get(name, {}).get("exec", ""),
                "enabled": not user_info["hidden"],
                "system": entries.get(name, {}).get("system", False),
            }
    return sorted(
        [(fid, e) for fid, e in entries.items()],
        key=lambda item: item[1]["name"].lower(),
    )


def _set_autostart_enabled(file_id, enabled):
    """ユーザー側の desktop ファイルで Hidden を切り替える（システム側は触らない）"""
    os.makedirs(AUTOSTART_DIR, exist_ok=True)
    user_file = os.path.join(AUTOSTART_DIR, file_id)
    lines = []
    if os.path.exists(user_file):
        try:
            with open(user_file, "r", encoding="utf-8", errors="replace") as f:
                lines = f.read().splitlines()
        except Exception:
            lines = []
    if not lines:
        src = os.path.join(SYSTEM_AUTOSTART_DIR, file_id)
        if os.path.exists(src):
            try:
                with open(src, "r", encoding="utf-8", errors="replace") as f:
                    lines = f.read().splitlines()
            except Exception:
                lines = []
        if not lines:
            lines = ["[Desktop Entry]", f"Name={file_id[:-8]}"]
    value = "true" if not enabled else "false"
    lines = [ln for ln in lines if not ln.strip().startswith("Hidden=")]
    insert_at = 1
    for i, ln in enumerate(lines):
        if ln.strip() == "[Desktop Entry]":
            insert_at = i + 1
            break
    lines.insert(insert_at, f"Hidden={value}")
    try:
        with open(user_file, "w", encoding="utf-8") as f:
            f.write("\n".join(lines) + "\n")
        return True
    except Exception:
        return False


def _add_autostart(exec_line, name, file_id):
    """任意のコマンドを自動起動に登録する"""
    os.makedirs(AUTOSTART_DIR, exist_ok=True)
    if not file_id.endswith(".desktop"):
        file_id = file_id + ".desktop"
    file_id = os.path.basename(file_id)
    path = os.path.join(AUTOSTART_DIR, file_id)
    try:
        with open(path, "w", encoding="utf-8") as f:
            f.write("[Desktop Entry]\n")
            f.write("Type=Application\n")
            f.write(f"Name={name}\n")
            f.write(f"Exec={exec_line}\n")
            f.write("X-GNOME-Autostart-enabled=true\n")
            f.write("Hidden=false\n")
        return True
    except Exception:
        return False


def _installed_apps():
    """/usr/share/applications から起動可能なアプリを集める: [(file_id, name, exec)]"""
    apps = []
    if not os.path.isdir(APPLICATIONS_DIR):
        return apps
    for name in sorted(os.listdir(APPLICATIONS_DIR)):
        if not name.endswith(".desktop"):
            continue
        info = _read_desktop_entry(os.path.join(APPLICATIONS_DIR, name))
        if info["nodisplay"] or not info["exec"]:
            continue
        cmd = _clean_exec(info["exec"])
        if not cmd or cmd.startswith("env "):
            continue
        apps.append((name, info["name"] or name[:-8], cmd))
    apps.sort(key=lambda item: item[1].lower())
    return apps


def _default_apps():
    browser = run("xdg-settings get default-web-browser 2>/dev/null", "")
    files = run("xdg-mime query default inode/directory 2>/dev/null", "")
    return browser, files


def _set_default_app(mime, desktop_file):
    if not desktop_file:
        return False
    try:
        if mime == "browser":
            r = subprocess.run(
                ["xdg-settings", "set", "default-web-browser", desktop_file],
                capture_output=True, text=True, timeout=5)
        else:
            r = subprocess.run(
                ["xdg-mime", "default", desktop_file, mime],
                capture_output=True, text=True, timeout=5)
        return r.returncode == 0
    except Exception:
        return False


def _desktop_name(file_id):
    if not file_id:
        return "—"
    for base in (APPLICATIONS_DIR,
                 os.path.expanduser("~/.local/share/applications")):
        path = os.path.join(base, file_id)
        if os.path.exists(path):
            info = _read_desktop_entry(path)
            if info["name"]:
                return info["name"]
    return file_id


def _backup_size_label(size):
    try:
        size = float(size)
    except Exception:
        return "?"
    for unit in ("B", "KB", "MB", "GB"):
        if size < 1024 or unit == "GB":
            return f"{size:.1f} {unit}" if unit != "B" else f"{int(size)} B"
        size /= 1024
    return "?"


def _list_backups():
    items = []
    if not os.path.isdir(BACKUP_DIR):
        return items
    for path in glob.glob(os.path.join(BACKUP_DIR, "*.tar.zst")):
        try:
            items.append((os.path.basename(path), path,
                          os.path.getsize(path), os.path.getmtime(path)))
        except Exception:
            continue
    items.sort(key=lambda item: item[3], reverse=True)
    return items


def _create_backup():
    """ホームの主要フォルダを tar.zst にまとめる。成功でパス、失敗で '' """
    targets = []
    for name in BACKUP_TARGETS:
        p = os.path.expanduser("~/" + name)
        if os.path.isdir(p):
            targets.append(name)
    if os.path.isdir(BACKUP_EXTRA):
        targets.append(BACKUP_EXTRA)

    os.makedirs(BACKUP_DIR, exist_ok=True)
    stamp = time.strftime("%Y%m%d-%H%M%S")
    out_path = os.path.join(BACKUP_DIR, f"backup-{stamp}.tar.zst")

    if shutil.which("tar"):
        cmd = ["tar", "--zstd", "-cf", out_path, "-C", os.path.expanduser("~")]
        cmd += targets
        try:
            r = subprocess.run(cmd, capture_output=True, text=True, timeout=3600)
            if r.returncode == 0 and os.path.exists(out_path):
                return out_path
        except Exception:
            pass
        # zstd が使えない場合は gzip にフォールバック
        try:
            if os.path.exists(out_path):
                os.remove(out_path)
        except Exception:
            pass
    gz_path = os.path.join(BACKUP_DIR, f"backup-{stamp}.tar.gz")
    try:
        cmd = ["tar", "-czf", gz_path, "-C", os.path.expanduser("~")] + targets
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=3600)
        if r.returncode == 0 and os.path.exists(gz_path):
            return gz_path
    except Exception:
        pass
    return ""


# ============================================================================
# ページ
# ============================================================================
class ExtrasPage(BasePage):
    TITLE = "Extras"
    TITLE_JA = "便利ツール"

    def build(self):
        self._build_hostname()
        self._build_autostart()
        self._build_default_apps()
        self._build_backup()
        self._build_quick_actions()

    # ------------------------------------------------------------------
    # ホスト名
    # ------------------------------------------------------------------
    def _build_hostname(self):
        self.heading("この PC の名前" if IS_JA else "Device name")
        grp = self.group()
        self.hostname_row = self.info_row(
            grp, "ホスト名" if IS_JA else "Hostname", socket.gethostname())
        self.action_row(
            grp,
            "ホスト名を変更" if IS_JA else "Change hostname",
            "ネットワーク上のこの PC の名前を変える（管理者パスワードが必要）" if IS_JA
            else "Change this PC's name on the network (requires admin password)",
            self._show_hostname_dialog,
        )

    def _show_hostname_dialog(self):
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title("ホスト名を変更" if IS_JA else "Change hostname")
        dlg.set_default_size(420, 200)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=12)
        root.append(Adw.HeaderBar())
        dlg.set_content(root)

        entry = Gtk.Entry()
        entry.set_text(socket.gethostname())
        entry.set_placeholder_text("my-ngeos-pc")
        entry.set_margin_top(12)
        entry.set_margin_start(20)
        entry.set_margin_end(20)
        entry.set_hexpand(True)
        root.append(entry)

        hint = Gtk.Label(
            label=("英小文字・数字・ハイフンのみ（1〜63 文字）" if IS_JA
                   else "Lowercase letters, digits and hyphens only (1-63 chars)"))
        hint.add_css_class("caption")
        hint.add_css_class("dim-label")
        hint.set_halign(Gtk.Align.START)
        hint.set_margin_start(20)
        hint.set_margin_end(20)
        root.append(hint)

        def apply(_btn):
            name = entry.get_text().strip()
            if not re.fullmatch(r"[a-z0-9]([a-z0-9-]{0,61}[a-z0-9])?", name):
                self.toast("ホスト名の形式が正しくありません" if IS_JA
                           else "Invalid hostname")
                return
            try:
                proc = subprocess.Popen(
                    ["pkexec", "hostnamectl", "set-hostname", name],
                    stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                proc.wait(timeout=60)
                ok = proc.returncode == 0
            except Exception:
                ok = False
            dlg.close()
            if ok:
                self._set_value(self.hostname_row, name)
                self.toast("ホスト名を変更しました" if IS_JA
                           else "Hostname changed")
            else:
                self.toast("ホスト名を変更できませんでした" if IS_JA
                           else "Could not change hostname")

        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        btn_box.set_halign(Gtk.Align.END)
        btn_box.set_margin_bottom(14)
        btn_box.set_margin_end(20)
        cancel = Gtk.Button(label="キャンセル" if IS_JA else "Cancel")
        cancel.connect("clicked", lambda b: dlg.close())
        ok_btn = Gtk.Button(label="変更" if IS_JA else "Change")
        ok_btn.add_css_class("suggested-action")
        ok_btn.add_css_class("pill")
        ok_btn.connect("clicked", apply)
        entry.connect("activate", apply)
        btn_box.append(cancel)
        btn_box.append(ok_btn)
        root.append(btn_box)

        dlg.present()

    # ------------------------------------------------------------------
    # 起動時アプリ
    # ------------------------------------------------------------------
    def _build_autostart(self):
        self.heading("起動時アプリ" if IS_JA else "Startup apps")
        entries = _autostart_entries()
        grp = self.group(
            description=("ログイン時に自動で開くアプリ" if IS_JA
                         else "Apps that open automatically when you log in"))
        if not entries:
            self.info_row(grp, "登録された自動起動アプリ" if IS_JA
                          else "Autostart entries",
                          "なし" if IS_JA else "None")
        for file_id, e in entries:
            row = Adw.ActionRow()
            row.set_title(e["name"])
            row.set_subtitle(e["exec"] or file_id)
            sw = Gtk.Switch()
            sw.set_active(bool(e["enabled"]))
            sw.set_valign(Gtk.Align.CENTER)
            sw.connect("notify::active",
                       self._on_autostart_switch, file_id)
            row.add_suffix(sw)
            row.set_activatable_widget(sw)
            grp.add(row)

        self.action_row(
            grp,
            "アプリを自動起動に追加" if IS_JA else "Add a startup app",
            "インストール済みアプリから選ぶ" if IS_JA
            else "Pick from installed apps",
            self._show_add_autostart_dialog,
        )

    def _on_autostart_switch(self, sw, _pspec, file_id):
        ok = _set_autostart_enabled(file_id, bool(sw.get_active()))
        if ok:
            self.toast("自動起動を変更しました" if IS_JA
                       else "Startup setting saved")
        else:
            self.toast("設定を保存できませんでした" if IS_JA
                       else "Could not save setting")

    def _show_add_autostart_dialog(self):
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title("自動起動に追加" if IS_JA else "Add startup app")
        dlg.set_default_size(520, 560)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        root.append(Adw.HeaderBar())
        dlg.set_content(root)

        apps = _installed_apps()
        if not apps:
            lbl = Gtk.Label(label="アプリが見つかりません" if IS_JA
                            else "No apps found")
            lbl.set_margin_top(24)
            root.append(lbl)
            dlg.present()
            return

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        listbox = Gtk.ListBox()
        listbox.set_selection_mode(Gtk.SelectionMode.NONE)
        listbox.add_css_class("boxed-list")
        listbox.set_margin_top(10)
        listbox.set_margin_bottom(10)
        listbox.set_margin_start(12)
        listbox.set_margin_end(12)

        def add_app(file_id, name, cmd):
            ok = _add_autostart(cmd, name, file_id)
            dlg.close()
            if ok:
                self.toast(f"「{name}」を自動起動に追加しました" if IS_JA
                           else f"Added {name} to startup")
                GLib.timeout_add(300, self._reload_self)
            else:
                self.toast("追加できませんでした" if IS_JA
                           else "Could not add app")

        for file_id, name, cmd in apps:
            row = Adw.ActionRow()
            row.set_title(name)
            row.set_subtitle(cmd)
            row.set_activatable(True)
            row.add_suffix(Gtk.Image.new_from_icon_name("list-add-symbolic"))
            row.connect("activated",
                        lambda r, fid=file_id, n=name, c=cmd:
                        add_app(fid, n, c))
            listbox.append(row)

        scrolled.set_child(listbox)
        root.append(scrolled)
        dlg.present()

    def _reload_self(self):
        try:
            self.window.reload_current_page()
        except Exception:
            pass
        return False

    # ------------------------------------------------------------------
    # デフォルトアプリ
    # ------------------------------------------------------------------
    def _build_default_apps(self):
        self.heading("既定のアプリ" if IS_JA else "Default apps")
        grp = self.group()
        browser, files = _default_apps()

        self.info_row(
            grp,
            "Web ブラウザ" if IS_JA else "Web browser",
            _desktop_name(browser))
        self.action_row(
            grp,
            "Web ブラウザを変更" if IS_JA else "Change web browser",
            "リンクを開くときに使うアプリ" if IS_JA
            else "App used to open links",
            lambda: self._show_default_app_dialog(
                "browser", "Web ブラウザを選択" if IS_JA else "Choose web browser",
                ("WebBrowser",)),
        )

        self.info_row(
            grp,
            "ファイルマネージャー" if IS_JA else "File manager",
            _desktop_name(files))
        self.action_row(
            grp,
            "ファイルマネージャーを変更" if IS_JA
            else "Change file manager",
            "フォルダーを開くときに使うアプリ" if IS_JA
            else "App used to open folders",
            lambda: self._show_default_app_dialog(
                "inode/directory",
                "ファイルマネージャーを選択" if IS_JA
                else "Choose file manager",
                ("FileManager", "System", "Utility")),
        )

    def _show_default_app_dialog(self, mime, title, categories):
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title(title)
        dlg.set_default_size(520, 560)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        root.append(Adw.HeaderBar())
        dlg.set_content(root)

        candidates = []
        apps = _installed_apps()
        for file_id, name, _cmd in apps:
            cats = ""
            try:
                with open(os.path.join(APPLICATIONS_DIR, file_id),
                          encoding="utf-8", errors="replace") as f:
                    text = f.read()
                m = re.search(r"^Categories=(.*)$", text, re.M)
                cats = m.group(1) if m else ""
            except Exception:
                pass
            if any(cat in cats for cat in categories):
                candidates.append((file_id, name))
        if not candidates:
            candidates = [(fid, name) for fid, name, _c in apps]

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        listbox = Gtk.ListBox()
        listbox.set_selection_mode(Gtk.SelectionMode.NONE)
        listbox.add_css_class("boxed-list")
        listbox.set_margin_top(10)
        listbox.set_margin_bottom(10)
        listbox.set_margin_start(12)
        listbox.set_margin_end(12)

        def choose(file_id):
            ok = _set_default_app(mime, file_id)
            dlg.close()
            if ok:
                self.toast("既定のアプリを変更しました" if IS_JA
                           else "Default app changed")
                GLib.timeout_add(300, self._reload_self)
            else:
                self.toast("変更できませんでした" if IS_JA
                           else "Could not change app")

        for file_id, name in candidates:
            row = Adw.ActionRow()
            row.set_title(name)
            row.set_subtitle(file_id)
            row.set_activatable(True)
            row.add_suffix(Gtk.Image.new_from_icon_name("object-select-symbolic"))
            row.connect("activated", lambda r, fid=file_id: choose(fid))
            listbox.append(row)

        if not candidates:
            lbl = Gtk.Label(label="候補が見つかりません" if IS_JA
                            else "No candidates found")
            lbl.set_margin_top(24)
            root.append(lbl)
        else:
            scrolled.set_child(listbox)
            root.append(scrolled)
        dlg.present()

    # ------------------------------------------------------------------
    # バックアップ
    # ------------------------------------------------------------------
    def _build_backup(self):
        self.heading("バックアップ" if IS_JA else "Backup")
        grp = self.group(
            description=("書類・ダウンロード・画像などを 1 つのファイルにまとめる" if IS_JA
                         else "Pack documents, downloads, pictures and more into one file"))

        self.backup_spinner = Gtk.Spinner()
        self.backup_status = Gtk.Label(
            label=("作成中…" if IS_JA else "Backing up…"))
        self.backup_status.add_css_class("ngeos-value")
        self.backup_status.set_visible(False)
        self.backup_spinner.set_visible(False)

        row = Adw.ActionRow()
        row.set_title("今すぐバックアップ" if IS_JA else "Back up now")
        row.set_subtitle("保存先: ~/NgeOS-Backups（tar.zst）" if IS_JA
                         else "Saved to ~/NgeOS-Backups (tar.zst)")
        row.add_prefix(Gtk.Image.new_from_icon_name("document-save-symbolic"))
        row.add_suffix(self.backup_spinner)
        row.add_suffix(self.backup_status)
        self.backup_btn = Gtk.Button(label="作成" if IS_JA else "Back up")
        self.backup_btn.set_valign(Gtk.Align.CENTER)
        self.backup_btn.add_css_class("suggested-action")
        self.backup_btn.connect("clicked", lambda b: self._start_backup())
        row.add_suffix(self.backup_btn)
        grp.add(row)

        backups = _list_backups()
        if backups:
            exp = Adw.ExpanderRow()
            exp.set_title("最近のバックアップ" if IS_JA else "Recent backups")
            exp.set_subtitle(f"{len(backups)} " + ("件" if IS_JA else "files"))
            for fname, path, size, mtime in backups[:10]:
                brow = Adw.ActionRow()
                brow.set_title(fname)
                stamp = time.strftime("%Y-%m-%d %H:%M",
                                      time.localtime(mtime))
                brow.set_subtitle(f"{stamp} · {_backup_size_label(size)}")
                copy_btn = Gtk.Button.new_from_icon_name("folder-open-symbolic")
                copy_btn.set_valign(Gtk.Align.CENTER)
                copy_btn.add_css_class("flat")
                copy_btn.set_tooltip_text("保存先を開く" if IS_JA
                                          else "Open folder")
                copy_btn.connect("clicked",
                                 lambda b: run_async(
                                     ["xdg-open", BACKUP_DIR]))
                brow.add_suffix(copy_btn)
                exp.add_row(brow)
            grp.add(exp)

        self.action_row(
            grp,
            "バックアップフォルダーを開く" if IS_JA else "Open backup folder",
            "~/NgeOS-Backups" if IS_JA else "~/NgeOS-Backups",
            self._open_backup_dir,
        )

    def _open_backup_dir(self):
        try:
            os.makedirs(BACKUP_DIR, exist_ok=True)
            run_async(["xdg-open", BACKUP_DIR])
        except Exception:
            pass

    def _start_backup(self):
        if getattr(self, "_backing_up", False):
            return
        self._backing_up = True
        self.backup_btn.set_sensitive(False)
        self.backup_status.set_visible(True)
        self.backup_spinner.set_visible(True)
        self.backup_spinner.start()
        self.backup_status.set_text("作成中…" if IS_JA else "Backing up…")

        def worker():
            path = _create_backup()
            GLib.idle_add(self._finish_backup, path)

        threading.Thread(target=worker, daemon=True).start()

    def _finish_backup(self, path):
        self._backing_up = False
        try:
            self.backup_spinner.stop()
            self.backup_spinner.set_visible(False)
            self.backup_btn.set_sensitive(True)
            if path:
                self.toast(f"バックアップを作成しました: {os.path.basename(path)}"
                           if IS_JA
                           else f"Backup created: {os.path.basename(path)}")
                GLib.timeout_add(500, self._reload_self)
            else:
                self.backup_status.set_text("失敗" if IS_JA else "Failed")
                self.toast("バックアップを作成できませんでした" if IS_JA
                           else "Could not create backup")
        except Exception:
            pass
        return False

    # ------------------------------------------------------------------
    # クイック操作
    # ------------------------------------------------------------------
    def _build_quick_actions(self):
        self.heading("クイック操作" if IS_JA else "Quick actions")
        grp = self.group()

        self.action_row(
            grp,
            "画面をロック" if IS_JA else "Lock screen",
            "今すぐ画面をロックする" if IS_JA else "Lock the screen now",
            lambda: run_async(["loginctl", "lock-session"]),
        )
        self.action_row(
            grp,
            "ログアウト" if IS_JA else "Log out",
            "このセッションを終了する" if IS_JA else "End this session",
            self._logout,
        )
        self.action_row(
            grp,
            "再起動" if IS_JA else "Restart",
            "PC を再起動する（管理者パスワードが必要）" if IS_JA
            else "Restart the PC (requires admin password)",
            lambda: self._confirm_and_run(
                "再起動しますか？" if IS_JA else "Restart?",
                "開いているアプリはすべて閉じられます。" if IS_JA
                else "All open apps will be closed.",
                "再起動" if IS_JA else "Restart",
                ["pkexec", "systemctl", "reboot"]),
        )
        self.action_row(
            grp,
            "シャットダウン" if IS_JA else "Shut down",
            "PC の電源を切る（管理者パスワードが必要）" if IS_JA
            else "Power off the PC (requires admin password)",
            lambda: self._confirm_and_run(
                "電源を切りますか？" if IS_JA else "Shut down?",
                "開いているアプリはすべて閉じられます。" if IS_JA
                else "All open apps will be closed.",
                "シャットダウン" if IS_JA else "Shut down",
                ["pkexec", "systemctl", "poweroff"]),
        )

    def _logout(self):
        session = os.environ.get("XDG_SESSION_ID", "")
        if session:
            run_async(["loginctl", "terminate-session", session])
        else:
            run_async(["cosmic-session", "logout"])

    def _confirm_and_run(self, heading, body, action_label, cmd):
        try:
            dlg = Adw.MessageDialog.new(self.window, heading, body)
            dlg.add_response("cancel",
                             "キャンセル" if IS_JA else "Cancel")
            dlg.add_response("ok", action_label)
            dlg.set_response_appearance(
                "ok", Adw.ResponseAppearance.DESTRUCTIVE)
            dlg.set_default_response("cancel")
            dlg.set_close_response("cancel")

            def on_response(d, response):
                if response == "ok":
                    try:
                        subprocess.Popen(cmd)
                    except Exception:
                        pass
                d.close()

            dlg.connect("response", on_response)
            dlg.present()
        except Exception:
            try:
                subprocess.Popen(cmd)
            except Exception:
                pass

    def _set_value(self, row, value):
        """info_row の suffix ラベルを更新する"""
        labels = []

        def collect(widget):
            if isinstance(widget, Gtk.Label):
                labels.append(widget)
            child = widget.get_first_child()
            while child is not None:
                collect(child)
                child = child.get_next_sibling()

        collect(row)
        if labels:
            labels[-1].set_text(str(value))
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/extras.py || \
    echo "[ERROR] extras.py syntax error"

# ----------------------------------------------------------------------------
# common.py に登録（既存の登録内容は変更しない）
# ----------------------------------------------------------------------------
python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/common.py"
with open(path, encoding="utf-8") as f:
    c = f.read()

if '("extras"' not in c.split("PAGES = [")[1].split("]")[0]:
    # PAGES の末尾に追加
    start = c.index("PAGES = [")
    end = c.index("]", start)
    block = c[start:end]
    if not block.rstrip().endswith(","):
        block = block.rstrip() + ",\n"
    else:
        block = block.rstrip() + "\n"
    block += '        ("extras",         "extras"),\n    '
    c = c[:start] + block + c[end:]
    print("[OK] common.py: extras added to PAGES")

    # GROUPS の末尾に追加
    start = c.index("GROUPS = [")
    end = c.index("]", start)
    block = c[start:end]
    if not block.rstrip().endswith(","):
        block = block.rstrip() + ",\n"
    else:
        block = block.rstrip() + "\n"
    block += '        ("extras",         "便利ツール",        "Extras"),\n    '
    c = c[:start] + block + c[end:]
    print("[OK] common.py: extras added to GROUPS")

    # ICONS に追加
    start = c.index("ICONS = {")
    end = c.index("}", start)
    icons = c[start:end]
    if '"extras":' not in icons:
        icons = icons.rstrip()
        if not icons.endswith(","):
            icons += ","
        icons += '\n        "extras":         "applications-utilities-symbolic",\n    '
        c = c[:start] + icons + c[end:]
    print("[OK] common.py: extras icon added")

    with open(path, "w", encoding="utf-8") as f:
        f.write(c)
else:
    print("[SKIP] extras page already registered")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/common.py || \
    echo "[ERROR] common.py syntax error"

echo "=== 60-ngeos-extras.sh done ==="
