#!/bin/bash
set -euo pipefail

# === xrandr をホストにインストール（XWayland 経由で COSMIC の情報を取得）===
dnf5 install -y xrandr 2>/dev/null || \
    dnf5 install -y xorg-x11-server-utils 2>/dev/null || \
    echo "[WARN] xrandr が入手できません"

# === system.py のディスプレイ検出を xrandr ファーストに ===
python3 << 'PATCH_EOF'
path = "/usr/lib/ngeos/panel/system.py"
with open(path) as f:
    content = f.read()

old = '''    def _get_outputs(self):
        import json

        # === 1. wlr-randr（COSMIC / wlroots系）===
        out = run("wlr-randr --json 2>/dev/null", "")
        if out:
            try:
                data = json.loads(out)
                result = []
                for o in data:
                    cur_mode = o.get("current_mode") or {}
                    cur_str = ""
                    if isinstance(cur_mode, dict) and cur_mode.get("width"):
                        cur_str = (f"{cur_mode['width']}x{cur_mode['height']}"
                                   f"@{cur_mode.get('refresh', 0):.2f}Hz")
                    result.append({
                        "name": o.get("name", ""),
                        "modes": [
                            f"{m.get('width')}x{m.get('height')}@{m.get('refresh', 0):.2f}Hz"
                            for m in o.get("modes", []) if m.get("width")
                        ],
                        "current": cur_str,
                    })
                if result:
                    return result
            except Exception:
                pass

        # === 2. xrandr（X11 / XWayland）===
        out = run("xrandr --query 2>/dev/null", "")
        if out:
            result = []
            for line in out.splitlines():
                if " connected" not in line:
                    continue
                parts = line.split()
                if not parts:
                    continue
                name = parts[0]
                cur_str = ""
                modes = []
                for p in parts[1:]:
                    if "x" in p and not p.startswith("+"):
                        # 1920x1080+0+0 → 1920x1080
                        mode = p.split("+")[0]
                        if mode not in modes and mode[0].isdigit():
                            modes.append(mode)
                # 現在モード抽出（"1920x1080+0+0"）
                for p in parts:
                    if "+" in p and "x" in p.split("+")[0]:
                        cur_str = p.split("+")[0]
                        break
                if modes:
                    result.append({
                        "name": name,
                        "modes": modes,
                        "current": cur_str,
                    })
            if result:
                return result

        # === 3. D-Bus (GNOME Mutter / COSMIC?) ===
        out = run(
            "gdbus call --session "
            "--dest org.gnome.Mutter.DisplayConfig "
            "--object-path /org/gnome/Mutter/DisplayConfig "
            "--method org.gnome.Mutter.DisplayConfig.GetCurrentState 2>/dev/null",
            "")
        if out:
            import re
            # 大雑把に解像度を抽出
            result = []
            seen = set()
            for m in re.finditer(r"\\((\\d+), (\\d+), ([\\d.]+)", out):
                w, h, r = m.groups()
                mode = f"{w}x{h}@{float(r):.2f}Hz"
                # 同じモニタ名は省略
                if mode not in seen:
                    seen.add(mode)
            if seen:
                # 1つだけモニタとして返す
                result.append({
                    "name": "Display",
                    "modes": sorted(seen),
                    "current": list(seen)[0] if seen else "",
                })
            return result

        return []'''

new = '''    def _get_outputs(self):
        import json

        # === 1. wlr-randr（COSMIC / wlroots系、対応していれば）===
        out = run("wlr-randr --json 2>/dev/null", "")
        if out:
            try:
                data = json.loads(out)
                result = []
                for o in data:
                    cur_mode = o.get("current_mode") or {}
                    cur_str = ""
                    if isinstance(cur_mode, dict) and cur_mode.get("width"):
                        cur_str = (f"{cur_mode['width']}x{cur_mode['height']}"
                                   f"@{cur_mode.get('refresh', 0):.2f}Hz")
                    result.append({
                        "name": o.get("name", ""),
                        "modes": [
                            f"{m.get('width')}x{m.get('height')}@{m.get('refresh', 0):.2f}Hz"
                            for m in o.get("modes", []) if m.get("width")
                        ],
                        "current": cur_str,
                    })
                if result:
                    return result
            except Exception:
                pass

        # === 2. xrandr（XWayland 経由、COSMIC でも動く）===
        out = run("xrandr --query 2>/dev/null", "")
        if out:
            result = []
            current_output = None
            for line in out.splitlines():
                if " connected" in line:
                    # 出力ヘッダー行: "eDP-1 connected primary 1821x1024+0+0 ..."
                    parts = line.split()
                    name = parts[0]
                    cur_str = ""
                    for p in parts:
                        if "x" in p and "+" in p:
                            cur_str = p.split("+")[0]
                            break
                    current_output = {
                        "name": name,
                        "modes": [],
                        "current": cur_str,
                    }
                    result.append(current_output)
                elif current_output and line.startswith(" "):
                    # モード行: "   1821x1024     59.96*+"
                    stripped = line.strip()
                    if not stripped:
                        continue
                    parts = stripped.split()
                    if not parts:
                        continue
                    mode = parts[0]
                    if "x" not in mode:
                        continue
                    if mode in current_output["modes"]:
                        continue
                    # リフレッシュレート取得
                    refresh = ""
                    for p in parts[1:]:
                        if p.replace(".", "").isdigit():
                            refresh = p.replace("*", "").replace("+", "")
                            break
                    mode_str = (f"{mode}@{float(refresh):.2f}Hz"
                                if refresh else mode)
                    current_output["modes"].append(mode_str)

            if result:
                return result

        # === 3. gnome-randr（XWayland 経由フォールバック）===
        out = run("gnome-randr 2>/dev/null | head -50", "")
        if "monitor" in out.lower() or "output" in out.lower():
            # 簡易パース
            import re
            result = []
            for m in re.finditer(r"(\\d+)x(\\d+)@([\\d.]+)", out):
                w, h, r = m.groups()
                mode = f"{w}x{h}@{float(r):.2f}Hz"
                if not result:
                    result.append({"name": "Display", "modes": [mode], "current": mode})
                elif mode not in result[0]["modes"]:
                    result[0]["modes"].append(mode)
            if result:
                return result

        return []'''

if old in content:
    content = content.replace(old, new)
    with open(path, "w") as f:
        f.write(content)
    print("[OK] system.py display detection rewritten (xrandr-first)")
else:
    print("[WARN] system.py not matched")
    # 既に 41 で修正済みの旧パターンを探す
    if "wlr-randr が入っている" in content:
        print("[INFO] already patched")

PATCH_EOF

python3 -m py_compile /usr/lib/ngeos/panel/system.py || \
    echo "[ERROR] system.py 構文エラー"

echo "=== 41-fix-display-detection.sh (v2) done ==="
