#!/bin/bash
set -euo pipefail

# ============================================================================
# NgeOS Fixes & Consolidation — バグ修正と重複コードの統合
#  * COSMIC アクセントカラーの書き込みを 1 つのヘルパーに統合（改行バグ修正）
#  * COSMIC の自動タイル設定を gsettings から RON ファイルへ修正
#  * バッテリー残量のライブ更新がラベルを更新できていなかった不具合を修正
#  * サードパーティアプリ向けテーマ適用を 1 つのスクリプトに統合
#  * nmcli の f-string エスケープ警告を修正
# ============================================================================

# ----------------------------------------------------------------------------
# 1. COSMIC アクセントカラーヘルパー（改行バグ修正・sudo 不要化）
# ----------------------------------------------------------------------------
cat > /usr/local/bin/ngeos-apply-cosmic-accent << 'EOF'
#!/usr/bin/env python3
"""COSMIC のアクセントカラーを設定する（ライト／ダーク両方）。"""
import os
import sys

def main():
    accent = sys.argv[1] if len(sys.argv) > 1 else "#2f6bff"
    accent = accent.strip()
    if not accent.startswith("#"):
        accent = "#" + accent
    h = accent.lstrip("#")
    if len(h) != 6:
        print(f"Invalid color: {accent}", file=sys.stderr)
        return 1
    try:
        r = int(h[0:2], 16) / 255.0
        g = int(h[2:4], 16) / 255.0
        b = int(h[4:6], 16) / 255.0
    except ValueError:
        print(f"Invalid color: {accent}", file=sys.stderr)
        return 1

    ron = (
        "Some(Color {\n"
        f"    red: {r:.4f},\n"
        f"    green: {g:.4f},\n"
        f"    blue: {b:.4f},\n"
        "    alpha: 1.0,\n"
        "})\n"
    )
    for sub in (
        "com.system76.CosmicTheme.Dark.Builder",
        "com.system76.CosmicTheme.Light.Builder",
    ):
        d = os.path.expanduser(f"~/.config/cosmic/{sub}/v1")
        os.makedirs(d, exist_ok=True)
        with open(os.path.join(d, "accent"), "w", encoding="utf-8") as f:
            f.write(ron)
    print(f"[OK] COSMIC accent -> {accent}")
    return 0

if __name__ == "__main__":
    sys.exit(main())
EOF
chmod +x /usr/local/bin/ngeos-apply-cosmic-accent
python3 -m py_compile /usr/local/bin/ngeos-apply-cosmic-accent || \
    echo "[ERROR] ngeos-apply-cosmic-accent syntax error"

# personalization.py の重複した COSMIC アクセント書き込みをヘルパー呼び出しに置換
python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/personalization.py"
with open(path, encoding="utf-8") as f:
    c = f.read()

start_marker = "        # COSMIC アクセントカラー"
end_marker = '        self.toast(f"アクセントカラーを {hex_color} に変更しました"'
if start_marker in c and "ngeos-apply-cosmic-accent" not in c:
    s = c.index(start_marker)
    e = c.index(end_marker, s)
    replacement = (
        "        # COSMIC アクセントカラー（共通ヘルパーに一本化）\n"
        "        try:\n"
        "            run_async([\"/usr/local/bin/ngeos-apply-cosmic-accent\",\n"
        "                       hex_color])\n"
        "        except Exception:\n"
        "            pass\n\n"
    )
    c = c[:s] + replacement + c[e:]
    with open(path, "w", encoding="utf-8") as f:
        f.write(c)
    print("[OK] personalization.py: COSMIC accent uses shared helper")
else:
    print("[SKIP] personalization.py accent block already unified")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/personalization.py || \
    echo "[ERROR] personalization.py 構文エラー"

# ----------------------------------------------------------------------------
# 2. COSMIC 自動タイル: 存在しない gsettings スキーマ → RON ファイルへ
# ----------------------------------------------------------------------------
python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/system.py"
with open(path, encoding="utf-8") as f:
    c = f.read()

import re
pattern = re.compile(
    r"    def _get_cosmic_tiling\(self\):.*?(?=\n    def _set_workspace_count\()",
    re.S)
match = pattern.search(c)

new_methods = '''    def _cosmic_comp_file(self, key):
        return os.path.join(
            os.path.expanduser("~/.config/cosmic"),
            "com.system76.CosmicComp", "v1", key)

    def _get_cosmic_tiling(self):
        # COSMIC は gsettings ではなく RON ファイルで設定する
        try:
            with open(self._cosmic_comp_file("autotile"), encoding="utf-8") as f:
                return f.read().strip().lower() == "true"
        except Exception:
            pass
        # システム既定値
        try:
            with open("/usr/share/cosmic/com.system76.CosmicComp/v1/autotile",
                      encoding="utf-8") as f:
                return f.read().strip().lower() == "true"
        except Exception:
            return False

    def _set_cosmic_tiling(self, sw, _pspec):
        enabled = bool(sw.get_active())
        try:
            path = self._cosmic_comp_file("autotile")
            os.makedirs(os.path.dirname(path), exist_ok=True)
            with open(path, "w", encoding="utf-8") as f:
                f.write("true\\n" if enabled else "false\\n")
            self.toast("タイル配置を変更しました" if IS_JA else "Tiling updated")
        except Exception as e:
            self.toast(f"設定を保存できませんでした: {e}" if IS_JA
                       else f"Could not save setting: {e}")

'''
if "_cosmic_comp_file" not in c:
    # system.py は os をトップレベルで import していないので追加
    if (chr(10) + "import os" + chr(10)) not in c.split("class SystemPage")[0]:
        c = c.replace("import subprocess\n", "import os\nimport subprocess\n", 1)
    if match is None:
        print("[WARN] system.py: tiling methods not found")
    else:
        c = pattern.sub(lambda _m: new_methods + chr(10), c, count=1)
        with open(path, "w", encoding="utf-8") as f:
            f.write(c)
        print("[OK] system.py: COSMIC autotile uses RON config")
else:
    print("[SKIP] system.py autotile already fixed")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/system.py || \
    echo "[ERROR] system.py 構文エラー"

# ----------------------------------------------------------------------------
# 3. バッテリー残量のライブ更新: ラベル探索を修正
# ----------------------------------------------------------------------------
python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/system.py"
with open(path, encoding="utf-8") as f:
    c = f.read()

old = '''    def _update_row_value(self, row, new_value):
        # Adw.ActionRow の最後の suffix が Gtk.Label のはず
        child = row.get_last_child()
        if isinstance(child, Gtk.Label):
            child.set_text(str(new_value))'''

new = '''    def _update_row_value(self, row, new_value):
        # ActionRow の suffix は内部 Box に包まれるため、末尾のラベルを探す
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
            labels[-1].set_text(str(new_value))'''

if old in c:
    c = c.replace(old, new, 1)
    with open(path, "w", encoding="utf-8") as f:
        f.write(c)
    print("[OK] system.py: battery row update fixed")
else:
    print("[SKIP] system.py battery update already fixed")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/system.py || \
    echo "[ERROR] system.py 構文エラー"

# ----------------------------------------------------------------------------
# 4. サードパーティアプリ向けテーマ適用を 1 つに統合
#    （旧 ngeos-apply-flatpak-theme / ngeos-apply-electron-theme はラッパー化）
# ----------------------------------------------------------------------------
cat > /usr/local/bin/ngeos-apply-third-party-theme << 'EOF'
#!/bin/bash
# NgeOS Aurora テーマを Flatpak / Electron などの GTK 系アプリへ適用する。
# 引数: flatpak | electron | all（省略時 all）
set -u

MODE="${1:-all}"
THEME_SRC="/usr/share/themes/NgeOS-Fluent"
THEME_DST="$HOME/.local/share/themes/NgeOS-Fluent"
IS_ROOT=0
[ "$(id -u)" = "0" ] && IS_ROOT=1

apply_user_theme() {
    [ -d "$THEME_SRC" ] || return 0
    mkdir -p "$HOME/.local/share/themes" 2>/dev/null || return 0
    if [ ! -d "$THEME_DST" ] || [ "$THEME_SRC/index.theme" -nt "$THEME_DST/index.theme" ]; then
        rm -rf "$THEME_DST" 2>/dev/null || true
        cp -r "$THEME_SRC" "$THEME_DST" 2>/dev/null || true
    fi
    mkdir -p "$HOME/.config/gtk-4.0" "$HOME/.config/gtk-3.0" 2>/dev/null || true
    if [ ! -f "$HOME/.config/gtk-4.0/gtk.css" ]; then
        echo '@import url("/usr/share/themes/NgeOS-Fluent/gtk-4.0/gtk.css");' \
            > "$HOME/.config/gtk-4.0/gtk.css" 2>/dev/null || true
    fi
    if [ ! -f "$HOME/.config/gtk-3.0/gtk.css" ]; then
        echo '@import url("/usr/share/themes/NgeOS-Fluent/gtk-3.0/gtk.css");' \
            > "$HOME/.config/gtk-3.0/gtk.css" 2>/dev/null || true
    fi
}

apply_flatpak() {
    command -v flatpak >/dev/null 2>&1 || return 0
    flatpak override --user --env=GTK_THEME=NgeOS-Fluent 2>/dev/null || true
    flatpak override --user --env=GTK_CSD=1 2>/dev/null || true
    flatpak override --user --filesystem=xdg-config/gtk-4.0 2>/dev/null || true
    flatpak override --user --filesystem=xdg-config/gtk-3.0 2>/dev/null || true
    for app_id in $(flatpak list --app --columns=application 2>/dev/null); do
        flatpak override --user --env=GTK_THEME=NgeOS-Fluent "$app_id" 2>/dev/null || true
    done
}

apply_electron() {
    # ユーザー単位の環境変数
    mkdir -p "$HOME/.config/environment.d" 2>/dev/null || true
    cat > "$HOME/.config/environment.d/60-ngeos-electron.conf" 2>/dev/null << 'ENVEOF' || true
ELECTRON_OZONE_PLATFORM_HINT=auto
GTK_THEME=NgeOS-Fluent
GTK_CSD=1
ENVEOF

    # システム全体（ビルド時のみ）
    if [ "$IS_ROOT" = "1" ]; then
        mkdir -p /etc/environment.d
        cp "$HOME/.config/environment.d/60-ngeos-electron.conf" \
           /etc/environment.d/60-ngeos-electron.conf 2>/dev/null || true
        for desktop_file in \
            "/usr/share/applications/code.desktop" \
            "/usr/share/applications/code-insiders.desktop" \
            "/usr/share/applications/code-oss.desktop" \
            "/usr/share/applications/google-chrome.desktop" \
            "/usr/share/applications/microsoft-edge.desktop" \
            "/usr/share/applications/discord.desktop" \
            "/usr/share/applications/slack.desktop" \
            "/usr/share/applications/spotify.desktop"; do
            [ -f "$desktop_file" ] || continue
            if ! grep -q "GTK_THEME=NgeOS-Fluent" "$desktop_file"; then
                sed -i 's|^Exec=\(.*\)$|Exec=env GTK_THEME=NgeOS-Fluent ELECTRON_OZONE_PLATFORM_HINT=auto \1|' \
                    "$desktop_file" 2>/dev/null || true
            fi
        done
    fi
}

case "$MODE" in
    flatpak)  apply_user_theme; apply_flatpak ;;
    electron) apply_user_theme; apply_electron ;;
    all)      apply_user_theme; apply_flatpak; apply_electron ;;
    *)        echo "Usage: $0 [flatpak|electron|all]" >&2; exit 2 ;;
esac
EOF
chmod +x /usr/local/bin/ngeos-apply-third-party-theme

cat > /usr/local/bin/ngeos-apply-flatpak-theme << 'EOF'
#!/bin/bash
exec /usr/local/bin/ngeos-apply-third-party-theme flatpak
EOF
chmod +x /usr/local/bin/ngeos-apply-flatpak-theme

cat > /usr/local/bin/ngeos-apply-electron-theme << 'EOF'
#!/bin/bash
exec /usr/local/bin/ngeos-apply-third-party-theme electron
EOF
chmod +x /usr/local/bin/ngeos-apply-electron-theme

bash -n /usr/local/bin/ngeos-apply-third-party-theme && echo "[OK] unified third-party theme helper"

# ----------------------------------------------------------------------------
# 5. network.py の無効なエスケープ（f-string 内の \*）を修正
# ----------------------------------------------------------------------------
python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/network.py"
with open(path, encoding="utf-8") as f:
    c = f.read()

fixed = c
for old, new in (
    ("grep '^\\*'", "grep '^[*]'"),
    ("grep '^\\\\*'", "grep '^[*]'"),
):
    if old in fixed:
        fixed = fixed.replace(old, new)

if fixed != c:
    with open(path, "w", encoding="utf-8") as f:
        f.write(fixed)
    print("[OK] network.py: nmcli escape fixed")
else:
    print("[SKIP] network.py escape already clean")
PYEOF

python3 -W error -m py_compile /usr/lib/ngeos/panel/network.py 2>/dev/null || \
    python3 -m py_compile /usr/lib/ngeos/panel/network.py || \
    echo "[ERROR] network.py 構文エラー"

echo "=== 55-ngeos-fixes.sh done ==="
