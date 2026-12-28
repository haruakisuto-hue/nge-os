# NgeOS ネットワークインストール用 Kickstart
# Fedora Everything netinst ISO に mkksiso で埋め込む。
# インストール時にコンテナイメージをレジストリから取得する（net download タイプ）。

# --- NgeOS installer defaults ---
graphical
lang ja_JP.UTF-8
keyboard --vckeymap=jp106 --xlayouts='jp'
timezone Asia/Tokyo --utc
rootpw --lock
selinux --enforcing
eula --agreed

# ネットワークが必要（イメージをレジストリから取得するため）
network --bootproto=dhcp --device=link --activate

# インストール先の既定（対話画面で変更可能）
zerombr
clearpart --none

# コンテナイメージをレジストリから取得してインストール
ostreecontainer --url ghcr.io/haruakisuto-hue/nge-os:latest --no-signature-verification

%post
# インストール済みシステムを NgeOS 本体イメージ（latest）へ切り替え
bootc switch --mutate-in-place --transport registry ghcr.io/haruakisuto-hue/nge-os:latest
%end
