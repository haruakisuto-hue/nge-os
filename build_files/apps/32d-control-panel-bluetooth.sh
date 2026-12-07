#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/lib/ngeos/panel/bluetooth.py
"""Bluetooth とデバイス — 新規ペアリング・接続・削除"""
import threading
import subprocess
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, GLib

from panel.common import BasePage, IS_JA, run


class BluetoothPage(BasePage):
    TITLE = "Bluetooth & devices"
    TITLE_JA = "Bluetooth とデバイス"

    def __init__(self, window, **kwargs):
        self._scanning = False
        super().__init__(window, **kwargs)

    def build(self):
        self._build_power()
        self._build_paired_devices()
        self._build_scan()

    # ------------------------------------------------------------------
    # 状態取得
    # ------------------------------------------------------------------
    def _is_enabled(self):
        return run("systemctl is-active bluetooth", "") == "active"

    def _paired_devices(self):
        """ペアリング済みデバイス: [{'mac','name','connected'}]"""
        paired = run("bluetoothctl devices Paired 2>/dev/null", "")
        connected = run("bluetoothctl devices Connected 2>/dev/null", "")
        connected_macs = set()
        for line in connected.splitlines():
            parts = line.split(" ", 2)
            if len(parts) >= 2 and parts[0] == "Device":
                connected_macs.add(parts[1])

        devices = []
        for line in paired.splitlines():
            parts = line.split(" ", 2)
            if len(parts) >= 3 and parts[0] == "Device":
                mac = parts[1]
                name = parts[2]
                devices.append({
                    "mac": mac,
                    "name": name,
                    "connected": mac in connected_macs,
                })
        return devices

    def _discovered_devices(self):
        """スキャンで見つかった全デバイス（ペアリング問わず）"""
        out = run("bluetoothctl devices 2>/dev/null", "")
        devices = []
        for line in out.splitlines():
            parts = line.split(" ", 2)
            if len(parts) >= 3 and parts[0] == "Device":
                devices.append({"mac": parts[1], "name": parts[2]})
        return devices

    # ------------------------------------------------------------------
    # 電源
    # ------------------------------------------------------------------
    def _build_power(self):
        self.heading("Bluetooth")
        grp = self.group()

        self.power_sw = self.switch_row(
            grp,
            "Bluetooth",
            "Bluetooth デバイスと接続" if IS_JA else "Connect with Bluetooth devices",
            self._is_enabled(),
            self._toggle_power,
        )

    def _toggle_power(self, sw, _pspec):
        try:
            if sw.get_active():
                subprocess.Popen(
                    ["pkexec", "systemctl", "enable", "--now", "bluetooth"])
            else:
                subprocess.Popen(
                    ["pkexec", "systemctl", "disable", "--now", "bluetooth"])
        except Exception as e:
            self.toast(f"エラー: {e}")
        GLib.timeout_add(1500, self._refresh_devices)

    # ------------------------------------------------------------------
    # ペアリング済みデバイス
    # ------------------------------------------------------------------
    def _build_paired_devices(self):
        self.heading("ペアリング済み" if IS_JA else "Paired devices")
        self.devices_grp = self.group()

        self._populate_paired()

    def _populate_paired(self):
        for child in list(self.devices_grp):
            self.devices_grp.remove(child)

        if not self._is_enabled():
            row = Adw.ActionRow()
            row.set_title("Bluetooth がオフです" if IS_JA else "Bluetooth is off")
            row.add_prefix(Gtk.Image.new_from_icon_name(
                "bluetooth-disabled-symbolic"))
            self.devices_grp.add(row)
            return

        devices = self._paired_devices()
        if not devices:
            row = Adw.ActionRow()
            row.set_title("デバイスなし" if IS_JA else "No devices")
            row.set_subtitle("下の「スキャン」からデバイスを追加" if IS_JA
                             else "Use Scan below to add devices")
            row.add_prefix(Gtk.Image.new_from_icon_name("bluetooth-symbolic"))
            self.devices_grp.add(row)
            return

        for d in devices:
            row = Adw.ActionRow()
            row.set_title(d["name"])
            subtitle = d["mac"]
            if d["connected"]:
                subtitle = ("接続中 · " if IS_JA else "Connected · ") + d["mac"]
            row.set_subtitle(subtitle)
            row.add_prefix(Gtk.Image.new_from_icon_name(
                "bluetooth-active-symbolic" if d["connected"]
                else "bluetooth-symbolic"))

            # 接続/切断ボタン
            btn = Gtk.Button(
                label=("切断" if d["connected"] else "接続") if IS_JA
                else ("Disconnect" if d["connected"] else "Connect"),
            )
            btn.set_valign(Gtk.Align.CENTER)
            btn.add_css_class("flat")
            btn.connect(
                "clicked",
                lambda b, mac=d["mac"], is_conn=d["connected"]:
                self._toggle_connect(mac, is_conn),
            )
            row.add_suffix(btn)

            # 削除ボタン
            del_btn = Gtk.Button(
                label="削除" if IS_JA else "Remove",
            )
            del_btn.set_valign(Gtk.Align.CENTER)
            del_btn.add_css_class("flat")
            del_btn.add_css_class("destructive-action")
            del_btn.connect(
                "clicked",
                lambda b, mac=d["mac"], name=d["name"]:
                self._confirm_remove(mac, name),
            )
            row.add_suffix(del_btn)

            self.devices_grp.add(row)

    def _toggle_connect(self, mac, is_connected):
        cmd = "disconnect" if is_connected else "connect"
        try:
            subprocess.Popen(["bluetoothctl", cmd, mac])
            self.toast(("切断しています…" if is_connected else "接続しています…")
                       if IS_JA else
                       ("Disconnecting…" if is_connected else "Connecting…"))
        except Exception as e:
            self.toast(f"エラー: {e}")
        GLib.timeout_add(2000, self._refresh_devices)

    def _confirm_remove(self, mac, name):
        dlg = Adw.MessageDialog(
            transient_for=self.window,
            heading="デバイスを削除" if IS_JA else "Remove device",
            body=(f"{name} を削除しますか？" if IS_JA
                  else f"Remove {name}?"),
        )
        dlg.add_response("cancel", "キャンセル" if IS_JA else "Cancel")
        dlg.add_response("remove", "削除" if IS_JA else "Remove")
        dlg.set_response_appearance("remove", Adw.ResponseAppearance.DESTRUCTIVE)
        dlg.connect("response", lambda d, r: self._do_remove(r, mac, name))
        dlg.present()

    def _do_remove(self, response, mac, name):
        if response != "remove":
            return
        subprocess.Popen(["bluetoothctl", "remove", mac])
        self.toast(f"{name} を削除しました" if IS_JA else f"Removed {name}")
        GLib.timeout_add(800, self._refresh_devices)

    # ------------------------------------------------------------------
    # スキャン（新規ペアリング）
    # ------------------------------------------------------------------
    def _build_scan(self):
        self.heading("新しいデバイスを追加" if IS_JA else "Add a new device")
        self.scan_grp = self.group()

        # スキャンボタン行
        row = Adw.ActionRow()
        row.set_title("スキャン" if IS_JA else "Scan")
        row.set_subtitle("近くの Bluetooth デバイスを検索" if IS_JA
                         else "Search for nearby Bluetooth devices")

        self.scan_spinner = Gtk.Spinner()
        self.scan_spinner.set_valign(Gtk.Align.CENTER)
        row.add_suffix(self.scan_spinner)

        self.scan_btn = Gtk.Button(label="スキャン開始" if IS_JA else "Scan")
        self.scan_btn.set_valign(Gtk.Align.CENTER)
        self.scan_btn.add_css_class("suggested-action")
        self.scan_btn.connect("clicked", lambda b: self._start_scan())
        row.add_suffix(self.scan_btn)
        self.scan_grp.add(row)

        # 発見済みデバイス用のグループ
        self.discovered_grp = Adw.PreferencesGroup()
        self.discovered_grp.set_title("見つかったデバイス" if IS_JA
                                       else "Discovered devices")
        self.content.append(self.discovered_grp)

    def _start_scan(self):
        if self._scanning:
            return
        if not self._is_enabled():
            self.toast("Bluetooth をオンにしてください" if IS_JA
                       else "Turn on Bluetooth first")
            return
        self._scanning = True
        self.scan_btn.set_sensitive(False)
        self.scan_spinner.start()

        # 発見済みリストをクリア
        for child in list(self.discovered_grp):
            self.discovered_grp.remove(child)

        def worker():
            try:
                # 10秒間スキャン（bluetoothctl の内蔵タイムアウト）
                subprocess.run(
                    ["bluetoothctl", "--timeout=10", "scan", "on"],
                    capture_output=True, timeout=20,
                )
            except Exception:
                pass
            GLib.idle_add(self._finish_scan)

        threading.Thread(target=worker, daemon=True).start()

    def _finish_scan(self):
        self._scanning = False
        self.scan_spinner.stop()
        self.scan_btn.set_sensitive(True)

        # 発見済みデバイスとペアリング済みを比較
        paired_macs = {d["mac"] for d in self._paired_devices()}
        discovered = self._discovered_devices()
        new_devices = [d for d in discovered if d["mac"] not in paired_macs]

        if not new_devices:
            row = Adw.ActionRow()
            row.set_title("新しいデバイスが見つかりません" if IS_JA
                          else "No new devices found")
            row.set_subtitle("デバイスをペアリングモードにしてください" if IS_JA
                             else "Put your device in pairing mode")
            row.add_prefix(Gtk.Image.new_from_icon_name("dialog-information-symbolic"))
            self.discovered_grp.add(row)
            return

        for d in new_devices:
            row = Adw.ActionRow()
            row.set_title(d["name"])
            row.set_subtitle(d["mac"])
            row.add_prefix(Gtk.Image.new_from_icon_name("bluetooth-symbolic"))

            pair_btn = Gtk.Button(label="ペアリング" if IS_JA else "Pair")
            pair_btn.set_valign(Gtk.Align.CENTER)
            pair_btn.add_css_class("suggested-action")
            pair_btn.connect(
                "clicked",
                lambda b, mac=d["mac"], name=d["name"]:
                self._pair_device(mac, name),
            )
            row.add_suffix(pair_btn)
            self.discovered_grp.add(row)

        self.toast(f"{len(new_devices)} 件のデバイスを発見" if IS_JA
                   else f"Found {len(new_devices)} devices")

    def _pair_device(self, mac, name):
        self.toast(f"{name} とペアリングしています…" if IS_JA
                   else f"Pairing with {name}…")

        def worker():
            try:
                # pair → trust → connect を1セッションで
                commands = (
                    f"pair {mac}\n"
                    f"trust {mac}\n"
                    f"connect {mac}\n"
                    f"quit\n"
                )
                subprocess.run(
                    ["bluetoothctl"],
                    input=commands, text=True,
                    capture_output=True, timeout=30,
                )
            except Exception:
                pass
            GLib.idle_add(self._refresh_devices)

        threading.Thread(target=worker, daemon=True).start()

    # ------------------------------------------------------------------
    def _refresh_devices(self):
        self._populate_paired()
        return False
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/bluetooth.py || \
    echo "[WARN] bluetooth.py の構文エラー"

echo "=== 32d-control-panel-bluetooth.sh done ==="
