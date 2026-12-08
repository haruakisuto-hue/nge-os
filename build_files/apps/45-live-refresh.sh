#!/bin/bash
set -euo pipefail

# ページ再オープンで値を更新するのではなく、ページ内で自動リフレッシュ
python3 << 'PYEOF'
# system.py のバッテリー表示を5秒ごとに更新
path = "/usr/lib/ngeos/panel/system.py"
with open(path) as f:
    content = f.read()

# バッテリー情報行を動的更新に
old_battery = '''        if bat["percent"] is not None:
            self.info_row(grp, "残量" if IS_JA else "Charge", f"{bat['percent']}%")
        if bat["health"] is not None:
            self.info_row(grp, "最大容量（健康度）" if IS_JA else "Maximum capacity (health)",
                          f"{bat['health']}%")
        self.info_row(grp, "状態" if IS_JA else "Status", bat["status"])'''

new_battery = '''        self._battery_rows = {}
        if bat["percent"] is not None:
            self._battery_rows["percent"] = self.info_row(
                grp, "残量" if IS_JA else "Charge", f"{bat['percent']}%")
        if bat["health"] is not None:
            self._battery_rows["health"] = self.info_row(
                grp, "最大容量（健康度）" if IS_JA else "Maximum capacity (health)",
                f"{bat['health']}%")
        self._battery_rows["status"] = self.info_row(
            grp, "状態" if IS_JA else "Status", bat["status"])

        # 5秒ごとにバッテリー情報を更新
        GLib.timeout_add_seconds(5, self._refresh_battery)

    def _refresh_battery(self):
        from panel.common import get_battery
        bat = get_battery()
        if not bat:
            return True
        if "percent" in self._battery_rows and bat["percent"] is not None:
            self._update_row_value(self._battery_rows["percent"], f"{bat['percent']}%")
        if "health" in self._battery_rows and bat["health"] is not None:
            self._update_row_value(self._battery_rows["health"], f"{bat['health']}%")
        if "status" in self._battery_rows:
            self._update_row_value(self._battery_rows["status"], bat["status"])
        return True

    def _update_row_value(self, row, new_value):
        # Adw.ActionRow の最後の suffix が Gtk.Label のはず
        child = row.get_last_child()
        if isinstance(child, Gtk.Label):
            child.set_text(str(new_value))'''

if old_battery in content:
    content = content.replace(old_battery, new_battery)
    print("[OK] battery live refresh added")

with open(path, "w") as f:
    f.write(content)
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/system.py || \
    echo "[ERROR] system.py 構文エラー"

# network.py の Wi-Fi 一覧を5秒ごとに更新
python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/network.py"
with open(path) as f:
    content = f.read()

# _populate_networks の末尾でタイマー再設定
old_populate_end = '''            self.networks_grp.add(row)

    def _connect_network(self, ssid, security):'''

new_populate_end = '''            self.networks_grp.add(row)

        # 5秒ごとに自動更新（多重起動防止）
        if not hasattr(self, "_refresh_timer_active"):
            self._refresh_timer_active = True
            GLib.timeout_add_seconds(5, self._auto_refresh)

    def _auto_refresh(self):
        try:
            if self._scanning:
                return True
            self._populate_networks()
        except Exception:
            pass
        return True

    def _connect_network(self, ssid, security):'''

if old_populate_end in content:
    content = content.replace(old_populate_end, new_populate_end)
    print("[OK] wifi auto refresh added")

with open(path, "w") as f:
    f.write(content)
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/network.py || \
    echo "[ERROR] network.py 構文エラー"

echo "=== 45-live-refresh.sh done ==="
