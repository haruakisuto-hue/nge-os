#!/bin/bash
set -euo pipefail

python3 << 'PYEOF'
path = "/usr/lib/ngeos/panel/network.py"
with open(path) as f:
    content = f.read()

# 現在接続中のネットワークに「詳細」ボタンを追加
old_populate = '''            if net["in_use"]:
                # 切断ボタン
                btn = Gtk.Button(label="切断" if IS_JA else "Disconnect")
                btn.set_valign(Gtk.Align.CENTER)
                btn.add_css_class("flat")
                btn.connect("clicked",
                            lambda b, ssid=net["ssid"]: self._disconnect(ssid))
                row.add_suffix(btn)'''

new_populate = '''            if net["in_use"]:
                # 詳細ボタン
                detail_btn = Gtk.Button(label="詳細" if IS_JA else "Details")
                detail_btn.set_valign(Gtk.Align.CENTER)
                detail_btn.add_css_class("flat")
                detail_btn.connect(
                    "clicked",
                    lambda b, ssid=net["ssid"]: self._show_details(ssid))
                row.add_suffix(detail_btn)

                # 切断ボタン
                btn = Gtk.Button(label="切断" if IS_JA else "Disconnect")
                btn.set_valign(Gtk.Align.CENTER)
                btn.add_css_class("flat")
                btn.connect("clicked",
                            lambda b, ssid=net["ssid"]: self._disconnect(ssid))
                row.add_suffix(btn)'''

if old_populate in content:
    content = content.replace(old_populate, new_populate)
    print("[OK] wifi details button added")

# _show_details メソッドを追加（_disconnect の前）
old_disconnect = '''    def _disconnect(self, ssid):
        def worker():'''

new_details = '''    def _show_details(self, ssid):
        """Wi-Fi 接続の詳細情報を表示"""
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title(f"{ssid} の詳細" if IS_JA else f"{ssid} details")
        dlg.set_default_size(600, 700)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        # 基本情報
        grp = Adw.PreferencesGroup()
        grp.set_title("接続情報" if IS_JA else "Connection info")
        page.add(grp)

        # nmcli で詳細を取得
        info_out = run(f"nmcli -f all connection show '{ssid}' 2>/dev/null", "")
        info_dict = {}
        for line in info_out.splitlines():
            if ":" in line:
                k, v = line.split(":", 1)
                info_dict[k.strip()] = v.strip()

        # 表示する情報
        info_pairs = [
            ("SSID", "802-11-wireless.ssid", ssid),
            ("BSSID", "802-11-wireless.bssid", "—"),
            ("セキュリティ" if IS_JA else "Security", "802-11-wireless-security.key-mgmt", "—"),
            ("MAC" if IS_JA else "MAC", "802-11-wireless.mac-address", "—"),
            ("IPv4", "IP4.ADDRESS[1]", "—"),
            ("IPv4 ゲートウェイ" if IS_JA else "IPv4 Gateway", "IP4.GATEWAY", "—"),
            ("IPv6", "IP6.ADDRESS[1]", "—"),
            ("DNS", "IP4.DNS[1]", "—"),
            ("速度" if IS_JA else "Speed", "GENERAL.SPEED", "—"),
            ("信号強度" if IS_JA else "Signal", "GENERAL.SIGNAL", "—"),
        ]

        # nmcli device show から現在の接続詳細を取得
        dev_out = run(f"nmcli -f all device show 2>/dev/null | head -100", "")

        # シンプルに表示
        self._add_detail_row(grp, "SSID", ssid)

        # 現在のIP等
        ip = run(f"ip -4 addr show | grep -A1 'inet ' | head -2 | tail -1 | awk '{{print $2}}'", "")
        if ip:
            self._add_detail_row(grp, "IPv4", ip)

        gw = run("ip route | awk '/default/{print $3; exit}'", "")
        if gw:
            self._add_detail_row(grp, "ゲートウェイ" if IS_JA else "Gateway", gw)

        dns = run("resolvectl status 2>/dev/null | awk '/DNS Servers/{getline; print $1; exit}'", "")
        if dns:
            self._add_detail_row(grp, "DNS", dns)

        # Wi-Fi 信号強度
        sig = run(f"nmcli -f IN-USE,SIGNAL dev wifi | grep '^\\*' | awk '{{print $2}}'", "")
        if sig:
            self._add_detail_row(grp, "信号強度" if IS_JA else "Signal", f"{sig}%")

        # セキュリティ
        sec = run(f"nmcli -f SSID,SECURITY dev wifi | grep '^{ssid}' | awk '{{print $2}}'", "")
        if sec:
            self._add_detail_row(grp, "セキュリティ" if IS_JA else "Security", sec)

        # 速度
        speed = run("iw dev 2>/dev/null | grep -E 'tx bitrate|rx bitrate' | head -2", "")
        if speed:
            self._add_detail_row(grp, "速度" if IS_JA else "Speed", speed.strip())

        # MAC アドレス
        mac = run(f"nmcli -f GENERAL.HWADDR device show 2>/dev/null | head -1 | awk '{{print $2}}'", "")
        if mac:
            self._add_detail_row(grp, "MAC", mac)

        # 操作グループ
        action_grp = Adw.PreferencesGroup()
        action_grp.set_title("操作" if IS_JA else "Actions")
        page.add(action_grp)

        # 再接続
        reconnect_row = Adw.ActionRow()
        reconnect_row.set_title("再接続" if IS_JA else "Reconnect")
        reconnect_btn = Gtk.Button(label="実行" if IS_JA else "Run")
        reconnect_btn.set_valign(Gtk.Align.CENTER)
        reconnect_btn.connect("clicked",
            lambda b: (self._disconnect(ssid), dlg.close()))
        reconnect_row.add_suffix(reconnect_btn)
        action_grp.add(reconnect_row)

        # 設定削除
        forget_row = Adw.ActionRow()
        forget_row.set_title("このネットワークを削除" if IS_JA
                              else "Forget this network")
        forget_btn = Gtk.Button(label="削除" if IS_JA else "Forget")
        forget_btn.set_valign(Gtk.Align.CENTER)
        forget_btn.add_css_class("destructive-action")
        forget_btn.connect("clicked",
            lambda b: self._forget_network(ssid, dlg))
        forget_row.add_suffix(forget_btn)
        action_grp.add(forget_row)

        dlg.present()

    def _add_detail_row(self, grp, title, value):
        row = Adw.ActionRow()
        row.set_title(title)
        lbl = Gtk.Label(label=str(value) if value else "—")
        lbl.set_selectable(True)
        lbl.add_css_class("ngeos-value")
        row.add_suffix(lbl)
        grp.add(row)

    def _forget_network(self, ssid, dialog):
        dialog.close()
        try:
            subprocess.run(["nmcli", "connection", "delete", ssid],
                           capture_output=True, timeout=10)
            self.toast(f"{ssid} を削除しました" if IS_JA
                       else f"Forgot {ssid}")
            GLib.timeout_add(500, self._populate_networks)
        except Exception as e:
            self.toast(f"エラー: {e}")

    def _disconnect(self, ssid):
        def worker():'''

if old_disconnect in content:
    content = content.replace(old_disconnect, new_details)
    print("[OK] wifi details dialog added")

with open(path, "w") as f:
    f.write(content)
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/network.py || \
    echo "[ERROR] network.py 構文エラー"

echo "=== 44-wifi-details.sh done ==="
