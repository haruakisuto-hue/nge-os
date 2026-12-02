#!/bin/bash
set -ouex pipefail

# 1. OSの表示名を NgeOS に設定
sed -i 's/^PRETTY_NAME=.*/PRETTY_NAME="NgeOS"/' /usr/lib/os-release
sed -i 's/^NAME=.*/NAME="NgeOS"/' /usr/lib/os-release

# 2. COSMIC デスクトップ環境と標準アプリ群のインストール
dnf5 install -y \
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
    cosmic-terminal \
    cosmic-edit \
    cosmic-store \
    xdg-desktop-portal-cosmic \
    gnome-keyring \
    gvfs-smb \
    NetworkManager-wifi \
    iwlwifi-mvm-firmware

# 3. 日本語入力（Mozc）とフォント（Noto Sans JP）の導入
dnf5 install -y \
    fcitx5-mozc \
    fcitx5-autostart \
    google-noto-sans-cjk-jp-fonts

# 4. COSMIC のログイン画面（cosmic-greeter）を有効化
systemctl enable cosmic-greeter.service

# 5. キャッシュを削除してイメージを軽量化
dnf5 clean all
