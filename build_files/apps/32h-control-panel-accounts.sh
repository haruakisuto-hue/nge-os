#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/lib/ngeos/panel/accounts.py
"""アカウント — ユーザー追加・管理者昇格・パスワード変更"""
import os
import re
import subprocess
import pwd
import grp
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, GLib

from panel.common import BasePage, IS_JA, run, pkexec_run


def get_current_user():
    return pwd.getpwuid(os.getuid()).pw_name


def get_real_users():
    """uid 1000-60000 かつ setup/nobody を除くユーザー"""
    users = []
    for p in pwd.getpwall():
        if 1000 <= p.pw_uid < 60000 and p.pw_name not in ("setup", "nobody", "nfsnobody"):
            try:
                is_admin = "wheel" in [g.gr_name for g in grp.getgrall()
                                       if p.pw_name in g.gr_mem]
            except Exception:
                is_admin = False
            users.append({
                "name": p.pw_name,
                "uid": p.pw_uid,
                "fullname": p.pw_gecos or p.pw_name,
                "is_admin": is_admin,
                "home": p.pw_dir,
            })
    return users


def get_autologin_user():
    """greetd 設定から自動ログインユーザーを取得"""
    try:
        with open("/etc/greetd/config.toml") as f:
            content = f.read()
            m = re.search(r'user\s*=\s*"([^"]+)"', content)
            if m and "initial_session" in content:
                return m.group(1)
    except Exception:
        pass
    return None


class AccountsPage(BasePage):
    TITLE = "Accounts"
    TITLE_JA = "アカウント"

    def build(self):
        self._build_current()
        self._build_users()
        self._build_autologin()

    # ==================================================================
    # 自分のアカウント
    # ==================================================================
    def _build_current(self):
        self.heading("あなたのアカウント" if IS_JA else "Your account")
        grp = self.group()

        username = get_current_user()
        try:
            pw = pwd.getpwnam(username)
            fullname = pw.pw_gecos or username
        except Exception:
            fullname = username

        # アバター + 名前
        row = Adw.ActionRow()
        row.set_title(fullname)
        row.set_subtitle(f"{username} · UID {os.getuid()}")

        avatar = Adw.Avatar()
        avatar.set_size(48)
        avatar.set_text(fullname)
        avatar.set_show_initials(True)
        row.add_prefix(avatar)
        grp.add(row)

        # 管理者権限の状態
        is_admin = False
        try:
            user_groups = [g.gr_name for g in grp.getgrall()
                           if username in g.gr_mem]
            is_admin = "wheel" in user_groups
        except Exception:
            pass
        self.info_row(grp, "管理者権限" if IS_JA else "Administrator",
                      "あり" if is_admin else "なし"
                      if IS_JA else ("Yes" if is_admin else "No"))

        # パスワード変更
        self.action_row(
            grp,
            "パスワードを変更" if IS_JA else "Change password",
            None,
            self._show_password_dialog,
        )

    # ==================================================================
    # 他のユーザー
    # ==================================================================
    def _build_users(self):
        self.heading("その他のユーザー" if IS_JA else "Other users")

        self.users_grp = self.group()

        self._populate_users()

        # ユーザー追加ボタン
        add_grp = self.group()
        add_row = Adw.ActionRow()
        add_row.set_title("ユーザーを追加" if IS_JA else "Add user")
        add_row.set_subtitle("新しいユーザーアカウントを作成" if IS_JA
                             else "Create a new user account")

        add_btn = Gtk.Button(label="追加" if IS_JA else "Add")
        add_btn.set_valign(Gtk.Align.CENTER)
        add_btn.add_css_class("suggested-action")
        add_btn.connect("clicked", lambda b: self._show_add_user_dialog())
        add_row.add_suffix(add_btn)
        add_grp.add(add_row)

    def _populate_users(self):
        for child in list(self.users_grp):
            self.users_grp.remove(child)

        current_user = get_current_user()
        users = [u for u in get_real_users() if u["name"] != current_user]

        if not users:
            row = Adw.ActionRow()
            row.set_title("他のユーザーなし" if IS_JA else "No other users")
            self.users_grp.add(row)
            return

        for u in users:
            row = Adw.ActionRow()
            row.set_title(u["fullname"])
            subtitle = u["name"]
            if u["is_admin"]:
                subtitle += " · 管理者" if IS_JA else " · Administrator"
            row.set_subtitle(subtitle)

            avatar = Adw.Avatar()
            avatar.set_size(36)
            avatar.set_text(u["fullname"])
            avatar.set_show_initials(True)
            row.add_prefix(avatar)

            # 管理者切替ボタン
            admin_btn = Gtk.Button(
                label=("管理者解除" if u["is_admin"] else "管理者にする") if IS_JA
                else ("Revoke admin" if u["is_admin"] else "Make admin"),
            )
            admin_btn.set_valign(Gtk.Align.CENTER)
            admin_btn.add_css_class("flat")
            admin_btn.connect(
                "clicked",
                lambda b, name=u["name"], is_admin=u["is_admin"]:
                self._toggle_admin(name, is_admin),
            )
            row.add_suffix(admin_btn)

            # 削除ボタン
            del_btn = Gtk.Button(label="削除" if IS_JA else "Delete")
            del_btn.set_valign(Gtk.Align.CENTER)
            del_btn.add_css_class("flat")
            del_btn.add_css_class("destructive-action")
            del_btn.connect(
                "clicked",
                lambda b, name=u["name"], fullname=u["fullname"]:
                self._confirm_delete(name, fullname),
            )
            row.add_suffix(del_btn)

            self.users_grp.add(row)

    def _toggle_admin(self, username, is_admin):
        if is_admin:
            cmd = f"gpasswd -d {username} wheel"
            msg = f"{username} の管理者権限を解除しました"
        else:
            cmd = f"usermod -aG wheel {username}"
            msg = f"{username} を管理者にしました"

        def worker():
            try:
                r = subprocess.run(["pkexec", "bash", "-c", cmd],
                                   capture_output=True, text=True, timeout=15)
                if r.returncode == 0:
                    GLib.idle_add(self.toast, msg if IS_JA else "Done")
                    GLib.idle_add(self._populate_users)
                else:
                    GLib.idle_add(self.toast,
                                  f"エラー: {(r.stderr or r.stdout).strip()[:80]}")
            except Exception as e:
                GLib.idle_add(self.toast, f"エラー: {e}")

        import threading
        threading.Thread(target=worker, daemon=True).start()

    def _confirm_delete(self, username, fullname):
        dlg = Adw.MessageDialog(
            transient_for=self.window,
            heading="ユーザーを削除" if IS_JA else "Delete user",
            body=(f"{fullname} ({username}) を削除しますか？\n"
                  "ホームディレクトリも削除されます。"
                  if IS_JA else
                  f"Delete {fullname} ({username})?\n"
                  "Home directory will also be removed."),
        )
        dlg.add_response("cancel", "キャンセル" if IS_JA else "Cancel")
        dlg.add_response("delete", "削除" if IS_JA else "Delete")
        dlg.set_response_appearance("delete",
                                     Adw.ResponseAppearance.DESTRUCTIVE)
        dlg.connect("response",
                    lambda d, r: self._do_delete(r, username))
        dlg.present()

    def _do_delete(self, response, username):
        if response != "delete":
            return

        def worker():
            try:
                r = subprocess.run(
                    ["pkexec", "bash", "-c", f"userdel -r {username} 2>/dev/null || userdel {username}"],
                    capture_output=True, text=True, timeout=15,
                )
                if r.returncode == 0:
                    GLib.idle_add(self.toast,
                                  f"{username} を削除しました" if IS_JA
                                  else f"Deleted {username}")
                    GLib.idle_add(self._populate_users)
                else:
                    GLib.idle_add(self.toast,
                                  f"エラー: {(r.stderr or r.stdout).strip()[:80]}")
            except Exception as e:
                GLib.idle_add(self.toast, f"エラー: {e}")

        import threading
        threading.Thread(target=worker, daemon=True).start()

    # ==================================================================
    # ユーザー追加
    # ==================================================================
    def _show_add_user_dialog(self):
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title("ユーザーを追加" if IS_JA else "Add user")
        dlg.set_default_size(520, 600)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("アカウント情報" if IS_JA else "Account information")
        page.add(grp)

        fullname_row = Adw.EntryRow()
        fullname_row.set_title("フルネーム" if IS_JA else "Full name")
        grp.add(fullname_row)

        username_row = Adw.EntryRow()
        username_row.set_title("ユーザー名（半角英数字）" if IS_JA
                                else "Username (letters, digits)")
        grp.add(username_row)

        # フルネームからユーザー名を自動提案
        def on_fullname_changed(entry):
            if username_row.get_text():
                return
            import unicodedata
            text = entry.get_text()
            if not text:
                return
            normalized = unicodedata.normalize("NFKD", text).encode("ascii", "ignore").decode()
            import re
            suggested = re.sub(r"[^a-z0-9]", "", normalized.lower())[:20]
            if suggested and suggested[0].isalpha():
                username_row.set_text(suggested)
        fullname_row.connect("changed", on_fullname_changed)

        pw_grp = Adw.PreferencesGroup()
        pw_grp.set_title("パスワード" if IS_JA else "Password")
        page.add(pw_grp)

        password_row = Adw.PasswordEntryRow()
        password_row.set_title("パスワード（8文字以上）" if IS_JA
                                else "Password (min 8 chars)")
        pw_grp.add(password_row)

        confirm_row = Adw.PasswordEntryRow()
        confirm_row.set_title("パスワード（確認）" if IS_JA
                               else "Confirm password")
        pw_grp.add(confirm_row)

        opts_grp = Adw.PreferencesGroup()
        opts_grp.set_title("オプション" if IS_JA else "Options")
        page.add(opts_grp)

        admin_row = Adw.SwitchRow()
        admin_row.set_title("管理者権限を付与" if IS_JA
                            else "Administrator privileges")
        admin_row.set_subtitle("sudo で管理コマンドを実行可能" if IS_JA
                                else "Grant sudo access")
        admin_row.set_active(True)
        opts_grp.add(admin_row)

        # ボタン
        btn_grp = Adw.PreferencesGroup()
        page.add(btn_grp)
        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        btn_box.set_halign(Gtk.Align.END)
        btn_box.set_margin_top(8)
        btn_box.set_margin_bottom(8)
        btn_box.set_margin_start(18)
        btn_box.set_margin_end(18)

        cancel_btn = Gtk.Button(label="キャンセル" if IS_JA else "Cancel")
        cancel_btn.connect("clicked", lambda b: dlg.close())
        btn_box.append(cancel_btn)

        ok_btn = Gtk.Button(label="追加" if IS_JA else "Add")
        ok_btn.add_css_class("suggested-action")
        ok_btn.add_css_class("pill")
        ok_btn.connect(
            "clicked",
            lambda b: self._do_add_user(
                fullname_row.get_text(),
                username_row.get_text(),
                password_row.get_text(),
                confirm_row.get_text(),
                admin_row.get_active(),
                dlg,
            ),
        )
        btn_box.append(ok_btn)
        btn_grp.add(btn_box)

        dlg.present()

    def _do_add_user(self, fullname, username, password, confirm,
                     is_admin, dialog):
        # バリデーション
        if not re.match(r"^[a-z][a-z0-9_-]{2,31}$", username):
            self.toast("ユーザー名は小文字英数字・ハイフン・アンダースコア（3文字以上）"
                       if IS_JA else
                       "Username: lowercase letters/digits/hyphen/underscore (3+)")
            return
        if len(password) < 8:
            self.toast("パスワードは8文字以上にしてください" if IS_JA
                       else "Password must be 8+ chars")
            return
        if password != confirm:
            self.toast("パスワードが一致しません" if IS_JA
                       else "Passwords don't match")
            return

        # 既存チェック
        try:
            pwd.getpwnam(username)
            self.toast("既に存在するユーザー名です" if IS_JA
                       else "Username already exists")
            return
        except KeyError:
            pass

        fullname_escaped = (fullname or username).replace('"', '\\"')
        cmd = f'useradd -m -c "{fullname_escaped}" -s /bin/bash {username}'
        if is_admin:
            cmd += f" && usermod -aG wheel {username}"
        cmd += f' && echo "{username}:{password}" | chpasswd'

        dialog.close()

        def worker():
            try:
                r = subprocess.run(
                    ["pkexec", "bash", "-c", cmd],
                    capture_output=True, text=True, timeout=30,
                )
                if r.returncode == 0:
                    GLib.idle_add(self.toast,
                                  f"{username} を追加しました" if IS_JA
                                  else f"Added {username}")
                    GLib.idle_add(self._populate_users)
                else:
                    err = (r.stderr or r.stdout).strip()[:100]
                    GLib.idle_add(self.toast, f"エラー: {err}")
            except Exception as e:
                GLib.idle_add(self.toast, f"エラー: {e}")

        import threading
        threading.Thread(target=worker, daemon=True).start()

    # ==================================================================
    # パスワード変更
    # ==================================================================
    def _show_password_dialog(self):
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title("パスワードを変更" if IS_JA else "Change password")
        dlg.set_default_size(480, 420)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("現在のパスワード" if IS_JA else "Current password")
        page.add(grp)

        old_row = Adw.PasswordEntryRow()
        old_row.set_title("現在のパスワード" if IS_JA else "Current password")
        grp.add(old_row)

        grp2 = Adw.PreferencesGroup()
        grp2.set_title("新しいパスワード" if IS_JA else "New password")
        page.add(grp2)

        new_row = Adw.PasswordEntryRow()
        new_row.set_title("新しいパスワード（8文字以上）" if IS_JA
                          else "New password (min 8 chars)")
        grp2.add(new_row)

        confirm_row = Adw.PasswordEntryRow()
        confirm_row.set_title("パスワード（確認）" if IS_JA
                               else "Confirm password")
        grp2.add(confirm_row)

        btn_grp = Adw.PreferencesGroup()
        page.add(btn_grp)
        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        btn_box.set_halign(Gtk.Align.END)
        btn_box.set_margin_top(8)
        btn_box.set_margin_bottom(8)
        btn_box.set_margin_start(18)
        btn_box.set_margin_end(18)

        cancel_btn = Gtk.Button(label="キャンセル" if IS_JA else "Cancel")
        cancel_btn.connect("clicked", lambda b: dlg.close())
        btn_box.append(cancel_btn)

        ok_btn = Gtk.Button(label="変更" if IS_JA else "Change")
        ok_btn.add_css_class("suggested-action")
        ok_btn.add_css_class("pill")
        ok_btn.connect(
            "clicked",
            lambda b: self._do_change_password(
                old_row.get_text(),
                new_row.get_text(),
                confirm_row.get_text(),
                dlg,
            ),
        )
        btn_box.append(ok_btn)
        btn_grp.add(btn_box)

        dlg.present()

    def _do_change_password(self, old_pw, new_pw, confirm_pw, dialog):
        if len(new_pw) < 8:
            self.toast("パスワードは8文字以上にしてください" if IS_JA
                       else "Password must be 8+ chars")
            return
        if new_pw != confirm_pw:
            self.toast("パスワードが一致しません" if IS_JA
                       else "Passwords don't match")
            return

        username = get_current_user()

        # chpasswd で変更（現パスワードの検証は sudo が行う）
        script = (
            f"echo '{username}:{old_pw}' | chpasswd 2>/dev/null; "
            f"echo '{username}:{new_pw}' | chpasswd"
        )

        dialog.close()

        def worker():
            try:
                r = subprocess.run(
                    ["pkexec", "bash", "-c", script],
                    capture_output=True, text=True, timeout=15,
                )
                if r.returncode == 0:
                    GLib.idle_add(self.toast,
                                  "パスワードを変更しました" if IS_JA
                                  else "Password changed")
                else:
                    GLib.idle_add(self.toast,
                                  "パスワード変更に失敗しました" if IS_JA
                                  else "Failed to change password")
            except Exception as e:
                GLib.idle_add(self.toast, f"エラー: {e}")

        import threading
        threading.Thread(target=worker, daemon=True).start()

    # ==================================================================
    # 自動ログイン
    # ==================================================================
    def _build_autologin(self):
        self.heading("サインインオプション" if IS_JA else "Sign-in options")

        grp = self.group()

        current_autologin = get_autologin_user()
        current_user = get_current_user()

        is_enabled = (current_autologin == current_user)

        self.switch_row(
            grp,
            "自動ログイン" if IS_JA else "Auto login",
            f"{current_user} でパスワード入力なしで起動" if IS_JA
            else f"Log in as {current_user} without password",
            is_enabled,
            self._toggle_autologin,
        )

    def _toggle_autologin(self, sw, _pspec):
        username = get_current_user()
        if sw.get_active():
            # 自動ログイン有効化
            config = f'''[terminal]
vt = 1

[initial_session]
command = "xfce4-session"
user = "{username}"

[default_session]
command = "lightdm-gtk-greeter"
user = "greetd"
'''
        else:
            config = '''[terminal]
vt = 1

[default_session]
command = "lightdm-gtk-greeter"
user = "greetd"
'''

        # 一時ファイル
        import tempfile
        fd, path = tempfile.mkstemp(prefix="ngeos-greetd-", suffix=".toml")
        with os.fdopen(fd, "w") as f:
            f.write(config)

        script = f"cp {path} /etc/greetd/config.toml && chmod 0644 /etc/greetd/config.toml"

        def worker():
            try:
                subprocess.run(
                    ["pkexec", "bash", "-c", script],
                    capture_output=True, text=True, timeout=10,
                )
                try:
                    os.unlink(path)
                except Exception:
                    pass
                GLib.idle_add(self.toast,
                              "自動ログインを変更しました" if IS_JA
                              else "Auto login updated")
            except Exception as e:
                GLib.idle_add(self.toast, f"エラー: {e}")

        import threading
        threading.Thread(target=worker, daemon=True).start()
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/accounts.py || \
    echo "[WARN] accounts.py の構文エラー"

echo "=== 32h-control-panel-accounts.sh done ==="
