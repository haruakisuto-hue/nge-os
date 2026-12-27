#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Restore — 「便利ツール」ページにバックアップの復元を追加
#  * ~/NgeOS-Backups のバックアップを選び、新しいフォルダへ展開する
#  * ホームのファイルは上書きしない（~/NgeOS-Restore-日時 に展開）
# ============================================================================

python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/extras.py"
with open(path, encoding="utf-8") as f:
    c = f.read()

if "_build_restore" not in c:
    old_build = """    def build(self):
        self._build_hostname()
        self._build_autostart()
        self._build_default_apps()
        self._build_backup()
        self._build_quick_actions()"""

    new_build = """    def build(self):
        self._build_hostname()
        self._build_autostart()
        self._build_default_apps()
        self._build_backup()
        self._build_restore()
        self._build_quick_actions()"""

    if old_build in c:
        c = c.replace(old_build, new_build, 1)
    else:
        print("[WARN] extras.py: build() pattern mismatch")

    methods = '''
    # ------------------------------------------------------------------
    # バックアップからの復元
    # ------------------------------------------------------------------
    def _build_restore(self):
        self.heading("バックアップから復元" if IS_JA else "Restore from backup")
        grp = self.group(
            description=("ホームのファイルは上書きせず、新しいフォルダに展開します"
                         if IS_JA else
                         "Extracts into a new folder; your home files are not overwritten"))
        backups = _list_backups()
        if not backups:
            self.info_row(
                grp,
                "復元できるバックアップ" if IS_JA else "Restorable backups",
                "なし" if IS_JA else "None")
            return
        self.action_row(
            grp,
            "バックアップを選んで復元" if IS_JA else "Choose a backup to restore",
            (f"{len(backups)} 件のバックアップがあります" if IS_JA
             else f"{len(backups)} backups available"),
            self._show_restore_dialog,
        )

    def _show_restore_dialog(self):
        backups = _list_backups()
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title("復元するバックアップを選択" if IS_JA
                      else "Choose a backup to restore")
        dlg.set_default_size(560, 520)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        root.append(Adw.HeaderBar())
        dlg.set_content(root)

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        listbox = Gtk.ListBox()
        listbox.set_selection_mode(Gtk.SelectionMode.NONE)
        listbox.add_css_class("boxed-list")
        listbox.set_margin_top(10)
        listbox.set_margin_bottom(10)
        listbox.set_margin_start(12)
        listbox.set_margin_end(12)

        def start(path):
            dlg.close()
            self._restore_backup(path)

        for fname, path, size, mtime in backups:
            row = Adw.ActionRow()
            row.set_title(fname)
            stamp = time.strftime("%Y-%m-%d %H:%M", time.localtime(mtime))
            row.set_subtitle(f"{stamp} · {_backup_size_label(size)}")
            row.set_activatable(True)
            row.add_suffix(Gtk.Image.new_from_icon_name(
                "document-revert-symbolic"))
            row.connect("activated", lambda r, p=path: start(p))
            listbox.append(row)

        scrolled.set_child(listbox)
        root.append(scrolled)
        dlg.present()

    def _restore_backup(self, path):
        if getattr(self, "_restoring", False):
            return
        self._restoring = True
        self.toast("復元中…" if IS_JA else "Restoring…")

        def worker():
            dest = _restore_archive(path)
            GLib.idle_add(self._finish_restore, dest)

        threading.Thread(target=worker, daemon=True).start()

    def _finish_restore(self, dest):
        self._restoring = False
        try:
            if dest:
                self.toast("復元しました: " + os.path.basename(dest) if IS_JA
                           else "Restored to " + os.path.basename(dest))
                run_async(["xdg-open", dest])
            else:
                self.toast("復元できませんでした" if IS_JA
                           else "Could not restore the backup")
        except Exception:
            pass
        return False
'''

    c = c.rstrip() + "\n" + methods
    print("[OK] extras.py: restore dialog added")

    helpers = '''

def _restore_archive(path):
    """バックアップを ~/NgeOS-Restore-日時 に展開して、そのパスを返す"""
    if not path or not os.path.isfile(path):
        return ""
    home = os.path.expanduser("~")
    if not shutil.which("tar"):
        return ""
    stamp = time.strftime("%Y%m%d-%H%M%S")
    dest = os.path.join(home, f"NgeOS-Restore-{stamp}")
    if os.path.exists(dest):
        dest = dest + "-1"
    try:
        os.makedirs(dest, exist_ok=False)
    except Exception:
        return ""
    if path.endswith(".tar.zst"):
        cmd = ["tar", "--zstd", "-xf", path, "-C", dest]
    elif path.endswith(".tar.gz") or path.endswith(".tgz"):
        cmd = ["tar", "-xzf", path, "-C", dest]
    else:
        return ""
    try:
        r = subprocess.run(cmd, capture_output=True, text=True, timeout=3600)
        if r.returncode == 0:
            return dest
    except Exception:
        pass
    return ""
'''

    # ヘルパーはクラス定義の前（ページクラスより上）へ追加する
    anchor = "# ============================================================================\n# ページ\n# ============================================================================\nclass ExtrasPage(BasePage):"
    if anchor in c and "_restore_archive" not in c.split("class ExtrasPage")[0]:
        c = c.replace(anchor, helpers.strip("\n") + "\n\n\n" + anchor, 1)
        print("[OK] extras.py: restore helper added")
    else:
        print("[SKIP] extras.py: restore helper already present")

    with open(path, "w", encoding="utf-8") as f:
        f.write(c)
else:
    print("[SKIP] extras.py restore already present")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/extras.py || \
    echo "[ERROR] extras.py syntax error"

echo "=== 63-ngeos-restore.sh done ==="
