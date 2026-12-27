#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/lib/ngeos/panel/time_language.py
"""時刻と言語 — タイムゾーン・システム言語・数値書式"""
import os
import subprocess
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, GLib

from panel.common import (
    BasePage, IS_JA, run, run_async,
    get_timezone, get_system_language, get_system_locale,
)


TIMEZONES = [
    ("UTC",                    "UTC"),
    ("Asia/Tokyo",             "東京 (Asia/Tokyo)"),
    ("Asia/Seoul",             "ソウル (Asia/Seoul)"),
    ("Asia/Shanghai",          "上海 (Asia/Shanghai)"),
    ("Asia/Singapore",         "シンガポール (Asia/Singapore)"),
    ("Asia/Kolkata",           "インド (Asia/Kolkata)"),
    ("Asia/Dubai",             "ドバイ (Asia/Dubai)"),
    ("Europe/London",          "ロンドン (Europe/London)"),
    ("Europe/Paris",           "パリ (Europe/Paris)"),
    ("Europe/Berlin",          "ベルリン (Europe/Berlin)"),
    ("Europe/Moscow",          "モスクワ (Europe/Moscow)"),
    ("America/New_York",       "ニューヨーク (America/New_York)"),
    ("America/Chicago",        "シカゴ (America/Chicago)"),
    ("America/Denver",         "デンバー (America/Denver)"),
    ("America/Los_Angeles",    "ロサンゼルス (America/Los_Angeles)"),
    ("America/Sao_Paulo",      "サンパウロ (America/Sao_Paulo)"),
    ("Australia/Sydney",       "シドニー (Australia/Sydney)"),
    ("Pacific/Auckland",       "オークランド (Pacific/Auckland)"),
]


class TimeLanguagePage(BasePage):
    TITLE = "Time & language"
    TITLE_JA = "時刻と言語"

    def build(self):
        self._build_time()
        self._build_language()

    # ==================================================================
    # 日時
    # ==================================================================
    def _build_time(self):
        self.heading("日時" if IS_JA else "Date & time")

        grp = self.group()

        current_tz = get_timezone()
        current_time = run("date '+%Y-%m-%d %H:%M:%S'", "unknown")

        # 現在時刻
        self.info_row(grp, "現在の日時" if IS_JA else "Current date & time",
                      current_time)

        # タイムゾーン
        row = Adw.ActionRow()
        row.set_title("タイムゾーン" if IS_JA else "Timezone")
        row.set_subtitle(current_tz)
        row.set_activatable(True)
        row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
        row.connect("activated", lambda r: self._show_timezone_dialog())
        grp.add(row)

        # NTP
        ntp_enabled = "yes" in run("timedatectl show -p NTP --value 2>/dev/null",
                                   "no")
        self.switch_row(
            grp,
            "時刻を自動的に設定" if IS_JA else "Set time automatically",
            "NTP サーバーと同期" if IS_JA else "Sync with NTP server",
            ntp_enabled,
            self._toggle_ntp,
        )

        # 24時間表示
        hour_format = run(
            "gsettings get org.gnome.desktop.interface clock-format 2>/dev/null",
            "'24h'",
        ).strip("'")
        self.switch_row(
            grp,
            "24時間表示" if IS_JA else "24-hour format",
            "17:30 形式" if IS_JA else "17:30 style",
            hour_format == "24h",
            self._toggle_24h,
        )

    def _show_timezone_dialog(self):
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title("タイムゾーン" if IS_JA else "Timezone")
        dlg.set_default_size(520, 700)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("地域を選択" if IS_JA else "Select region")
        page.add(grp)

        current = get_timezone()

        for tz, label in TIMEZONES:
            row = Adw.ActionRow()
            row.set_title(label)
            if tz == current:
                row.set_subtitle("現在のタイムゾーン" if IS_JA
                                 else "Current timezone")
                row.add_prefix(Gtk.Image.new_from_icon_name("emblem-ok-symbolic"))
            row.set_activatable(True)
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect(
                "activated",
                lambda r, t=tz: self._set_timezone(t, dlg),
            )
            grp.add(row)

        dlg.present()

    def _set_timezone(self, tz, dialog):
        dialog.close()
        script = (
            f"timedatectl set-timezone '{tz}' 2>/dev/null || "
            f"(ln -sf /usr/share/zoneinfo/{tz} /etc/localtime && "
            f"echo '{tz}' > /etc/timezone)"
        )

        def worker():
            try:
                subprocess.run(
                    ["pkexec", "bash", "-c", script],
                    capture_output=True, text=True, timeout=10,
                )
                GLib.idle_add(self.toast,
                              f"タイムゾーンを {tz} に設定しました" if IS_JA
                              else f"Timezone set to {tz}")
                GLib.idle_add(self._reload)
            except Exception as e:
                GLib.idle_add(self.toast, f"エラー: {e}")

        import threading
        threading.Thread(target=worker, daemon=True).start()

    def _toggle_ntp(self, sw, _pspec):
        val = "true" if sw.get_active() else "false"
        try:
            subprocess.Popen(
                ["pkexec", "timedatectl", "set-ntp", val])
            self.toast("NTP を変更しました" if IS_JA else "NTP updated")
        except Exception as e:
            self.toast(f"エラー: {e}")

    def _toggle_24h(self, sw, _pspec):
        fmt = "24h" if sw.get_active() else "12h"
        run_async(["gsettings", "set",
                   "org.gnome.desktop.interface", "clock-format", fmt])

    # ==================================================================
    # 言語
    # ==================================================================
    def _build_language(self):
        self.heading("言語" if IS_JA else "Language")

        grp = self.group()

        current_lang = get_system_language()
        current_full = get_system_locale()

        # 現在の言語表示
        lang_name = ("日本語" if current_lang == "ja"
                     else "English (US)")
        self.info_row(grp, "システム言語" if IS_JA else "System language",
                      f"{lang_name} ({current_full})")

        # 言語選択
        row = Adw.ActionRow()
        row.set_title("表示言語" if IS_JA else "Display language")
        row.set_activatable(True)
        row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
        row.connect("activated", lambda r: self._show_language_dialog())
        grp.add(row)

        # 注記
        note = Adw.ActionRow()
        note.set_title("変更は次回ログインで反映されます" if IS_JA
                       else "Changes apply from next login")
        note.add_prefix(Gtk.Image.new_from_icon_name("dialog-information-symbolic"))
        grp.add(note)

    def _show_language_dialog(self):
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title("言語を選択" if IS_JA else "Select language")
        dlg.set_default_size(480, 500)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("利用可能な言語" if IS_JA else "Available languages")
        page.add(grp)

        current = get_system_language()

        languages = [
            ("ja", "日本語 (ja_JP.UTF-8)", "Japanese"),
            ("en", "English (en_US.UTF-8)", "English"),
        ]

        for code, label, label_en in languages:
            row = Adw.ActionRow()
            row.set_title(label if not IS_JA else f"{label}")
            if code == current:
                row.set_subtitle("現在の言語" if IS_JA else "Current language")
                row.add_prefix(Gtk.Image.new_from_icon_name("emblem-ok-symbolic"))
            row.set_activatable(True)
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect(
                "activated",
                lambda r, c=code: self._confirm_language(c, dlg),
            )
            grp.add(row)

        dlg.present()

    def _confirm_language(self, lang_code, dialog):
        dialog.close()
        lang_full = "ja_JP.UTF-8" if lang_code == "ja" else "en_US.UTF-8"
        keymap = "jp106" if lang_code == "ja" else "us"

        dlg = Adw.MessageDialog(
            transient_for=self.window,
            heading="システム言語を変更" if IS_JA else "Change system language",
            body=(f"システム言語を「{lang_full}」に変更します。\n"
                  "次回ログイン時から反映されます。\n\n"
                  "変更しますか？"
                  if IS_JA else
                  f"Change system language to '{lang_full}'.\n"
                  "Applied from next login.\n\nProceed?"),
        )
        dlg.add_response("cancel", "キャンセル" if IS_JA else "Cancel")
        dlg.add_response("ok", "変更" if IS_JA else "Change")
        dlg.set_response_appearance("ok",
                                     Adw.ResponseAppearance.SUGGESTED)
        dlg.connect(
            "response",
            lambda d, r: self._apply_language(r, lang_full, keymap),
        )
        dlg.present()

    def _apply_language(self, response, lang, keymap):
        if response != "ok":
            return
        import shlex
        user_home = os.path.expanduser("~")
        env_dir = os.path.join(user_home, ".config", "environment.d")
        env_file = os.path.join(env_dir, "50-locale.conf")
        language = "ja_JP:ja" if lang.startswith("ja") else "en_US:en"
        script = (
            f"printf 'LANG={lang}\\n' > /etc/locale.conf; "
            f"printf 'KEYMAP={keymap}\\n' > /etc/vconsole.conf; "
            f"mkdir -p {shlex.quote(env_dir)} && "
            f"printf 'LANG={lang}\\nLANGUAGE={language}\\n' > {shlex.quote(env_file)} && "
            f"chown {os.getuid()}:{os.getgid()} {shlex.quote(env_file)}; "
            "flatpak config --system --set languages 'en;ja' 2>/dev/null || true"
        )

        def worker():
            try:
                subprocess.run(
                    ["pkexec", "bash", "-c", script],
                    capture_output=True, text=True, timeout=10,
                )
                try:
                    subprocess.Popen(
                        ["flatpak", "config", "--user", "--set",
                         "languages", "en;ja"],
                        stdout=subprocess.DEVNULL, stderr=subprocess.DEVNULL)
                except Exception:
                    pass
                GLib.idle_add(self.toast,
                              "言語を変更しました（次回ログインで反映）"
                              if IS_JA else
                              "Language changed (applies from next login)")
                GLib.idle_add(self._reload)
            except Exception as e:
                GLib.idle_add(self.toast, f"エラー: {e}")

        import threading
        threading.Thread(target=worker, daemon=True).start()

    # ==================================================================
    # 再読み込み
    # ==================================================================
    def _reload(self):
        try:
            self.window.nav_view.pop()
            self.window._select_group("time")
        except Exception:
            pass
        return False
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/time_language.py || \
    echo "[WARN] time_language.py の構文エラー"

echo "=== 32i-control-panel-time-language.sh done ==="
