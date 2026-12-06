
#!/bin/bash
set -euo pipefail

cat << 'PYEOF' > /usr/local/bin/ngeos-setup-wizard
#!/usr/bin/env python3
import os, sys, re, subprocess, threading, tempfile, unicodedata
import gi
gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
gi.require_version('Gdk', '4.0')
from gi.repository import Gtk, Adw, Gio, GLib, Gdk

sys.path.insert(0, "/usr/lib/ngeos")
from ngeos_ui import IS_JA

MODE = "auto"
for arg in sys.argv[1:]:
    if arg == "--mode=first-boot":
        MODE = "first-boot"
    elif arg == "--mode=version-update":
        MODE = "version-update"

def T(ja, en):
    return ja if IS_JA else en

def get_current_version():
    try:
        with open("/usr/share/ngeos/version", "r") as f:
            for line in f:
                if line.startswith("NGEOS_VERSION="):
                    return line.strip().split("=", 1)[1]
    except Exception:
        pass
    return "0.1.2"

def has_real_users():
    try:
        r = subprocess.run(["getent", "passwd"], capture_output=True, text=True, timeout=3)
        for line in r.stdout.splitlines():
            parts = line.split(":")
            if len(parts) < 3:
                continue
            try:
                uid = int(parts[2])
            except ValueError:
                continue
            if 1000 <= uid < 60000 and parts[0] not in ("setup", "nobody", "nfsnobody"):
                return True
    except Exception:
        pass
    return False

def detect_timezone():
    try:
        with open("/etc/timezone", "r") as f:
            return f.read().strip()
    except Exception:
        pass
    return "Asia/Tokyo"

def suggest_username(fullname):
    if not fullname:
        return ""
    normalized = unicodedata.normalize("NFKD", fullname).encode("ascii", "ignore").decode()
    s = re.sub(r"[^a-z0-9]", "", normalized.lower())[:20]
    if not s:
        return ""
    if not s[0].isalpha():
        s = "user" + s
    return s

def check_network():
    try:
        r = subprocess.run(
            ["nmcli", "-t", "-f", "STATE", "g", "connectivity"],
            capture_output=True, text=True, timeout=3)
        return r.stdout.strip() in ("full", "limited")
    except Exception:
        return False

class StepPage(Gtk.Box):
    def __init__(self, icon_name, title, description, content_widget=None,
                 icon_size=112, auto_focus=True):
        super().__init__(orientation=Gtk.Orientation.VERTICAL, spacing=0)
        self.auto_focus = auto_focus
        self.content_widget = content_widget

        clamp = Adw.Clamp()
        clamp.set_maximum_size(560)
        clamp.set_margin_top(56)
        clamp.set_margin_bottom(24)
        clamp.set_vexpand(True)
        self.append(clamp)

        inner = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(inner)

        icon = Gtk.Image.new_from_icon_name(icon_name)
        icon.set_pixel_size(icon_size)
        icon.set_halign(Gtk.Align.CENTER)
        icon.set_margin_bottom(4)
        icon.add_css_class("ngeos-step-icon")
        inner.append(icon)

        title_label = Gtk.Label()
        title_label.set_markup(
            f"<span size='xx-large' weight='bold'>{GLib.markup_escape_text(title)}</span>")
        title_label.set_halign(Gtk.Align.CENTER)
        title_label.set_justify(Gtk.Justification.CENTER)
        title_label.set_wrap(True)
        inner.append(title_label)

        if description:
            desc_label = Gtk.Label(label=description)
            desc_label.set_halign(Gtk.Align.CENTER)
            desc_label.set_justify(Gtk.Justification.CENTER)
            desc_label.set_wrap(True)
            desc_label.set_max_width_chars(48)
            desc_label.add_css_class("dim-label")
            desc_label.add_css_class("body")
            inner.append(desc_label)

        if content_widget:
            content_widget.set_margin_top(16)
            inner.append(content_widget)

        self.connect("map", self._on_map)

    def _on_map(self, _w):
        if self.auto_focus and self.content_widget:
            GLib.idle_add(self._focus_first, self.content_widget)

    def _focus_first(self, w):
        if isinstance(w, (Adw.EntryRow, Adw.PasswordEntryRow)):
            w.grab_focus()
            return False
        if isinstance(w, (Adw.PreferencesGroup, Adw.PreferencesPage)):
            return False
        child = w.get_first_child()
        while child:
            if not self._focus_first(child):
                return False
            child = child.get_next_sibling()
        return True

class SetupWizard(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title(T("NgeOS セットアップ", "NgeOS Setup"))
        self.set_default_size(980, 760)

        self.version = get_current_version()
        self.needs_user_creation = not has_real_users()
        self.mode = MODE
        if self.mode == "auto":
            self.mode = "first-boot" if self.needs_user_creation else "version-update"

        if self.mode == "first-boot":
            self.fullscreen()

        self.chosen_lang = "ja_JP.UTF-8" if IS_JA else "en_US.UTF-8"
        self.chosen_tz = detect_timezone()
        self.username = ""
        self.fullname = ""
        self.password = ""
        self.is_admin = True
        self.autologin = True
        self.analytics_optin = False
        self._finalizing = False

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)

        header = Adw.HeaderBar()
        header.set_show_end_title_buttons(self.mode != "first-boot")
        self.step_label = Gtk.Label()
        self.step_label.add_css_class("caption")
        self.step_label.add_css_class("dim-label")
        header.pack_start(self.step_label)

        self.dots_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=6)
        self.dots_box.set_valign(Gtk.Align.CENTER)
        header.set_title_widget(self.dots_box)
        root.append(header)

        self.stack = Gtk.Stack()
        self.stack.set_transition_type(Gtk.StackTransitionType.SLIDE_LEFT_RIGHT)
        self.stack.set_transition_duration(280)
        self.stack.set_vexpand(True)
        root.append(self.stack)

        self.page_names = []
        self._build_pages()

        footer = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        footer.set_margin_top(16)
        footer.set_margin_bottom(22)
        footer.set_margin_start(36)
        footer.set_margin_end(36)
        root.append(footer)

        self.back_btn = Gtk.Button(label=T("戻る", "Back"))
        self.back_btn.add_css_class("pill")
        self.back_btn.connect("clicked", lambda b: self._go_back())
        footer.append(self.back_btn)

        spacer = Gtk.Box()
        spacer.set_hexpand(True)
        footer.append(spacer)

        self.next_btn = Gtk.Button(label=T("次へ", "Continue"))
        self.next_btn.add_css_class("suggested-action")
        self.next_btn.add_css_class("pill")
        self.next_btn.set_size_request(140, -1)
        self.next_btn.connect("clicked", lambda b: self._go_next())
        footer.append(self.next_btn)

        kc = Gtk.EventControllerKey()
        kc.connect("key-pressed", self._on_key)
        self.add_controller(kc)

        self._install_css()
        self._update_ui()

    def _build_pages(self):
        if self.mode == "first-boot":
            self._build_first_boot_pages()
        else:
            self._build_version_update_pages()

    def _build_first_boot_pages(self):
        self._add_page("welcome", StepPage(
            "system-software-install-symbolic",
            T("NgeOS へようこそ", "Welcome to NgeOS"),
            T("次世代のイミュータブル OS をセットアップします。\n数分で完了します。",
              "Set up your next-generation immutable OS.\nTakes just a few minutes.")))

        # Language
        lang_page = Adw.PreferencesPage()
        grp = Adw.PreferencesGroup()
        grp.set_title(T("表示言語", "Display Language"))
        self.lang_row = Adw.ComboRow()
        self.lang_row.set_title(T("言語", "Language"))
        self.lang_row.set_model(Gtk.StringList.new([
            "日本語 (Japanese) - ja_JP.UTF-8",
            "English (US) - en_US.UTF-8",
        ]))
        self.lang_row.set_selected(0 if IS_JA else 1)
        grp.add(self.lang_row)
        lang_page.add(grp)
        self._add_page("language", StepPage(
            "preferences-desktop-locale-symbolic",
            T("言語を選択", "Choose Your Language"),
            T("後からコントロールパネルで変更できます。",
              "You can change it later in Control Panel."),
            lang_page))

        # Timezone
        tz_page = Adw.PreferencesPage()
        grp_tz = Adw.PreferencesGroup()
        grp_tz.set_title(T("タイムゾーン", "Timezone"))
        self.tz_row = Adw.ComboRow()
        self.tz_row.set_title(T("地域", "Region"))
        tz_list = [
            "Asia/Tokyo (日本標準時)",
            "UTC",
            "America/New_York (Eastern)",
            "America/Los_Angeles (Pacific)",
            "Europe/London (GMT)",
            "Europe/Berlin (CET)",
        ]
        self.tz_row.set_model(Gtk.StringList.new(tz_list))
        idx = 0
        if self.chosen_tz == "UTC":
            idx = 1
        elif self.chosen_tz.startswith("America/New_York"):
            idx = 2
        elif self.chosen_tz.startswith("America/Los_Angeles"):
            idx = 3
        elif self.chosen_tz.startswith("Europe/London"):
            idx = 4
        elif self.chosen_tz.startswith("Europe/Berlin"):
            idx = 5
        self.tz_row.set_selected(idx)
        grp_tz.add(self.tz_row)
        tz_page.add(grp_tz)
        self._add_page("timezone", StepPage(
            "preferences-system-time-symbolic",
            T("タイムゾーン", "Set Timezone"),
            T("お住まいの地域を選択してください。", "Choose the region you're in."),
            tz_page))

        # Network
        net_page = Adw.PreferencesPage()
        grp_net = Adw.PreferencesGroup()
        connected = check_network()
        status_row = Adw.ActionRow()
        status_row.set_title(T("接続状態", "Connection Status"))
        status_row.set_subtitle(T("オンライン", "Online") if connected else T("オフライン", "Offline"))
        status_row.add_prefix(Gtk.Image.new_from_icon_name(
            "network-wireless-signal-excellent-symbolic" if connected
            else "network-wireless-offline-symbolic"))
        grp_net.add(status_row)

        net_btn_row = Adw.ActionRow()
        net_btn_row.set_title(T("Wi-Fi 設定を開く", "Open Wi-Fi Settings"))
        net_btn_row.set_subtitle(T("ネットワークに接続します", "Connect to a network"))
        net_btn_row.set_activatable(True)
        net_btn_row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
        net_btn_row.connect("activated",
            lambda r: subprocess.Popen(["cosmic-settings", "network"]))
        grp_net.add(net_btn_row)
        net_page.add(grp_net)
        self._add_page("network", StepPage(
            "network-wireless-symbolic",
            T("ネットワークに接続", "Connect to Network"),
            T("セットアップに必須ではありません。後からでも接続できます。",
              "Not required for setup. You can connect later."),
            net_page))

        # Analytics
        an_page = Adw.PreferencesPage()
        grp_an = Adw.PreferencesGroup()
        grp_an.set_title(T("利用状況の共有", "Usage Data"))
        self.analytics_row = Adw.SwitchRow()
        self.analytics_row.set_title(T("匿名の利用統計を送信", "Send anonymous usage statistics"))
        self.analytics_row.set_subtitle(T("NgeOS の改善に役立ちます（任意）",
                                          "Helps improve NgeOS (optional)"))
        self.analytics_row.set_active(False)
        grp_an.add(self.analytics_row)
        an_page.add(grp_an)
        self._add_page("analytics", StepPage(
            "utilities-system-monitor-symbolic",
            T("プライバシー設定", "Privacy"),
            T("既定では送信しません。あなたの選択を尊重します。",
              "Off by default. Your choice is respected."),
            an_page))

        # User creation
        if self.needs_user_creation:
            self._build_user_creation_page()

        # Finish
        finish_page = Adw.PreferencesPage()
        grp_sum = Adw.PreferencesGroup()
        grp_sum.set_title(T("設定内容", "Summary"))
        self.summary_row = Adw.ActionRow()
        self.summary_row.set_title(T("準備が整いました", "Ready to apply"))
        self.summary_row.set_subtitle(T("「完了」でセットアップを実行します。",
                                        "Click Finish to apply settings."))
        grp_sum.add(self.summary_row)
        finish_page.add(grp_sum)
        self._add_page("finish", StepPage(
            "emblem-ok-symbolic",
            T("準備完了", "Ready to Go"),
            T("セットアップを適用して、まもなく再起動します。",
              "Setup will be applied and the system will reboot."),
            finish_page))

    def _build_user_creation_page(self):
        page = Adw.PreferencesPage()

        form = Adw.PreferencesGroup()
        form.set_title(T("アカウント情報", "Account Information"))
        page.add(form)

        self.username_row = Adw.EntryRow()
        self.username_row.set_title(T("ユーザー名（半角英数字）", "Username (letters, digits)"))
        self.username_row.connect("changed", self._on_username_changed)
        form.add(self.username_row)

        self.fullname_row = Adw.EntryRow()
        self.fullname_row.set_title(T("フルネーム（任意）", "Full Name (optional)"))
        self.fullname_row.connect("changed", self._on_fullname_changed)
        form.add(self.fullname_row)

        self.password_row = Adw.PasswordEntryRow()
        self.password_row.set_title(T("パスワード（8文字以上）", "Password (min 8 chars)"))
        self.password_row.connect("changed", self._on_password_changed)
        form.add(self.password_row)

        self.confirm_row = Adw.PasswordEntryRow()
        self.confirm_row.set_title(T("パスワード（確認）", "Confirm Password"))
        self.confirm_row.connect("changed", self._on_password_changed)
        form.add(self.confirm_row)

        self.strength_bar = Gtk.ProgressBar()
        self.strength_bar.set_margin_top(6)
        self.strength_bar.set_margin_start(12)
        self.strength_bar.set_margin_end(12)
        form.add(self.strength_bar)

        self.strength_lbl = Gtk.Label(label="")
        self.strength_lbl.set_margin_start(12)
        self.strength_lbl.set_margin_end(12)
        self.strength_lbl.add_css_class("caption")
        self.strength_lbl.add_css_class("dim-label")
        form.add(self.strength_lbl)

        opts = Adw.PreferencesGroup()
        opts.set_title(T("オプション", "Options"))
        page.add(opts)

        self.admin_row = Adw.SwitchRow()
        self.admin_row.set_title(T("管理者権限を付与", "Administrator privileges"))
        self.admin_row.set_subtitle(T("sudo で管理コマンドを実行可能", "Grant sudo access"))
        self.admin_row.set_active(True)
        opts.add(self.admin_row)

        self.autologin_row = Adw.SwitchRow()
        self.autologin_row.set_title(T("自動ログイン", "Auto login"))
        self.autologin_row.set_subtitle(T("パスワード入力なしで起動", "Log in without password"))
        self.autologin_row.set_active(True)
        opts.add(self.autologin_row)

        self._add_page("user", StepPage(
            "avatar-default-symbolic",
            T("アカウント作成", "Create Your Account"),
            T("初回ログインに使用するアカウントを作成します。",
              "Create the account for your first login."),
            page))

    def _build_version_update_pages(self):
        page = Adw.PreferencesPage()
        grp = Adw.PreferencesGroup()
        grp.set_title(f"NgeOS {self.version} (Genesis)")
        page.add(grp)

        changes = [
            (T("日本語ロケールの完全対応", "Complete Japanese localization"),
             T("全アプリで ja_JP を維持", "ja_JP maintained across all apps")),
            (T("コントロールパネル追加", "Control Panel added"),
             T("全設定を 1 か所に統合", "All settings in one hub")),
            (T("自動更新 ON/OFF スイッチ", "Automatic update toggle"),
             T("rpm-ostree 自動更新を GUI 制御", "GUI control of rpm-ostree auto updates")),
            (T("Wine 日本語入力対応", "Japanese input for Wine"),
             T("cjkfonts 自動導入 + フォント置換", "cjkfonts auto-installed + font replacements")),
            (T("セットアップウィザードの刷新", "Redesigned Setup Wizard"),
             T("Mac 超えのセットアップ体験", "Setup experience beyond Mac")),
        ]
        for title, sub in changes:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.add_prefix(Gtk.Image.new_from_icon_name("emblem-ok-symbolic"))
            grp.add(row)

        self._add_page("whats-new", StepPage(
            "application-x-executable-symbolic",
            T("アップデート完了", "Update Complete"),
            T(f"NgeOS {self.version} へようこそ。主な変更点は以下の通りです。",
              f"Welcome to NgeOS {self.version}. Here are the highlights."),
            page))

        finish_page = Adw.PreferencesPage()
        self._add_page("finish", StepPage(
            "emblem-ok-symbolic",
            T("さあ、始めましょう", "You're All Set"),
            T("最新の NgeOS をお楽しみください。",
              "Enjoy the latest NgeOS."),
            finish_page))

    def _add_page(self, name, widget):
        self.stack.add_named(widget, name)
        self.page_names.append(name)
        dot = Gtk.DrawingArea()
        dot.set_size_request(8, 8)
        dot.add_css_class("ngeos-dot")
        self.dots_box.append(dot)

    def _on_username_changed(self, entry):
        t = entry.get_text()
        if t and not re.match(r"^[a-z][a-z0-9_-]{2,31}$", t):
            entry.add_css_class("error")
        else:
            entry.remove_css_class("error")
        self._update_ui()

    def _on_fullname_changed(self, entry):
        if hasattr(self, "username_row") and not self.username_row.get_text():
            suggestion = suggest_username(entry.get_text())
            if suggestion:
                self.username_row.set_text(suggestion)

    def _on_password_changed(self, entry):
        pw = self.password_row.get_text()
        cf = self.confirm_row.get_text()
        strength, label = 0.0, ""
        if len(pw) >= 8:
            strength, label = 0.3, T("弱い", "Weak")
        if len(pw) >= 12:
            strength, label = 0.6, T("普通", "Medium")
        if len(pw) >= 12 and re.search(r"[A-Z]", pw) and re.search(r"[0-9]", pw):
            strength, label = 0.95, T("強い", "Strong")
        self.strength_bar.set_fraction(strength)
        self.strength_lbl.set_text(label)
        if cf and pw != cf:
            self.confirm_row.add_css_class("error")
        else:
            self.confirm_row.remove_css_class("error")
        self._update_ui()

    def _is_current_valid(self):
        cur = self.stack.get_visible_child_name()
        if cur == "user":
            u = self.username_row.get_text().strip()
            p = self.password_row.get_text()
            c = self.confirm_row.get_text()
            if not re.match(r"^[a-z][a-z0-9_-]{2,31}$", u):
                return False
            if len(p) < 8 or p != c:
                return False
        return True

    def _update_ui(self):
        cur = self.stack.get_visible_child_name()
        idx = self.page_names.index(cur) if cur in self.page_names else 0
        total = len(self.page_names)
        self.step_label.set_text(T(f"ステップ {idx + 1} / {total}", f"Step {idx + 1} of {total}"))
        child = self.dots_box.get_first_child()
        i = 0
        while child:
            if i == idx:
                child.add_css_class("active")
            else:
                child.remove_css_class("active")
            child = child.get_next_sibling()
            i += 1
        self.back_btn.set_visible(idx > 0)
        self.next_btn.set_label(T("完了", "Finish") if idx == total - 1 else T("次へ", "Continue"))
        self.next_btn.set_sensitive(self._is_current_valid())

    def _go_back(self):
        cur = self.stack.get_visible_child_name()
        idx = self.page_names.index(cur)
        if idx > 0:
            self.stack.set_visible_child_name(self.page_names[idx - 1])
            self._update_ui()

    def _go_next(self):
        if self._finalizing or not self._is_current_valid():
            return
        cur = self.stack.get_visible_child_name()
        idx = self.page_names.index(cur)
        total = len(self.page_names)

        if cur == "language":
            self.chosen_lang = ("ja_JP.UTF-8" if self.lang_row.get_selected() == 0 else "en_US.UTF-8")
        elif cur == "timezone":
            items = ["Asia/Tokyo", "UTC", "America/New_York", "America/Los_Angeles", "Europe/London", "Europe/Berlin"]
            self.chosen_tz = items[self.tz_row.get_selected()]
        elif cur == "analytics":
            self.analytics_optin = self.analytics_row.get_active()
        elif cur == "user":
            self.username = self.username_row.get_text().strip()
            self.fullname = self.fullname_row.get_text().strip() or self.username
            self.password = self.password_row.get_text()
            self.is_admin = self.admin_row.get_active()
            self.autologin = self.autologin_row.get_active()

        if idx == total - 1:
            self._finalize()
        else:
            self.stack.set_visible_child_name(self.page_names[idx + 1])
            self._update_ui()

    def _on_key(self, _c, keyval, _kc, state):
        if self._finalizing:
            return False
        if keyval == Gdk.KEY_Return and not (state & Gdk.ModifierType.SHIFT_MASK):
            if isinstance(self.get_focus(), Gtk.Button):
                return False
            self._go_next()
            return True
        if keyval == Gdk.KEY_Escape:
            self._go_back()
            return True
        return False

    def _finalize(self):
        self._finalizing = True
        if self.mode == "first-boot":
            self._finalize_first_boot()
        else:
            self._finalize_version_update()

    def _finalize_first_boot(self):
        self._show_loading(T("セットアップを適用しています…", "Applying setup…"))
        script = self._build_finalize_script()

        def worker():
            try:
                fd, path = tempfile.mkstemp(prefix="ngeos-setup-", suffix=".sh")
                with os.fdopen(fd, "w") as f:
                    f.write(script)
                os.chmod(path, 0o700)
                r = subprocess.run(["sudo", "bash", path], capture_output=True, text=True, timeout=180)
                try:
                    os.unlink(path)
                except Exception:
                    pass
                if r.returncode != 0:
                    GLib.idle_add(self._show_error, r.stderr or r.stdout)
                else:
                    GLib.idle_add(self._show_reboot)
            except Exception as e:
                GLib.idle_add(self._show_error, str(e))

        threading.Thread(target=worker, daemon=True).start()

    def _build_finalize_script(self):
        is_admin = "true" if self.is_admin else "false"
        autologin = "true" if self.autologin else "false"
        analytics = "true" if self.analytics_optin else "false"
        return f"""
set -e
userdel -r setup 2>/dev/null || true
rm -rf /home/setup 2>/dev/null || true
useradd -m -u 1000 -c "{self.fullname}" -s /bin/bash {self.username}
if [ "{is_admin}" = "true" ]; then
    usermod -aG wheel {self.username}
fi
echo "{self.username}:{self.password}" | chpasswd
cat > /etc/locale.conf << 'LEOF'
LANG={self.chosen_lang}
LEOF
ln -sf /usr/share/zoneinfo/{self.chosen_tz} /etc/localtime
echo "{self.chosen_tz}" > /etc/timezone
if [ "{autologin}" = "true" ]; then
    cat > /etc/greetd/config.toml << 'GEOF'
[terminal]
vt = 1

[initial_session]
command = "cosmic-session"
user = "{self.username}"

[default_session]
command = "cosmic-greeter"
user = "greetd"
GEOF
    chmod 0644 /etc/greetd/config.toml
else
    cp /etc/greetd/config.toml.login /etc/greetd/config.toml
fi
mkdir -p "/home/{self.username}/.config/cosmic/com.system76.CosmicBackground/v1"
cat > "/home/{self.username}/.config/cosmic/com.system76.CosmicBackground/v1/all" << 'BGEOF'
(
    output: "all",
    source: Path("/usr/share/backgrounds/ngeos/default.png"),
    filter_by_theme: true,
    rotation_frequency: 300,
    filter_method: Lanczos,
    scaling_mode: Zoom,
    sampling_method: Alphanumeric,
)
BGEOF
mkdir -p "/home/{self.username}/.config/ngeos"
touch "/home/{self.username}/.config/ngeos/version-{self.version}-done"
if [ "{analytics}" = "true" ]; then
    touch "/home/{self.username}/.config/ngeos/analytics-optin"
fi
        # Flatpak サンドボックス用 fontconfig
        mkdir -p "/home/{self.username}/.var/app"
        # 主要な Flatpak アプリの fontconfig ディレクトリを事前作成
        # （アプリ初回起動時に自動生成されるが、先に作っておくと確実）
        for app_id in "org.mozilla.firefox" "com.google.Chrome" "org.gnome.Builder" "com.visualstudio.code"; do
            mkdir -p "/home/{self.username}/.var/app/${app_id}/config/fontconfig"
        done
        # システムの日本語 fontconfig を各アプリにコピー
        if [ -f /etc/fonts/conf.d/99-ngeos-ja.conf ]; then
            for app_id in "org.mozilla.firefox" "com.google.Chrome" "org.gnome.Builder" "com.visualstudio.code"; do
                cp /etc/fonts/conf.d/99-ngeos-ja.conf \
                   "/home/{self.username}/.var/app/${app_id}/config/fontconfig/fonts.conf" 2>/dev/null || true
            done
        fi
chown -R {self.username}:{self.username} "/home/{self.username}/.config"
mkdir -p /var/lib/ngeos
touch /var/lib/ngeos/first-setup-done
echo "{self.version}" > /var/lib/ngeos/setup-version-done
sleep 2
systemctl reboot
"""

    def _finalize_version_update(self):
        try:
            marker_dir = os.path.expanduser("~/.config/ngeos")
            os.makedirs(marker_dir, exist_ok=True)
            with open(os.path.join(marker_dir, f"version-{self.version}-done"), "w") as f:
                f.write("done")
            self.close()
        except Exception as e:
            self._show_error(str(e))

    def _show_loading(self, message):
        page = StepPage("emblem-synchronizing-symbolic", message,
                        T("しばらくお待ちください…", "Please wait…"),
                        auto_focus=False)
        sp = Gtk.Spinner()
        sp.set_size_request(48, 48)
        sp.set_halign(Gtk.Align.CENTER)
        sp.start()
        page.append(sp)
        self.stack.add_named(page, "__loading")
        self.stack.set_visible_child_name("__loading")
        self.back_btn.set_visible(False)
        self.next_btn.set_visible(False)
        self.step_label.set_text("")

    def _show_error(self, msg):
        self._finalizing = False
        dlg = Adw.MessageDialog(
            transient_for=self,
            heading=T("エラーが発生しました", "An error occurred"),
            body=str(msg)[:1500])
        dlg.add_response("close", T("閉じる", "Close"))
        dlg.present()
        self.next_btn.set_visible(True)
        self.next_btn.set_sensitive(True)
        self.back_btn.set_visible(True)
        self._update_ui()

    def _show_reboot(self):
        page = StepPage("system-reboot-symbolic",
                        T("再起動してください", "Please Reboot"),
                        T("セットアップが完了しました。まもなく自動的に再起動します。",
                          "Setup complete. Rebooting shortly."),
                        auto_focus=False)
        self.stack.add_named(page, "__reboot")
        self.stack.set_visible_child_name("__reboot")
        self.back_btn.set_visible(False)
        self.next_btn.set_visible(False)

    def _install_css(self):
        css = Gtk.CssProvider()
        css.load_from_data(b"""
            window { background: transparent; }
            .ngeos-step-icon { color: alpha(currentColor, 0.92); }
            .ngeos-dot {
                border-radius: 999px;
                background: alpha(currentColor, 0.22);
                min-width: 8px; min-height: 8px;
                transition: background 200ms ease, transform 200ms ease;
            }
            .ngeos-dot.active {
                background: @accent_bg_color;
                transform: scale(1.3);
            }
            entry.error, entry.error:focus { color: @destructive_color; }
            button.pill { padding: 8px 22px; min-height: 36px; }
        """)
        Gtk.StyleContext.add_provider_for_display(
            Gdk.Display.get_default(), css,
            Gtk.STYLE_PROVIDER_PRIORITY_APPLICATION)

class SetupApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Setup",
                         flags=Gio.ApplicationFlags.FLAGS_NONE)
    def do_activate(self):
        win = self.props.active_window or SetupWizard(application=self)
        win.present()

if __name__ == "__main__":
    SetupApp().run(None)
PYEOF
chmod +x /usr/local/bin/ngeos-setup-wizard

cat > /usr/share/applications/org.ngeos.Setup.desktop << 'EOF'
[Desktop Entry]
Name=NgeOS Setup
Name[ja]=NgeOS セットアップ
Comment=NgeOS first-boot and version-update wizard
Comment[ja]=NgeOS の初回セットアップ・バージョンアップデートウィザード
Exec=/usr/local/bin/ngeos-setup-wizard
Icon=system-software-install
Terminal=false
Type=Application
NoDisplay=true
Categories=System;
EOF
