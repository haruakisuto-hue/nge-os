#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/lib/ngeos/panel/system.py
"""システム — ディスプレイ・電源・バッテリー・ストレージ・マルチタスク"""
import subprocess
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw

from panel.common import (
    BasePage, IS_JA, run, run_async, pkexec_run,
    get_version_info, get_disk_usage, get_battery, get_deployment,
    get_system_locale,
)


class SystemPage(BasePage):
    TITLE = "System"
    TITLE_JA = "システム"

    def build(self):
        self._build_display()
        self._build_battery()
        self._build_storage()
        self._build_multitasking()
        self._build_about()

    # ------------------------------------------------------------------
    def _build_display(self):
        self.heading("ディスプレイ" if IS_JA else "Display")
        grp = self.group()

        outputs = self._get_outputs()
        if not outputs:
            self.info_row(grp, "ディスプレイ" if IS_JA else "Display",
                          "検出できません" if IS_JA else "Not detected")
            return

        for o in outputs:
            row = Adw.ActionRow()
            row.set_title(o["name"])
            cur = o.get("current")
            row.set_subtitle(cur or f"{len(o['modes'])} modes")
            if o["modes"]:
                combo = Gtk.DropDown.new_from_strings(o["modes"])
                combo.set_valign(Gtk.Align.CENTER)
                combo.connect(
                    "notify::selected",
                    lambda c, pspec, name=o["name"]:
                    self._set_display_mode(name, c.get_selected_item().get_string()),
                )
                row.add_suffix(combo)
            grp.add(row)

    def _get_outputs(self):
        import json
        out = run("wlr-randr --json 2>/dev/null", "")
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
            return result
        except Exception:
            return []

    def _set_display_mode(self, output, mode):
        run_async(["wlr-randr", "--output", output, "--mode", mode])
        self.toast(f"{output} を {mode} に変更しました")

    # ------------------------------------------------------------------
    def _build_battery(self):
        bat = get_battery()
        if not bat:
            return

        self.heading("バッテリー" if IS_JA else "Battery")
        grp = self.group()

        if bat["percent"] is not None:
            self.info_row(grp, "残量" if IS_JA else "Charge", f"{bat['percent']}%")
        if bat["health"] is not None:
            self.info_row(grp, "最大容量（健康度）" if IS_JA else "Maximum capacity (health)",
                          f"{bat['health']}%")
        self.info_row(grp, "状態" if IS_JA else "Status", bat["status"])

        # 電源モード
        pwr_grp = self.group()
        pwr_grp.set_title("電源モード" if IS_JA else "Power mode")

        modes = [
            ("power-saver", "省電力" if IS_JA else "Power saver"),
            ("balanced",    "バランス" if IS_JA else "Balanced"),
            ("performance", "パフォーマンス" if IS_JA else "Performance"),
        ]
        import shutil
        if shutil.which("powerprofilesctl"):
            current = run("powerprofilesctl get 2>/dev/null", "balanced")
        elif shutil.which("busctl"):
            out = run("busctl get-property net.hadess.PowerProfiles /net/hadess/PowerProfiles net.hadess.PowerProfiles ActiveProfile 2>/dev/null", "")
            current = "balanced"
            for name in ("power-saver", "balanced", "performance"):
                if name in out:
                    current = name
                    break
        elif shutil.which("tuned-adm"):
            out = run("tuned-adm active 2>/dev/null", "")
            current = "balanced"
            if "powersave" in out:
                current = "power-saver"
            elif "throughput-performance" in out or "performance" in out:
                current = "performance"
        else:
            current = "balanced"
        for key, label in modes:
            row = Adw.ActionRow()
            row.set_title(label)
            if key == current:
                row.add_suffix(Gtk.Image.new_from_icon_name("emblem-ok-symbolic"))
            row.set_activatable(True)
            row.connect("activated",
                        lambda r, k=key: self._set_power_mode(k))
            pwr_grp.add(row)

    def _set_power_mode(self, mode):
        import shutil
        # powerprofilesctl
        ppdctl = shutil.which("powerprofilesctl")
        if ppdctl:
            try:
                subprocess.Popen([ppdctl, "set", mode])
                self.toast(f"電源モードを {mode} にしました")
                return
            except Exception as e:
                pass
        # D-Bus (power-profiles-daemon / tuned-ppd)
        busctl = shutil.which("busctl")
        if busctl:
            try:
                r = subprocess.run(
                    [busctl, "set-property", "net.hadess.PowerProfiles",
                     "/net/hadess/PowerProfiles", "net.hadess.PowerProfiles",
                     "ActiveProfile", "s", mode],
                    capture_output=True, text=True, timeout=10)
                if r.returncode == 0:
                    self.toast(f"電源モードを {mode} にしました")
                    return
            except Exception:
                pass
        # tuned-adm フォールバック
        tuned = shutil.which("tuned-adm")
        if tuned:
            tuned_profile = {
                "power-saver": "powersave",
                "balanced": "balanced",
                "performance": "throughput-performance",
            }.get(mode, mode)
            try:
                r = subprocess.run(["pkexec", tuned, "profile", tuned_profile],
                                   capture_output=True, text=True, timeout=20)
                if r.returncode == 0:
                    self.toast(f"電源モードを {mode} にしました")
                    return
            except Exception:
                pass
        self.toast("電源モードを変更できません" if IS_JA else "Could not change power mode")

    # ------------------------------------------------------------------
    def _build_storage(self):
        self.heading("ストレージ" if IS_JA else "Storage")
        grp = self.group()

        disk = get_disk_usage()
        self.info_row(grp, "合計" if IS_JA else "Total", disk["total"])
        self.info_row(grp, "使用中" if IS_JA else "Used", disk["used"])
        self.info_row(grp, "使用率" if IS_JA else "Usage", f"{disk['percent']}%")

        # ストレージ詳細
        self.action_row(
            grp,
            "ディスク管理" if IS_JA else "Manage Disks",
            "GNOME Disks で詳細を表示" if IS_JA else "Show details in GNOME Disks",
            lambda: run_async(["gnome-disks"]),
        )

    # ------------------------------------------------------------------
    def _build_multitasking(self):
        self.heading("マルチタスク" if IS_JA else "Multitasking")
        grp = self.group()

        # COSMIC のタイル型切り替え
        self.switch_row(
            grp,
            "ウィンドウのタイル配置" if IS_JA else "Auto tile windows",
            "ウィンドウを自動でタイル配置" if IS_JA else "Automatically tile windows",
            self._get_cosmic_tiling(),
            self._set_cosmic_tiling,
        )

        # パネル・ドックのレイアウトを初期状態に戻す
        row = Adw.ActionRow()
        row.set_title("パネル・ドックのレイアウトを初期状態に戻す" if IS_JA else "Reset panel and dock layout")
        row.set_subtitle("NgeOS 標準の配置に戻します" if IS_JA else "Restore the NgeOS default layout")
        btn = Gtk.Button(label="リセット" if IS_JA else "Reset")
        btn.set_valign(Gtk.Align.CENTER)
        btn.connect("clicked", lambda b: (run_async(["/usr/local/bin/ngeos-reset-layout"]), self.toast("レイアウトを初期状態に戻しました" if IS_JA else "Layout reset")))

        row.add_suffix(btn)
        grp.add(row)

        # ワークスペース数
        ws_count = run("gsettings get org.gnome.desktop.wm.preferences num-workspaces",
                       "4").replace("'", "")
        try:
            ws_count = int(ws_count)
        except ValueError:
            ws_count = 4

        row = Adw.ActionRow()
        row.set_title("ワークスペース数" if IS_JA else "Workspaces")
        row.set_subtitle(str(ws_count))
        spin = Gtk.SpinButton.new_with_range(1, 10, 1)
        spin.set_value(ws_count)
        spin.set_valign(Gtk.Align.CENTER)
        spin.connect("value-changed", self._set_workspace_count)
        row.add_suffix(spin)
        grp.add(row)

    def _get_cosmic_tiling(self):
        out = run("gsettings get com.system76.CosmicComp autotile 2>/dev/null", "false")
        return "true" in out

    def _set_cosmic_tiling(self, sw, _pspec):
        val = "true" if sw.get_active() else "false"
        run_async(["gsettings", "set", "com.system76.CosmicComp", "autotile", val])
        self.toast("タイル配置を変更しました" if IS_JA else "Tiling updated")

    def _set_workspace_count(self, spin):
        n = int(spin.get_value())
        run_async(["gsettings", "set",
                   "org.gnome.desktop.wm.preferences",
                   "num-workspaces", str(n)])

    # ------------------------------------------------------------------
    def _build_about(self):
        self.heading("このデバイスについて" if IS_JA else "About this device")
        grp = self.group()

        v = get_version_info()
        self.info_row(grp, "デバイス名" if IS_JA else "Device name",
                      run("hostname", "unknown"))
        self.info_row(grp, "OS" if IS_JA else "OS",
                      f"NgeOS {v['version']} ({v['codename']})")
        self.info_row(grp, "ベース" if IS_JA else "Base", v["base"])
        self.info_row(grp, "カーネル" if IS_JA else "Kernel", v["kernel"])
        self.info_row(grp, "アーキテクチャ" if IS_JA else "Architecture", v["arch"])
        self.info_row(grp, "デスクトップ" if IS_JA else "Desktop", v["desktop"])
        self.info_row(grp, "ロケール" if IS_JA else "Locale", get_system_locale())

        # システム情報へのリンク
        self.action_row(
            grp,
            "システム情報" if IS_JA else "System Information",
            "CPU・メモリ・GPU・ネットワーク詳細" if IS_JA else "CPU, memory, GPU, network",
            self._show_sysinfo,
        )

        # バージョン情報
        self.action_row(
            grp,
            "NgeOS について" if IS_JA else "About NgeOS",
            f"Version {v['version']}" if not IS_JA else f"バージョン {v['version']}",
            self._show_about,
        )

    def _show_sysinfo(self):
        info = self._collect_sysinfo()
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title("システム情報" if IS_JA else "System Information")
        dlg.set_default_size(760, 760)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        sections = [
            ("OS", [
                ("OS 名" if IS_JA else "Name", info["os_name"]),
                ("バージョン" if IS_JA else "Version", info["os_version"]),
                ("カーネル" if IS_JA else "Kernel", info["kernel"]),
                ("ホスト名" if IS_JA else "Hostname", info["hostname"]),
            ]),
            ("CPU / メモリ" if IS_JA else "CPU / Memory", [
                ("CPU", "CPU", info["cpu_model"]),
                ("コア数" if IS_JA else "Cores", info["cpu_cores"]),
                ("メモリ" if IS_JA else "Memory", info["mem_total"]),
            ]),
            ("GPU" if IS_JA else "GPU", [
                ("GPU", "GPU", info["gpu"]),
            ]),
            ("ネットワーク" if IS_JA else "Network", [
                ("IP" if IS_JA else "IP", info["ip"]),
                ("ゲートウェイ" if IS_JA else "Gateway", info["gateway"]),
                ("DNS", "DNS", info["dns"]),
            ]),
            ("デプロイ" if IS_JA else "Deployment", [
                ("rpm-ostree", "rpm-ostree", info["deployment"]),
            ]),
        ]

        for sec_title, rows in sections:
            grp = Adw.PreferencesGroup()
            grp.set_title(sec_title)
            page.add(grp)
            for ja, en, val in rows:
                row = Adw.ActionRow()
                row.set_title(ja if IS_JA else en)
                lbl = Gtk.Label(label=str(val) if val else "unknown")
                lbl.set_selectable(True)
                lbl.set_wrap(True)
                lbl.set_xalign(1.0)
                lbl.set_max_width_chars(50)
                row.add_suffix(lbl)
                grp.add(row)

        dlg.present()

    def _collect_sysinfo(self):
        import os
        return {
            "os_name": "NgeOS",
            "os_version": open("/etc/ngeos-version").read().strip()
                          if os.path.exists("/etc/ngeos-version") else "unknown",
            "kernel": run("uname -r", "unknown"),
            "hostname": run("hostname", "unknown"),
            "cpu_model": run("grep -m1 'model name' /proc/cpuinfo | cut -d: -f2", "unknown").strip(),
            "cpu_cores": str(os.cpu_count() or "?"),
            "mem_total": run("free -h | awk '/^Mem:/{print $2\" total / \"$3\" used\"}'", "unknown"),
            "gpu": run("lspci 2>/dev/null | grep -Ei 'vga|3d|display' | cut -d: -f3 | sed 's/^ //'", "unknown"),
            "ip": run("ip -br addr show scope global | awk '{print $1\": \"$3}'", "unknown"),
            "gateway": run("ip route | awk '/default/{print $3}' | head -1", "unknown"),
            "dns": run("resolvectl status 2>/dev/null | awk '/DNS Servers/{getline; print $1; exit}'", "unknown"),
            "deployment": get_deployment(),
        }

    def _show_about(self):
        v = get_version_info()
        dlg = Adw.AboutWindow(transient_for=self.window)
        dlg.set_application_name("NgeOS")
        dlg.set_application_icon("computer-symbolic")
        dlg.set_version(f"{v['version']} ({v['codename']})")
        dlg.set_developer_name("NgeOS Project")
        dlg.set_comments("次世代のイミュータブル OS" if IS_JA else "Next-generation Immutable OS")
        dlg.set_license_type(Gtk.License.GPL_3_0)
        dlg.add_credit_section("システム" if IS_JA else "System", [
            f"Base: {v['base']}",
            f"Desktop: {v['desktop']}",
            f"Kernel: {v['kernel']}",
            f"Architecture: {v['arch']}",
        ])
        dlg.present()
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/system.py || \
    echo "[WARN] system.py の構文エラー"

echo "=== 32c-control-panel-system.sh done ==="
