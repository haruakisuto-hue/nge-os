#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/lib/ngeos/panel/gaming.py
"""ゲーミング — Wine プレフィックス管理・Winetricks GUI 埋め込み・コンテナ"""
import os
import glob
import json
import threading
import subprocess
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, GLib

from panel.common import BasePage, IS_JA, run, run_async, CONFIG_DIR


# 既知の winetricks verb カテゴリ（GUI埋め込み用）
WINETRICKS_CATEGORIES = [
    ("フォント" if IS_JA else "Fonts", [
        ("cjkfonts",  "CJK フォント（日本語・中国語・韓国語）",
                      "CJK fonts (Japanese/Chinese/Korean)"),
        ("corefonts", "Microsoft コアフォント",
                      "Microsoft core fonts"),
        ("tahoma",    "Tahoma フォント", "Tahoma font"),
        ("arial",     "Arial フォント", "Arial font"),
    ]),
    ("ランタイム" if IS_JA else "Runtimes", [
        ("dotnet48",     ".NET Framework 4.8", ".NET Framework 4.8"),
        ("dotnet472",    ".NET Framework 4.7.2", ".NET Framework 4.7.2"),
        ("vcrun2019",    "Visual C++ 2019", "Visual C++ 2019"),
        ("vcrun2015",    "Visual C++ 2015", "Visual C++ 2015"),
        ("d3dx9",        "DirectX 9", "DirectX 9"),
        ("d3dx11_43",    "DirectX 11", "DirectX 11"),
    ]),
    ("コンポーネント" if IS_JA else "Components", [
        ("riched20",   "Rich Edit 2.0", "Rich Edit 2.0"),
        ("msxml3",     "MSXML 3", "MSXML 3"),
        ("msxml6",     "MSXML 6", "MSXML 6"),
        ("gdiplus",    "GDI+", "GDI+"),
        ("w_sha2",     "SHA-2 署名サポート", "SHA-2 support"),
    ]),
    ("ゲーム向け" if IS_JA else "Gaming", [
        ("xact",       "XACT (Audio)", "XACT (Audio)"),
        ("xact_x64",   "XACT x64", "XACT x64"),
        ("mf",         "Media Foundation", "Media Foundation"),
        ("devenum",    "DirectShow devenum", "DirectShow devenum"),
    ]),
]


def get_wine_prefixes():
    """Wine プレフィックス一覧を返す"""
    prefixes = []
    # デフォルト
    default_prefix = os.path.expanduser("~/.wine")
    if os.path.isdir(default_prefix):
        prefixes.append({
            "path": default_prefix,
            "name": "default",
            "is_default": True,
        })
    # NgeOS 管理下
    ngeos_dir = os.path.expanduser("~/.local/share/ngeos-wine-prefixes")
    if os.path.isdir(ngeos_dir):
        for entry in sorted(os.listdir(ngeos_dir)):
            p = os.path.join(ngeos_dir, entry)
            if os.path.isdir(p):
                prefixes.append({
                    "path": p,
                    "name": entry,
                    "is_default": False,
                })
    # カスタム検索（~/Games など）
    for base in (os.path.expanduser("~/Games"),
                 os.path.expanduser("~/Wine"),
                 os.path.expanduser("~/wine-prefixes")):
        if not os.path.isdir(base):
            continue
        for entry in sorted(os.listdir(base)):
            p = os.path.join(base, entry)
            if os.path.isdir(os.path.join(p, "drive_c")):
                prefixes.append({
                    "path": p,
                    "name": entry,
                    "is_default": False,
                })
    return prefixes


def get_wine_version():
    return run("wine --version 2>/dev/null", "not installed")


def is_winetricks_installed():
    return run("command -v winetricks", "") != ""


def get_prefix_size(prefix_path):
    try:
        out = run(f"du -sh '{prefix_path}' 2>/dev/null | cut -f1", "")
        return out or "?"
    except Exception:
        return "?"


class GamingPage(BasePage):
    TITLE = "Gaming"
    TITLE_JA = "ゲーミング"

    def build(self):
        self._build_overview()
        self._build_prefixes()
        self._build_winetricks()
        self._build_tools()

    # ==================================================================
    # 概要
    # ==================================================================
    def _build_overview(self):
        self.heading("Wine 環境" if IS_JA else "Wine environment")
        grp = self.group()

        self.info_row(grp, "Wine バージョン" if IS_JA else "Wine version",
                      get_wine_version())
        self.info_row(grp, "Winetricks",
                      "インストール済み" if is_winetricks_installed() else "未インストール"
                      if IS_JA else
                      ("Installed" if is_winetricks_installed() else "Not installed"))

    # ==================================================================
    # プレフィックス管理
    # ==================================================================
    def _build_prefixes(self):
        self.heading("プレフィックス" if IS_JA else "Prefixes")
        self.prefixes_grp = self.group()

        self._populate_prefixes()

        # 新規作成ボタン
        add_grp = self.group()
        row = Adw.ActionRow()
        row.set_title("新しいプレフィックスを作成" if IS_JA
                      else "Create new prefix")
        row.set_subtitle("ゲームごとに独立した Wine 環境を作る" if IS_JA
                         else "Create isolated Wine environment per game")

        btn = Gtk.Button(label="作成" if IS_JA else "Create")
        btn.set_valign(Gtk.Align.CENTER)
        btn.add_css_class("suggested-action")
        btn.connect("clicked", lambda b: self._show_create_prefix_dialog())
        row.add_suffix(btn)
        add_grp.add(row)

    def _populate_prefixes(self):
        for child in list(self.prefixes_grp):
            self.prefixes_grp.remove(child)

        prefixes = get_wine_prefixes()
        if not prefixes:
            row = Adw.ActionRow()
            row.set_title("プレフィックスなし" if IS_JA
                          else "No prefixes")
            row.set_subtitle("「新しいプレフィックスを作成」から追加" if IS_JA
                             else "Use 'Create new prefix' to add")
            self.prefixes_grp.add(row)
            return

        for p in prefixes:
            row = Adw.ActionRow()
            title = p["name"]
            if p["is_default"]:
                title = f"{title} ★"
            row.set_title(title)
            size = get_prefix_size(p["path"])
            subtitle = f"{p['path']} · {size}"
            row.set_subtitle(subtitle)

            # 設定ボタン（winecfg）
            btn_cfg = Gtk.Button(label="設定" if IS_JA else "Config")
            btn_cfg.set_valign(Gtk.Align.CENTER)
            btn_cfg.add_css_class("flat")
            btn_cfg.connect(
                "clicked",
                lambda b, path=p["path"]: self._open_winecfg(path),
            )
            row.add_suffix(btn_cfg)

            # Winetricks ボタン
            btn_wt = Gtk.Button(label="Winetricks")
            btn_wt.set_valign(Gtk.Align.CENTER)
            btn_wt.add_css_class("flat")
            btn_wt.connect(
                "clicked",
                lambda b, path=p["path"]: self._open_winetricks_gui(path),
            )
            row.add_suffix(btn_wt)

            # cmd ボタン
            btn_cmd = Gtk.Button(label="cmd")
            btn_cmd.set_valign(Gtk.Align.CENTER)
            btn_cmd.add_css_class("flat")
            btn_cmd.connect(
                "clicked",
                lambda b, path=p["path"]: self._open_cmd(path),
            )
            row.add_suffix(btn_cmd)

            # 削除ボタン
            if not p["is_default"]:
                btn_del = Gtk.Button(label="削除" if IS_JA else "Delete")
                btn_del.set_valign(Gtk.Align.CENTER)
                btn_del.add_css_class("flat")
                btn_del.add_css_class("destructive-action")
                btn_del.connect(
                    "clicked",
                    lambda b, path=p["path"], name=p["name"]:
                    self._confirm_delete_prefix(path, name),
                )
                row.add_suffix(btn_del)

            self.prefixes_grp.add(row)

    def _open_winecfg(self, prefix_path):
        try:
            env = os.environ.copy()
            env["WINEPREFIX"] = prefix_path
            subprocess.Popen(["winecfg"], env=env)
        except Exception as e:
            self.toast(f"エラー: {e}")

    def _open_winetricks_gui(self, prefix_path):
        """Winetricks の GTK GUI を起動"""
        if not is_winetricks_installed():
            self.toast("Winetricks がインストールされていません" if IS_JA
                       else "Winetricks not installed")
            return
        try:
            env = os.environ.copy()
            env["WINEPREFIX"] = prefix_path
            subprocess.Popen(["winetricks", "--gui"], env=env)
        except Exception as e:
            self.toast(f"エラー: {e}")

    def _open_cmd(self, prefix_path):
        try:
            env = os.environ.copy()
            env["WINEPREFIX"] = prefix_path
            subprocess.Popen(
                ["xfce4-terminal", "-e", "bash", "-c",
                 f"WINEPREFIX='{prefix_path}' wine cmd"],
                env=env,
            )
        except Exception as e:
            self.toast(f"エラー: {e}")

    def _confirm_delete_prefix(self, path, name):
        dlg = Adw.MessageDialog(
            transient_for=self.window,
            heading="プレフィックスを削除" if IS_JA else "Delete prefix",
            body=(f"「{name}」を削除しますか？\n"
                  f"パス: {path}\n\n"
                  "この操作は取り消せません。"
                  if IS_JA else
                  f"Delete prefix '{name}'?\n"
                  f"Path: {path}\n\n"
                  "This cannot be undone."),
        )
        dlg.add_response("cancel", "キャンセル" if IS_JA else "Cancel")
        dlg.add_response("delete", "削除" if IS_JA else "Delete")
        dlg.set_response_appearance("delete",
                                     Adw.ResponseAppearance.DESTRUCTIVE)
        dlg.connect("response",
                    lambda d, r: self._do_delete_prefix(r, path))
        dlg.present()

    def _do_delete_prefix(self, response, path):
        if response != "delete":
            return
        try:
            subprocess.run(["rm", "-rf", path], timeout=30)
            self.toast("削除しました" if IS_JA else "Deleted")
            GLib.timeout_add(500, self._reload)
        except Exception as e:
            self.toast(f"エラー: {e}")

    def _show_create_prefix_dialog(self):
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title("新しいプレフィックス" if IS_JA
                      else "New prefix")
        dlg.set_default_size(480, 480)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("プレフィックス名" if IS_JA else "Prefix name")
        grp.set_description("半角英数字・ハイフン・アンダースコア" if IS_JA
                            else "Lowercase letters, digits, hyphen, underscore")
        page.add(grp)

        name_row = Adw.EntryRow()
        name_row.set_title("名前（例: my-game）" if IS_JA
                           else "Name (e.g. my-game)")
        grp.add(name_row)

        opts_grp = Adw.PreferencesGroup()
        opts_grp.set_title("初期化オプション" if IS_JA
                           else "Initialization options")
        page.add(opts_grp)

        install_cjk = Adw.SwitchRow()
        install_cjk.set_title("CJK フォントを導入" if IS_JA
                              else "Install CJK fonts")
        install_cjk.set_subtitle("日本語ゲームで必要" if IS_JA
                                 else "Required for Japanese games")
        install_cjk.set_active(True)
        opts_grp.add(install_cjk)

        install_vcrun = Adw.SwitchRow()
        install_vcrun.set_title("Visual C++ ランタイム" if IS_JA
                                else "Visual C++ runtime")
        install_vcrun.set_subtitle("多くのゲームで必要" if IS_JA
                                   else "Required by many games")
        install_vcrun.set_active(True)
        opts_grp.add(install_vcrun)

        install_d3dx = Adw.SwitchRow()
        install_d3dx.set_title("DirectX 9" if IS_JA
                               else "DirectX 9")
        install_d3dx.set_subtitle("古いゲーム向け" if IS_JA
                                  else "For older games")
        install_d3dx.set_active(False)
        opts_grp.add(install_d3dx)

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

        ok_btn = Gtk.Button(label="作成" if IS_JA else "Create")
        ok_btn.add_css_class("suggested-action")
        ok_btn.add_css_class("pill")
        ok_btn.connect(
            "clicked",
            lambda b: self._do_create_prefix(
                name_row.get_text().strip(),
                install_cjk.get_active(),
                install_vcrun.get_active(),
                install_d3dx.get_active(),
                dlg,
            ),
        )
        btn_box.append(ok_btn)
        btn_grp.add(btn_box)

        dlg.present()

    def _do_create_prefix(self, name, install_cjk, install_vcrun,
                          install_d3dx, dialog):
        import re
        if not re.match(r"^[a-z0-9][a-z0-9_-]{1,31}$", name):
            self.toast("プレフィックス名は半角英数字・ハイフン・アンダースコア（2文字以上）"
                       if IS_JA else
                       "Name: lowercase letters/digits/hyphen/underscore (2+)")
            return

        ngeos_dir = os.path.expanduser("~/.local/share/ngeos-wine-prefixes")
        prefix_path = os.path.join(ngeos_dir, name)

        if os.path.exists(prefix_path):
            self.toast("既に存在するプレフィックス名です" if IS_JA
                       else "Prefix already exists")
            return

        dialog.close()
        self.toast("プレフィックスを作成しています…" if IS_JA
                   else "Creating prefix…")

        def worker():
            try:
                os.makedirs(ngeos_dir, exist_ok=True)
                os.makedirs(prefix_path, exist_ok=True)
                env = os.environ.copy()
                env["WINEPREFIX"] = prefix_path

                # wineboot で初期化
                subprocess.run(
                    ["wineboot", "-u"],
                    env=env, capture_output=True, timeout=120,
                )

                # Winetricks で初期パッケージ
                verbs = []
                if install_cjk:
                    verbs.append("cjkfonts")
                if install_vcrun:
                    verbs.append("vcrun2019")
                if install_d3dx:
                    verbs.append("d3dx9")

                if verbs and is_winetricks_installed():
                    subprocess.run(
                        ["winetricks", "-q"] + verbs,
                        env=env, capture_output=True, timeout=600,
                    )

                GLib.idle_add(self.toast,
                              f"「{name}」を作成しました" if IS_JA
                              else f"Created '{name}'")
                GLib.idle_add(self._reload)
            except Exception as e:
                GLib.idle_add(self.toast, f"エラー: {e}")

        threading.Thread(target=worker, daemon=True).start()

    # ==================================================================
    # Winetricks GUI 埋め込み（独自UI）
    # ==================================================================
    def _build_winetricks(self):
        self.heading("Winetricks（コンポーネント導入）" if IS_JA
                     else "Winetricks (install components)")

        if not is_winetricks_installed():
            grp = self.group()
            row = Adw.ActionRow()
            row.set_title("Winetricks がインストールされていません" if IS_JA
                          else "Winetricks not installed")
            row.add_prefix(Gtk.Image.new_from_icon_name("dialog-warning-symbolic"))
            grp.add(row)
            return

        grp = self.group()
        grp.set_title("対象プレフィックス" if IS_JA
                      else "Target prefix")

        self.prefix_combo = Adw.ComboRow()
        self.prefix_combo.set_title("インストール先" if IS_JA
                                    else "Install to")
        self._refresh_prefix_combo()
        grp.add(self.prefix_combo)

        # カテゴリ別のチェックボックス
        for cat_name_ja, verbs in WINETRICKS_CATEGORIES:
            cat_grp = self.group()
            cat_grp.set_title(cat_name_ja if IS_JA
                              else cat_name_ja.split("（")[0])

            for verb_id, verb_ja, verb_en in verbs:
                row = Adw.ActionRow()
                row.set_title(verb_ja if IS_JA else verb_en)
                row.set_subtitle(verb_id)

                check = Gtk.CheckButton()
                check.set_valign(Gtk.Align.CENTER)
                check.verb_id = verb_id
                row.add_suffix(check)
                cat_grp.add(row)

        # 実行ボタン
        btn_grp = self.group()
        btn_row = Adw.ActionRow()
        btn_row.set_title("選択したコンポーネントをインストール" if IS_JA
                          else "Install selected components")

        install_btn = Gtk.Button(label="インストール" if IS_JA
                                  else "Install")
        install_btn.set_valign(Gtk.Align.CENTER)
        install_btn.add_css_class("suggested-action")
        install_btn.connect("clicked", lambda b: self._install_selected_verbs())
        btn_row.add_suffix(install_btn)
        btn_grp.add(btn_row)

    def _refresh_prefix_combo(self):
        prefixes = get_wine_prefixes()
        names = [p["name"] for p in prefixes] or ["（なし）" if IS_JA
                                                   else "(none)"]
        self.prefix_combo.set_model(Gtk.StringList.new(names))
        self.prefix_combo.set_selected(0)

    def _install_selected_verbs(self):
        # 選択されたプレフィックス
        prefixes = get_wine_prefixes()
        if not prefixes:
            self.toast("プレフィックスがありません" if IS_JA
                       else "No prefixes available")
            return

        idx = self.prefix_combo.get_selected()
        prefix_path = prefixes[idx]["path"]

        # 選択された verb を収集
        selected_verbs = []

        def collect(widget):
            if isinstance(widget, Adw.ActionRow):
                for child in [widget.get_first_child()]:
                    pass
                # ActionRow 内の CheckButton を探す
                suffix = widget
                while suffix:
                    if isinstance(suffix, Gtk.CheckButton):
                        if suffix.get_active() and hasattr(suffix, "verb_id"):
                            selected_verbs.append(suffix.verb_id)
                    if hasattr(suffix, "get_first_child"):
                        collect_children = suffix.get_first_child()
                        while collect_children:
                            if (isinstance(collect_children, Gtk.CheckButton)
                                and collect_children.get_active()
                                and hasattr(collect_children, "verb_id")):
                                selected_verbs.append(collect_children.verb_id)
                            collect_children = collect_children.get_next_sibling()
                    suffix = None

        # シンプルに: 各カテゴリのActionRowから探す
        selected_verbs = []
        def find_checks(widget):
            if isinstance(widget, Gtk.CheckButton) and hasattr(widget, "verb_id"):
                if widget.get_active():
                    selected_verbs.append(widget.verb_id)
            child = widget.get_first_child()
            while child:
                find_checks(child)
                child = child.get_next_sibling()
        find_checks(self.content)

        if not selected_verbs:
            self.toast("コンポーネントを選択してください" if IS_JA
                       else "Select components first")
            return

        self.toast(f"{len(selected_verbs)} 件をインストールしています…"
                   if IS_JA else f"Installing {len(selected_verbs)} items…")

        def worker():
            try:
                env = os.environ.copy()
                env["WINEPREFIX"] = prefix_path
                cmd = ["winetricks", "-q"] + selected_verbs
                r = subprocess.run(cmd, env=env, capture_output=True,
                                   text=True, timeout=1200)
                if r.returncode == 0:
                    GLib.idle_add(self.toast,
                                  "インストール完了" if IS_JA
                                  else "Installation complete")
                else:
                    err = (r.stderr or r.stdout or "").strip()[:120]
                    GLib.idle_add(self.toast, f"一部失敗: {err}")
            except subprocess.TimeoutExpired:
                GLib.idle_add(self.toast,
                              "タイムアウト（20分）" if IS_JA
                              else "Timeout (20 min)")
            except Exception as e:
                GLib.idle_add(self.toast, f"エラー: {e}")

        threading.Thread(target=worker, daemon=True).start()

    # ==================================================================
    # ツール
    # ==================================================================
    def _build_tools(self):
        self.heading("ユーティリティ" if IS_JA else "Utilities")
        grp = self.group()

        # Wine 設定
        self.action_row(
            grp,
            "Wine 設定（winecfg）を開く" if IS_JA
            else "Open Wine Configuration (winecfg)",
            "デフォルトプレフィックス" if IS_JA
            else "Default prefix",
            lambda: subprocess.Popen(["winecfg"]),
        )

        # Wine cmd
        self.action_row(
            grp,
            "Wine 内 cmd.exe を開く" if IS_JA
            else "Open Wine cmd.exe",
            "Windows コマンドプロンプト" if IS_JA
            else "Windows command prompt",
            lambda: subprocess.Popen(
                ["xfce4-terminal", "-e", "bash", "-c", "wine cmd"]),
        )

        # 日本語フォントセットアップ
        self.action_row(
            grp,
            "日本語フォントをセットアップ" if IS_JA
            else "Setup Japanese fonts",
            "cjkfonts とフォント置換を自動適用" if IS_JA
            else "Apply cjkfonts and font replacements",
            self._run_jp_setup,
        )

        # コンテナ（Distrobox）
        self.action_row(
            grp,
            "コンテナ環境" if IS_JA else "Container environments",
            "Distrobox で Ubuntu / Fedora / Arch 環境" if IS_JA
            else "Distrobox: Ubuntu / Fedora / Arch",
            self._show_container_dialog,
        )

    def _run_jp_setup(self):
        try:
            subprocess.Popen(["/usr/local/bin/ngeos-wine-jp-setup"])
            self.toast("日本語フォントセットアップを実行中…" if IS_JA
                       else "Running Japanese font setup…")
        except Exception as e:
            self.toast(f"エラー: {e}")

    def _show_container_dialog(self):
        dlg = Adw.Window(transient_for=self.window, modal=True)
        dlg.set_title("コンテナ環境" if IS_JA else "Container environments")
        dlg.set_default_size(520, 600)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        dlg.set_content(root)
        root.append(Adw.HeaderBar())

        page = Adw.PreferencesPage()
        page.set_vexpand(True)
        root.append(page)

        grp = Adw.PreferencesGroup()
        grp.set_title("Distrobox コンテナ" if IS_JA
                      else "Distrobox containers")
        page.add(grp)

        containers = self._list_containers()
        if not containers:
            row = Adw.ActionRow()
            row.set_title("コンテナなし" if IS_JA else "No containers")
            grp.add(row)
        else:
            for c in containers:
                row = Adw.ActionRow()
                row.set_title(c["name"])
                row.set_subtitle(c["image"])
                row.add_prefix(Gtk.Image.new_from_icon_name(
                    "utilities-terminal-symbolic"))

                # ターミナルで入る
                enter_btn = Gtk.Button(label="入る" if IS_JA else "Enter")
                enter_btn.set_valign(Gtk.Align.CENTER)
                enter_btn.add_css_class("flat")
                enter_btn.connect(
                    "clicked",
                    lambda b, name=c["name"]:
                    subprocess.Popen(
                        ["xfce4-terminal", "-e", "distrobox", "enter", name]),
                )
                row.add_suffix(enter_btn)

                # 削除
                del_btn = Gtk.Button(label="削除" if IS_JA else "Remove")
                del_btn.set_valign(Gtk.Align.CENTER)
                del_btn.add_css_class("flat")
                del_btn.add_css_class("destructive-action")
                del_btn.connect(
                    "clicked",
                    lambda b, name=c["name"]:
                    self._remove_container(name, dlg),
                )
                row.add_suffix(del_btn)
                grp.add(row)

        # 新規作成
        add_grp = Adw.PreferencesGroup()
        add_grp.set_title("新規作成" if IS_JA else "Create new")
        page.add(add_grp)

        for name, label, image in [
            ("ngeos-ubuntu", "Ubuntu",  "docker.io/library/ubuntu:latest"),
            ("ngeos-fedora", "Fedora",  "registry.fedoraproject.org/fedora:latest"),
            ("ngeos-arch",   "Arch",    "docker.io/library/archlinux:latest"),
        ]:
            row = Adw.ActionRow()
            row.set_title(label)
            row.set_subtitle(image)
            row.add_prefix(Gtk.Image.new_from_icon_name("utilities-terminal-symbolic"))

            create_btn = Gtk.Button(label="作成" if IS_JA else "Create")
            create_btn.set_valign(Gtk.Align.CENTER)
            create_btn.add_css_class("suggested-action")
            create_btn.connect(
                "clicked",
                lambda b, n=name, img=image:
                self._create_container(n, img, dlg),
            )
            row.add_suffix(create_btn)
            add_grp.add(row)

        dlg.present()

    def _list_containers(self):
        out = run("distrobox list 2>/dev/null", "")
        containers = []
        for line in out.splitlines()[1:]:  # ヘッダースキップ
            parts = [p.strip() for p in line.split("|")]
            if len(parts) >= 2 and parts[0]:
                containers.append({
                    "id": parts[0],
                    "name": parts[1],
                    "image": parts[3] if len(parts) > 3 else "",
                })
        return containers

    def _create_container(self, name, image, dialog):
        dialog.close()
        self.toast(f"{name} を作成しています…" if IS_JA
                   else f"Creating {name}…")

        def worker():
            try:
                subprocess.run(
                    ["distrobox", "create", "-i", image, "-n", name, "-Y"],
                    capture_output=True, text=True, timeout=600,
                )
                GLib.idle_add(self.toast,
                              f"{name} を作成しました" if IS_JA
                              else f"Created {name}")
            except Exception as e:
                GLib.idle_add(self.toast, f"エラー: {e}")

        threading.Thread(target=worker, daemon=True).start()

    def _remove_container(self, name, dialog):
        dialog.close()
        try:
            subprocess.Popen(["distrobox", "rm", "--force", name])
            self.toast(f"{name} を削除しています…" if IS_JA
                       else f"Removing {name}…")
        except Exception as e:
            self.toast(f"エラー: {e}")

    # ==================================================================
    def _reload(self):
        try:
            self.window.nav_view.pop()
            self.window._select_group("gaming")
        except Exception:
            pass
        return False
PYEOF

python3 -m py_compile /usr/lib/ngeos/panel/gaming.py || \
    echo "[WARN] gaming.py の構文エラー"

echo "=== 32j-control-panel-gaming.sh done ==="
