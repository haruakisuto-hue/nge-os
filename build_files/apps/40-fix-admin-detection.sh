#!/bin/bash
set -euo pipefail

python3 << 'PATCH_EOF'
path = "/usr/lib/ngeos/panel/accounts.py"
with open(path) as f:
    content = f.read()

# ============================================================================
# 修正1: 現在ユーザーの管理者判定を `groups` コマンドに変更
# ============================================================================
old_current = '''        # 管理者権限の状態
        is_admin = False
        try:
            user_groups = [g.gr_name for g in grp.getgrall()
                           if username in g.gr_mem]
            is_admin = "wheel" in user_groups
        except Exception:
            pass'''

new_current = '''        # 管理者権限の状態（groups コマンドで確実に取得）
        is_admin = False
        try:
            groups_out = run(f"groups {username} 2>/dev/null", "")
            is_admin = "wheel" in groups_out.split()
        except Exception:
            pass'''

if old_current in content:
    content = content.replace(old_current, new_current)
    print("[OK] current user admin detection fixed")
else:
    print("[WARN] current user admin detection pattern not found")

# ============================================================================
# 修正2: get_real_users() の管理者判定も同様に
# ============================================================================
old_get_users = '''            try:
                is_admin = "wheel" in [g.gr_name for g in grp.getgrall()
                                       if p.pw_name in g.gr_mem]
            except Exception:
                is_admin = False'''

new_get_users = '''            try:
                groups_out = run(f"groups {p.pw_name} 2>/dev/null", "")
                is_admin = "wheel" in groups_out.split()
            except Exception:
                is_admin = False'''

if old_get_users in content:
    content = content.replace(old_get_users, new_get_users)
    print("[OK] get_real_users admin detection fixed")
else:
    print("[WARN] get_real_users admin detection pattern not found")

# ============================================================================
# 修正3: 管理者切替後の即時反映を保証（キャッシュクリア的処理）
# ============================================================================
old_toggle = '''    def _toggle_admin(self, username, is_admin):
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
        threading.Thread(target=worker, daemon=True).start()'''

new_toggle = '''    def _toggle_admin(self, username, is_admin):
        if is_admin:
            cmd = f"gpasswd -d {username} wheel"
            msg = f"{username} の管理者権限を解除しました" if IS_JA else f"Revoked admin from {username}"
        else:
            cmd = f"usermod -aG wheel {username}"
            msg = f"{username} を管理者にしました" if IS_JA else f"{username} is now an administrator"

        def worker():
            try:
                r = subprocess.run(["pkexec", "bash", "-c", cmd],
                                   capture_output=True, text=True, timeout=15)
                if r.returncode == 0:
                    GLib.idle_add(self.toast, msg)
                    GLib.idle_add(self._reload)
                else:
                    GLib.idle_add(self.toast,
                                  f"エラー: {(r.stderr or r.stdout).strip()[:80]}")
            except Exception as e:
                GLib.idle_add(self.toast, f"エラー: {e}")

        import threading
        threading.Thread(target=worker, daemon=True).start()

    def _reload(self):
        try:
            self.window.nav_view.pop()
            self.window._select_group("accounts")
        except Exception:
            pass
        return False'''

if old_toggle in content:
    content = content.replace(old_toggle, new_toggle)
    print("[OK] _toggle_admin reload added")
else:
    print("[WARN] _toggle_admin pattern not found")

# ============================================================================
# 修正4: ユーザー追加後に _reload（既存の _populate_users から置換）
# ============================================================================
old_add_refresh = '''                if r.returncode == 0:
                    GLib.idle_add(self.toast,
                                  f"{username} を追加しました" if IS_JA
                                  else f"Added {username}")
                    GLib.idle_add(self._populate_users)'''

new_add_refresh = '''                if r.returncode == 0:
                    GLib.idle_add(self.toast,
                                  f"{username} を追加しました" if IS_JA
                                  else f"Added {username}")
                    GLib.idle_add(self._reload)'''

if old_add_refresh in content:
    content = content.replace(old_add_refresh, new_add_refresh)
    print("[OK] add user reload fixed")

# ============================================================================
# 修正5: ユーザー削除後も _reload
# ============================================================================
old_del_refresh = '''                if r.returncode == 0:
                    GLib.idle_add(self.toast,
                                  f"{username} を削除しました" if IS_JA
                                  else f"Deleted {username}")
                    GLib.idle_add(self._populate_users)'''

new_del_refresh = '''                if r.returncode == 0:
                    GLib.idle_add(self.toast,
                                  f"{username} を削除しました" if IS_JA
                                  else f"Deleted {username}")
                    GLib.idle_add(self._reload)'''

if old_del_refresh in content:
    content = content.replace(old_del_refresh, new_del_refresh)
    print("[OK] delete user reload fixed")

with open(path, "w") as f:
    f.write(content)

print("[DONE] accounts.py patched")
PATCH_EOF

python3 -m py_compile /usr/lib/ngeos/panel/accounts.py || \
    echo "[ERROR] accounts.py 構文エラー"

echo "=== 40-fix-admin-detection.sh done ==="
