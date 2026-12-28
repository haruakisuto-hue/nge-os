# NgeOS

[日本語](#日本語) | [English](#english)

---
<img width="1366" height="768" alt="image" src="https://github.com/user-attachments/assets/5f777256-d43f-4309-9487-7c0b0b16e1ac" />

## 日本語
本OSにはAIのコードが一部含まれています。
まだ開発中です。近日公開予定。
Nvidia製gpuでは動作しません。ご了承ください。
インストーラーにはlive環境は搭載されていません。
まだベータ版ですので常用機には向きません。（なお、制作者である私は常用しています。）
Next 
**NgeOS** は、`bootc` ベースのイミュータブルな OS 基盤と **XFCE デスクトップ環境** を組み合わせたカスタム OSです。
**n**ext-**ge**nerationの略です。
Linuxというと使いたくなくなってしまうような人でも簡単に使えるOSをつくりたいというコンセプトです。

Ngeの略としては
日本語入力（Fcitx5 + Mozc）・日本語フォント（Noto Sans CJK JP）、Wine / Winetricks、ClamAV、Podman / Distrobox、Flathub に加え、日常操作やメンテナンスを支援する各種 GTK4 / libadwaita ユーティリティを備えています。

### 主な特徴

* **イミュータブル基盤 & XFCE デスクトップ**：`bootc` による堅牢なイメージ管理、XFCE デスクトップ環境・ログイン画面（`lightdm-gtk-greeter` / `lightdm`）、初回起動 OOBE / ウェルカム画面に対応。
* **日本語環境**：Fcitx5 + Mozc（`ja_JP` ロケール自動起動）と Noto Sans CJK JP を標準導入し、Wine 向けフォント共有・置換設定も組み込み。
* **アプリ導入の選択肢**：アプリストア（GNOME Software / Flathub）に加え、Distrobox（`ngeos-deb`）を活用した Debian アプリストア（Synaptic）や `.deb` ダブルクリック導入にも対応。
* **Windows アプリ・ゲーム対応**：Wine / Winetricks と用途別プレフィックス管理、および Flathub / ストア経由の Steam によるゲームプレイに対応。
* **コンテナ & OS 開発**：Podman（Docker 互換）・Distrobox・Git を整備し、隔離環境での開発や OS イメージ作成を支援。
* **Aurora UI テーマ**：全 GTK4 / GTK3 アプリ共通の独自テーマ。角丸ガラス調のカード、アクセント連動の配色、ライト／ダーク自動切替、そして上品なモーション（カードのライズ、スイッチのスプリング、ポップオーバーの出現、フォーカスグローなど）を備えています。モーション低減設定にも対応します。
* **統合設定アプリ（NgeOS コントロールパネル）**：ホーム・システム・パフォーマンス・Bluetooth・ネットワーク・個人用設定・デスクトップ・通知・アプリ権限・サウンド・アプリ・アカウント・時刻と言語・ゲーミング・アクセシビリティ・プライバシー・Ngeセキュリティ・アップデート・便利ツール・自動化・ストレージの 21 ページを、検索付きサイドバーから操作できます。
* **ホーム**：設定アプリを開くと最初に表示される概要ページ。バージョン・稼働時間・メモリ／ストレージ使用量・バッテリー、セキュリティとバックアップの状態をひと目で確認でき、よく使うページへすぐ移動できます。
* **タスクマネージャー**：独自のタスクマネージャー。プロセスの検索・並び替え・終了／強制終了、CPU／メモリ使用率のライブグラフとコア別使用率、systemd サービスの開始／停止／再起動ができます。
* **ファイルマネージャー**：独自のファイルマネージャー「NgeOS Files」。フォルダ移動、名前検索、リスト／グリッド表示、並び替え、新しいフォルダ、名前変更、コピー／切り取り／貼り付け、ゴミ箱（元に戻す・空にする）、「…で開く」、プロパティに対応し、フォルダを開く既定アプリとして登録されます。
* **デスクトップ**：XFCE を採用し、下部パネル + docklike による Windows 風タスクバーを標準にしています。レイアウトは NgeOS 標準に固定し、NgeOS 設定アプリから初期状態に戻せます。既定の壁紙・テーマ・パネル設定は `/etc/skel` に同梱しています。
* **インストーラー**：`disk_config/netinstall.ks` を Fedora Everything netinst ISO に埋め込み、インストール時に NgeOS イメージをレジストリからダウンロードします（ネットダウンロードタイプ）。Anaconda Web UI（言語選択・Asia/Tokyo・jp106）を NgeOS ロゴとダークテーマでブランド化しています。
* **時刻同期**：起動直後に NTP（chrony）を有効化し、時刻を自動同期します。
* **多言語**：主要言語のロケールと言語パックを導入し、設定アプリから言語を切り替えられます。
* **オフラインの更新内容表示**：リリースノートはイメージ内の `release-notes.json` から読み込み、GitHub などのネットワークには依存しません。アップデート画面と初回セットアップウィザードで同じ内容を表示します。
* **Wine の更新**：設定アプリのゲーミングページから、Wine と Winetricks のバージョン確認・更新ができます。
* **メンテナンス**：設定アプリのシステムページで、ディスクの健康状態（SMART）、直近のエラーログ、システム診断を確認できます。
* **セキュリティ（ClamAV）**：`clamav-freshclam` による定義更新、手動／定期スキャン（`ngeos-clamscan.timer`）に対応。
* **便利ツール**：設定アプリの「便利ツール」ページで、ホスト名の変更、起動時アプリの管理、既定のアプリ（Web ブラウザ／ファイルマネージャー）の変更、ホームフォルダのバックアップ作成と復元、ロック・ログアウト・再起動・シャットダウンのクイック操作、シャットダウンの予約ができます。
* **自動化**：設定アプリの「自動化」ページで、週 1 回のクリーンアップ（サムネイル削除・未使用 Flatpak の整理）と毎日の Flatpak アプリ自動更新をオン／オフできます。今すぐ実行と実行ログの確認もできます。
* **ストレージ**：設定アプリの「ストレージ」ページで、ディスク使用量、ホームフォルダの内訳、200 MB 以上の大きいファイル、ゴミ箱の内容確認と空にする操作ができます。

### 組み込みユーティリティ一覧

* **`ngeos-center`**：NgeOS ガイド＆コントロール（初回ウェルカム画面・クイック操作・基本ガイド・免責事項）
* **`ngeos-center-pro`**：NgeOS 統合ハブ Pro
* **`ngeos-hub`**：NgeOS 統合ランチャー（各種ツールへの一括アクセス）
* **`ngeos-update-screen`**：NgeOS アップデート画面（`bootc`・Flatpak・`ngeos-deb`・ClamAV の更新とログ表示）
* **`ngeos-apply-third-party-theme`**：Flatpak / Electron アプリへ Aurora テーマを適用（旧 `ngeos-apply-flatpak-theme`・`ngeos-apply-electron-theme` は統合済みのラッパー）
* **`ngeos-system-manager`**：システム更新＆状態管理（`bootc status`・`bootc upgrade`・ロールバック確認・Flatpak 更新）
* **`ngeos-debian-store`**：Debian アプリストア（Synaptic 起動＆アプリ一覧への自動エクスポート）
* **`ngeos-deb-installer`**：`.deb` パッケージ自動インストーラー
* **`ngeos-wine-manager`**：Wine プレフィックス管理（初期化・`winecfg`・`winetricks`・`tar.zst` バックアップ）
* **`ngeos-task-manager`**：タスクマネージャー（プロセス管理・CPU／メモリのライブグラフ・サービス管理）
* **`ngeos-files`**：ファイルマネージャー（フォルダ移動・検索・コピー／移動・ゴミ箱・表示切替）
* **`ngeos-theme-manager`**：テーマカラー設定（ダーク／ライト基調・プリセットカラー・カスタム HEX）
* **`ngeos-disk-health`**：ディスク寿命・健康診断（`smartctl`・`nvme`・`lsblk` / `df -h`）
* **`ngeos-equalizer`**：オーディオイコライザー（プリセット・帯域別 dB 調整・EasyEffects 連携）
* **`ngeos-battery-health`**：バッテリー寿命・健康診断（健康度目安・サイクル数・`upower` 詳細）
* **`ngeos-doctor`**：システム診断（OS・メモリ／ディスク・ネットワーク・サービス状態）
* **`ngeos-box-setup`**：Distrobox 環境プリセット作成（Ubuntu / Fedora / Arch）
* **`ngeos-dev-kit`**：開発環境セットアップ（`ngeos-dev` コンテナ・VS Code・Git 設定）
* **`ngeos-capture`**：スクリーンショット＆画面録画（`grim` / `slurp` / `wl-clipboard` / `wf-recorder`）
* **`ngeos-net-check`**：ネットワーク診断（IP・ルート・DNS・Ping・NetworkManager）
* **`ngeos-clipboard`**：クリップボード履歴（コピー履歴の保持とワンクリック再コピー）
* **`ngeos-nightlight`**：ナイトライト＆色温度調整（`wlsunset` によるケルビン指定）
* **`ngeos-cleaner`**：キャッシュ＆一時ファイル掃除（サムネイル・未使用 Flatpak ランタイム整理）
* **`ngeos-window-helper`**：作業セット起動＆ディスプレイ確認
* **`ngeos-msinfo`**：システム情報（Windows の msinfo32 相当）
* **`ngeos-ver`**：NgeOS のバージョン情報（winver 相当、`ngever` でも起動）
* **`ngeos-open-tweaks`**：XFCE 設定の起動ツール

### 免責事項

* `.deb` ファイルや外部パッケージ・外部ソースを導入した際のデータ損失や不具合については、一切の責任を負いません。
* OS やアプリケーションのアップデート時に発生した問題についても、一切の責任を負いません。

---

## English
This OS contains some AI-generated code. 
Still under development. Coming soon.Please note that this does not work on NVIDIA GPUs.
The installer does not include a live environment.
NgeOS (short for **N**ext-**GE**neration OS) is a custom, bootc-based immutable operating system featuring the XFCE desktop environment.
**NgeOS** is a custom OS build script and utility suite combining a **`bootc`-based immutable system** with the **XFCE desktop environment**.
It includes Japanese input/fonts (Fcitx5 + Mozc, Noto Sans CJK JP), Wine / Winetricks, ClamAV, Podman / Distrobox, Flathub, and a collection of GTK4 / libadwaita tools for daily tasks and system maintenance.

### Key Features

* **Immutable Base & XFCE Desktop**: Supports `bootc` image updates/status, XFCE desktop & greeter (`lightdm-gtk-greeter` / `lightdm`), first-boot OOBE, and a welcome screen.
* **Japanese Support**: Installs Fcitx5 + Mozc (auto-started on `ja_JP` locale) and Noto Sans CJK JP, including font sharing and replacement mappings for Wine.
* **Flexible App Installation**: Supports GNOME Software (Flathub) as well as a Distrobox-backed (`ngeos-deb`) Debian App Store (Synaptic) and `.deb` double-click installation.
* **Windows Apps & Gaming**: Provides Wine / Winetricks, multi-prefix management, and gaming support via Steam.
* **Containers & OS Development**: Includes Podman (Docker-compatible), Distrobox, and Git for isolated development and OS image workflows.
* **Aurora UI Theme**: A single refined theme for every GTK4 / GTK3 app. It adds rounded glass cards, accent-aware colors, automatic light/dark switching, and subtle motion (card rise, switch spring, popover reveal, focus glow, and more), and respects reduced-motion settings.
* **Unified Settings App (NgeOS Control Panel)**: 21 pages — Home, System, Performance, Bluetooth, Network, Personalization, Desktop, Notifications, App Permissions, Sound, Apps, Accounts, Time & Language, Gaming, Accessibility, Privacy, Nge Security, Update, Extras, Automation, and Storage — reachable from a searchable sidebar.
* **Home**: The first page when Settings opens. It shows the version, uptime, memory and storage usage, battery, and security and backup status at a glance, with shortcuts to common pages.
* **Task Manager**: A custom task manager. Search, sort and end processes (or force end), see live CPU and memory graphs with per-core usage, and start, stop or restart systemd services.
* **File Manager**: A custom file manager, NgeOS Files. It supports folder navigation, name search, list and grid views, sorting, new folders, rename, copy/cut/paste, Trash (restore and empty), Open With, and properties, and it is registered as the default app for opening folders.
* **Desktop**: Uses XFCE with a Windows-style bottom panel and docklike taskbar. The layout is fixed to the NgeOS default and can be reset from NgeOS Settings. Default wallpaper, theme and panel settings ship in `/etc/skel`.
* **Installer**: Embeds `disk_config/netinstall.ks` into a Fedora Everything netinst ISO and downloads the NgeOS image from the registry during install (network-download type). The Anaconda Web UI (language selection, Asia/Tokyo, jp106) is branded with the NgeOS logo and dark theme.
* **Time Sync**: Enables NTP (chrony) on boot and syncs the clock automatically.
* **Multilingual**: Installs locale and language packs for major languages; switch languages in Settings.
* **Offline Release Notes**: Release notes come from `release-notes.json` inside the image. No network or GitHub is needed. The update page and the first-boot wizard show the same content.
* **Wine Updates**: The Gaming page in Settings checks and updates Wine and Winetricks.
* **Maintenance**: The System page in Settings shows disk health (SMART), recent error logs, and system diagnostics.
* **Antivirus Protection (ClamAV)**: Enables signature updates via `clamav-freshclam`, on-demand scans, and daily scheduled scans (`ngeos-clamscan.timer`).
* **Extras**: The Extras page in Settings lets you change the hostname, manage startup apps, change default apps (web browser / file manager), create and restore home folder backups, run quick actions (lock, log out, restart, shut down), and schedule a shutdown.
* **Automation**: The Automation page in Settings turns weekly cleanup (thumbnails and unused Flatpak runtimes) and daily Flatpak app updates on or off. You can also run them now and view the logs.
* **Storage**: The Storage page in Settings shows disk usage, a home folder breakdown, large files (200 MB and more), and lets you view or empty the Trash.

### Included Utilities

* **`ngeos-center`**: NgeOS Control & Guide (first-boot welcome, quick actions, guide, and disclaimer)
* **`ngeos-center-pro`**: NgeOS Control Hub Pro
* **`ngeos-hub`**: NgeOS All-in-One Hub
* **`ngeos-update-screen`**: Update screen with progress bar and logs for `bootc`, Flatpak, `ngeos-deb`, and ClamAV
* **`ngeos-apply-third-party-theme`**: Applies the Aurora theme to Flatpak and Electron apps (the old `ngeos-apply-flatpak-theme` and `ngeos-apply-electron-theme` are now wrappers)
* **`ngeos-system-manager`**: System & `bootc` manager (`bootc status`, `bootc upgrade`, rollback info, Flatpak updates)
* **`ngeos-debian-store`**: Debian App Store (Synaptic launcher with automatic desktop app export)
* **`ngeos-deb-installer`**: Automatic `.deb` package installer via Distrobox
* **`ngeos-wine-manager`**: Wine prefix manager (init, `winecfg`, `winetricks`, `tar.zst` backup)
* **`ngeos-task-manager`**: Task Manager (process list, live CPU/memory graphs, and service management)
* **`ngeos-files`**: File Manager (folder navigation, search, copy/move, Trash, and view modes)
* **`ngeos-theme-manager`**: Theme & color settings (dark/light mode, presets, and custom HEX colors)
* **`ngeos-disk-health`**: Disk health & lifespan tool (`smartctl`, `nvme`, `lsblk` / `df -h`)
* **`ngeos-equalizer`**: Audio equalizer (presets, band gain in dB, and EasyEffects integration)
* **`ngeos-battery-health`**: Battery health & lifespan tool (estimated health %, cycle count, `upower` details)
* **`ngeos-doctor`**: System health diagnostics
* **`ngeos-box-setup`**: Distrobox container presets (Ubuntu / Fedora / Arch)
* **`ngeos-dev-kit`**: Developer setup kit (`ngeos-dev` container, VS Code, Git config)
* **`ngeos-capture`**: Screenshot & screen recording tool (`grim` / `slurp` / `wl-clipboard` / `wf-recorder`)
* **`ngeos-net-check`**: Network diagnostics (IP, routes, DNS, ping, NetworkManager)
* **`ngeos-clipboard`**: Clipboard history manager
* **`ngeos-nightlight`**: Night light & color temperature tool (`wlsunset`)
* **`ngeos-cleaner`**: Cache & cleanup utility (thumbnails and unused Flatpak runtimes)
* **`ngeos-window-helper`**: Workset launcher & display/session inspection
* **`ngeos-msinfo`**: System information (msinfo32 equivalent)
* **`ngeos-ver`**: NgeOS version information (winver equivalent, also `ngever`)
* **`ngeos-open-tweaks`**: Launcher for XFCE settings

### Disclaimer

* No responsibility is assumed for any data loss or damage caused by installing `.deb` files or external packages.
* No responsibility is assumed for any issues or malfunctions occurring during system or application updates.
