#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/lib/ngeos/panel/network.py
"""ネットワークとインターネット — Wi-Fi スキャン・接続・VPN"""
import threading
import subprocess
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, GLib

from panel.common import BasePage, IS_JA, run


class NetworkPage(BasePage):
    TITLE = "Network & internet"
    TITLE_JA = "ネットワークとインターネット"

    def __init__(self, window, **kwargs):
        self._scanning = False
        super().__init__(window, **kwargs)

    def build(self):
        self._build_status()
        self._build_wifi()
        self._build_vpn()

    # ------------------------------------------------------------------
    # 状態取得
    # ------------------------------------------------------------------
    def _wifi_enabled(self):
        return "enabled" in run("nmcli radio wifi", "")

    def _wifi_networks(self):
        """[{'ssid','signal','security','active','in_use'}]"""
        run("nmcli device wifi rescan 2>/dev/null || true", timeout=5)
        out = run(
            "nmcli -t -f IN-USE,SSID,SIGNAL,SECURITY device wifi list 2>/dev/null",
            "",
        )
        nets = []
        seen = set()
        for line in out.splitlines():
            # IN-USE:SSID:SIGNAL:SECURITY (SSID に : が含まれる可能性を考慮)
            parts = line.split(":")
            if len(parts) < 4:
                continue
            # 最後の2つが SIGNAL と SECURITY
            security = parts[-1]
            signal = parts[-2]
            in_use = parts[0]
            ssid = ":".join(parts[1:-2])
            if not ssid or ssid in seen:
                continue
            if not signal.isdigit():
                continue
            seen.add(ssid)
            nets.append({
                "ssid": ssid,
                "signal": int(signal),
                "security": security or "",
                "in_use": in_use.strip() == "*",
            })
        # 接続中のものを先頭に、次に信号強度順
        nets.sort(key=lambda n: (not n["in_use"], -n["signal"]))
        return nets

    def _current_connection(self):
        return run(
            "nmcli -t -f NAME,TYPE connection show --active 2>/dev/null | head -1",
            "",
        )

    # ------------------------------------------------------------------
    # 接続状態
    # ------------------------------------------------------------------
    def _build_status(self):
        self.heading("接続" if IS_JA else "Connection")
        grp = self.group()

        current = self._current_connection()
        if current:
            parts = current.split(":")
            conn_name = parts[0] if parts else "unknown"
            conn_type = parts[1] if len(parts) > 1 else "unknown"
            self.info_row(grp, "接続中" if IS_JA else "Connected",
                          f"{conn_name} ({conn_type})")
        else:
            self.info_row(grp, "接続中" if IS_JA else "Connected",
                          "未接続" if IS_JA else "Disconnected")

        ip = run("ip -br addr show scope global | awk '{print $3}' | head -1", "")
        if ip:
            self.info_row(grp, "IP アドレス", ip)

    # ------------------------------------------------------------------
    # Wi-Fi
    # ------------------------------------------------------------------
    def _build_wifi(self):
        self.heading("Wi-Fi")
        grp = self.group()

        self.wifi_sw = self.switch_row(
            grp,
            "Wi-Fi",
            "Wi-Fi を使用する" if IS_JA else "Use Wi-Fi",
            self._wifi_enabled(),
            self._toggle_wifi,
        )

        # スキャン行
        row = Adw.ActionRow()
        row.set_title("ネットワークをスキャン" if IS_JA else "Scan networks")

        self.scan_spinner = Gtk.Spinner()
        self.scan_spinner.set_valign(Gtk.Align.CENTER)
        row.add_suffix(self.scan_spinner)

        self.scan_btn = Gtk.Button(label="スキャン" if IS_JA else "Scan")
        self.scan_btn.set_valign(Gtk.Align.CENTER)
        self.scan_btn.add_css_class("suggested-action")
        self.scan_btn.connect("clicked", lambda b: self._start_scan())
        row.add_suffix(self.scan_btn)
        grp.add(row)

        # ネットワーク一覧用グループ
        self.networks_grp = Adw.PreferencesGroup()
        self.networks_grp.set_title("利用可能なネットワーク" if IS_JA
                                     else "Available networks")
        self.content.append(self.networks_grp)

        # 初期表示
        GLib.idle_add(self._populate_networks)

    def _toggle_wifi(self, sw, _pspec):
        state = "on" if sw.get_active() else "off"
        subprocess.Popen(["nmcli", "radio", "wifi", state])
        GLib.timeout_add(1000, self._populate_networks)

    def _start_scan(self):
        if self._scanning:
            return
        if not self._wifi_enabled():
            self.toast("Wi-Fi をオンにしてください" if IS_JA
                       else "Turn on Wi-Fi first")
            return
        self._scanning = True
        self.scan_btn.set_sensitive(False)
        self.scan_spinner.start()

        def worker():
            try:
                subprocess.run(
                    ["nmcli", "device", "wifi", "rescan"],
                    capture_output=True, timeout=15,
                )
            except Exception:
                pass
            GLib.idle_add(self._finish_scan)

        threading.Thread(target=worker, daemon=True).start()

    def _finish_scan(self):
        self._scanning = False
        self.scan_spinner.stop()
        self.scan_btn.set_sensitive(True)
        self._populate_networks()

    def _populate_networks(self):
        for child in list(self.networks_grp):
            self.networks_grp.remove(child)

        if not self._wifi_enabled():
            row = Adw.ActionRow()
            row.set_title("Wi-Fi がオフです" if IS_JA else "Wi-Fi is off")
            row.add_prefix(Gtk.Image.new_from_icon_name(
                "network-wireless-offline-symbolic"))
            self.networks_grp.add(row)
            return

        nets = self._wifi_networks()
        if not nets:
            row = Adw.ActionRow()
            row.set_title("ネットワークが見つかりません" if IS_JA
                          else "No networks found")
            row.set_subtitle("スキャンを試してください" if IS_JA
                             else "Try scanning")
            row.add_prefix(Gtk.Image.new_from_icon_name(
                "network-wireless-offline-symbolic"))
            self.networks_grp.add(row)
            return

        for net in nets:
            row = Adw.ActionRow()
            title = net["ssid"]
            if net["in_use"]:
                title = "✓ " + title
            row.set_title(title)

            sig_text = (f"{net['signal']}%"
                        + (f" · {net['security']}" if net["security"] else " · Open"))
            row.set_subtitle(sig_text)

            # 信号強度アイコン
            if net["signal"] >= 80:
                icon = "network-wireless-signal-excellent-symbolic"
            elif net["signal"] >= 60:
                icon = "network-wireless-signal-good-symbolic"
            elif net["signal"] >= 40:
                icon = "network-wireless-signal-ok-symbolic"
            elif net["signal"] >= 20:
                icon = "network-wireless-signal-weak-symbolic"
            else:
                icon = "network-wireless-signal-none-symbolic"
            row.add_prefix(Gtk.Image.new_from_icon_name(icon))

            if net["in_use"]:
                # 切断ボタン
                btn = Gtk.Button(label="切断" if IS_JA else "Disconnect")
                btn.set_valign(Gtk.Align.CENTER)
                btn.add_css_class("flat")
                btn.connect("clicked",
                            lambda b, ssid=net["ssid"]: self._disconnect(ssid))
                row.add_suffix(btn)
            else:
                # 接続ボタン
                btn = Gtk.Button(label="接続" if IS_JA else "Connect")
                btn.set_valign(Gtk.Align.CENTER)
                btn.add_css_class("suggested-action")
                btn.connect(
                    "clicked",
                    lambda b, ssid=net["ssid"], sec=net["security"]:
                    self._connect_network(ssid, sec),
                )
                row.add_suffix(btn)

            self.networks_grp.add(row)

    def _connect_network(self, ssid, security):
        # オープンネットワーク or パスワード不要ならそのまま接続
        if not security or security == "--":
            self._do_connect(ssid, None)
            return
        self._prompt_password(ssid)

    def _prompt_password(self, ssid):
        dlg = Adw.MessageDialog(
            transient_for=self.window,
            heading="Wi-Fi パスワード" if IS_JA else "Wi-Fi Password",
            body=(f"{ssid} のパスワードを入力" if IS_JA
                  else f"Enter password for {ssid}"),
        )
        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=8)
        box.set_margin_top(8)

        entry = Gtk.Entry()
        entry.set_visibility(False)
        entry.set_input_purpose(Gtk.InputPurpose.PASSWORD)
        entry.set_placeholder_text("パスワード" if IS_JA else "Password")
        box.append(entry)

        show_cb = Gtk.CheckButton(label="パスワードを表示" if IS_JA
                                   else "Show password")
        show_cb.connect("toggled",
                        lambda b: entry.set_visibility(b.get_active()))
        box.append(show_cb)

        dlg.set_extra_child(box)
        dlg.add_response("cancel", "キャンセル" if IS_JA else "Cancel")
        dlg.add_response("connect", "接続" if IS_JA else "Connect")
        dlg.set_response_appearance("connect",
                                     Adw.ResponseAppearance.SUGGESTED)
        dlg.connect(
            "response",
            lambda d, r: self._do_connect(ssid, entry.get_text()) if r == "connect" else None,
        )
        dlg.present()

    def _do_connect(self, ssid, password):
        cmd = ["nmcli", "device", "wifi", "connect", ssid]
        if password:
            cmd += ["password", password]

        def worker():
            try:
                r = subprocess.run(cmd, capture_output=True,
                                   text=True, timeout=30)
                if r.returncode == 0:
                    GLib.idle_add(self.toast,
                                  f"{ssid} に接続しました" if IS_JA
                                  else f"Connected to {ssid}")
                else:
                    err = (r.stderr or r.stdout or "unknown").strip()[:100]
                    GLib.idle_add(self.toast,
                                  f"接続失敗: {err}" if IS_JA
                                  else f"Failed: {err}")
            except Exception as e:
                GLib.idle_add(self.toast, f"エラー: {e}")
            GLib.idle_add(self._populate_networks)

        threading.Thread(target=worker, daemon=True).start()
        self.toast(f"{ssid} に接続しています…" if IS_JA
                   else f"Connecting to {ssid}…")

    def _disconnect(self, ssid):
        def worker():
            try:
                subprocess.run(
                    ["nmcli", "connection", "down", ssid],
                    capture_output=True, timeout=15,
                )
            except Exception:
                pass
            GLib.idle_add(self._populate_networks)

        threading.Thread(target=worker, daemon=True).start()
        self.toast(f"{ssid} から切断しています…" if IS_JA
                   else f"Disconnecting from {ssid}…")

    # ------------------------------------------------------------------
    # VPN
    # ------------------------------------------------------------------
    def _build_vpn(self):
        self.heading("VPN")
        grp = self.group()

        vpns = self._list_vpns()
        if not vpns:
            row = Adw.ActionRow()
            row.set_title("VPN なし" if IS_JA else "No VPN")
            row.set_subtitle("NetworkManager で VPN 接続を追加してください" if IS_JA
                             else "Add VPN connections in NetworkManager")
            row.add_prefix(Gtk.Image.new_from_icon_name("network-vpn-symbolic"))
            grp.add(row)
        else:
            for v in vpns:
                row = Adw.ActionRow()
                row.set_title(v["name"])
                row.set_subtitle(v["type"])
                row.add_prefix(Gtk.Image.new_from_icon_name("network-vpn-symbolic"))
                row.set_activatable(True)
                row.connect("activated",
                            lambda r, n=v["name"]: self._toggle_vpn(n))
                grp.add(row)

    def _list_vpns(self):
        out = run("nmcli -t -f NAME,TYPE connection show 2>/dev/null", "")
        vpns = []
        for line in out.splitlines():
            parts = line.split(":")
            if len(parts) >= 2 and "vpn" in parts[1].lower():
                vpns.append({"name": parts[0], "type": parts[1]})
        return vpns

    def _toggle_vpn(self, name):
        subprocess.Popen(["nmcli", "connection", "up", name])
        self.toast(f"{name} を有効化しています…" if IS_JA
                   else f"Activating {name}…")
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/network.py || \
    echo "[WARN] network.py の構文エラー"

echo "=== 32e-control-panel-network.sh done ==="
