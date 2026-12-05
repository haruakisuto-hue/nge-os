#!/bin/bash
set -ouex pipefail

# 1. OSの表示名を NgeOS に設定
sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="NgeOS"/' /usr/lib/os-release
sed -i 's/^NAME=.*/NAME="NgeOS"/' /usr/lib/os-release

# 2. bootc インストール必須ツール ＋ COSMIC デスクトップ環境・GUI開発基盤のインストール
dnf5 install -y \
    bubblewrap \
    greetd \
    cosmic-session \
    cosmic-comp \
    cosmic-panel \
    cosmic-applets \
    cosmic-app-library \
    cosmic-bg \
    cosmic-icon-theme \
    cosmic-launcher \
    cosmic-notifications \
    cosmic-osd \
    cosmic-settings \
    cosmic-settings-daemon \
    cosmic-greeter \
    cosmic-files \
    cosmic-term \
    cosmic-store \
    cosmic-initial-setup \
    kate \
    python3-gobject \
    gtk4 \
    libadwaita \
    xdg-desktop-portal-cosmic \
    gnome-keyring \
    gvfs-smb \
    NetworkManager-wifi \
    iwlwifi-mvm-firmware \
    bluez \
    bluez-tools

# 3. 日本語入力（Mozc）とフォント（Noto Sans JP）の導入
dnf5 install -y \
    fcitx5 \
    fcitx5-mozc \
    fcitx5-configtool \
    google-noto-sans-cjk-jp-fonts

# ロケール（LANG）が日本語（ja_JP）の場合のみ Fcitx5 を自動起動
mkdir -p /etc/xdg/autostart
cat << 'EOF' > /etc/xdg/autostart/ngeos-fcitx5-jp.desktop
[Desktop Entry]
Name=Fcitx5 (Japanese Locale Only)
Exec=sh -c 'case "$LANG" in ja_JP*) exec fcitx5 -d ;; esac'
Type=Application
Categories=System;Utility;
NoDisplay=true
EOF

# 4. Wine（通常版）と winetricks の導入 ＋ .exe 関連付け ＋ Wine設定メニュー登録 ＋ 日本語フォント共有
dnf5 install -y \
    wine \
    wine.i686 \
    winetricks \
    cabextract \
    samba-winbind-clients

# ファイルマネージャーから .exe をダブルクリックで Wine 起動できるようにする
if [ -f /usr/share/doc/wine/wine.desktop ]; then
    cp /usr/share/doc/wine/wine.desktop /usr/share/applications/wine.desktop
elif [ ! -f /usr/share/applications/wine.desktop ]; then
    cat << 'EOF' > /usr/share/applications/wine.desktop
[Desktop Entry]
Name=Wine Windows Program Loader
Exec=wine start /unix %f
Type=Application
MimeType=application/x-ms-dos-executable;application/x-executable;application/x-msdownload;
NoDisplay=true
EOF
fi

# アプリ一覧から直接「Wine 設定（winecfg）」を開けるようにデスクトップエントリを登録
cat << 'EOF' > /usr/share/applications/winecfg.desktop
[Desktop Entry]
Name=Wine Configuration
Name[ja]=Wine 設定
Comment=Configure Wine Windows compatibility environment
Comment[ja]=Windows互換環境（Wine）のバージョンやドライブ・表示設定を行います
Exec=winecfg
Icon=wine
Terminal=false
Type=Application
Categories=Settings;System;Utility;
EOF

update-desktop-database /usr/share/applications || true

# Wine 全体のシステムフォントフォルダに Noto Sans CJK JP を自動検索して共有（リンク切れ防止）
mkdir -p /usr/share/wine/fonts
NOTO_REGULAR=$(find /usr/share/fonts -name "NotoSansCJK*Regular*" | head -n 1)
NOTO_BOLD=$(find /usr/share/fonts -name "NotoSansCJK*Bold*" | head -n 1)
[ -n "$NOTO_REGULAR" ] && ln -sf "$NOTO_REGULAR" "/usr/share/wine/fonts/$(basename "$NOTO_REGULAR")"
[ -n "$NOTO_BOLD" ] && ln -sf "$NOTO_BOLD" "/usr/share/wine/fonts/$(basename "$NOTO_BOLD")"

# MS UI Gothic / メイリオ / ＭＳ ゴシック を Noto Sans CJK JP に自動割り当て
if [ -f /usr/share/wine/wine.inf ]; then
    cat << 'EOF' >> /usr/share/wine/wine.inf

[Fonts]
HKCU,Software\Wine\Fonts\Replacements,"MS UI Gothic",,"Noto Sans CJK JP"
HKCU,Software\Wine\Fonts\Replacements,"MS Gothic",,"Noto Sans CJK JP"
HKCU,Software\Wine\Fonts\Replacements,"ＭＳ ゴシック",,"Noto Sans CJK JP"
HKCU,Software\Wine\Fonts\Replacements,"ＭＳ Ｐゴシック",,"Noto Sans CJK JP"
HKCU,Software\Wine\Fonts\Replacements,"Meiryo",,"Noto Sans CJK JP"
HKCU,Software\Wine\Fonts\Replacements,"メイリオ",,"Noto Sans CJK JP"
EOF
fi

# 5. 無料ウイルス対策ソフト（ClamAV）の導入と定義自動更新の有効化
dnf5 install -y \
    clamav \
    clamav-freshclam

systemctl enable clamav-freshclam.service || true

# 6. コンテナ開発・OS作成基盤（Podman Docker互換 ＋ Distrobox）の整備
dnf5 install -y \
    podman-docker \
    distrobox \
    git

systemctl enable podman.socket || true

# 7. Flathub を完全版（フィルターなし）で有効化（ビルド時ネットワークエラー回避付き）
flatpak remote-add --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo || true
flatpak remote-modify --no-filter --enable flathub || true

# 8. 専用アプリ①：NgeOS Control & Guide（全画面ウェルカム＆統合管理アプリ）の作成
cat << 'EOF' > /usr/local/bin/ngeos-center
#!/usr/bin/env python3
import os
import sys
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio, GLib

IS_FIRST_BOOT = "--first-boot" in sys.argv
IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

class NgeOSCenterWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS ガイド & コントロール" if IS_JA else "NgeOS Control & Guide")
        self.set_default_size(1000, 740)

        if IS_FIRST_BOOT:
            self.fullscreen()

        main_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(main_box)

        header = Adw.HeaderBar()
        main_box.append(header)

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        main_box.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(900)
        clamp.set_margin_top(28)
        clamp.set_margin_bottom(36)
        clamp.set_margin_start(24)
        clamp.set_margin_end(24)
        scrolled.set_child(clamp)

        content_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=22)
        clamp.set_child(content_box)

        # タイトル
        title_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
        title_label = Gtk.Label()
        title_label.set_markup(
            "<span size='xx-large' weight='bold'>NgeOS へようこそ！</span>"
            if IS_JA else
            "<span size='xx-large' weight='bold'>Welcome to NgeOS!</span>"
        )
        title_label.set_halign(Gtk.Align.START)
        title_box.append(title_label)

        sub_label = Gtk.Label(
            label="次世代のイミュータブルOS — クイック操作と基本ガイド"
            if IS_JA else
            "Next-generation Immutable OS — Quick Actions & Essential Guide"
        )
        sub_label.add_css_class("dim-label")
        sub_label.set_halign(Gtk.Align.START)
        title_box.append(sub_label)
        content_box.append(title_box)

        # クイックアクション（各種ツール・設定へのショートカット）
        actions_group = Adw.PreferencesGroup()
        actions_group.set_title("クイックツール & システム操作" if IS_JA else "Quick Tools & System Actions")
        content_box.append(actions_group)

        actions = [
            (
                "COSMIC ストアを開く" if IS_JA else "Open COSMIC Store",
                "コマンド不要でアプリやSteamを検索・インストール" if IS_JA else "Search and install apps or Steam without commands",
                "system-software-install-symbolic",
                lambda: subprocess.Popen(["cosmic-store"])
            ),
            (
                "Debian アプリストア（Synaptic）を開く" if IS_JA else "Open Debian App Store (Synaptic)",
                "カテゴリ絞り込みや検索でDebianのaptアプリをGUI導入・自動メニュー登録" if IS_JA else "Browse, filter, and install Debian apt packages via GUI",
                "package-x-generic-symbolic",
                lambda: subprocess.Popen(["/usr/local/bin/ngeos-debian-store"])
            ),
            (
                "COSMIC システム設定を開く" if IS_JA else "Open System Settings",
                "Wi-Fi・Bluetooth・ディスプレイ・外観などのシステム設定" if IS_JA else "Configure Wi-Fi, Bluetooth, Display, and Appearance",
                "preferences-system-symbolic",
                lambda: subprocess.Popen(["cosmic-settings"])
            ),
            (
                "ダウンロードフォルダをウイルススキャン（ClamAV）" if IS_JA else "Scan Downloads Folder (ClamAV)",
                "入手したexeファイル等のマルウェアチェックを実行" if IS_JA else "Check downloaded exe files for malware",
                "security-high-symbolic",
                lambda: subprocess.Popen(["cosmic-term", "-e", "bash", "-c", "echo '=== ClamAV スキャン開始 ==='; clamscan -r -i ~/Downloads; echo ''; read -p 'Enterキーで閉じます...'"])
            ),
        ]

        for act_title, act_sub, icon_name, callback in actions:
            row = Adw.ActionRow()
            row.set_title(act_title)
            row.set_subtitle(act_sub)
            row.set_activatable(True)

            icon = Gtk.Image.new_from_icon_name(icon_name)
            row.add_prefix(icon)

            arrow = Gtk.Image.new_from_icon_name("go-next-symbolic")
            row.add_suffix(arrow)
            row.connect("activated", lambda r, cb=callback: cb())
            actions_group.add(row)

        # ガイドカード群
        guides_group = Adw.PreferencesGroup()
        guides_group.set_title("NgeOS 基本ガイド・免責事項" if IS_JA else "NgeOS Essential Guide & Disclaimer")
        content_box.append(guides_group)

        cards = [
            (
                "■ アプリの追加（コマンド不要）",
                "ソフトウェアをインストールするときにコマンドを打つ必要はありません。\nストアを開いて自分好みのアプリを入れましょう。また、Debian アプリストア（Synaptic）からのカテゴリ検索や、ネットから落とした .deb ファイルのダブルクリック導入にも対応しています。"
            ),
            (
                "■ いままでのアプリを使いたいですか？（Windows .exe）",
                "exeはあまりおすすめしませんが、どうしても使いたければネットから落としてきたexeファイルの一部を実行できます。ただし文字入力などに癖が残ることがあります。\nランナーやwineを追加でインストールする必要は多くの人にとっては必要ありません。exeファイルを普段使ってるPCのように実行するだけです。\n注意：リアルタイム監視型のセキュリティソフトは導入されていないため、ウイルスがexeファイルから混入する可能性があります。なるべく怪しいファイルは開かないようにしてください（上の「ウイルススキャン」で事前チェックが可能です）。"
            ),
            (
                "■ ネイティブのみのアプリの実行・OS開発",
                "docker内でコンソールを立ち上げて実行できます。コンテナ設定からOSの作成ができます。"
            ),
            (
                "■ ゲームが遊びたいですか？",
                "ストアにはsteamも存在しているためwindows用の一部のゲームをそのままプレイすることができます。"
            ),
            (
                "■ 圧倒的な堅牢性と安全性（イミュータブル構造）",
                "本OSを破壊することは本当に難しいです。外部のPCからなにかファイルをいじる、またはこのPCを物理的に破壊しない限り壊すことはできません。"
            ),
            (
                "■ 免責事項",
                "debファイルや外部パッケージなどをインストールした場合のデータの損害については一切責任を問いません。また、OSやアプリのアップデート時の不具合についても一切責任を取りません。"
            ),
        ] if IS_JA else [
            (
                "■ Installing Apps (No Commands Needed)",
                "You don't need to type commands to install software.\nOpen the Store and install your favorite apps. You can also browse Debian apt packages via Synaptic or double-click downloaded .deb files."
            ),
            (
                "■ Want to use your existing apps? (Windows .exe)",
                "Running .exe files is generally not recommended, but if you really need to, you can run some exe files downloaded from the web. However, some quirks may remain, such as with text input.\nFor most people, there is no need to install additional runners or Wine. Just run exe files like on a regular PC.\nNote: Real-time antivirus protection is not active, so viruses could enter through exe files. Avoid opening suspicious files."
            ),
            (
                "■ Running Native-Only Apps & Building OS",
                "You can launch a console inside Docker to run native Linux apps, and build custom OS images from container configurations."
            ),
            (
                "■ Want to play games?",
                "Steam is also available in the Store, allowing you to play many Windows games directly."
            ),
            (
                "■ Rock-Solid Reliability (Immutable Design)",
                "Breaking this OS is truly difficult. Unless files are modified from an external PC or the hardware is physically damaged, the system cannot be broken."
            ),
            (
                "■ Disclaimer",
                "We assume no responsibility for any data loss or damage resulting from installing .deb files or external packages, nor for any issues caused during system or application updates."
            ),
        ]

        for c_title, c_body in cards:
            card_box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
            card_box.add_css_class("card")
            card_box.set_margin_bottom(12)

            inner = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=6)
            inner.set_margin_top(14)
            inner.set_margin_bottom(14)
            inner.set_margin_start(18)
            inner.set_margin_end(18)
            card_box.append(inner)

            lbl_t = Gtk.Label()
            lbl_t.set_markup(f"<span size='large' weight='bold'>{GLib.markup_escape_text(c_title)}</span>")
            lbl_t.set_halign(Gtk.Align.START)
            lbl_t.set_wrap(True)
            inner.append(lbl_t)

            lbl_b = Gtk.Label(label=c_body)
            lbl_b.set_halign(Gtk.Align.START)
            lbl_b.set_wrap(True)
            lbl_b.set_xalign(0.0)
            inner.append(lbl_b)

            guides_group.add(card_box)

        # 下部エリア（初回起動時のみの注記 ＋ 閉じるボタン）
        footer_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        footer_box.set_margin_top(8)
        content_box.append(footer_box)

        if IS_FIRST_BOOT:
            note_label = Gtk.Label(
                label="※この画面は初回起動時のみ表示されます（次回以降はアプリ一覧の「NgeOS ガイド & コントロール」からいつでも開けます）"
                if IS_JA else
                "* This screen is shown only on first boot (you can reopen it anytime from 'NgeOS Control & Guide' in the app menu)."
            )
            note_label.add_css_class("dim-label")
            note_label.set_wrap(True)
            note_label.set_halign(Gtk.Align.START)
            note_label.set_hexpand(True)
            footer_box.append(note_label)
        else:
            spacer = Gtk.Box()
            spacer.set_hexpand(True)
            footer_box.append(spacer)

        btn_close = Gtk.Button(label="デスクトップへ進む" if IS_JA else "Continue to Desktop")
        btn_close.add_css_class("suggested-action")
        btn_close.add_css_class("pill")
        btn_close.connect("clicked", lambda b: self.close())
        footer_box.append(btn_close)

class NgeOSCenterApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.ControlCenter", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window
        if not win:
            win = NgeOSCenterWindow(application=self)
        win.present()

if __name__ == "__main__":
    app = NgeOSCenterApp()
    app.run(None)
EOF

chmod +x /usr/local/bin/ngeos-center

# アプリケーション一覧からいつでも起動できるように .desktop ファイルを登録
cat << 'EOF' > /usr/share/applications/org.ngeos.ControlCenter.desktop
[Desktop Entry]
Name=NgeOS Control & Guide
Name[ja]=NgeOS ガイド & コントロール
Comment=NgeOS setup guide, Debian store, and security tools
Comment[ja]=NgeOSの使い方ガイド・Debianストア・ウイルススキャン統合ツール
Exec=/usr/local/bin/ngeos-center
Icon=preferences-system
Terminal=false
Type=Application
Categories=System;Settings;Utility;
EOF

# 9. 専用アプリ②：Debian アプリストア（Synaptic GUI 起動＆自動アプリ登録ラッパー）
cat << 'EOF' > /usr/local/bin/ngeos-debian-store
#!/bin/bash
cosmic-term -e bash -c '
echo "===================================================="
echo "  NgeOS Debian アプリストア (Synaptic)"
echo "===================================================="
echo ""
if ! distrobox list | grep -q "ngeos-deb"; then
    echo "初回セットアップ：Debian 環境と Synaptic を構築しています（数分かかります）..."
    distrobox create -i debian:latest -n ngeos-deb -Y
    distrobox enter ngeos-deb -- sudo apt-get update
    distrobox enter ngeos-deb -- sudo apt-get install -y synaptic fonts-noto-cjk
fi

echo "Synaptic パッケージマネージャを起動しています..."
echo "※アプリをインストール後、Synaptic を閉じると自動的にデスクトップのアプリ一覧へ登録されます。"
distrobox enter ngeos-deb -- sudo synaptic

echo ""
echo "新しく追加されたアプリをデスクトップ一覧へ同期しています..."
distrobox enter ngeos-deb -- bash -c '\''
    for app in /usr/share/applications/*.desktop; do
        [ -e "$app" ] || continue
        base="$(basename "$app" .desktop)"
        [ "$base" = "synaptic" ] && continue
        distrobox-export --app "$base" 2>/dev/null || true
    done
'\''
echo "同期が完了しました！"
sleep 2
'
EOF

chmod +x /usr/local/bin/ngeos-debian-store

cat << 'EOF' > /usr/share/applications/org.ngeos.DebianStore.desktop
[Desktop Entry]
Name=Debian App Store (Synaptic)
Name[ja]=Debian アプリストア (Synaptic)
Comment=Browse and install Debian apt packages via GUI
Comment[ja]=カテゴリ絞り込みや検索でDebianのaptアプリをGUI導入・自動登録します
Exec=/usr/local/bin/ngeos-debian-store
Icon=system-software-install
Terminal=false
Type=Application
Categories=System;PackageManager;
EOF

# 10. 専用アプリ③：NgeOS DEB Installer（.deb ダブルクリック自動導入ツール）
cat << 'EOF' > /usr/local/bin/ngeos-deb-installer
#!/bin/bash
DEB_FILE="$(realpath "$1")"
if [ ! -f "$DEB_FILE" ]; then
    exit 1
fi

cosmic-term -e bash -c '
DEB_PATH="$1"
DEB_NAME="$(basename "$DEB_PATH")"
echo "===================================================="
echo "  NgeOS DEB パッケージインストーラー"
echo "  対象ファイル: $DEB_NAME"
echo "===================================================="
echo ""
echo "1. 隔離コンテナ環境（ngeos-deb）を確認しています..."
if ! distrobox list | grep -q "ngeos-deb"; then
    echo "初回のみ Debian コンテナを作成します（数分かかります）..."
    distrobox create -i debian:latest -n ngeos-deb -Y
    distrobox enter ngeos-deb -- sudo apt-get update
    distrobox enter ngeos-deb -- sudo apt-get install -y synaptic fonts-noto-cjk
fi

echo ""
echo "2. パッケージをインストールしています..."
distrobox enter ngeos-deb -- sudo apt-get update
distrobox enter ngeos-deb -- sudo apt-get install -y "$DEB_PATH"

echo ""
echo "3. デスクトップのアプリ一覧へアイコンを登録しています..."
distrobox enter ngeos-deb -- bash -c '\''
    for app in /usr/share/applications/*.desktop; do
        [ -e "$app" ] || continue
        base="$(basename "$app" .desktop)"
        [ "$base" = "synaptic" ] && continue
        distrobox-export --app "$base" 2>/dev/null || true
    done
'\''

echo ""
echo "完了しました！アプリランチャーから起動できます。"
read -p "Enterキーを押してウィンドウを閉じます..."
' _ "$DEB_FILE"
EOF

chmod +x /usr/local/bin/ngeos-deb-installer

cat << 'EOF' > /usr/share/applications/ngeos-deb-installer.desktop
[Desktop Entry]
Name=NgeOS DEB Package Installer
Name[ja]=NgeOS DEB インストーラー
Comment=Install Debian (.deb) packages automatically via container
Exec=/usr/local/bin/ngeos-deb-installer %f
Icon=package-x-generic
Terminal=false
Type=Application
MimeType=application/vnd.debian.binary-package;application/x-deb;
NoDisplay=true
EOF

update-desktop-database /usr/share/applications || true

# 11. 初回ログイン時に COSMIC 初期設定ウィザード → NgeOS 全画面ウェルカムを連続実行
cat << 'EOF' > /usr/local/bin/ngeos-first-boot
#!/bin/bash
DONE_FLAG="$HOME/.config/ngeos-first-boot-done"
if [ -f "$DONE_FLAG" ]; then
    exit 0
fi

mkdir -p "$HOME/.config"
touch "$DONE_FLAG"
# NgeOS 公式デフォルト壁紙が存在する場合は初期設定として適用
if [ -f /usr/share/backgrounds/ngeos/default.jpg ]; then
    mkdir -p "$HOME/.config/cosmic/com.system76.CosmicBackground/v1"
    cat << 'BG_EOF' > "$HOME/.config/cosmic/com.system76.CosmicBackground/v1/all"
(
    output: "all",
    source: Path("/usr/share/backgrounds/ngeos/default.png"),
    filter_by_theme: true,
    rotation_frequency: 300,
    filter_method: Lanczos,
    scaling_mode: Zoom,
    sampling_method: Alphanumeric,
)
BG_EOF
fi

# Flathub の確実な有効化（ビルド時にオフラインだった場合の保険）
flatpak remote-add --user --if-not-exists flathub https://dl.flathub.org/repo/flathub.flatpakrepo 2>/dev/null || true

cosmic-initial-setup
/usr/local/bin/ngeos-center --first-boot
EOF

chmod +x /usr/local/bin/ngeos-first-boot

cat << 'EOF' > /etc/xdg/autostart/ngeos-welcome.desktop
[Desktop Entry]
Name=NgeOS Welcome
Exec=/usr/local/bin/ngeos-first-boot
Type=Application
X-COSMIC-OnlyShowIn=COSMIC
EOF
# 12. 初回起動時にユーザーが未作成なら cosmic-initial-setup（OOBE）をログイン画面より先に起動
cat << 'EOF' > /etc/systemd/system/ngeos-oobe.service
[Unit]
Description=NgeOS Out-Of-Box Experience (User Creation Setup)
Before=greetd.service cosmic-greeter.service
ConditionFirstBoot=yes

[Service]
Type=oneshot
ExecStart=/usr/bin/cosmic-initial-setup --oem
RemainAfterExit=yes

[Install]
WantedBy=graphical.target
EOF

systemctl enable ngeos-oobe.service || true
systemctl enable cosmic-greeter.service || systemctl enable greetd.service
systemctl enable bluetooth.service || true
systemctl enable bootc-fetch-apply-updates.timer || true
systemctl set-default graphical.target

# 12. COSMIC のログイン画面・Bluetooth・自動更新タイマー・グラフィカル起動を有効化
# 13. 起動高速化とイメージの軽量化
systemctl disable NetworkManager-wait-online.service || true
rm -rf /usr/share/doc/* /usr/share/man/*
dnf5 clean all
# ==============================================================================
# 新機能群（既存処理 #1〜#13 の末尾にそのまま追記可能）
# ==============================================================================

# 14. 専用アプリ④：NgeOS システム更新＆ロールバック管理（bootc GUI）
cat << 'EOF' > /usr/local/bin/ngeos-system-manager
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

def run_in_term(cmd_str):
    subprocess.Popen([
        "cosmic-term", "-e", "bash", "-c",
        f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"
    ])

class SystemManagerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS システム更新 & 状態管理" if IS_JA else "NgeOS System & bootc Manager")
        self.set_default_size(760, 540)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(24)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        clamp.set_child(box)

        grp_ops = Adw.PreferencesGroup()
        grp_ops.set_title("bootc システム操作" if IS_JA else "bootc System Operations")
        box.append(grp_ops)

        items = [
            (
                "現在のブートイメージ状態を表示" if IS_JA else "Show Current bootc Status",
                "適用中のイメージ・ステージング状態を確認します" if IS_JA else "Inspect active and staged bootc image status",
                "dialog-information-symbolic",
                "bootc status"
            ),
            (
                "システムのアップデートを取得・適用" if IS_JA else "Fetch & Apply System Updates",
                "新しいイメージを取得します（次回再起動で反映）" if IS_JA else "Download and stage system updates for next reboot",
                "software-update-available-symbolic",
                "pkexec bootc upgrade"
            ),
            (
                "ロールバック手順・履歴の確認" if IS_JA else "Rollback Information & Status",
                "アップデート後に不具合が出た場合の戻し方を確認します" if IS_JA else "Check how to revert to the previous deployment if needed",
                "edit-undo-symbolic",
                "bootc status; echo '--- ロールバック方法 ---'; echo '必要に応じて sudo bootc rollback を実行し、再起動してください。'"
            ),
            (
                "Flatpak アプリを一括更新" if IS_JA else "Update All Flatpak Apps",
                "Flathub 等からインストールしたアプリを最新化します" if IS_JA else "Update all installed Flatpak applications",
                "system-software-update-symbolic",
                "flatpak update -y"
            ),
        ]

        for title, sub, icon_name, cmd in items:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, c=cmd: run_in_term(c))
            grp_ops.add(row)

class SystemManagerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.SystemManager", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or SystemManagerWindow(application=self)
        win.present()

if __name__ == "__main__":
    SystemManagerApp().run(None)
EOF

chmod +x /usr/local/bin/ngeos-system-manager

cat << 'EOF' > /usr/share/applications/org.ngeos.SystemManager.desktop
[Desktop Entry]
Name=NgeOS System & Update Manager
Name[ja]=NgeOS システム更新 & 状態管理
Comment=Check bootc status, apply system updates, and update Flatpaks
Comment[ja]=bootcイメージの状態確認・システム更新・Flatpak一括更新を行います
Exec=/usr/local/bin/ngeos-system-manager
Icon=system-software-update
Terminal=false
Type=Application
Categories=System;Settings;
EOF

# 15. 専用アプリ⑤：NgeOS Wine プレフィックス管理ツール
cat << 'EOF' > /usr/local/bin/ngeos-wine-manager
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")
BASE_DIR = os.path.expanduser("~/.local/share/ngeos-wine-prefixes")

def launch_term(cmd):
    subprocess.Popen([
        "cosmic-term", "-e", "bash", "-c",
        f"{cmd}; echo ''; read -p 'Enterキーで閉じます...'"
    ])

class WineManagerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS Wine プレフィックス管理" if IS_JA else "NgeOS Wine Prefix Manager")
        self.set_default_size(760, 560)
        os.makedirs(BASE_DIR, exist_ok=True)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(24)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        clamp.set_child(box)

        self.entry_name = Adw.EntryRow()
        self.entry_name.set_title("プレフィックス名（例: default, jp-app, game）" if IS_JA else "Prefix Name (e.g. default, jp-app, game)")
        self.entry_name.set_text("default")
        grp_input = Adw.PreferencesGroup()
        grp_input.set_title("対象プレフィックス指定" if IS_JA else "Target Prefix")
        grp_input.add(self.entry_name)
        box.append(grp_input)

        grp_act = Adw.PreferencesGroup()
        grp_act.set_title("Wine 操作メニュー" if IS_JA else "Wine Actions")
        box.append(grp_act)

        actions = [
            (
                "プレフィックス初期化・作成" if IS_JA else "Initialize / Create Prefix",
                "指定した名前の Wine 環境を作成します" if IS_JA else "Create or initialize the selected Wine prefix",
                "folder-new-symbolic",
                lambda p: f"mkdir -p '{p}' && WINEPREFIX='{p}' wineboot -u"
            ),
            (
                "Wine 設定（winecfg）を開く" if IS_JA else "Open Wine Configuration (winecfg)",
                "Windows バージョンや画面 DPI などを設定します" if IS_JA else "Configure Windows version, drives, and graphics",
                "preferences-system-symbolic",
                lambda p: f"mkdir -p '{p}' && WINEPREFIX='{p}' winecfg"
            ),
            (
                "Winetricks を開く" if IS_JA else "Open Winetricks",
                "ランタイムやフォント・コンポーネントを追加します" if IS_JA else "Install Windows runtimes, fonts, or components",
                "system-software-install-symbolic",
                lambda p: f"mkdir -p '{p}' && WINEPREFIX='{p}' winetricks"
            ),
            (
                "プレフィックスをバックアップ（tar.zst）" if IS_JA else "Backup Prefix (tar.zst)",
                "ホームの Backups/wine フォルダへ保存します" if IS_JA else "Save archive under ~/Backups/wine",
                "document-save-symbolic",
                lambda p, n="": f"mkdir -p ~/Backups/wine && tar --zstd -cf ~/Backups/wine/$(basename '{p}')-$(date +%Y%m%d-%H%M%S).tar.zst -C '{p}' ."
            ),
        ]

        for title, sub, icon_name, cmd_fn in actions:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", self._on_action, cmd_fn)
            grp_act.add(row)

    def _on_action(self, row, cmd_fn):
        raw = self.entry_name.get_text().strip() or "default"
        safe = "".join(c for c in raw if c.isalnum() or c in ("-", "_")) or "default"
        prefix_path = os.path.join(BASE_DIR, safe)
        launch_term(cmd_fn(prefix_path))

class WineManagerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.WineManager", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or WineManagerWindow(application=self)
        win.present()

if __name__ == "__main__":
    WineManagerApp().run(None)
EOF

chmod +x /usr/local/bin/ngeos-wine-manager

cat << 'EOF' > /usr/share/applications/org.ngeos.WineManager.desktop
[Desktop Entry]
Name=NgeOS Wine Prefix Manager
Name[ja]=NgeOS Wine プレフィックス管理
Comment=Manage Wine prefixes, winecfg, winetricks, and backups
Comment[ja]=用途別Wineプレフィックスの作成・設定・バックアップを行います
Exec=/usr/local/bin/ngeos-wine-manager
Icon=wine
Terminal=false
Type=Application
Categories=System;Utility;
EOF

# 16. 専用アプリ⑥：NgeOS システム診断ツール（ngeos-doctor）
cat << 'EOF' > /usr/local/bin/ngeos-doctor
#!/bin/bash
cosmic-term -e bash -c '
echo "===================================================="
echo "  NgeOS システム診断レポート"
echo "===================================================="
echo ""
echo "[1] OS / カーネル情報"
cat /etc/os-release | grep -E "^(NAME|PRETTY_NAME|VERSION_ID)=" || true
uname -r
echo ""
echo "[2] メモリ & ディスク空き容量"
free -h | head -n 2
df -h / /var /home 2>/dev/null | awk "NR==1 || /\/$/ || /\/var$/ || /\/home$/"
echo ""
echo "[3] ネットワーク疎通確認"
if ping -c 1 -W 2 1.1.1.1 >/dev/null 2>&1; then
    echo "  インターネット接続: OK"
else
    echo "  インターネット接続: 確認不可（オフラインまたは制限環境）"
fi
echo ""
echo "[4] Flatpak / Podman / Distrobox / ClamAV 状態"
echo "  Flatpak remotes: $(flatpak remotes 2>/dev/null | tr "\n" " " | xargs)"
systemctl is-active podman.socket >/dev/null 2>&1 && echo "  podman.socket: active" || echo "  podman.socket: inactive"
systemctl is-active clamav-freshclam.service >/dev/null 2>&1 && echo "  clamav-freshclam: active" || echo "  clamav-freshclam: inactive"
echo "  Distrobox containers: $(distrobox list --no-color 2>/dev/null | tail -n +2 | awk -F"|" "{print \$2}" | xargs)"
echo ""
read -p "Enterキーを押して閉じます..."
'
EOF

chmod +x /usr/local/bin/ngeos-doctor

cat << 'EOF' > /usr/share/applications/org.ngeos.Doctor.desktop
[Desktop Entry]
Name=NgeOS System Doctor
Name[ja]=NgeOS システム診断
Comment=Run health and environment diagnostics for NgeOS
Comment[ja]=ネットワーク・ストレージ・コンテナ・セキュリティの状態を診断します
Exec=/usr/local/bin/ngeos-doctor
Icon=utilities-system-monitor
Terminal=false
Type=Application
Categories=System;Utility;
EOF

# 17. ClamAV 定期スキャン（毎日1回・ログ保存）の systemd サービス＆タイマー追加
cat << 'EOF' > /usr/local/bin/ngeos-scheduled-scan
#!/bin/bash
LOG_DIR="/var/log/ngeos-clamav"
mkdir -p "$LOG_DIR"
LOG_FILE="$LOG_DIR/scan-$(date +%Y%m%d).log"
{
    echo "=== NgeOS Scheduled ClamAV Scan ($(date)) ==="
    clamscan -r -i /home --exclude-dir='^/home/[^/]+/\.cache' || true
} >> "$LOG_FILE" 2>&1
# 30日以上前のログを削除
find "$LOG_DIR" -name "scan-*.log" -mtime +30 -delete 2>/dev/null || true
EOF

chmod +x /usr/local/bin/ngeos-scheduled-scan

cat << 'EOF' > /etc/systemd/system/ngeos-clamscan.service
[Unit]
Description=NgeOS Scheduled ClamAV Home Scan
After=network-online.target

[Service]
Type=oneshot
ExecStart=/usr/local/bin/ngeos-scheduled-scan
EOF

cat << 'EOF' > /etc/systemd/system/ngeos-clamscan.timer
[Unit]
Description=Run NgeOS ClamAV Scan Daily

[Timer]
OnCalendar=daily
RandomizedDelaySec=30m
Persistent=true

[Install]
WantedBy=timers.target
EOF

systemctl enable ngeos-clamscan.timer || true

# 18. Distrobox 開発／検証環境プリセット作成ツール（ngeos-box-setup）
cat << 'EOF' > /usr/local/bin/ngeos-box-setup
#!/bin/bash
cosmic-term -e bash -c '
echo "===================================================="
echo "  NgeOS Distrobox 環境プリセット作成ツール"
echo "===================================================="
echo "1) Ubuntu LTS (ngeos-ubuntu)"
echo "2) Fedora (ngeos-fedora)"
echo "3) Arch Linux (ngeos-arch)"
echo "4) 既存コンテナ一覧を表示"
echo "0) 終了"
echo ""
read -p "番号を選択してください: " choice

case "$choice" in
    1)
        distrobox create -i docker.io/library/ubuntu:latest -n ngeos-ubuntu -Y
        ;;
    2)
        distrobox create -i registry.fedoraproject.org/fedora:latest -n ngeos-fedora -Y
        ;;
    3)
        distrobox create -i docker.io/library/archlinux:latest -n ngeos-arch -Y
        ;;
    4)
        distrobox list
        ;;
    *)
        exit 0
        ;;
esac
echo ""
read -p "Enterキーを押して閉じます..."
'
EOF

chmod +x /usr/local/bin/ngeos-box-setup

cat << 'EOF' > /usr/share/applications/org.ngeos.BoxSetup.desktop
[Desktop Entry]
Name=NgeOS Distrobox Presets
Name[ja]=NgeOS コンテナ環境作成
Comment=Create Ubuntu, Fedora, or Arch Distrobox environments
Comment[ja]=Ubuntu・Fedora・Arch などの開発/検証コンテナを簡単に作成します
Exec=/usr/local/bin/ngeos-box-setup
Icon=utilities-terminal
Terminal=false
Type=Application
Categories=Development;System;
EOF

# 19. NgeOS 統合ハブ Pro（既存 ngeos-center を変更せずに新機能へ一括アクセス）
cat << 'EOF' > /usr/local/bin/ngeos-center-pro
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

class NgeOSProWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS 統合ハブ Pro" if IS_JA else "NgeOS Control Hub Pro")
        self.set_default_size(820, 600)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(760)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(24)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        clamp.set_child(box)

        grp = Adw.PreferencesGroup()
        grp.set_title("NgeOS 拡張ツール一覧" if IS_JA else "NgeOS Extended Tools")
        box.append(grp)

        tools = [
            (
                "基本ガイド & コントロール (ngeos-center)" if IS_JA else "Basic Guide & Control (ngeos-center)",
                "従来のウェルカム画面・基本ガイドを開きます" if IS_JA else "Open the standard NgeOS guide and control center",
                "help-about-symbolic",
                ["/usr/local/bin/ngeos-center"]
            ),
            (
                "システム更新 & 状態管理" if IS_JA else "System & bootc Manager",
                "bootc の状態確認・システム更新・Flatpak 一括更新" if IS_JA else "Check bootc status, apply updates, and update Flatpaks",
                "system-software-update-symbolic",
                ["/usr/local/bin/ngeos-system-manager"]
            ),
            (
                "Wine プレフィックス管理" if IS_JA else "Wine Prefix Manager",
                "用途別 Wine 環境の作成・winecfg・winetricks・バックアップ" if IS_JA else "Manage Wine prefixes, winecfg, winetricks, and backups",
                "application-x-ms-dos-executable-symbolic",
                ["/usr/local/bin/ngeos-wine-manager"]
            ),
            (
                "システム診断 (NgeOS Doctor)" if IS_JA else "System Doctor",
                "ネットワーク・容量・コンテナ・セキュリティの一括診断" if IS_JA else "Run diagnostics for network, storage, containers, and security",
                "utilities-system-monitor-symbolic",
                ["/usr/local/bin/ngeos-doctor"]
            ),
            (
                "コンテナ環境作成 (Ubuntu / Fedora / Arch)" if IS_JA else "Distrobox Presets",
                "用途別の Distrobox 環境を素早く作成" if IS_JA else "Create Ubuntu, Fedora, or Arch Distrobox containers",
                "utilities-terminal-symbolic",
                ["/usr/local/bin/ngeos-box-setup"]
            ),
        ]

        for title, sub, icon_name, cmd in tools:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, c=cmd: subprocess.Popen(c))
            grp.add(row)

class NgeOSProApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.ControlHubPro", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or NgeOSProWindow(application=self)
        win.present()

if __name__ == "__main__":
    NgeOSProApp().run(None)
EOF

chmod +x /usr/local/bin/ngeos-center-pro

cat << 'EOF' > /usr/share/applications/org.ngeos.ControlHubPro.desktop
[Desktop Entry]
Name=NgeOS Control Hub Pro
Name[ja]=NgeOS 統合ハブ Pro
Comment=Launch NgeOS guide, system manager, Wine manager, and diagnostics
Comment[ja]=NgeOSの各種管理・診断・Wine・コンテナツールをまとめて開きます
Exec=/usr/local/bin/ngeos-center-pro
Icon=preferences-system
Terminal=false
Type=Application
Categories=System;Settings;Utility;
EOF

update-desktop-database /usr/share/applications || true
# ==============================================================================
# 20. 専用アプリ⑦：NgeOS テーマカラー設定（ngeos-theme-manager）
# ==============================================================================
cat << 'EOF' > /usr/local/bin/ngeos-theme-manager
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio, Gdk

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

COSMIC_THEME_DIR = os.path.expanduser("~/.config/cosmic")
GTK4_DIR = os.path.expanduser("~/.config/gtk-4.0")
GTK3_DIR = os.path.expanduser("~/.config/gtk-3.0")

PRESETS = [
    ("NgeOS Blue", "青（デフォルト系）", "#2563EB"),
    ("Emerald Green", "エメラルドグリーン", "#10B981"),
    ("Amber Gold", "アンバーゴールド", "#F59E0B"),
    ("Rose Crimson", "ローズクリムゾン", "#E11D48"),
    ("Cosmic Violet", "バイオレット", "#8B5CF6"),
    ("Nordic Teal", "ティール", "#0D9488"),
]

def hex_to_rgba_tuple(hex_str):
    h = hex_str.strip().lstrip("#")
    if len(h) == 3:
        h = "".join(c * 2 for c in h)
    if len(h) != 6:
        return None
    try:
        r = int(h[0:2], 16) / 255.0
        g = int(h[2:4], 16) / 255.0
        b = int(h[4:6], 16) / 255.0
        return (r, g, b)
    except ValueError:
        return None

def apply_theme_settings(mode_key, hex_color):
    rgb = hex_to_rgba_tuple(hex_color) or (0.145, 0.388, 0.922)
    r, g, b = rgb
    clean_hex = "#{:02X}{:02X}{:02X}".format(int(r * 255), int(g * 255), int(b * 255))

    # 1. libadwaita / GTK4 / GTK3 のカラースキームとアクセント CSS を反映
    style_mgr = Adw.StyleManager.get_default()
    if mode_key == "dark":
        style_mgr.set_color_scheme(Adw.ColorScheme.FORCE_DARK)
    elif mode_key == "light":
        style_mgr.set_color_scheme(Adw.ColorScheme.FORCE_LIGHT)
    else:
        style_mgr.set_color_scheme(Adw.ColorScheme.DEFAULT)

    os.makedirs(GTK4_DIR, exist_ok=True)
    os.makedirs(GTK3_DIR, exist_ok=True)

    css_content = f"""/* NgeOS Theme Color */
@define-color accent_bg_color {clean_hex};
@define-color accent_color {clean_hex};
@define-color ngeos_accent {clean_hex};

button.suggested-action {{
    background-color: {clean_hex};
    color: #ffffff;
}}
"""
    for target_dir in (GTK4_DIR, GTK3_DIR):
        with open(os.path.join(target_dir, "ngeos-theme.css"), "w", encoding="utf-8") as f:
            f.write(css_content)
        gtk_css_path = os.path.join(target_dir, "gtk.css")
        import_line = '@import url("ngeos-theme.css");\n'
        existing = ""
        if os.path.exists(gtk_css_path):
            with open(gtk_css_path, "r", encoding="utf-8") as f:
                existing = f.read()
        if import_line.strip() not in existing:
            with open(gtk_css_path, "w", encoding="utf-8") as f:
                f.write(import_line + existing)

    # 2. COSMIC テーマ設定ディレクトリへ保存（COSMIC 側の設定ファイルにも反映）
    is_dark = (mode_key == "dark")
    theme_subdir = "ComSystem76CosmicThemeDark" if is_dark else "ComSystem76CosmicThemeLight"
    cosmic_target = os.path.join(COSMIC_THEME_DIR, theme_subdir, "v1")
    os.makedirs(cosmic_target, exist_ok=True)

    mode_dir = os.path.join(COSMIC_THEME_DIR, "com.system76.CosmicTheme.Mode", "v1")
    os.makedirs(mode_dir, exist_ok=True)
    with open(os.path.join(mode_dir, "is_dark"), "w", encoding="utf-8") as f:
        f.write("true\n" if is_dark else "false\n")

    accent_ron = f"""(
    custom_accent: Some(Rgb((
        {r:.4f},
        {g:.4f},
        {b:.4f},
    ))),
)
"""
    with open(os.path.join(cosmic_target, "ngeos_accent.ron"), "w", encoding="utf-8") as f:
        f.write(accent_ron)

    # ユーザー設定としても記録
    user_theme_cfg = os.path.expanduser("~/.config/ngeos-theme.conf")
    with open(user_theme_cfg, "w", encoding="utf-8") as f:
        f.write(f"MODE={mode_key}\nACCENT={clean_hex}\n")

    return clean_hex

class ThemeManagerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS テーマカラー設定" if IS_JA else "NgeOS Theme & Color Settings")
        self.set_default_size(760, 620)

        self.selected_mode = "dark"
        self.current_hex = "#2563EB"

        if os.path.exists(os.path.expanduser("~/.config/ngeos-theme.conf")):
            with open(os.path.expanduser("~/.config/ngeos-theme.conf"), "r", encoding="utf-8") as f:
                for line in f:
                    if line.startswith("MODE="):
                        self.selected_mode = line.strip().split("=", 1)[1]
                    elif line.startswith("ACCENT="):
                        self.current_hex = line.strip().split("=", 1)[1]

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        # 基調モード選択（ダーク / ライト / 自動）
        grp_mode = Adw.PreferencesGroup()
        grp_mode.set_title("カラーモード（ダーク / ライト）" if IS_JA else "Color Mode (Dark / Light)")
        box.append(grp_mode)

        mode_row = Adw.ComboRow()
        mode_row.set_title("表示モード" if IS_JA else "Appearance Mode")
        modes_model = Gtk.StringList.new(
            ["ダーク (Dark)", "ライト (Light)", "システム既定 (Default)"]
            if IS_JA else
            ["Dark", "Light", "System Default"]
        )
        mode_row.set_model(modes_model)
        idx_map = {"dark": 0, "light": 1, "default": 2}
        mode_row.set_selected(idx_map.get(self.selected_mode, 0))
        mode_row.connect("notify::selected", self._on_mode_changed)
        grp_mode.add(mode_row)

        # プリセットテーマカラー
        grp_presets = Adw.PreferencesGroup()
        grp_presets.set_title("プリセットテーマカラー" if IS_JA else "Preset Theme Colors")
        box.append(grp_presets)

        for en_name, ja_name, hex_val in PRESETS:
            row = Adw.ActionRow()
            row.set_title(f"{ja_name} ({en_name})" if IS_JA else en_name)
            row.set_subtitle(hex_val)
            row.set_activatable(True)

            swatch = Gtk.DrawingArea()
            swatch.set_size_request(28, 28)
            swatch.set_valign(Gtk.Align.CENTER)
            rgba = Gdk.RGBA()
            rgba.parse(hex_val)
            swatch.set_draw_func(lambda area, cr, w, h, c=rgba: (
                cr.set_source_rgba(c.red, c.green, c.blue, 1.0),
                cr.rectangle(0, 0, w, h),
                cr.fill()
            ))
            row.add_prefix(swatch)

            btn_apply = Gtk.Button(label="適用" if IS_JA else "Apply")
            btn_apply.set_valign(Gtk.Align.CENTER)
            btn_apply.connect("clicked", lambda b, hv=hex_val: self._apply_hex(hv))
            row.add_suffix(btn_apply)
            row.connect("activated", lambda r, hv=hex_val: self._apply_hex(hv))
            grp_presets.add(row)

        # カスタム HEX カラー指定
        grp_custom = Adw.PreferencesGroup()
        grp_custom.set_title("カスタムカラー（HEXコード）" if IS_JA else "Custom Color (HEX Code)")
        box.append(grp_custom)

        self.hex_entry = Adw.EntryRow()
        self.hex_entry.set_title("16進カラーコード（例: #2563EB）" if IS_JA else "HEX Color (e.g. #2563EB)")
        self.hex_entry.set_text(self.current_hex)
        grp_custom.add(self.hex_entry)

        btn_custom = Gtk.Button(label="カスタムカラーを適用" if IS_JA else "Apply Custom Color")
        btn_custom.add_css_class("suggested-action")
        btn_custom.add_css_class("pill")
        btn_custom.set_halign(Gtk.Align.END)
        btn_custom.connect("clicked", lambda b: self._apply_hex(self.hex_entry.get_text()))
        box.append(btn_custom)

        self.status_lbl = Gtk.Label(
            label=f"現在の設定: {self.selected_mode} / {self.current_hex}"
            if IS_JA else
            f"Current: {self.selected_mode} / {self.current_hex}"
        )
        self.status_lbl.add_css_class("dim-label")
        self.status_lbl.set_halign(Gtk.Align.START)
        box.append(self.status_lbl)

    def _on_mode_changed(self, row, _pspec):
        rev = {0: "dark", 1: "light", 2: "default"}
        self.selected_mode = rev.get(row.get_selected(), "dark")

    def _apply_hex(self, raw_hex):
        if not hex_to_rgba_tuple(raw_hex):
            self.status_lbl.set_text(
                "無効なカラーコードです（#RRGGBB 形式で入力してください）"
                if IS_JA else
                "Invalid HEX color (use #RRGGBB format)"
            )
            return
        applied = apply_theme_settings(self.selected_mode, raw_hex)
        self.current_hex = applied
        self.hex_entry.set_text(applied)
        self.status_lbl.set_text(
            f"適用しました: {self.selected_mode} / {applied}（一部アプリは再起動後に反映されます）"
            if IS_JA else
            f"Applied: {self.selected_mode} / {applied} (some apps apply on restart)"
        )

class ThemeManagerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.ThemeManager", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or ThemeManagerWindow(application=self)
        win.present()

if __name__ == "__main__":
    ThemeManagerApp().run(None)
EOF

chmod +x /usr/local/bin/ngeos-theme-manager

cat << 'EOF' > /usr/share/applications/org.ngeos.ThemeManager.desktop
[Desktop Entry]
Name=NgeOS Theme Color Settings
Name[ja]=NgeOS テーマカラー設定
Comment=Configure dark/light mode and theme accent colors
Comment[ja]=ダーク/ライト基調とテーマカラー（アクセントカラー）を設定します
Exec=/usr/local/bin/ngeos-theme-manager
Icon=preferences-desktop-theme
Terminal=false
Type=Application
Categories=Settings;DesktopSettings;Utility;
EOF

update-desktop-database /usr/share/applications || true

# ==============================================================================
# 21. 専用アプリ⑧：NgeOS ディスク寿命・健康診断（ngeos-disk-health）
# ==============================================================================
dnf5 install -y \
    smartmontools \
    nvme-cli || true

cat << 'EOF' > /usr/local/bin/ngeos-disk-health
#!/usr/bin/env python3
import os
import glob
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

def run_in_term(cmd_str):
    subprocess.Popen([
        "cosmic-term", "-e", "bash", "-c",
        f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"
    ])

def list_block_devices():
    devs = []
    for pat in ("/dev/nvme[0-9]n[0-9]", "/dev/sd[a-z]", "/dev/vd[a-z]", "/dev/mmcblk[0-9]"):
        devs.extend(sorted(glob.glob(pat)))
    return devs

class DiskHealthWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS ディスク寿命・健康診断" if IS_JA else "NgeOS Disk Health & Lifespan")
        self.set_default_size(780, 580)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(740)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        self.devices = list_block_devices()

        grp_dev = Adw.PreferencesGroup()
        grp_dev.set_title("対象ストレージデバイス" if IS_JA else "Target Storage Device")
        box.append(grp_dev)

        self.dev_combo = Adw.ComboRow()
        self.dev_combo.set_title("ドライブ選択" if IS_JA else "Select Drive")
        if self.devices:
            self.dev_combo.set_model(Gtk.StringList.new(self.devices))
            self.dev_combo.set_selected(0)
        else:
            self.dev_combo.set_model(Gtk.StringList.new(["/dev/nvme0n1"]))
            self.dev_combo.set_selected(0)
        grp_dev.add(self.dev_combo)

        grp_diag = Adw.PreferencesGroup()
        grp_diag.set_title("寿命・SMART・容量チェック" if IS_JA else "Lifespan, SMART & Usage Checks")
        box.append(grp_diag)

        items = [
            (
                "SMART 総合診断 & 寿命指標を表示" if IS_JA else "Run SMART Health & Lifespan Check",
                "smartctl で健康状態（PASSED/FAILED）と寿命・摩耗・温度を確認します" if IS_JA else "Check SMART health status, wear/lifespan indicators, and temperature",
                "drive-harddisk-symbolic",
                lambda d: f"echo '=== SMART 健康＆寿命確認 ({d}) ==='; pkexec smartctl -H -A '{d}' || sudo smartctl -H -A '{d}'"
            ),
            (
                "NVMe スマートログ（寿命・書き込み量）を表示" if IS_JA else "Show NVMe Smart Log (Wear & Writes)",
                "NVMe SSD の Percentage Used / Data Units Written 等を確認します" if IS_JA else "Inspect NVMe percentage used, temperature, and data written",
                "drive-optical-symbolic",
                lambda d: f"echo '=== NVMe Smart Log ({d}) ==='; if command -v nvme >/dev/null 2>&1; then pkexec nvme smart-log '{d}' || sudo nvme smart-log '{d}'; else echo 'nvme-cli が見つかりません'; fi"
            ),
            (
                "全ドライブ構成とパーティション空き容量を表示" if IS_JA else "Show Block Devices & Disk Usage",
                "lsblk と df -h でストレージ構成と空き容量を確認します" if IS_JA else "View lsblk device tree and df -h filesystem usage",
                "system-file-manager-symbolic",
                lambda d: "echo '=== ブロックデバイス一覧 ==='; lsblk -o NAME,SIZE,TYPE,FSTYPE,MOUNTPOINT,MODEL; echo ''; echo '=== ファイルシステム空き容量 ==='; df -h"
            ),
        ]

        for title, sub, icon_name, cmd_fn in items:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", self._on_run, cmd_fn)
            grp_diag.add(row)

    def _selected_dev(self):
        item = self.dev_combo.get_selected_item()
        if item:
            return item.get_string()
        return "/dev/nvme0n1"

    def _on_run(self, row, cmd_fn):
        dev = self._selected_dev()
        run_in_term(cmd_fn(dev))

class DiskHealthApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.DiskHealth", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or DiskHealthWindow(application=self)
        win.present()

if __name__ == "__main__":
    DiskHealthApp().run(None)
EOF

chmod +x /usr/local/bin/ngeos-disk-health

cat << 'EOF' > /usr/share/applications/org.ngeos.DiskHealth.desktop
[Desktop Entry]
Name=NgeOS Disk Health & Lifespan
Name[ja]=NgeOS ディスク寿命・健康診断
Comment=Check SSD/HDD SMART status, lifespan indicators, and disk usage
Comment[ja]=SSD/HDDのSMART状態・寿命指標・ストレージ空き容量を確認します
Exec=/usr/local/bin/ngeos-disk-health
Icon=drive-harddisk
Terminal=false
Type=Application
Categories=System;Utility;
EOF

update-desktop-database /usr/share/applications || true

# ==============================================================================
# 22. 専用アプリ⑨：NgeOS オーディオイコライザー（ngeos-equalizer）
# ==============================================================================
dnf5 install -y \
    easyeffects \
    pipewire-utils || true

cat << 'EOF' > /usr/local/bin/ngeos-equalizer
#!/usr/bin/env python3
import os
import json
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")
CFG_PATH = os.path.expanduser("~/.config/ngeos-equalizer.json")

BANDS = [
    ("60Hz", "60 Hz (超低音 / Sub Bass)"),
    ("230Hz", "230 Hz (低音 / Bass)"),
    ("910Hz", "910 Hz (中低音 / Low-Mid)"),
    ("4kHz", "4 kHz (中高音・声 / Presence)"),
    ("14kHz", "14 kHz (高音・空気感 / Treble)"),
]

PRESETS = {
    "flat": {"60Hz": 0.0, "230Hz": 0.0, "910Hz": 0.0, "4kHz": 0.0, "14kHz": 0.0},
    "bass": {"60Hz": 6.0, "230Hz": 4.5, "910Hz": 0.0, "4kHz": -1.0, "14kHz": 1.0},
    "vocal": {"60Hz": -2.0, "230Hz": 0.0, "910Hz": 3.5, "4kHz": 4.5, "14kHz": 1.5},
    "cinema": {"60Hz": 5.0, "230Hz": 2.0, "910Hz": -1.0, "4kHz": 2.5, "14kHz": 3.5},
}

class EqualizerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS オーディオイコライザー" if IS_JA else "NgeOS Audio Equalizer")
        self.set_default_size(760, 640)

        self.values = dict(PRESETS["flat"])
        self.current_preset = "flat"
        self._load_config()

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        # プリセット選択
        grp_preset = Adw.PreferencesGroup()
        grp_preset.set_title("サウンドプリセット" if IS_JA else "Sound Presets")
        box.append(grp_preset)

        preset_items = [
            ("フラット (Flat)", "フラット (Flat)", "flat"),
            ("低音ブースト (Bass Boost)", "低音ブースト (Bass Boost)", "bass"),
            ("ボーカル強調 (Vocal)", "ボーカル強調 (Vocal)", "vocal"),
            ("映画・シアター (Cinema)", "映画・シアター (Cinema)", "cinema"),
        ]
        for ja_lbl, en_lbl, key in preset_items:
            row = Adw.ActionRow()
            row.set_title(ja_lbl if IS_JA else en_lbl)
            row.set_subtitle(", ".join(f"{b}:{v:+.1f}dB" for b, v in PRESETS[key].items()))
            row.set_activatable(True)
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, k=key: self._apply_preset(k))
            grp_preset.add(row)

        # 帯域別スライダー（-12.0 dB 〜 +12.0 dB）
        grp_bands = Adw.PreferencesGroup()
        grp_bands.set_title("周波数帯域調整（dB）" if IS_JA else "Frequency Band Gain (dB)")
        box.append(grp_bands)

        self.scales = {}
        self.val_labels = {}

        for key, label_text in BANDS:
            row = Adw.ActionRow()
            row.set_title(label_text)

            val_lbl = Gtk.Label(label=f"{self.values.get(key, 0.0):+.1f} dB")
            val_lbl.set_width_chars(8)
            self.val_labels[key] = val_lbl

            adj = Gtk.Adjustment(value=self.values.get(key, 0.0), lower=-12.0, upper=12.0, step_increment=0.5, page_increment=1.0)
            scale = Gtk.Scale(orientation=Gtk.Orientation.HORIZONTAL, adjustment=adj)
            scale.set_size_request(220, -1)
            scale.set_valign(Gtk.Align.CENTER)
            scale.connect("value-changed", lambda s, k=key: self._on_scale_changed(k, s.get_value()))
            self.scales[key] = scale

            row.add_suffix(scale)
            row.add_suffix(val_lbl)
            grp_bands.add(row)

        # 保存・外部ツール連携ボタン
        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        btn_box.set_halign(Gtk.Align.END)
        box.append(btn_box)

        btn_ee = Gtk.Button(label="EasyEffects を開く" if IS_JA else "Open EasyEffects")
        btn_ee.connect("clicked", self._open_easyeffects)
        btn_box.append(btn_ee)

        btn_save = Gtk.Button(label="設定を保存" if IS_JA else "Save Settings")
        btn_save.add_css_class("suggested-action")
        btn_save.add_css_class("pill")
        btn_save.connect("clicked", lambda b: self._save_config())
        btn_box.append(btn_save)

        self.status_lbl = Gtk.Label(label="")
        self.status_lbl.add_css_class("dim-label")
        self.status_lbl.set_halign(Gtk.Align.START)
        box.append(self.status_lbl)

    def _load_config(self):
        if os.path.exists(CFG_PATH):
            try:
                with open(CFG_PATH, "r", encoding="utf-8") as f:
                    data = json.load(f)
                self.current_preset = data.get("preset", "flat")
                bands = data.get("bands", {})
                for k, _ in BANDS:
                    if k in bands:
                        self.values[k] = float(bands[k])
            except Exception:
                pass

    def _apply_preset(self, key):
        self.current_preset = key
        for b_key, val in PRESETS[key].items():
            self.values[b_key] = val
            if b_key in self.scales:
                self.scales[b_key].set_value(val)
            if b_key in self.val_labels:
                self.val_labels[b_key].set_label(f"{val:+.1f} dB")
        self._save_config()

    def _on_scale_changed(self, key, val):
        rounded = round(val * 2.0) / 2.0
        self.values[key] = rounded
        self.current_preset = "custom"
        if key in self.val_labels:
            self.val_labels[key].set_label(f"{rounded:+.1f} dB")

    def _save_config(self):
        os.makedirs(os.path.dirname(CFG_PATH), exist_ok=True)
        payload = {"preset": self.current_preset, "bands": self.values}
        with open(CFG_PATH, "w", encoding="utf-8") as f:
            json.dump(payload, f, indent=2, ensure_ascii=False)
        self.status_lbl.set_text(
            f"イコライザー設定を保存しました ({CFG_PATH})"
            if IS_JA else
            f"Saved equalizer settings ({CFG_PATH})"
        )

    def _open_easyeffects(self, _btn):
        try:
            subprocess.Popen(["easyeffects"])
        except FileNotFoundError:
            self.status_lbl.set_text(
                "EasyEffects が未インストールです"
                if IS_JA else
                "EasyEffects is not installed"
            )

class EqualizerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Equalizer", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or EqualizerWindow(application=self)
        win.present()

if __name__ == "__main__":
    EqualizerApp().run(None)
EOF

chmod +x /usr/local/bin/ngeos-equalizer

cat << 'EOF' > /usr/share/applications/org.ngeos.Equalizer.desktop
[Desktop Entry]
Name=NgeOS Audio Equalizer
Name[ja]=NgeOS オーディオイコライザー
Comment=Adjust audio presets and frequency bands
Comment[ja]=サウンドプリセットや周波数帯域（dB）を調整します
Exec=/usr/local/bin/ngeos-equalizer
Icon=multimedia-volume-control
Terminal=false
Type=Application
Categories=AudioVideo;Audio;Settings;
EOF

update-desktop-database /usr/share/applications || true

# ==============================================================================
# 23. 専用アプリ⑩：NgeOS バッテリー寿命・健康診断（ngeos-battery-health）
# ==============================================================================
dnf5 install -y \
    upower || true

cat << 'EOF' > /usr/local/bin/ngeos-battery-health
#!/usr/bin/env python3
import os
import glob
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

def run_in_term(cmd_str):
    subprocess.Popen([
        "cosmic-term", "-e", "bash", "-c",
        f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"
    ])

def read_sys_float(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return float(f.read().strip())
    except Exception:
        return None

def read_sys_str(path):
    try:
        with open(path, "r", encoding="utf-8") as f:
            return f.read().strip()
    except Exception:
        return None

def collect_batteries():
    results = []
    for bat_dir in sorted(glob.glob("/sys/class/power_supply/BAT*")):
        name = os.path.basename(bat_dir)
        status = read_sys_str(os.path.join(bat_dir, "status")) or "Unknown"
        cap_now = read_sys_float(os.path.join(bat_dir, "capacity"))
        cycle_cnt = read_sys_float(os.path.join(bat_dir, "cycle_count"))

        health_pct = None
        full = read_sys_float(os.path.join(bat_dir, "charge_full"))
        design = read_sys_float(os.path.join(bat_dir, "charge_full_design"))
        if not (full and design and design > 0):
            full = read_sys_float(os.path.join(bat_dir, "energy_full"))
            design = read_sys_float(os.path.join(bat_dir, "energy_full_design"))

        if full and design and design > 0:
            health_pct = (full / design) * 100.0

        results.append({
            "name": name,
            "path": bat_dir,
            "status": status,
            "cap_now": cap_now,
            "health_pct": health_pct,
            "cycle_count": int(cycle_cnt) if cycle_cnt is not None else None,
        })
    return results

class BatteryHealthWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS バッテリー寿命・健康診断" if IS_JA else "NgeOS Battery Health & Lifespan")
        self.set_default_size(780, 580)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(740)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        bats = collect_batteries()
        grp_bat = Adw.PreferencesGroup()
        grp_bat.set_title("バッテリー健康度（寿命目安）" if IS_JA else "Battery Health & Lifespan")
        box.append(grp_bat)

        if not bats:
            row = Adw.ActionRow()
            row.set_title(
                "バッテリーが検出されませんでした"
                if IS_JA else
                "No Battery Detected"
            )
            row.set_subtitle(
                "デスクトップPC・仮想環境・またはバッテリー非搭載デバイスの可能性があります"
                if IS_JA else
                "This device may be a desktop PC, VM, or lack a battery"
            )
            row.add_prefix(Gtk.Image.new_from_icon_name("battery-missing-symbolic"))
            grp_bat.add(row)
        else:
            for b in bats:
                row = Adw.ActionRow()
                health_str = f"{b['health_pct']:.1f}%" if b["health_pct"] is not None else ("取得不可" if IS_JA else "N/A")
                cap_str = f"{b['cap_now']:.0f}%" if b["cap_now"] is not None else "N/A"
                cyc_str = str(b["cycle_count"]) if b["cycle_count"] is not None else ("取得不可" if IS_JA else "N/A")

                row.set_title(
                    f"{b['name']} — 寿命目安（健康度）: {health_str}"
                    if IS_JA else
                    f"{b['name']} — Estimated Health: {health_str}"
                )
                row.set_subtitle(
                    f"残量: {cap_str} / 状態: {b['status']} / サイクル数: {cyc_str}"
                    if IS_JA else
                    f"Charge: {cap_str} / Status: {b['status']} / Cycles: {cyc_str}"
                )
                row.add_prefix(Gtk.Image.new_from_icon_name("battery-full-symbolic"))
                grp_bat.add(row)

        grp_tools = Adw.PreferencesGroup()
        grp_tools.set_title("詳細診断ツール" if IS_JA else "Detailed Diagnostics")
        box.append(grp_tools)

        row_up = Adw.ActionRow()
        row_up.set_title("UPower バッテリー詳細レポートを表示" if IS_JA else "Show UPower Battery Details")
        row_up.set_subtitle("容量・電圧・健康状態・充放電レートの詳細を確認します" if IS_JA else "Inspect capacity, voltage, state, and energy rates")
        row_up.set_activatable(True)
        row_up.add_prefix(Gtk.Image.new_from_icon_name("dialog-information-symbolic"))
        row_up.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
        row_up.connect("activated", lambda r: run_in_term(
            "echo '=== UPower バッテリー情報 ==='; if command -v upower >/dev/null 2>&1; then upower -e | xargs -r -I{} upower -i '{}'; else echo 'upower が見つかりません'; fi"
        ))
        grp_tools.add(row_up)

        row_sys = Adw.ActionRow()
        row_sys.set_title("sysfs 電源属性一覧を表示" if IS_JA else "Show sysfs Power Supply Attributes")
        row_sys.set_subtitle("/sys/class/power_supply/ 配下の生データを表示します" if IS_JA else "View raw attributes under /sys/class/power_supply")
        row_sys.set_activatable(True)
        row_sys.add_prefix(Gtk.Image.new_from_icon_name("utilities-terminal-symbolic"))
        row_sys.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
        row_sys.connect("activated", lambda r: run_in_term(
            "for p in /sys/class/power_supply/*; do [ -e \"$p\" ] || continue; echo \"=== $p ===\"; head -n 5 \"$p\"/* 2>/dev/null || true; done"
        ))
        grp_tools.add(row_sys)

class BatteryHealthApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.BatteryHealth", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or BatteryHealthWindow(application=self)
        win.present()

if __name__ == "__main__":
    BatteryHealthApp().run(None)
EOF

chmod +x /usr/local/bin/ngeos-battery-health

cat << 'EOF' > /usr/share/applications/org.ngeos.BatteryHealth.desktop
[Desktop Entry]
Name=NgeOS Battery Health & Lifespan
Name[ja]=NgeOS バッテリー寿命・健康診断
Comment=Check battery health percentage, cycle count, and UPower details
Comment[ja]=バッテリーの健康度（寿命目安）・サイクル数・詳細情報を確認します
Exec=/usr/local/bin/ngeos-battery-health
Icon=battery
Terminal=false
Type=Application
Categories=System;Utility;
EOF

update-desktop-database /usr/share/applications || true

# ==============================================================================
# 独自追加機能群（既存処理 #1〜#23 の末尾にそのまま追記可能）
# ==============================================================================

# 24. 専用アプリ⑪：NgeOS スクリーンショット＆画面録画（ngeos-capture）
dnf5 install -y \
    grim \
    slurp \
    wl-clipboard || true

cat << 'EOF' > /usr/local/bin/ngeos-capture
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")
CAP_DIR = os.path.expanduser("~/Pictures/NgeOS-Captures")

def run_in_term(cmd_str):
    subprocess.Popen([
        "cosmic-term", "-e", "bash", "-c",
        f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"
    ])

class CaptureWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS スクリーンショット & 画面録画" if IS_JA else "NgeOS Screen Capture")
        self.set_default_size(760, 520)
        os.makedirs(CAP_DIR, exist_ok=True)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        grp = Adw.PreferencesGroup()
        grp.set_title("キャプチャ操作" if IS_JA else "Capture Actions")
        box.append(grp)

        items = [
            (
                "全画面スクリーンショットを保存＆コピー" if IS_JA else "Capture Full Screen (Save & Copy)",
                f"保存先: {CAP_DIR}" if IS_JA else f"Saved to: {CAP_DIR}",
                "camera-photo-symbolic",
                f"mkdir -p '{CAP_DIR}' && F='{CAP_DIR}/screen-$(date +%Y%m%d-%H%M%S).png' && if command -v grim >/dev/null 2>&1; then grim \"$F\" && (wl-copy < \"$F\" 2>/dev/null || true) && echo \"保存完了: $F\"; else echo 'grim が見つかりません'; fi"
            ),
            (
                "選択範囲スクリーンショットを保存＆コピー" if IS_JA else "Capture Selected Region (Save & Copy)",
                "ドラッグで範囲を指定して撮影します" if IS_JA else "Select a screen region to capture",
                "insert-image-symbolic",
                f"mkdir -p '{CAP_DIR}' && F='{CAP_DIR}/region-$(date +%Y%m%d-%H%M%S).png' && if command -v grim >/dev/null 2>&1 && command -v slurp >/dev/null 2>&1; then REG=$(slurp) && [ -n \"$REG\" ] && grim -g \"$REG\" \"$F\" && (wl-copy < \"$F\" 2>/dev/null || true) && echo \"保存完了: $F\"; else echo 'grim または slurp が見つかりません'; fi"
            ),
            (
                "画面録画を開始（Ctrl+C で停止）" if IS_JA else "Start Screen Recording (Ctrl+C to Stop)",
                "wf-recorder が利用可能な場合に mp4 へ録画します" if IS_JA else "Record screen to mp4 if wf-recorder is installed",
                "media-record-symbolic",
                f"mkdir -p '{CAP_DIR}' && V='{CAP_DIR}/record-$(date +%Y%m%d-%H%M%S).mp4' && if command -v wf-recorder >/dev/null 2>&1; then echo \"録画中... 停止するには Ctrl+C を押してください (保存先: $V)\"; wf-recorder -f \"$V\"; else echo 'wf-recorder が未導入です。Flatpak 等から導入するか COSMIC 標準機能をご利用ください。'; fi"
            ),
            (
                "キャプチャ保存フォルダを開く" if IS_JA else "Open Captures Folder",
                CAP_DIR,
                "folder-open-symbolic",
                f"xdg-open '{CAP_DIR}' >/dev/null 2>&1 || ls -la '{CAP_DIR}'"
            ),
        ]

        for title, sub, icon_name, cmd in items:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, c=cmd: run_in_term(c))
            grp.add(row)

class CaptureApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Capture", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or CaptureWindow(application=self)
        win.present()

if __name__ == "__main__":
    CaptureApp().run(None)
EOF

chmod +x /usr/local/bin/ngeos-capture

cat << 'EOF' > /usr/share/applications/org.ngeos.Capture.desktop
[Desktop Entry]
Name=NgeOS Screen Capture
Name[ja]=NgeOS スクリーンショット & 録画
Comment=Take full/region screenshots and start screen recordings
Comment[ja]=全画面・範囲指定スクリーンショットや画面録画を行います
Exec=/usr/local/bin/ngeos-capture
Icon=camera-photo
Terminal=false
Type=Application
Categories=Graphics;Utility;
EOF

# 25. 専用アプリ⑫：NgeOS ネットワーク＆通信チェック（ngeos-net-check）
cat << 'EOF' > /usr/local/bin/ngeos-net-check
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

def run_in_term(cmd_str):
    subprocess.Popen([
        "cosmic-term", "-e", "bash", "-c",
        f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"
    ])

class NetCheckWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS ネットワーク診断" if IS_JA else "NgeOS Network Check")
        self.set_default_size(760, 500)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        grp = Adw.PreferencesGroup()
        grp.set_title("ネットワーク確認メニュー" if IS_JA else "Network Diagnostics")
        box.append(grp)

        items = [
            (
                "IPアドレス・インターフェース・DNS状態を確認" if IS_JA else "Show IP, Interfaces & DNS Status",
                "ip addr / ip route / resolvectl または /etc/resolv.conf を表示します" if IS_JA else "Display IP addresses, routes, and DNS configuration",
                "network-workgroup-symbolic",
                "echo '=== IP アドレス一覧 ==='; ip -br addr; echo ''; echo '=== デフォルトルート ==='; ip route; echo ''; echo '=== DNS 設定 ==='; resolvectl status 2>/dev/null || cat /etc/resolv.conf 2>/dev/null || true"
            ),
            (
                "インターネット疎通＆遅延テスト（Ping）" if IS_JA else "Connectivity & Latency Test (Ping)",
                "1.1.1.1 および flathub.org への応答を確認します" if IS_JA else "Test reachability and latency to 1.1.1.1 and flathub.org",
                "network-transmit-receive-symbolic",
                "echo '--- 1.1.1.1 ---'; ping -c 4 1.1.1.1 || true; echo ''; echo '--- flathub.org ---'; ping -c 4 flathub.org || true"
            ),
            (
                "NetworkManager 接続一覧を表示" if IS_JA else "Show NetworkManager Connections",
                "nmcli で現在の Wi-Fi / 有線接続状態を確認します" if IS_JA else "Inspect active and saved connections via nmcli",
                "network-wireless-symbolic",
                "nmcli device status; echo ''; nmcli connection show"
            ),
        ]

        for title, sub, icon_name, cmd in items:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, c=cmd: run_in_term(c))
            grp.add(row)

class NetCheckApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.NetCheck", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or NetCheckWindow(application=self)
        win.present()

if __name__ == "__main__":
    NetCheckApp().run(None)
EOF

chmod +x /usr/local/bin/ngeos-net-check

cat << 'EOF' > /usr/share/applications/org.ngeos.NetCheck.desktop
[Desktop Entry]
Name=NgeOS Network Check
Name[ja]=NgeOS ネットワーク診断
Comment=Check IP address, DNS, ping connectivity, and NetworkManager status
Comment[ja]=IPアドレス・DNS・インターネット疎通・接続状態を確認します
Exec=/usr/local/bin/ngeos-net-check
Icon=network-workgroup
Terminal=false
Type=Application
Categories=System;Network;Utility;
EOF

# 26. 専用アプリ⑬：NgeOS 開発環境セットアップ支援（ngeos-dev-kit）
cat << 'EOF' > /usr/local/bin/ngeos-dev-kit
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

def run_in_term(cmd_str):
    subprocess.Popen([
        "cosmic-term", "-e", "bash", "-c",
        f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"
    ])

class DevKitWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS 開発環境セットアップ" if IS_JA else "NgeOS Dev Environment Kit")
        self.set_default_size(760, 520)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        grp = Adw.PreferencesGroup()
        grp.set_title("開発ツール＆コンテナ環境" if IS_JA else "Developer Tools & Containers")
        box.append(grp)

        items = [
            (
                "Python / Node / Go / Rust 開発用コンテナ（ngeos-dev）を作成" if IS_JA else "Create Dev Container (ngeos-dev)",
                "Ubuntu ベースの Distrobox 開発コンテナを作成し基本ツールを導入します" if IS_JA else "Create a Distrobox development container with common build tools",
                "utilities-terminal-symbolic",
                "distrobox create -i docker.io/library/ubuntu:latest -n ngeos-dev -Y && distrobox enter ngeos-dev -- bash -c 'sudo apt-get update && sudo apt-get install -y build-essential git curl python3-pip nodejs npm'"
            ),
            (
                "Flatpak から Visual Studio Code を導入" if IS_JA else "Install Visual Studio Code via Flatpak",
                "Flathub から com.visualstudio.code をインストールします" if IS_JA else "Install com.visualstudio.code from Flathub",
                "system-software-install-symbolic",
                "flatpak install -y flathub com.visualstudio.code"
            ),
            (
                "Git ユーザー名・メールアドレスを設定" if IS_JA else "Configure Git User Name & Email",
                "~/.gitconfig に開発者情報を対話設定します" if IS_JA else "Interactively set git user.name and user.email",
                "preferences-system-symbolic",
                "read -p 'Git user.name: ' gn; read -p 'Git user.email: ' ge; [ -n \"$gn\" ] && git config --global user.name \"$gn\"; [ -n \"$ge\" ] && git config --global user.email \"$ge\"; git config --global --list"
            ),
        ]

        for title, sub, icon_name, cmd in items:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, c=cmd: run_in_term(c))
            grp.add(row)

class DevKitApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.DevKit", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or DevKitWindow(application=self)
        win.present()

if __name__ == "__main__":
    DevKitApp().run(None)
EOF

chmod +x /usr/local/bin/ngeos-dev-kit

cat << 'EOF' > /usr/share/applications/org.ngeos.DevKit.desktop
[Desktop Entry]
Name=NgeOS Dev Environment Kit
Name[ja]=NgeOS 開発環境セットアップ
Comment=Set up developer containers, editors, and Git configuration
Comment[ja]=開発コンテナ・エディタ・Git設定をセットアップします
Exec=/usr/local/bin/ngeos-dev-kit
Icon=utilities-terminal
Terminal=false
Type=Application
Categories=Development;System;
EOF

# 27. 専用アプリ⑭：NgeOS 統合ランチャー（ngeos-hub：全独自ツール一括一覧）
cat << 'EOF' > /usr/local/bin/ngeos-hub
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

ALL_TOOLS = [
    ("NgeOS ガイド & コントロール", "NgeOS Control & Guide", "基本ガイド・クイックツール", "Essential guide & quick actions", "help-about-symbolic", "/usr/local/bin/ngeos-center"),
    ("NgeOS 統合ハブ Pro", "NgeOS Control Hub Pro", "拡張ツール一覧", "Extended tools hub", "preferences-system-symbolic", "/usr/local/bin/ngeos-center-pro"),
    ("システム更新 & 状態管理", "System & bootc Manager", "bootc 状態確認・更新・Flatpak更新", "bootc status, updates & Flatpak", "system-software-update-symbolic", "/usr/local/bin/ngeos-system-manager"),
    ("Wine プレフィックス管理", "Wine Prefix Manager", "用途別 Wine 環境・winecfg・winetricks", "Wine prefixes, winecfg & winetricks", "application-x-ms-dos-executable-symbolic", "/usr/local/bin/ngeos-wine-manager"),
    ("テーマカラー設定", "Theme Color Settings", "ダーク/ライト基調とアクセントカラー", "Dark/light mode & accent colors", "preferences-desktop-theme-symbolic", "/usr/local/bin/ngeos-theme-manager"),
    ("ディスク寿命・健康診断", "Disk Health & Lifespan", "SMART 状態・寿命指標・空き容量", "SMART health, lifespan & usage", "drive-harddisk-symbolic", "/usr/local/bin/ngeos-disk-health"),
    ("オーディオイコライザー", "Audio Equalizer", "プリセット・帯域別 dB 調整", "Presets & frequency band gain", "multimedia-volume-control-symbolic", "/usr/local/bin/ngeos-equalizer"),
    ("バッテリー寿命・健康診断", "Battery Health & Lifespan", "バッテリー健康度・サイクル数・詳細", "Battery health, cycles & details", "battery-full-symbolic", "/usr/local/bin/ngeos-battery-health"),
    ("スクリーンショット & 録画", "Screen Capture", "全画面・範囲キャプチャ・録画", "Full/region screenshot & recording", "camera-photo-symbolic", "/usr/local/bin/ngeos-capture"),
    ("ネットワーク診断", "Network Check", "IP・DNS・疎通・接続確認", "IP, DNS, ping & connections", "network-workgroup-symbolic", "/usr/local/bin/ngeos-net-check"),
    ("開発環境セットアップ", "Dev Environment Kit", "開発コンテナ・VS Code・Git設定", "Dev containers, VS Code & Git", "utilities-terminal-symbolic", "/usr/local/bin/ngeos-dev-kit"),
    ("システム診断", "System Doctor", "システム全体の状態診断", "Overall system health check", "utilities-system-monitor-symbolic", "/usr/local/bin/ngeos-doctor"),
]

class HubWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS 統合ランチャー" if IS_JA else "NgeOS All-in-One Hub")
        self.set_default_size(840, 660)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(780)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        clamp.set_child(box)

        grp = Adw.PreferencesGroup()
        grp.set_title("NgeOS ツール一覧" if IS_JA else "NgeOS Tools")
        box.append(grp)

        for ja_t, en_t, ja_s, en_s, icon_name, exe_path in ALL_TOOLS:
            row = Adw.ActionRow()
            row.set_title(ja_t if IS_JA else en_t)
            row.set_subtitle(ja_s if IS_JA else en_s)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, p=exe_path: subprocess.Popen([p]) if os.path.exists(p) else None)
            grp.add(row)

class HubApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Hub", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or HubWindow(application=self)
        win.present()

if __name__ == "__main__":
    HubApp().run(None)
EOF

chmod +x /usr/local/bin/ngeos-hub

cat << 'EOF' > /usr/share/applications/org.ngeos.Hub.desktop
[Desktop Entry]
Name=NgeOS All-in-One Hub
Name[ja]=NgeOS 統合ランチャー
Comment=Launch any NgeOS utility from a single place
Comment[ja]=NgeOS の各種専用ツールをまとめて起動できます
Exec=/usr/local/bin/ngeos-hub
Icon=preferences-system
Terminal=false
Type=Application
Categories=System;Utility;
EOF

update-desktop-database /usr/share/applications || true
# ==============================================================================
# 28. 専用アプリ⑮：NgeOS アップデート画面（ngeos-update-screen）
# ==============================================================================
cat << 'EOF' > /usr/local/bin/ngeos-update-screen
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio, GLib

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

class UpdateScreenWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS アップデート" if IS_JA else "NgeOS System & App Updates")
        self.set_default_size(840, 660)

        self.is_running = False

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(780)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=18)
        clamp.set_child(box)

        # ステータス＆プログレスバー
        grp_status = Adw.PreferencesGroup()
        grp_status.set_title("更新ステータス" if IS_JA else "Update Status")
        box.append(grp_status)

        self.status_row = Adw.ActionRow()
        self.status_row.set_title("待機中" if IS_JA else "Ready")
        self.status_row.set_subtitle(
            "更新したい項目を選択して「アップデート開始」を押してください"
            if IS_JA else
            "Select update targets and click Start Update"
        )
        self.status_row.add_prefix(Gtk.Image.new_from_icon_name("software-update-available-symbolic"))
        grp_status.add(self.status_row)

        self.progress = Gtk.ProgressBar()
        self.progress.set_fraction(0.0)
        self.progress.set_show_text(True)
        self.progress.set_text("0%")
        box.append(self.progress)

        # 更新対象スイッチ
        grp_targets = Adw.PreferencesGroup()
        grp_targets.set_title("更新対象" if IS_JA else "Update Targets")
        box.append(grp_targets)

        self.sw_bootc = self._add_switch_row(
            grp_targets,
            "NgeOS システムイメージ (bootc)" if IS_JA else "NgeOS System Image (bootc)",
            "OS本体の最新イメージを取得します（反映には再起動が必要）" if IS_JA else "Fetch latest OS image (reboot required to apply)",
            True
        )
        self.sw_flatpak = self._add_switch_row(
            grp_targets,
            "Flatpak アプリケーション" if IS_JA else "Flatpak Applications",
            "Flathub 等から導入したアプリを更新します" if IS_JA else "Update installed Flatpak apps",
            True
        )
        self.sw_deb = self._add_switch_row(
            grp_targets,
            "Debian コンテナ環境 (ngeos-deb)" if IS_JA else "Debian Container (ngeos-deb)",
            "存在する場合のみ apt パッケージを更新します" if IS_JA else "Update apt packages if ngeos-deb exists",
            True
        )
        self.sw_clam = self._add_switch_row(
            grp_targets,
            "ClamAV ウイルス定義" if IS_JA else "ClamAV Virus Definitions",
            "最新のマルウェア定義データベースを取得します" if IS_JA else "Update ClamAV signature database",
            False
        )

        # アクションボタン群
        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        btn_box.set_halign(Gtk.Align.END)
        box.append(btn_box)

        self.btn_reboot = Gtk.Button(label="今すぐ再起動" if IS_JA else "Reboot Now")
        self.btn_reboot.set_sensitive(False)
        self.btn_reboot.connect("clicked", self._on_reboot)
        btn_box.append(self.btn_reboot)

        self.btn_start = Gtk.Button(label="アップデート開始" if IS_JA else "Start Update")
        self.btn_start.add_css_class("suggested-action")
        self.btn_start.add_css_class("pill")
        self.btn_start.connect("clicked", self._on_start_update)
        btn_box.append(self.btn_start)

        # 更新ログビュー
        grp_log = Adw.PreferencesGroup()
        grp_log.set_title("更新ログ" if IS_JA else "Update Log")
        box.append(grp_log)

        log_frame = Gtk.Frame()
        log_frame.set_size_request(-1, 200)
        self.log_view = Gtk.TextView()
        self.log_view.set_editable(False)
        self.log_view.set_monospace(True)
        self.log_view.set_wrap_mode(Gtk.WrapMode.WORD_CHAR)
        log_frame.set_child(self.log_view)
        box.append(log_frame)

    def _add_switch_row(self, group, title, subtitle, active_default):
        row = Adw.ActionRow()
        row.set_title(title)
        row.set_subtitle(subtitle)
        sw = Gtk.Switch()
        sw.set_active(active_default)
        sw.set_valign(Gtk.Align.CENTER)
        row.add_suffix(sw)
        row.set_activatable_widget(sw)
        group.add(row)
        return sw

    def _append_log(self, text):
        buf = self.log_view.get_buffer()
        end_iter = buf.get_end_iter()
        buf.insert(end_iter, text + "\n")
        mark = buf.create_mark(None, buf.get_end_iter(), False)
        self.log_view.scroll_mark_onscreen(mark)

    def _set_progress(self, frac, label_txt, status_title, status_sub):
        self.progress.set_fraction(frac)
        self.progress.set_text(f"{int(frac * 100)}%")
        self.status_row.set_title(status_title)
        self.status_row.set_subtitle(status_sub)
        if label_txt:
            self._append_log(label_txt)

    def _on_reboot(self, _btn):
        subprocess.Popen(["systemctl", "reboot"])

    def _on_start_update(self, _btn):
        if self.is_running:
            return
        steps = []
        if self.sw_bootc.get_active():
            steps.append(("NgeOS システムイメージ (bootc)", ["pkexec", "bootc", "upgrade"], True))
        if self.sw_flatpak.get_active():
            steps.append(("Flatpak アプリケーション", ["flatpak", "update", "-y"], False))
        if self.sw_deb.get_active():
            steps.append((
                "Debian コンテナ (ngeos-deb)",
                ["bash", "-c", "if distrobox list 2>/dev/null | grep -q ngeos-deb; then distrobox enter ngeos-deb -- sudo apt-get update && distrobox enter ngeos-deb -- sudo apt-get upgrade -y; else echo 'ngeos-deb 未作成のためスキップ'; fi"],
                False
            ))
        if self.sw_clam.get_active():
            steps.append(("ClamAV ウイルス定義", ["pkexec", "freshclam"], False))

        if not steps:
            self._append_log("更新対象が選択されていません。" if IS_JA else "No targets selected.")
            return

        self.is_running = True
        self.btn_start.set_sensitive(False)
        buf = self.log_view.get_buffer()
        buf.set_text("")

        def worker():
            total = len(steps)
            bootc_updated = False
            for idx, (label, cmd, is_bootc) in enumerate(steps):
                base_frac = idx / total
                GLib.idle_add(
                    self._set_progress,
                    base_frac,
                    f"--- [{idx + 1}/{total}] {label} を更新中... ---",
                    f"更新中: {label}" if IS_JA else f"Updating: {label}",
                    f"ステップ {idx + 1} / {total}" if IS_JA else f"Step {idx + 1} of {total}"
                )
                try:
                    proc = subprocess.Popen(
                        cmd,
                        stdout=subprocess.PIPE,
                        stderr=subprocess.STDOUT,
                        text=True
                    )
                    for line in proc.stdout:
                        GLib.idle_add(self._append_log, line.rstrip())
                    rc = proc.wait()
                    if rc == 0:
                        if is_bootc:
                            bootc_updated = True
                        GLib.idle_add(self._append_log, f"完了: {label} (終了コード {rc})")
                    else:
                        GLib.idle_add(self._append_log, f"注意: {label} は終了コード {rc} で終了しました")
                except Exception as e:
                    GLib.idle_add(self._append_log, f"エラー ({label}): {e}")

            def finish_ui():
                self.is_running = False
                self.btn_start.set_sensitive(True)
                self.progress.set_fraction(1.0)
                self.progress.set_text("100%")
                if bootc_updated:
                    self.btn_reboot.set_sensitive(True)
                    self.status_row.set_title(
                        "アップデート完了（再起動でOS更新が反映されます）"
                        if IS_JA else
                        "Updates Complete (Reboot to apply OS update)"
                    )
                    self.status_row.set_subtitle(
                        "「今すぐ再起動」を押すか、後ほど再起動してください"
                        if IS_JA else
                        "Click Reboot Now or restart later"
                    )
                else:
                    self.status_row.set_title("アップデート完了" if IS_JA else "Updates Complete")
                    self.status_row.set_subtitle("すべての選択項目処理が終了しました" if IS_JA else "All selected tasks finished")
                self._append_log("=== すべての更新処理が完了しました ===")

            GLib.idle_add(finish_ui)

        import threading
        threading.Thread(target=worker, daemon=True).start()

class UpdateScreenApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.UpdateScreen", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or UpdateScreenWindow(application=self)
        win.present()

if __name__ == "__main__":
    UpdateScreenApp().run(None)
EOF

chmod +x /usr/local/bin/ngeos-update-screen

cat << 'EOF' > /usr/share/applications/org.ngeos.UpdateScreen.desktop
[Desktop Entry]
Name=NgeOS Update Screen
Name[ja]=NgeOS アップデート画面
Comment=Visual update screen for bootc system, Flatpak, and containers
Comment[ja]=OS本体・Flatpak・コンテナ等のアップデート進捗とログを表示します
Exec=/usr/local/bin/ngeos-update-screen
Icon=system-software-update
Terminal=false
Type=Application
Categories=System;Settings;
EOF

update-desktop-database /usr/share/applications || true

# ==============================================================================
# COSMIC 標準にはない補完機能群（既存処理 #1〜#28 の末尾にそのまま追記可能）
# ==============================================================================

# 29. 専用アプリ⑯：NgeOS クリップボード履歴（ngeos-clipboard）
dnf5 install -y \
    wl-clipboard \
    wlsunset \
    brightnessctl || true

cat << 'EOF' > /usr/local/bin/ngeos-clipboard
#!/usr/bin/env python3
import os
import json
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio, GLib

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")
HIST_PATH = os.path.expanduser("~/.local/share/ngeos/clipboard-history.json")
MAX_ITEMS = 40

class ClipboardWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS クリップボード履歴" if IS_JA else "NgeOS Clipboard History")
        self.set_default_size(760, 560)
        self.history = self._load_history()

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        self.box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
        clamp.set_child(self.box)

        top_bar = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=10)
        self.box.append(top_bar)

        btn_cap = Gtk.Button(label="現在のクリップボードを取り込む" if IS_JA else "Capture Current Clipboard")
        btn_cap.add_css_class("suggested-action")
        btn_cap.connect("clicked", lambda b: (self._capture_current(), self._rebuild_list()))
        top_bar.append(btn_cap)

        btn_clr = Gtk.Button(label="履歴をクリア" if IS_JA else "Clear History")
        btn_clr.connect("clicked", lambda b: (self._clear_history(), self._rebuild_list()))
        top_bar.append(btn_clr)

        self.grp = Adw.PreferencesGroup()
        self.grp.set_title("保存されたテキスト履歴" if IS_JA else "Saved Text Entries")
        self.box.append(self.grp)

        self._capture_current()
        self._rebuild_list()
        GLib.timeout_add_seconds(2, self._poll_clipboard)

    def _load_history(self):
        if os.path.exists(HIST_PATH):
            try:
                with open(HIST_PATH, "r", encoding="utf-8") as f:
                    data = json.load(f)
                if isinstance(data, list):
                    return [str(x) for x in data][:MAX_ITEMS]
            except Exception:
                pass
        return []

    def _save_history(self):
        os.makedirs(os.path.dirname(HIST_PATH), exist_ok=True)
        with open(HIST_PATH, "w", encoding="utf-8") as f:
            json.dump(self.history[:MAX_ITEMS], f, ensure_ascii=False, indent=2)

    def _capture_current(self):
        try:
            res = subprocess.run(["wl-paste", "--no-newline"], capture_output=True, text=True, timeout=2)
            if res.returncode == 0 and res.stdout:
                txt = res.stdout.strip()
                if txt:
                    if txt in self.history:
                        self.history.remove(txt)
                    self.history.insert(0, txt)
                    self.history = self.history[:MAX_ITEMS]
                    self._save_history()
                    return True
        except Exception:
            pass
        return False

    def _poll_clipboard(self):
        if self._capture_current():
            self._rebuild_list()
        return True

    def _clear_history(self):
        self.history = []
        self._save_history()

    def _copy_entry(self, text):
        try:
            subprocess.run(["wl-copy"], input=text, text=True, timeout=2)
        except Exception:
            pass

    def _rebuild_list(self):
        # 既存の PreferencesGroup を作り直す
        self.box.remove(self.grp)
        self.grp = Adw.PreferencesGroup()
        self.grp.set_title("保存されたテキスト履歴（クリックで再コピー）" if IS_JA else "Saved Text Entries (Click to Copy)")
        self.box.append(self.grp)

        if not self.history:
            r = Adw.ActionRow()
            r.set_title("履歴はまだありません" if IS_JA else "No clipboard entries yet")
            r.add_prefix(Gtk.Image.new_from_icon_name("edit-paste-symbolic"))
            self.grp.add(r)
            return

        for item in self.history:
            single_line = " ".join(item.splitlines())
            preview = single_line[:80] + ("..." if len(single_line) > 80 else "")
            row = Adw.ActionRow()
            row.set_title(preview)
            row.set_subtitle(f"{len(item)} chars")
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name("edit-copy-symbolic"))
            row.connect("activated", lambda r, t=item: self._copy_entry(t))
            self.grp.add(row)

class ClipboardApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Clipboard", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or ClipboardWindow(application=self)
        win.present()

if __name__ == "__main__":
    ClipboardApp().run(None)
EOF

chmod +x /usr/local/bin/ngeos-clipboard

cat << 'EOF' > /usr/share/applications/org.ngeos.Clipboard.desktop
[Desktop Entry]
Name=NgeOS Clipboard History
Name[ja]=NgeOS クリップボード履歴
Comment=Keep and re-copy clipboard text entries
Comment[ja]=コピーしたテキスト履歴を保持してワンクリックで再コピーします
Exec=/usr/local/bin/ngeos-clipboard
Icon=edit-paste
Terminal=false
Type=Application
Categories=Utility;
EOF

# 30. 専用アプリ⑰：NgeOS ナイトライト＆色温度調整（ngeos-nightlight）
cat << 'EOF' > /usr/local/bin/ngeos-nightlight
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

class NightLightWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS ナイトライト & 色温度" if IS_JA else "NgeOS Night Light & Color Temp")
        self.set_default_size(760, 540)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        grp_p = Adw.PreferencesGroup()
        grp_p.set_title("色温度プリセット" if IS_JA else "Color Temperature Presets")
        box.append(grp_p)

        presets = [
            ("標準昼光 (6500K)", "Standard Daylight (6500K)", 6500),
            ("夕方リラックス (4500K)", "Evening Relax (4500K)", 4500),
            ("深夜ナイトライト (3200K)", "Late Night Warm (3200K)", 3200),
        ]
        for ja_t, en_t, kelvin in presets:
            row = Adw.ActionRow()
            row.set_title(ja_t if IS_JA else en_t)
            row.set_subtitle(f"{kelvin}K")
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name("weather-clear-night-symbolic"))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, k=kelvin: self._apply_temp(k))
            grp_p.add(row)

        grp_c = Adw.PreferencesGroup()
        grp_c.set_title("カスタム色温度 (2000K - 6500K)" if IS_JA else "Custom Color Temperature (2000K - 6500K)")
        box.append(grp_c)

        row_s = Adw.ActionRow()
        row_s.set_title("色温度 (ケルビン)" if IS_JA else "Temperature (Kelvin)")
        self.lbl_k = Gtk.Label(label="4500K")
        adj = Gtk.Adjustment(value=4500, lower=2000, upper=6500, step_increment=100, page_increment=250)
        self.scale = Gtk.Scale(orientation=Gtk.Orientation.HORIZONTAL, adjustment=adj)
        self.scale.set_size_request(220, -1)
        self.scale.set_valign(Gtk.Align.CENTER)
        self.scale.connect("value-changed", lambda s: self.lbl_k.set_label(f"{int(s.get_value())}K"))
        row_s.add_suffix(self.scale)
        row_s.add_suffix(self.lbl_k)
        grp_c.add(row_s)

        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        btn_box.set_halign(Gtk.Align.END)
        box.append(btn_box)

        btn_off = Gtk.Button(label="停止 / リセット" if IS_JA else "Stop / Reset")
        btn_off.connect("clicked", lambda b: self._stop_temp())
        btn_box.append(btn_off)

        btn_apply = Gtk.Button(label="適用" if IS_JA else "Apply")
        btn_apply.add_css_class("suggested-action")
        btn_apply.add_css_class("pill")
        btn_apply.connect("clicked", lambda b: self._apply_temp(int(self.scale.get_value())))
        btn_box.append(btn_apply)

        self.status = Gtk.Label(label="")
        self.status.add_css_class("dim-label")
        self.status.set_halign(Gtk.Align.START)
        box.append(self.status)

    def _stop_temp(self):
        subprocess.run(["pkill", "-x", "wlsunset"], check=False)
        self.status.set_text("色温度フィルターを停止しました" if IS_JA else "Stopped color temperature filter")

    def _apply_temp(self, kelvin):
        self.scale.set_value(kelvin)
        self.lbl_k.set_label(f"{kelvin}K")
        subprocess.run(["pkill", "-x", "wlsunset"], check=False)
        try:
            subprocess.Popen(["wlsunset", "-t", str(kelvin), "-T", str(max(kelvin, 6500))])
            self.status.set_text(
                f"色温度を {kelvin}K に設定しました（Wayland 拡張対応環境で有効）"
                if IS_JA else
                f"Set color temperature to {kelvin}K (active on supported Wayland compositors)"
            )
        except FileNotFoundError:
            self.status.set_text("wlsunset が見つかりません" if IS_JA else "wlsunset not found")

class NightLightApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.NightLight", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or NightLightWindow(application=self)
        win.present()

if __name__ == "__main__":
    NightLightApp().run(None)
EOF

chmod +x /usr/local/bin/ngeos-nightlight

cat << 'EOF' > /usr/share/applications/org.ngeos.NightLight.desktop
[Desktop Entry]
Name=NgeOS Night Light & Color Temp
Name[ja]=NgeOS ナイトライト & 色温度
Comment=Adjust screen color temperature for evening and night use
Comment[ja]=時間帯や好みに合わせて画面の色温度（ブルーライト軽減）を調整します
Exec=/usr/local/bin/ngeos-nightlight
Icon=weather-clear-night
Terminal=false
Type=Application
Categories=Settings;Utility;
EOF

# 31. 専用アプリ⑱：NgeOS キャッシュ＆一時ファイル掃除（ngeos-cleaner）
cat << 'EOF' > /usr/local/bin/ngeos-cleaner
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

def run_in_term(cmd_str):
    subprocess.Popen([
        "cosmic-term", "-e", "bash", "-c",
        f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"
    ])

class CleanerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS キャッシュ & 一時ファイル掃除" if IS_JA else "NgeOS Cache & Cleanup")
        self.set_default_size(760, 520)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        grp = Adw.PreferencesGroup()
        grp.set_title("クリーンアップ操作" if IS_JA else "Cleanup Actions")
        box.append(grp)

        items = [
            (
                "キャッシュ使用量を確認する" if IS_JA else "Check Cache & Temp Usage",
                "~/.cache およびサムネイルキャッシュの容量を表示します" if IS_JA else "Inspect size of ~/.cache and thumbnail directories",
                "folder-saved-search-symbolic",
                "du -sh ~/.cache ~/.cache/thumbnails 2>/dev/null || true"
            ),
            (
                "サムネイルキャッシュを掃除する" if IS_JA else "Clean Thumbnail Cache",
                "~/.cache/thumbnails 内の古いサムネイルを削除します" if IS_JA else "Remove cached thumbnails under ~/.cache/thumbnails",
                "user-trash-symbolic",
                "rm -rf ~/.cache/thumbnails/* && echo 'サムネイルキャッシュを掃除しました。'"
            ),
            (
                "未使用の Flatpak ランタイムを整理する" if IS_JA else "Prune Unused Flatpak Runtimes",
                "どのアプリからも使われていない古いランタイムを削除します" if IS_JA else "Remove unused Flatpak runtimes via flatpak uninstall --unused",
                "edit-clear-symbolic",
                "flatpak uninstall --unused -y"
            ),
        ]

        for title, sub, icon_name, cmd in items:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, c=cmd: run_in_term(c))
            grp.add(row)

class CleanerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.Cleaner", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or CleanerWindow(application=self)
        win.present()

if __name__ == "__main__":
    CleanerApp().run(None)
EOF

chmod +x /usr/local/bin/ngeos-cleaner

cat << 'EOF' > /usr/share/applications/org.ngeos.Cleaner.desktop
[Desktop Entry]
Name=NgeOS Cache & Cleanup
Name[ja]=NgeOS キャッシュ掃除
Comment=Inspect and clean user cache and unused Flatpak runtimes
Comment[ja]=キャッシュ容量の確認やサムネイル・未使用ランタイムの整理を行います
Exec=/usr/local/bin/ngeos-cleaner
Icon=user-trash
Terminal=false
Type=Application
Categories=System;Utility;
EOF

# 32. 専用アプリ⑲：NgeOS 作業セット＆ディスプレイ確認（ngeos-window-helper）
cat << 'EOF' > /usr/local/bin/ngeos-window-helper
#!/usr/bin/env python3
import os
import subprocess
import gi

gi.require_version('Gtk', '4.0')
gi.require_version('Adw', '1')
from gi.repository import Gtk, Adw, Gio

IS_JA = os.environ.get("LANG", "").startswith("ja_JP")

def run_in_term(cmd_str):
    subprocess.Popen([
        "cosmic-term", "-e", "bash", "-c",
        f"{cmd_str}; echo ''; read -p 'Enterキーで閉じます...'"
    ])

class WindowHelperWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.set_title("NgeOS 作業セット & ディスプレイ確認" if IS_JA else "NgeOS Workspaces & Display Helper")
        self.set_default_size(760, 520)

        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)
        root.append(Adw.HeaderBar())

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(720)
        clamp.set_margin_top(24)
        clamp.set_margin_bottom(28)
        clamp.set_margin_start(20)
        clamp.set_margin_end(20)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=20)
        clamp.set_child(box)

        grp = Adw.PreferencesGroup()
        grp.set_title("作業セット起動 & 表示状態確認" if IS_JA else "Workspace Presets & Display Info")
        box.append(grp)

        items = [
            (
                "ブラウジング＋メモ作業セットを起動" if IS_JA else "Launch Browser + Notes Workset",
                "テキストエディタ（Kate）と端末（cosmic-term）を素早く開きます" if IS_JA else "Quickly open Kate editor and cosmic-term",
                "view-dual-symbolic",
                "nohup kate >/dev/null 2>&1 & nohup cosmic-term >/dev/null 2>&1 & echo '作業アプリを起動しました。'"
            ),
            (
                "ディスプレイ・Wayland セッション情報を表示" if IS_JA else "Show Display & Session Info",
                "XDG_SESSION_TYPE / WAYLAND_DISPLAY / DRM 出力状態を確認します" if IS_JA else "Check XDG_SESSION_TYPE, WAYLAND_DISPLAY, and DRM connectors",
                "video-display-symbolic",
                "echo \"SESSION_TYPE=${XDG_SESSION_TYPE:-unknown}\"; echo \"WAYLAND_DISPLAY=${WAYLAND_DISPLAY:-none}\"; for p in /sys/class/drm/card*-*; do [ -e \"$p/status\" ] && echo \"$(basename \"$p\"): $(cat \"$p/status\")\"; done"
            ),
        ]

        for title, sub, icon_name, cmd in items:
            row = Adw.ActionRow()
            row.set_title(title)
            row.set_subtitle(sub)
            row.set_activatable(True)
            row.add_prefix(Gtk.Image.new_from_icon_name(icon_name))
            row.add_suffix(Gtk.Image.new_from_icon_name("go-next-symbolic"))
            row.connect("activated", lambda r, c=cmd: run_in_term(c))
            grp.add(row)

class WindowHelperApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.WindowHelper", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or WindowHelperWindow(application=self)
        win.present()

if __name__ == "__main__":
    WindowHelperApp().run(None)
EOF

chmod +x /usr/local/bin/ngeos-window-helper

cat << 'EOF' > /usr/share/applications/org.ngeos.WindowHelper.desktop
[Desktop Entry]
Name=NgeOS Workspaces & Display Helper
Name[ja]=NgeOS 作業セット & ディスプレイ確認
Comment=Launch common work apps and inspect display/session status
Comment[ja]=作業アプリの起動やディスプレイ・セッション状態の確認を行います
Exec=/usr/local/bin/ngeos-window-helper
Icon=video-display
Terminal=false
Type=Application
Categories=System;Utility;
EOF

update-desktop-database /usr/share/applications || true

# ==============================================================================
# 修正パッチ（日英両対応）：言語パック同梱・GRUB/EFI・動的ロケール同期・独自アプリ多言語追従
# ==============================================================================

# A. 言語除外設定を解除し、英語・日本語の両言語パックと UEFI GRUB パッケージを導入
sed -i '/^override_install_langs/d' /etc/dnf/dnf.conf 2>/dev/null || true
dnf5 install -y \
    glibc-langpack-en \
    glibc-langpack-ja \
    glibc-common \
    grub2-efi-x64 \
    grub2-efi-x64-modules \
    shim-x64 \
    efibootmgr

# B. デフォルトロケールは英語（en_US.UTF-8）を維持（必要に応じて OOBE や設定で変更）
if [ ! -f /etc/locale.conf ]; then
    cat << 'EOF' > /etc/locale.conf
LANG=en_US.UTF-8
LC_MESSAGES=en_US.UTF-8
EOF
fi

systemctl enable systemd-localed.service || true

# C. 現在の /etc/locale.conf を読み込み、COSMIC / ユーザーセッションへそのまま反映する同期処理
cat << 'EOF' > /usr/local/bin/ngeos-sync-locale
#!/bin/bash
CUR_LANG=""
CUR_MESSAGES=""

if [ -f /etc/locale.conf ]; then
    while IFS='=' read -r k v; do
        v="${v%\"}"
        v="${v#\"}"
        case "$k" in
            LANG) CUR_LANG="$v" ;;
            LC_MESSAGES) CUR_MESSAGES="$v" ;;
        esac
    done < /etc/locale.conf
fi

TARGET_LANG="${CUR_LANG:-${LANG:-en_US.UTF-8}}"
TARGET_MSG="${CUR_MESSAGES:-$TARGET_LANG}"

mkdir -p "$HOME/.config/environment.d"
cat << LOC_EOF > "$HOME/.config/environment.d/10-ngeos-locale.conf"
LANG=$TARGET_LANG
LC_MESSAGES=$TARGET_MSG
LOC_EOF

export LANG="$TARGET_LANG"
export LC_MESSAGES="$TARGET_MSG"
systemctl --user import-environment LANG LC_MESSAGES 2>/dev/null || true
dbus-update-activation-environment --systemd LANG LC_MESSAGES 2>/dev/null || true
EOF
chmod +x /usr/local/bin/ngeos-sync-locale

cat << 'EOF' > /etc/profile.d/ngeos-locale.sh
if [ -f /etc/locale.conf ]; then
    while IFS='=' read -r k v; do
        v="${v%\"}"
        v="${v#\"}"
        case "$k" in
            LANG) [ -n "$v" ] && export LANG="$v" ;;
            LC_MESSAGES) [ -n "$v" ] && export LC_MESSAGES="$v" ;;
        esac
    done < /etc/locale.conf
fi
EOF
chmod +x /etc/profile.d/ngeos-locale.sh

cat << 'EOF' > /etc/xdg/autostart/ngeos-locale-sync.desktop
[Desktop Entry]
Name=NgeOS Locale Sync
Exec=/usr/local/bin/ngeos-sync-locale
Type=Application
X-COSMIC-OnlyShowIn=COSMIC
NoDisplay=true
EOF

if [ -f /usr/local/bin/ngeos-first-boot ]; then
    sed -i 's|^cosmic-initial-setup|/usr/local/bin/ngeos-sync-locale\ncosmic-initial-setup|' /usr/local/bin/ngeos-first-boot
fi

# D. 独自アプリ（/usr/local/bin/ngeos-*）が現在のロケール（英語/日本語）に追従するよう更新
python3 - << 'PYEOF'
import glob

old_pattern = 'IS_JA = os.environ.get("LANG", "").startswith("ja_JP")'
new_code = '''def _ngeos_detect_ja():
    import locale as _loc
    for _k in ("LC_ALL", "LC_MESSAGES", "LANG"):
        _v = os.environ.get(_k, "")
        if _v:
            return _v.lower().startswith("ja")
    _lang_list = os.environ.get("LANGUAGE", "")
    if _lang_list:
        _first = _lang_list.split(":")[0].strip().lower()
        if _first:
            return _first.startswith("ja")
    try:
        if os.path.exists("/etc/locale.conf"):
            with open("/etc/locale.conf", "r", encoding="utf-8") as _f:
                for _line in _f:
                    if _line.startswith("LANG="):
                        _val = _line.split("=", 1)[1].strip().strip('"').lower()
                        if _val:
                            return _val.startswith("ja")
    except Exception:
        pass
    try:
        return (_loc.getlocale()[0] or "").lower().startswith("ja")
    except Exception:
        return False

IS_JA = _ngeos_detect_ja()'''

for path in glob.glob("/usr/local/bin/ngeos-*"):
    try:
        with open(path, "r", encoding="utf-8") as f:
            src = f.read()
        if old_pattern in src:
            src = src.replace(old_pattern, new_code)
            with open(path, "w", encoding="utf-8") as f:
                f.write(src)
    except Exception:
        pass
PYEOF

# ==============================================================================
# インストーラー修正：UEFI GRUB書き込み・600MB EFI対応・日英ロケール同期
# ==============================================================================

sed -i '/^override_install_langs/d' /etc/dnf/dnf.conf 2>/dev/null || true
dnf5 install -y \
    glibc-langpack-en \
    glibc-langpack-ja \
    glibc-common \
    grub2-efi-x64 \
    grub2-efi-x64-modules \
    shim-x64 \
    efibootmgr
systemctl enable systemd-localed.service || true

cat << 'EOF' > /usr/local/bin/ngeos-installer
#!/usr/bin/env bash
set -euo pipefail

TARGET_DISK="${1:-}"
EFI_PART="${2:-}"
LOCALE_CHOICE="${3:-en_US.UTF-8}"

if [ -z "$TARGET_DISK" ] || [ -z "$EFI_PART" ]; then
    echo "Usage: ngeos-installer <target-disk> <600mb-efi-partition> [en_US.UTF-8|ja_JP.UTF-8]"
    echo "Example: ngeos-installer /dev/nvme0n1 /dev/nvme0n1p1 ja_JP.UTF-8"
    exit 1
fi

if [ ! -d /sys/firmware/efi ]; then
    echo "ERROR: System is not booted in UEFI mode (/sys/firmware/efi missing)."
    exit 1
fi

FSTYPE_EFI=$(blkid -o value -s TYPE "$EFI_PART" 2>/dev/null || true)
if [ "$FSTYPE_EFI" != "vfat" ]; then
    echo "Formatting $EFI_PART as FAT32 (vfat) for 600MB EFI System Partition..."
    mkfs.vfat -F 32 "$EFI_PART"
fi

mkdir -p /mnt/ngeos-install/boot/efi
mountpoint -q /mnt/ngeos-install/boot/efi || mount "$EFI_PART" /mnt/ngeos-install/boot/efi

BOOTC_ARGS=(install to-disk --filesystem ext4 --bootloader grub)
if ! efibootmgr >/dev/null 2>&1; then
    BOOTC_ARGS+=(--no-nvram)
fi
BOOTC_ARGS+=("$TARGET_DISK")

echo "Running: bootc ${BOOTC_ARGS[*]}"
bootc "${BOOTC_ARGS[@]}"

mkdir -p /mnt/ngeos-install/etc
if [ "$LOCALE_CHOICE" = "ja_JP.UTF-8" ]; then
    printf 'LANG=ja_JP.UTF-8\nLC_MESSAGES=ja_JP.UTF-8\nLANGUAGE=ja_JP:ja\n' > /mnt/ngeos-install/etc/locale.conf
else
    printf 'LANG=en_US.UTF-8\nLC_MESSAGES=en_US.UTF-8\n' > /mnt/ngeos-install/etc/locale.conf
fi

echo "NgeOS installation completed on $TARGET_DISK (EFI: $EFI_PART, Locale: $LOCALE_CHOICE)."
EOF
chmod +x /usr/local/bin/ngeos-installer
# ==============================================================================
# OOBE 言語選択（英語 / 日本語）→ /etc/locale.conf & COSMIC セッション反映
# ==============================================================================

cat << 'EOF' > /usr/local/bin/ngeos-oobe-locale
#!/usr/bin/env bash
set -euo pipefail

CHOSEN_LOCALE=""

# 1. GUI（GTK4/PyGObject）が使える場合は言語選択ダイアログを表示
if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] && python3 - << 'PYCHECK' 2>/dev/null
import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
PYCHECK
then
    CHOSEN_LOCALE=$(python3 - << 'PYDIALOG'
import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Gtk, Adw, Gio

class LangDialogApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.OobeLocale", flags=Gio.ApplicationFlags.FLAGS_NONE)
        self.selected = "en_US.UTF-8"

    def do_activate(self):
        win = Adw.ApplicationWindow(application=self)
        win.set_title("NgeOS Language / 言語選択")
        win.set_default_size(460, 260)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
        box.set_margin_top(24)
        box.set_margin_bottom(24)
        box.set_margin_start(24)
        box.set_margin_end(24)
        win.set_content(box)

        lbl_title = Gtk.Label(label="Choose Language / 言語を選択してください")
        lbl_title.add_css_class("title-2")
        box.append(lbl_title)

        lbl_sub = Gtk.Label(label="Applied to /etc/locale.conf, COSMIC session, and NgeOS apps.\n/etc/locale.conf・COSMIC・独自アプリに反映されます。")
        lbl_sub.set_justify(Gtk.Justification.CENTER)
        box.append(lbl_sub)

        btn_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=14)
        btn_box.set_halign(Gtk.Align.CENTER)
        box.append(btn_box)

        btn_en = Gtk.Button(label="English (en_US.UTF-8)")
        btn_en.add_css_class("pill")
        def pick_en(_b):
            self.selected = "en_US.UTF-8"
            win.close()
        btn_en.connect("clicked", pick_en)
        btn_box.append(btn_en)

        btn_ja = Gtk.Button(label="日本語 (ja_JP.UTF-8)")
        btn_ja.add_css_class("suggested-action")
        btn_ja.add_css_class("pill")
        def pick_ja(_b):
            self.selected = "ja_JP.UTF-8"
            win.close()
        btn_ja.connect("clicked", pick_ja)
        btn_box.append(btn_ja)

        win.present()

app = LangDialogApp()
app.run(None)
print(app.selected)
PYDIALOG
)
fi

# 2. GUI が使えない環境（コンソール/OEM前段など）ではテキスト選択にフォールバック
if [ -z "$CHOSEN_LOCALE" ]; then
    echo "Select system language / 言語を選択してください:"
    echo "  1) English (en_US.UTF-8)"
    echo "  2) 日本語 (ja_JP.UTF-8)"
    read -r -p "[1/2] (default: 1): " ans || true
    case "${ans:-1}" in
        2|ja|JA|j|J) CHOSEN_LOCALE="ja_JP.UTF-8" ;;
        *)             CHOSEN_LOCALE="en_US.UTF-8" ;;
    esac
fi

# 3. /etc/locale.conf と systemd-localed へ反映（root権限がある場合）
if [ "$(id -u)" -eq 0 ]; then
    if [ "$CHOSEN_LOCALE" = "ja_JP.UTF-8" ]; then
        cat << 'EOF' > /etc/locale.conf
LANG=ja_JP.UTF-8
LC_MESSAGES=ja_JP.UTF-8
LANGUAGE=ja_JP:ja
EOF
    else
        cat << 'EOF' > /etc/locale.conf
LANG=en_US.UTF-8
LC_MESSAGES=en_US.UTF-8
EOF
    fi
    command -v localectl >/dev/null 2>&1 && localectl set-locale "LANG=$CHOSEN_LOCALE" 2>/dev/null || true
elif command -v pkexec >/dev/null 2>&1; then
    if [ "$CHOSEN_LOCALE" = "ja_JP.UTF-8" ]; then
        pkexec sh -c 'printf "LANG=ja_JP.UTF-8\nLC_MESSAGES=ja_JP.UTF-8\nLANGUAGE=ja_JP:ja\n" > /etc/locale.conf && (command -v localectl >/dev/null 2>&1 && localectl set-locale LANG=ja_JP.UTF-8 || true)' || true
    else
        pkexec sh -c 'printf "LANG=en_US.UTF-8\nLC_MESSAGES=en_US.UTF-8\n" > /etc/locale.conf && (command -v localectl >/dev/null 2>&1 && localectl set-locale LANG=en_US.UTF-8 || true)' || true
    fi
fi

# 4. 現在のユーザーセッション・COSMIC 用環境変数へ反映
mkdir -p "$HOME/.config/environment.d"
if [ "$CHOSEN_LOCALE" = "ja_JP.UTF-8" ]; then
    cat << 'EOF' > "$HOME/.config/environment.d/10-ngeos-locale.conf"
LANG=ja_JP.UTF-8
LC_MESSAGES=ja_JP.UTF-8
LANGUAGE=ja_JP:ja
EOF
    export LANG="ja_JP.UTF-8" LC_MESSAGES="ja_JP.UTF-8" LANGUAGE="ja_JP:ja"
    systemctl --user import-environment LANG LC_MESSAGES LANGUAGE 2>/dev/null || true
    dbus-update-activation-environment --systemd LANG LC_MESSAGES LANGUAGE 2>/dev/null || true
else
    cat << 'EOF' > "$HOME/.config/environment.d/10-ngeos-locale.conf"
LANG=en_US.UTF-8
LC_MESSAGES=en_US.UTF-8
EOF
    export LANG="en_US.UTF-8" LC_MESSAGES="en_US.UTF-8"
    systemctl --user unset-environment LANGUAGE 2>/dev/null || true
    systemctl --user import-environment LANG LC_MESSAGES 2>/dev/null || true
    dbus-update-activation-environment --systemd LANG LC_MESSAGES 2>/dev/null || true
fi
EOF
chmod +x /usr/local/bin/ngeos-oobe-locale
# ==============================================================================
# NgeOS ビルド統合修正：
# 1. glibc-langpack-en / ja と UEFI GRUB / efibootmgr の導入
# 2. インストーラー（600MB EFI・UEFI GRUB・言語選択）と OOBE 言語選択の組み込み
# 3. /etc/locale.conf と COSMIC セッション環境変数の自動同期（英語/日本語どちらも維持）
# 4. NgeOS 独自アプリ（/usr/local/bin/ngeos-*）の動的言語判定への更新
# ==============================================================================

sed -i '/^override_install_langs/d' /etc/dnf/dnf.conf 2>/dev/null || true
dnf5 install -y \
    glibc-langpack-en \
    glibc-langpack-ja \
    glibc-common \
    grub2-efi-x64 \
    grub2-efi-x64-modules \
    shim-x64 \
    efibootmgr

systemctl enable systemd-localed.service || true

# デフォルトは英語（en_US.UTF-8）を維持しつつ、選択や設定変更で切り替えられるようにする
if [ ! -f /etc/locale.conf ]; then
    cat << 'EOF' > /etc/locale.conf
LANG=en_US.UTF-8
LC_MESSAGES=en_US.UTF-8
EOF
fi

# 言語選択（English / 日本語）→ /etc/locale.conf & COSMIC セッション反映共通関数
cat << 'EOF' > /usr/local/bin/ngeos-apply-locale
#!/usr/bin/env bash
set -euo pipefail

LOCALE_VAL="${1:-en_US.UTF-8}"
case "$LOCALE_VAL" in
    ja|ja_JP|ja_JP.UTF-8|ja_JP.utf8)
        TARGET_LANG="ja_JP.UTF-8"
        TARGET_MSG="ja_JP.UTF-8"
        TARGET_LANGUAGE="ja_JP:ja"
        ;;
    *)
        TARGET_LANG="en_US.UTF-8"
        TARGET_MSG="en_US.UTF-8"
        TARGET_LANGUAGE=""
        ;;
esac

if [ "$(id -u)" -eq 0 ]; then
    if [ -n "$TARGET_LANGUAGE" ]; then
        printf 'LANG=%s\nLC_MESSAGES=%s\nLANGUAGE=%s\n' "$TARGET_LANG" "$TARGET_MSG" "$TARGET_LANGUAGE" > /etc/locale.conf
    else
        printf 'LANG=%s\nLC_MESSAGES=%s\n' "$TARGET_LANG" "$TARGET_MSG" > /etc/locale.conf
    fi
    command -v localectl >/dev/null 2>&1 && localectl set-locale "LANG=$TARGET_LANG" 2>/dev/null || true
elif command -v pkexec >/dev/null 2>&1; then
    if [ -n "$TARGET_LANGUAGE" ]; then
        pkexec sh -c "printf 'LANG=%s\nLC_MESSAGES=%s\nLANGUAGE=%s\n' '$TARGET_LANG' '$TARGET_MSG' '$TARGET_LANGUAGE' > /etc/locale.conf" 2>/dev/null || true
    else
        pkexec sh -c "printf 'LANG=%s\nLC_MESSAGES=%s\n' '$TARGET_LANG' '$TARGET_MSG' > /etc/locale.conf" 2>/dev/null || true
    fi
fi

if [ -n "${HOME:-}" ]; then
    mkdir -p "$HOME/.config/environment.d"
    if [ -n "$TARGET_LANGUAGE" ]; then
        printf 'LANG=%s\nLC_MESSAGES=%s\nLANGUAGE=%s\n' "$TARGET_LANG" "$TARGET_MSG" "$TARGET_LANGUAGE" > "$HOME/.config/environment.d/10-ngeos-locale.conf"
    else
        printf 'LANG=%s\nLC_MESSAGES=%s\n' "$TARGET_LANG" "$TARGET_MSG" > "$HOME/.config/environment.d/10-ngeos-locale.conf"
    fi
fi

export LANG="$TARGET_LANG" LC_MESSAGES="$TARGET_MSG"
if [ -n "$TARGET_LANGUAGE" ]; then
    export LANGUAGE="$TARGET_LANGUAGE"
    systemctl --user import-environment LANG LC_MESSAGES LANGUAGE 2>/dev/null || true
    dbus-update-activation-environment --systemd LANG LC_MESSAGES LANGUAGE 2>/dev/null || true
else
    unset LANGUAGE 2>/dev/null || true
    systemctl --user unset-environment LANGUAGE 2>/dev/null || true
    systemctl --user import-environment LANG LC_MESSAGES 2>/dev/null || true
    dbus-update-activation-environment --systemd LANG LC_MESSAGES 2>/dev/null || true
fi
EOF
chmod +x /usr/local/bin/ngeos-apply-locale

# 現在の /etc/locale.conf を COSMIC / ユーザーセッションへ同期するスクリプト
cat << 'EOF' > /usr/local/bin/ngeos-sync-locale
#!/usr/bin/env bash
set -euo pipefail

CUR_LANG=""
if [ -f /etc/locale.conf ]; then
    while IFS='=' read -r k v; do
        v="${v%\"}"
        v="${v#\"}"
        if [ "$k" = "LANG" ] && [ -n "$v" ]; then
            CUR_LANG="$v"
            break
        fi
    done < /etc/locale.conf
fi

exec /usr/local/bin/ngeos-apply-locale "${CUR_LANG:-${LANG:-en_US.UTF-8}}"
EOF
chmod +x /usr/local/bin/ngeos-sync-locale

cat << 'EOF' > /etc/profile.d/ngeos-locale.sh
if [ -f /etc/locale.conf ]; then
    while IFS='=' read -r k v; do
        v="${v%\"}"
        v="${v#\"}"
        case "$k" in
            LANG) [ -n "$v" ] && export LANG="$v" ;;
            LC_MESSAGES) [ -n "$v" ] && export LC_MESSAGES="$v" ;;
            LANGUAGE) [ -n "$v" ] && export LANGUAGE="$v" ;;
        esac
    done < /etc/locale.conf
fi
EOF
chmod +x /etc/profile.d/ngeos-locale.sh

cat << 'EOF' > /etc/xdg/autostart/ngeos-locale-sync.desktop
[Desktop Entry]
Name=NgeOS Locale Sync
Exec=/usr/local/bin/ngeos-sync-locale
Type=Application
X-COSMIC-OnlyShowIn=COSMIC
NoDisplay=true
EOF

# 言語選択ダイアログ／プロンプト（English / 日本語）
cat << 'EOF' > /usr/local/bin/ngeos-select-lang
#!/usr/bin/env bash
set -euo pipefail

CHOSEN="en_US.UTF-8"
if [ -n "${DISPLAY:-}${WAYLAND_DISPLAY:-}" ] && python3 - << 'PYCHK' 2>/dev/null
import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
PYCHK
then
    CHOSEN=$(python3 - << 'PYUI'
import gi
gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Gtk, Adw, Gio

class LangApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.LangSelect", flags=Gio.ApplicationFlags.FLAGS_NONE)
        self.loc = "en_US.UTF-8"

    def do_activate(self):
        win = Adw.ApplicationWindow(application=self)
        win.set_title("Language / 言語選択")
        win.set_default_size(440, 230)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
        box.set_margin_top(24)
        box.set_margin_bottom(24)
        box.set_margin_start(24)
        box.set_margin_end(24)
        win.set_content(box)

        title = Gtk.Label(label="Select Language / 言語を選択してください")
        title.add_css_class("title-3")
        box.append(title)

        desc = Gtk.Label(label="English or Japanese (日本語)\nBoth language packs are included.")
        desc.set_justify(Gtk.Justification.CENTER)
        box.append(desc)

        hb = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=14)
        hb.set_halign(Gtk.Align.CENTER)
        box.append(hb)

        btn_en = Gtk.Button(label="English")
        btn_en.connect("clicked", lambda _b: (setattr(self, "loc", "en_US.UTF-8"), win.close()))
        hb.append(btn_en)

        btn_ja = Gtk.Button(label="日本語")
        btn_ja.add_css_class("suggested-action")
        btn_ja.connect("clicked", lambda _b: (setattr(self, "loc", "ja_JP.UTF-8"), win.close()))
        hb.append(btn_ja)

        win.present()

app = LangApp()
app.run(None)
print(app.loc)
PYUI
)
else
    echo "Select language / 言語を選択してください:"
    echo "  1) English (en_US.UTF-8)"
    echo "  2) 日本語 (ja_JP.UTF-8)"
    read -r -p "[1/2] (default: 1): " ans || true
    case "${ans:-1}" in
        2|ja|JA|j|J) CHOSEN="ja_JP.UTF-8" ;;
        *)             CHOSEN="en_US.UTF-8" ;;
    esac
fi

/usr/local/bin/ngeos-apply-locale "$CHOSEN"
printf '%s\n' "$CHOSEN"
EOF
chmod +x /usr/local/bin/ngeos-select-lang

# インストーラー本体（600MB EFI パーティション・UEFI GRUB・言語選択対応）
cat << 'EOF' > /usr/local/bin/ngeos-installer
#!/usr/bin/env bash
set -euo pipefail

TARGET_DISK="${1:-}"
EFI_PART="${2:-}"
LOCALE_ARG="${3:-}"

if [ -z "$TARGET_DISK" ] || [ -z "$EFI_PART" ]; then
    echo "Usage: ngeos-installer <target-disk> <600mb-efi-partition> [en_US.UTF-8|ja_JP.UTF-8]"
    exit 1
fi

if [ -z "$LOCALE_ARG" ]; then
    LOCALE_ARG=$(/usr/local/bin/ngeos-select-lang | tail -n 1)
else
    /usr/local/bin/ngeos-apply-locale "$LOCALE_ARG"
fi

if [ ! -d /sys/firmware/efi ]; then
    echo "ERROR: UEFI mode is required (/sys/firmware/efi not found)."
    exit 1
fi

EFI_FS=$(blkid -o value -s TYPE "$EFI_PART" 2>/dev/null || true)
if [ "$EFI_FS" != "vfat" ]; then
    mkfs.vfat -F 32 "$EFI_PART"
fi

mkdir -p /mnt/ngeos-target/boot/efi
mountpoint -q /mnt/ngeos-target/boot/efi || mount "$EFI_PART" /mnt/ngeos-target/boot/efi

BOOTC_CMD=(bootc install to-disk --filesystem ext4 --bootloader grub)
if ! efibootmgr >/dev/null 2>&1; then
    BOOTC_CMD+=(--no-nvram)
fi
BOOTC_CMD+=("$TARGET_DISK")

"${BOOTC_CMD[@]}"

mkdir -p /mnt/ngeos-target/etc
if [ "$LOCALE_ARG" = "ja_JP.UTF-8" ]; then
    printf 'LANG=ja_JP.UTF-8\nLC_MESSAGES=ja_JP.UTF-8\nLANGUAGE=ja_JP:ja\n' > /mnt/ngeos-target/etc/locale.conf
else
    printf 'LANG=en_US.UTF-8\nLC_MESSAGES=en_US.UTF-8\n' > /mnt/ngeos-target/etc/locale.conf
fi

echo "Installed NgeOS to $TARGET_DISK (EFI: $EFI_PART, Locale: $LOCALE_ARG)"
EOF
chmod +x /usr/local/bin/ngeos-installer

# ngeos-first-boot で言語選択と同期をセットアップ前に実行
if [ -f /usr/local/bin/ngeos-first-boot ]; then
    if ! grep -q "ngeos-select-lang" /usr/local/bin/ngeos-first-boot; then
        sed -i 's|^cosmic-initial-setup|/usr/local/bin/ngeos-select-lang >/dev/null\ncosmic-initial-setup|' /usr/local/bin/ngeos-first-boot
    fi
fi

# すべての ngeos-* 独自アプリの IS_JA 判定を動的追従へ一括更新
python3 - << 'PYPATCH'
import glob

old_line = 'IS_JA = os.environ.get("LANG", "").startswith("ja_JP")'
new_block = '''def _ngeos_is_ja():
    import locale as _loc
    for _k in ("LC_ALL", "LC_MESSAGES", "LANG"):
        _v = os.environ.get(_k, "")
        if _v:
            return _v.lower().startswith("ja")
    _langs = os.environ.get("LANGUAGE", "")
    if _langs:
        _first = _langs.split(":")[0].strip().lower()
        if _first:
            return _first.startswith("ja")
    try:
        if os.path.exists("/etc/locale.conf"):
            with open("/etc/locale.conf", "r", encoding="utf-8") as _f:
                for _l in _f:
                    if _l.startswith("LANG="):
                        _val = _l.split("=", 1)[1].strip().strip('"').lower()
                        if _val:
                            return _val.startswith("ja")
    except Exception:
        pass
    try:
        return (_loc.getlocale()[0] or "").lower().startswith("ja")
    except Exception:
        return False

IS_JA = _ngeos_is_ja()'''

for p in glob.glob("/usr/local/bin/ngeos-*"):
    try:
        with open(p, "r", encoding="utf-8") as f:
            txt = f.read()
        if old_line in txt:
            with open(p, "w", encoding="utf-8") as f:
                f.write(txt.replace(old_line, new_block))
    except Exception:
        pass
PYPATCH

# ==============================================================================
# NgeOS 独自インストーラー画面（GTK4 / libadwaita：言語選択・600MB EFI・bootc実行）
# ==============================================================================
cat << 'EOF' > /usr/local/bin/ngeos-installer-gui
#!/usr/bin/env python3
import json
import os
import subprocess
import threading
import gi

gi.require_version("Gtk", "4.0")
gi.require_version("Adw", "1")
from gi.repository import Gtk, Adw, Gio, GLib


def detect_ja() -> bool:
    for k in ("LC_ALL", "LC_MESSAGES", "LANG"):
        v = os.environ.get(k, "")
        if v:
            return v.lower().startswith("ja")
    langs = os.environ.get("LANGUAGE", "")
    if langs:
        first = langs.split(":")[0].strip().lower()
        if first:
            return first.startswith("ja")
    return False


def list_block_devices():
    disks = []
    efi_parts = []
    try:
        out = subprocess.check_output(
            ["lsblk", "-J", "-o", "NAME,PATH,SIZE,TYPE,FSTYPE,MOUNTPOINT"],
            text=True,
        )
        data = json.loads(out)
        for dev in data.get("blockdevices", []):
            dtype = dev.get("type")
            path = dev.get("path", "")
            size = dev.get("size", "")
            if dtype == "disk" and path:
                disks.append((path, f"{path} ({size})"))
            for child in dev.get("children", []) or []:
                cpath = child.get("path", "")
                csize = child.get("size", "")
                cfstype = child.get("fstype") or "unformatted"
                if cpath and ("600M" in csize or cfstype == "vfat"):
                    efi_parts.append((cpath, f"{cpath} [{csize}, {cfstype}]"))
    except Exception:
        pass
    return disks, efi_parts


class NgeOSInstallerWindow(Adw.ApplicationWindow):
    def __init__(self, **kwargs):
        super().__init__(**kwargs)
        self.ja = detect_ja()
        self.running = False
        self.set_default_size(760, 620)
        self._build_ui()
        self._refresh_texts()

    def _t(self, en: str, ja: str) -> str:
        return ja if self.ja else en

    def _build_ui(self):
        root = Gtk.Box(orientation=Gtk.Orientation.VERTICAL)
        self.set_content(root)

        self.header = Adw.HeaderBar()
        root.append(self.header)

        scrolled = Gtk.ScrolledWindow()
        scrolled.set_vexpand(True)
        root.append(scrolled)

        clamp = Adw.Clamp()
        clamp.set_maximum_size(700)
        clamp.set_margin_top(20)
        clamp.set_margin_bottom(24)
        clamp.set_margin_start(18)
        clamp.set_margin_end(18)
        scrolled.set_child(clamp)

        box = Gtk.Box(orientation=Gtk.Orientation.VERTICAL, spacing=16)
        clamp.set_child(box)

        # 言語選択グループ
        self.grp_lang = Adw.PreferencesGroup()
        box.append(self.grp_lang)

        self.row_lang = Adw.ActionRow()
        self.grp_lang.add(self.row_lang)

        lang_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=8)
        lang_box.set_valign(Gtk.Align.CENTER)
        self.btn_en = Gtk.Button(label="English")
        self.btn_en.connect("clicked", self._on_select_en)
        self.btn_ja = Gtk.Button(label="日本語")
        self.btn_ja.connect("clicked", self._on_select_ja)
        lang_box.append(self.btn_en)
        lang_box.append(self.btn_ja)
        self.row_lang.add_suffix(lang_box)

        # ディスク / 600MB EFI 設定グループ
        self.grp_disk = Adw.PreferencesGroup()
        box.append(self.grp_disk)

        disks, efi_parts = list_block_devices()

        self.row_disk = Adw.EntryRow()
        if disks:
            self.row_disk.set_text(disks[0][0])
        self.grp_disk.add(self.row_disk)

        self.row_efi = Adw.EntryRow()
        if efi_parts:
            self.row_efi.set_text(efi_parts[0][0])
        self.grp_disk.add(self.row_efi)

        self.row_fs = Adw.ComboRow()
        self.row_fs.set_model(Gtk.StringList.new(["ext4", "btrfs", "xfs"]))
        self.grp_disk.add(self.row_fs)

        # 実行ボタンと進捗
        action_box = Gtk.Box(orientation=Gtk.Orientation.HORIZONTAL, spacing=12)
        action_box.set_halign(Gtk.Align.END)
        box.append(action_box)

        self.btn_install = Gtk.Button()
        self.btn_install.add_css_class("suggested-action")
        self.btn_install.add_css_class("pill")
        self.btn_install.connect("clicked", self._on_start_install)
        action_box.append(self.btn_install)

        self.progress = Gtk.ProgressBar()
        self.progress.set_show_text(True)
        box.append(self.progress)

        # ログビュー
        self.grp_log = Adw.PreferencesGroup()
        box.append(self.grp_log)

        frame = Gtk.Frame()
        frame.set_size_request(-1, 220)
        self.log_view = Gtk.TextView()
        self.log_view.set_editable(False)
        self.log_view.set_monospace(True)
        frame.set_child(self.log_view)
        box.append(frame)

    def _refresh_texts(self):
        self.set_title(self._t("NgeOS Installer", "NgeOS インストーラー"))
        self.grp_lang.set_title(self._t("Language", "言語設定"))
        self.row_lang.set_title(self._t("Installer & System Language", "インストーラーとシステムの言語"))
        self.row_lang.set_subtitle(
            self._t(
                "Switch UI immediately and write locale to target system",
                "画面表示を即座に切り替え、インストール先ロケールにも反映します",
            )
        )
        self.grp_disk.set_title(self._t("Partition & Boot Targets", "ディスクと EFI 設定"))
        self.row_disk.set_title(self._t("Target Disk (e.g. /dev/nvme0n1)", "インストール先ディスク（例: /dev/nvme0n1）"))
        self.row_efi.set_title(self._t("600MB EFI Partition (e.g. /dev/sda14)", "600MB EFI パーティション（例: /dev/sda14）"))
        self.row_fs.set_title(self._t("Root Filesystem", "ルートファイルシステム"))
        self.btn_install.set_label(self._t("Install NgeOS", "NgeOS をインストール"))
        self.grp_log.set_title(self._t("Installation Log", "インストールログ"))

    def _apply_locale_env(self, locale_code: str):
        os.environ["LANG"] = locale_code
        os.environ["LC_ALL"] = locale_code
        os.environ["LC_MESSAGES"] = locale_code
        if locale_code.startswith("ja"):
            os.environ["LANGUAGE"] = "ja_JP:ja"
        else:
            os.environ.pop("LANGUAGE", None)
        self.ja = locale_code.startswith("ja")
        self._refresh_texts()

    def _on_select_en(self, _btn):
        self._apply_locale_env("en_US.UTF-8")

    def _on_select_ja(self, _btn):
        self._apply_locale_env("ja_JP.UTF-8")

    def _append_log(self, line: str):
        buf = self.log_view.get_buffer()
        buf.insert(buf.get_end_iter(), line + "\n")

    def _on_start_install(self, _btn):
        if self.running:
            return
        disk = self.row_disk.get_text().strip()
        efi = self.row_efi.get_text().strip()
        fs_idx = self.row_fs.get_selected()
        fs = ["ext4", "btrfs", "xfs"][fs_idx] if fs_idx < 3 else "ext4"
        locale_code = "ja_JP.UTF-8" if self.ja else "en_US.UTF-8"

        if not disk or not efi:
            self._append_log(
                self._t("Please specify both target disk and 600MB EFI partition.", "対象ディスクと600MB EFIパーティションを指定してください。")
            )
            return

        self.running = True
        self.btn_install.set_sensitive(False)
        self.log_view.get_buffer().set_text("")
        self.progress.set_fraction(0.15)
        self.progress.set_text("15%")

        def worker():
            cmd = [
                "pkexec",
                "bash",
                "-c",
                f"""
                set -euo pipefail
                if [ ! -d /sys/firmware/efi ]; then
                    echo "ERROR: Not booted in UEFI mode"
                    exit 1
                fi
                FSTYPE=$(blkid -o value -s TYPE "{efi}" 2>/dev/null || true)
                if [ "$FSTYPE" != "vfat" ]; then
                    mkfs.vfat -F 32 "{efi}"
                fi
                mkdir -p /mnt/ngeos-target/boot/efi
                mountpoint -q /mnt/ngeos-target/boot/efi || mount "{efi}" /mnt/ngeos-target/boot/efi
                BOOTC_ARGS=(install to-disk --filesystem "{fs}" --bootloader grub)
                if ! efibootmgr >/dev/null 2>&1; then
                    BOOTC_ARGS+=(--no-nvram)
                fi
                bootc "${{BOOTC_ARGS[@]}}" "{disk}"
                mkdir -p /mnt/ngeos-target/etc
                if [ "{locale_code}" = "ja_JP.UTF-8" ]; then
                    printf 'LANG=ja_JP.UTF-8\\nLC_MESSAGES=ja_JP.UTF-8\\nLANGUAGE=ja_JP:ja\\n' > /mnt/ngeos-target/etc/locale.conf
                else
                    printf 'LANG=en_US.UTF-8\\nLC_MESSAGES=en_US.UTF-8\\n' > /mnt/ngeos-target/etc/locale.conf
                fi
                """,
            ]
            try:
                proc = subprocess.Popen(cmd, stdout=subprocess.PIPE, stderr=subprocess.STDOUT, text=True)
                for line in proc.stdout:
                    GLib.idle_add(self._append_log, line.rstrip())
                rc = proc.wait()
                GLib.idle_add(self._finish, rc == 0, rc)
            except Exception as exc:
                GLib.idle_add(self._append_log, f"Error: {exc}")
                GLib.idle_add(self._finish, False, 1)

        threading.Thread(target=worker, daemon=True).start()

    def _finish(self, ok: bool, rc: int):
        self.running = False
        self.btn_install.set_sensitive(True)
        self.progress.set_fraction(1.0 if ok else 0.0)
        self.progress.set_text("100%" if ok else "Error")
        if ok:
            self._append_log(self._t("Installation finished successfully.", "インストールが完了しました。再起動してください。"))
        else:
            self._append_log(self._t(f"Installation failed (exit code {rc}).", f"インストールに失敗しました（終了コード: {rc}）。"))


class NgeOSInstallerApp(Adw.Application):
    def __init__(self):
        super().__init__(application_id="org.ngeos.InstallerGui", flags=Gio.ApplicationFlags.FLAGS_NONE)

    def do_activate(self):
        win = self.props.active_window or NgeOSInstallerWindow(application=self)
        win.present()


if __name__ == "__main__":
    NgeOSInstallerApp().run(None)
EOF
chmod +x /usr/local/bin/ngeos-installer-gui

cat << 'EOF' > /usr/share/applications/org.ngeos.InstallerGui.desktop
[Desktop Entry]
Name=NgeOS Installer
Name[ja]=NgeOS インストーラー
Comment=Custom graphical installer for NgeOS (UEFI / 600MB EFI / bootc)
Comment[ja]=NgeOS 用の独自グラフィカルインストーラーです
Exec=/usr/local/bin/ngeos-installer-gui
Icon=system-software-install
Terminal=false
Type=Application
Categories=System;
EOF
update-desktop-database /usr/share/applications || true
