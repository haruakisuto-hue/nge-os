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
