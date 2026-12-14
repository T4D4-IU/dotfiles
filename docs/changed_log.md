# 変更履歴 (PRレビュー対応およびCIエラー修正)

## 1. 変更箇所: `lib/helpers.nix` および `modules/home/common/default.nix`
*   **何故**: GitHub Actions の `macos-home-manager` や `nixos-config` のCIが `infinite recursion encountered`（無限再帰）エラーで失敗していたためです。このエラーは、`modules/home/common/default.nix` の `imports` セクション内でOSを判定するために `pkgs.stdenv.isDarwin` 等を参照したことで発生していました。Home Managerは `pkgs` の構築のために `imports` を評価しようとするため、そこで `pkgs` を参照すると依存関係がループしてしまいます。
*   **どのように**: `lib/helpers.nix` 側で `system` 変数からOSを判定した結果 (`isDarwin`, `isLinux`) を `extraSpecialArgs` に直接追加しました。そして `modules/home/common/default.nix` では、`pkgs` を使わずにその引数 (`isDarwin`, `isLinux`) を受け取って `imports` の条件分岐に使用するように修正しました。

## 2. 変更箇所: `flake.nix` (applyスクリプト部分)
*   **何故**: GitHub Copilot のレビューから、「macOSやWSLでは実際のホスト名(`hostname -s`)が、flake上の名前(`macbook` や `wsl`)と一致しないことが多く、そのまま `nix run .` を実行するとエラーになる可能性がある」との指摘を受けたためです。
*   **どのように**: `HOSTNAME="''${1:-$(hostname -s)}"` とすることで、`nix run . -- wsl` のようにコマンドライン引数からホスト名を直接指定（上書き）できるようにしました。引数がない場合はこれまで通り自動で `hostname -s` を取得して利用します。

## 3. 変更箇所: `hosts/*/home.nix` および `modules/home/common/default.nix` (前回の修正を含む)
*   **何故**: オプション名と引数名の衝突による評価エラーを防止するためです。
*   **どのように**: 各ホストの `home.nix` に直書きされていた `features` ブロックを削除し、純粋に `extraSpecialArgs` から渡される `features` 引数を参照する設計に統一しました。

## 4. 変更箇所: `modules/home/darwin/gui.nix` および `modules/home/linux/gui.nix`
*   **何故**: 前回 `modules/home/common/default.nix` で `options.features` を削除したことで、これらGUIモジュール内に記述されていた `config.features.gui` へのアクセスがエラー（`attribute 'features' missing`）を引き起こしていました。
*   **どのように**: これらのファイルはすでに親モジュール（`common/default.nix`）側で `isDarwin && guiEnabled` や `isLinux && guiEnabled` に基づいて条件付きでインポートされるようになっているため、ファイル内部での `config.features.gui` による条件分岐 (`lib.mkIf`) を削除し、直接パッケージリストを設定するように修正しました。
## 2026-05-16: スマホ・仕事用PC向け独立ターミナル環境（MyHelix）の構築

**1. 何処を変更したか**
* 新規作成: `~/MyHelix/flake.nix`, `~/MyHelix/modules/helix.nix`, `~/MyHelix/modules/zellij.nix` (Dotfiles外)
* 変更: `flake.nix`, `modules/home/common/cli.nix`, `modules/home/common/default.nix` (Dotfiles内)

**2. 何故変更したか**
* ユーザーがスマホなど狭い画面や不安定な回線からSSHで接続する際、ZellijとIDE機能（Helix）を省スペースなUIで利用できるようにするため。
* 会社のセキュリティポリシーに配慮し、巨大なDotfiles全体ではなく、ターミナル環境（HelixとZellij）のみを独立して利用・持ち出し可能にするため。

**3. どのように変更したか**
* Dotfiles外部に `~/MyHelix` という独立したNix Flakeリポジトリを構築し、そこにHelixとZellijの設定を隔離しました。
* スマホ用に省スペースで起動するための専用のラッパースクリプト（`mzj-mobile`, `myhx-mobile`）を定義しました。
* Dotfilesの `flake.nix` の `inputs` に `MyHelix` リポジトリをローカル参照として追加し、`default.nix` を経由してHome Managerモジュールとして読み込むように連携させました。

## 2026-05-17: ドキュメントの最新化（アーキテクチャ変更への追従）

**1. 何処を変更したか**
* 変更: `README.md`, `docs/MAC_SETUP.md`, `docs/WSL_SETUP.md`

**2. 何故変更したか**
* 最近行った「一発適用のApplyスクリプトの導入」「macOSにおけるnix-darwinの標準化」「MyHelix環境へのターミナルIDE分離」といったアーキテクチャの変更が、各セットアップ用ドキュメントに反映されておらず、古いコマンド（`home-manager switch` 等）や古い情報（Neovimの利用等）が残っていたため。

**3. どのように変更したか**
* `README.md`, `MAC_SETUP.md`, `WSL_SETUP.md` 内の適用コマンドをすべて `nix run . -- <hostname>` ベースのものに統一・更新しました。
* エディターの項目にHelix（MyHelixリポジトリ）を追加し、Zellijと共にスマホ対応の省スペースターミナルIDE環境（`mzj-mobile`, `myhx-mobile`）として利用できる旨を各所に追記しました。
* `MAC_SETUP.md` から「nix-darwinの導入（上級者向け）」という時代遅れの記述を削除し、システム設定がnix-darwinで管理されていることを標準の前提として記載しました。

## 2026-05-17: CI最適化（高コストな macOS 専用ランナーの廃止と Linux への統合）

**1. 何処を変更したか**
* 削除: `.github/workflows/macos-check.yml`
* 変更: `.github/workflows/nix-check.yml`
* 新規: `docs/ci_optimization_report.md`

**2. 何故変更したか**
* macOS の Home-manager 構成の CI ビルドが 10分以上と非常に長く、かつ macOS ランナー（`macos-latest`）は Linux ランナーの約10倍と極めて高コストであるため。
* CIで検知したいコードミス（記述エラーや無限再帰等）は、実際にパッケージのコンパイルを行う「ビルド」を行わなくても、安価で高速な Linux ランナー上でドライラン（`nix build ... --dry-run`）を実行するだけで 100% 検出可能であるため。
* 単一属性の `nix eval` では遅延評価により他の複雑な設定（Karabinerなど）のエラーがスルーされるのを防ぐため、`activationPackage` に対するドライランチェックを採用しました。
* macOS 専用ランナーの廃止に伴い、macOS のシステム環境設定 (`nix-darwin`) も検証対象から外れてしまうのを防ぐため、Linux 上で `nix-darwin` のドライランチェックを走らせる必要性があるため。

**3. どのように変更したか**
* 高コストな `.github/workflows/macos-check.yml` を完全に削除しました。
* `.github/workflows/nix-check.yml` の構文チェック（`module-check`）マトリックスに `darwin` を追加し、Linux 上で Darwin 用モジュールの構文チェックを統合しました。
* `.github/workflows/nix-check.yml` に新規ジョブ `macos-hm-check` を追加し、Linux 上で macOS 用 Home Manager 構成 (`t4d4@macbook`) の `activationPackage` ドライラン検証 (`nix build ... --dry-run`) を数十秒で完了させる設計に最適化しました。
* `.github/workflows/nix-check.yml` に新規ジョブ `darwin-config` を追加し、Linux 上で macOS システム構成 (`darwinConfigurations.macbook`) の評価およびドライラン検証 (`nix build ... --dry-run`) を実行するように統合しました。

## 2026-05-18: cliclick の Nix (Homebrew) 導入による自動クリック環境の構築

**1. 何処を変更したか**
* 変更: `hosts/macbook/default.nix`

**2. 何故変更したか**
* ユーザーが希望する、Windowsの「お〜とくりっかー」と同等の機能（ミリ秒単位の間隔指定、クリック種別選択、グローバルホットキー、および**指定したX,Y座標の固定クリック**）を持つ完全無料の自動クリック環境を安全かつスマートに実現するため。
* 当初提案した `macos-auto-clicker` には座標固定クリック機能が存在しないことが発覚したため、方針を転換し、Nix-darwin の Homebrew 連携機能（`homebrew.brews`）を用いて、Mac 向け定番の CLI クリックツール `cliclick` を導入しました。これにより、外部の野良GUIアプリを導入することなく、macOS標準の「ショートカット.app」との連携によって安全で非常に軽量なホットキー付オートクリッカーマクロが構築可能になりました。

**3. どのように変更したか**
* `hosts/macbook/default.nix` の `homebrew.brews` に `"cliclick"` を追加しました。これにより、Nix の宣言的管理下に Homebrew 経由で `cliclick` が自動的にインストールされるようになります。

## 2026-05-21: Sikarugir の追加による Mac での Windows ゲーム動作環境の構築

**1. 何処を変更したか**
* 変更: `hosts/macbook/default.nix`

**2. 何故変更したか**
* Mac上でWindows向けのPCゲームを遊ぶため、Wineskinの後継でApple Silicon対応のオープンソース of Wineラッパーツール「Sikarugir」をHomebrew経由でインストールするため。

**3. どのように変更したか**
* `hosts/macbook/default.nix` の `homebrew.taps` に `"Sikarugir-App/sikarugir"` を追加しました。
* `homebrew.casks` のリストに、アルファベット順（`shottr` の次、`sonobus` の前）で `"sikarugir"` を追加しました。

## 2026-05-24: Background Music の追加による Mac でのアプリ毎音量制御環境の構築

**1. 何処を変更したか**
* 変更: `hosts/macbook/default.nix`

**2. 何故変更したか**
* ユーザーが希望する、Windowsの「EarTrumpet」と同等の機能（Mac上でアプリごとに音量を個別にコントロールできる機能）を持つ完全無料のオープンソースツール「Background Music」を導入するため。
* AppVolumeが将来的に有料となる可能性を考慮し、無料で使い続けられる定番のBackground Musicが選定されたため。

**3. どのように変更したか**
* `hosts/macbook/default.nix` の `homebrew.casks` のリストに、アルファベット順（`appcleaner` の次、`bluestacks` の前）で `"background-music"` を追加しました。

## 2026-10-12: adb コマンド (android-platform-tools) の追加

**1. 何処を変更したか**
* 変更: `hosts/macbook/default.nix`

**2. 何故変更したか**
* ユーザーから `adb` (Android Debug Bridge) コマンドを利用したいという要望があったため。
* macOS環境において、EscrcpyなどのAndroid連携ツールと整合し、かつ最も安定して公式バイナリが提供されるHomebrew Cask (`android-platform-tools`) 経由での導入を行うため。

**3. どのように変更したか**
* `hosts/macbook/default.nix` の `homebrew.casks` リストに、アルファベット順（`anki` の前）で `"android-platform-tools"` を追加しました。

## 2026-10-12: Homebrew bundle の cleanup 廃止に伴う設定変更 (error_report_006 対応)

**1. 何処を変更したか**
* 変更: `hosts/macbook/default.nix`

**2. 何故変更したか**
* Homebrew のアップデートにより `brew bundle` における `--cleanup` スイッチが廃止（disabled）され、nix-darwin 適用時に `Calling the --cleanup switch is disabled!` エラーが発生していたため。

**3. どのように変更したか**
* `hosts/macbook/default.nix` の `homebrew.onActivation.cleanup` を `"uninstall"` から `"none"` に変更しました。これにより廃止されたフラグの呼び出しを回避し、正常に Homebrew bundle 処理が完了するようにしました。

## 2026-10-12: nix-darwin における Homebrew パス (systemPath) および Zsh 統合の追加

**1. 何処を変更したか**
* 変更: `hosts/macbook/default.nix`

**2. 何故変更したか**
* Homebrew（および Cask の `android-platform-tools` 等）でインストールされた CLI バイナリ（`adb`, `cliclick` 等）にシステム全体・シェルから自動的に PATH が通るようにするため。
* 個別のシェル設定にハードコードするのではなく、nix-darwin のベストプラクティスに従い、アーキテクチャ差分（Apple Silicon/Intel）を自動解決する形で宣言的に管理するため。

**3. どのように変更したか**
* `hosts/macbook/default.nix` の引数に `config` を受け取るように変更しました。
* `environment.systemPath` に `"${config.homebrew.prefix}/bin"` を追加し、システム全体の PATH に Homebrew のバイナリディレクトリを自動登録しました。
* `programs.zsh.enable = true;` を追加し、nix-darwin によるシステムレベルの Zsh 統合および補完・PATH 連携を有効化しました。

## 2026-11-06: Blender と Godot の追加 (Homebrew Cask)

**1. 何処を変更したか**
* 変更: `hosts/macbook/default.nix`

**2. 何故変更したか**
* macOS 環境で 3D モデリングソフト「Blender」およびゲームエンジン「Godot（標準版）」を導入して学習・開発を行うため。
* macOS における GPU アクセラレーション（Metal）や OS 権限・アプリバンドル認識の安定性を重視し、本体アプリは Dotfiles の `homebrew.casks` でグローバルに宣言管理し、プロジェクト固有のアドオンや周辺ツールは各プロジェクトディレクトリ（Git / Devbox）で分離管理する構成としたため。

**3. どのように変更したか**
* `hosts/macbook/default.nix` の `homebrew.casks` リストに、アルファベット順で `"blender"`（`background-music` の次、`bluestacks` の前）および `"godot"`（`ghostty` の次、`google-chrome` の前）を追加しました。

## 2026-12-12: Sunshine の追加 (Homebrew Formula / 常駐サービス)

**1. 何処を変更したか**
* 変更: `hosts/macbook/default.nix`

**2. 何故変更したか**
* macOS (`macbook`) 環境を Moonlight 向けのセルフホスト型ゲームストリーミングホストとして利用できるよう、LizardByte 公式の Sunshine（安定版）を導入し、ログイン時に自動起動（常駐）させるため。

**3. どのように変更したか**
* `hosts/macbook/default.nix` の `homebrew.taps` に公式タップ `"LizardByte/homebrew"` を追加しました。
* `homebrew.brews` に `{ name = "lizardbyte/homebrew/sunshine"; start_service = true; }` を追加し、宣言的にインストールおよび `brew services` による自動起動を有効化しました。

## 2026-12-14: Sunshine 向け仮想ディスプレイ環境と自動切替スクリプトの追加

**1. 何処を変更したか**
* 変更: `hosts/macbook/default.nix`, `modules/home/darwin/default.nix`
* 新規: `modules/home/darwin/sunshine.nix`

**2. 何故変更したか**
* Android タブレット／スマホの Moonlight から Steam ゲームおよび通常アプリを起動する際、MacBook 本体の作業用デスクトップを巻き込まず、専用の仮想ディスプレイ上で対象アプリだけを表示（Steam Link 風の体験）できるようにするため。
* macOS では Steam ゲームやフルスクリーンアプリがメインディスプレイに起動する仕様があるため、配信中だけ仮想ディスプレイをメイン画面へ自動切替し、切断時に元の配置へ自動復元する仕組みを dotfiles で宣言的に管理するため。

**3. どのように変更したか**
* `hosts/macbook/default.nix` の `homebrew.casks` に `"betterdisplay"`、`homebrew.brews` に `"displayplacer"` を追加しました。
* `modules/home/darwin/sunshine.nix` を作成し、`~/.local/bin/` に以下3つのスクリプトを Home Manager 経由で配置しました（`modules/home/darwin/default.nix` から自動インポート）。
  * `sunshine-display-start`: 接続前に元のディスプレイ配置をバックアップし、仮想ディスプレイをメイン画面（`origin:(0,0)`）へ切替（クライアント要求の解像度/FPS への自動マッチ対応）＋ WindowServer 安定待機
  * `sunshine-display-stop`: 切断時に元のディスプレイ配置（MacBook メイン）へ自動復元
  * `sunshine-launch-app`: 通常アプリを起動・前面化し、仮想ディスプレイ（メイン画面）の `(0,25)` へ移動・最大化（`--fullscreen` 切替対応）

## 2026-12-14: Sunshine 仮想ディスプレイ運用をメイン画面維持方式へ修正

**1. 何処を変更したか**
* 変更: `modules/home/darwin/sunshine.nix`

**2. 何故変更したか**
* macOS ではメインディスプレイ（`origin:(0,0)`）を仮想ディスプレイへ切り替えると、元のメインモニター（27インチ外部モニター）上の開いているウィンドウ一式（Desktop 1）が仮想ディスプレイ側へ丸ごと移動してしまい、Mac 側が空っぽになりタブレット側に普段の作業ウィンドウが出てしまう挙動が発生したため。
* Sunshine は `output_name` でサブディスプレイである仮想ディスプレイを直接キャプチャできるため、メインディスプレイを動かさず仮想ディスプレイのみを配信・配置対象にする方が安全かつ意図通りの動作になるため。

**3. どのように変更したか**
* `sunshine-display-start` を修正し、メインディスプレイや各画面の `origin` には一切触れず、仮想ディスプレイの解像度・FPS だけをクライアント要求に合わせて変更する動作にしました（現在解像度と一致している場合は何もしない）。
* `sunshine-launch-app` を修正し、`~/.config/sunshine/virtual_display_id` に該当する仮想ディスプレイの実際の座標 `(origin_x, origin_y)` と解像度を取得して、起動したアプリのウィンドウを仮想ディスプレイ座標へ移動・最大化するようにしました。

## 2026-12-14: Sunshine ダイレクトタッチ対応（仮想画面メイン切替＋既存ウィンドウ退避＋フルスクリーン化）

**1. 何処を変更したか**
* 変更: `modules/home/darwin/sunshine.nix`

**2. 何故変更したか**
* Sunshine（macOS 版）の入力実装ではタッチ／絶対座標マウス入力が常に macOS のメインディスプレイ（`origin:(0,0)`）基準で注入される制限があり、サブ画面のままでは Android タブレットからのダイレクトタッチが27インチ側へ飛んでしまうため。
* 仮想ディスプレイをメインへ切り替えた際に macOS が移動させてしまう普段のウィンドウ（Antigravity 等）を自動で27インチ側へ退避しつつ、選択したアプリだけを仮想ディスプレイ上でフルスクリーン表示できるようにするため。

**3. どのように変更したか**
* `sunshine-display-start` で仮想ディスプレイをメイン（`origin:(0,0)`）・物理ディスプレイを隣（`origin:(virt_w,0)`）へ切り替えた直後、仮想ディスプレイ領域内にある既存の可視ウィンドウを AppleScript で自動的に物理ディスプレイ側（`x + virt_w`）へ退避するようにしました。
* `sunshine-display-stop` で元のディスプレイ配置（27インチをメイン）へ復元した後、退避したウィンドウが仮想画面側へ残っている場合に27インチ側へ引き戻す処理を追加しました。
* `sunshine-launch-app` の `--fullscreen` 処理で、`AXFullScreen` 設定後に反映確認し、非対応アプリの場合は `Ctrl+Cmd+F` ショートカット送信へフォールバックするよう強化しました。

## 2026-12-14: Sunshine スクリプトのハング防止・復元堅牢化 (error_report_008 対応)

**1. 何処を変更したか**
* 変更: `modules/home/darwin/sunshine.nix`

**2. 何故変更したか**
* `sunshine-display-start` 内の全可視プロセス走査 AppleScript が約95秒間ブロックする不具合があったため。
* 仮想ディスプレイが一時切断／再認識された状態で `sunshine-display-stop` が走ると、保存済み復元コマンドが `Unable to find screen` で失敗して仮想画面がメインのまま取り残される可能性があったため。

**3. どのように変更したか**
* `sunshine-display-start` から重い全ウィンドウ走査処理を削除し、ディスプレイ切替＋安定待機（約2秒）で確実に完了するようにしました（フルスクリーン化したアプリは独立 Space に表示されるため、他ウィンドウは映りません）。
* `sunshine-display-stop` に最大3回のリトライと、失敗時に現在の `displayplacer list` から物理モニターを自動でメイン（`origin:(0,0)`）へ戻すフォールバック処理を追加しました。
* すべての `displayplacer` / `osascript` 呼び出しに明示的なタイムアウト（5〜15秒）を設定しました。

## 2026-12-14: Sunshine 仮想ディスプレイの非 HiDPI (scaling:off) 優先によるタッチ座標2倍ズレ修正

**1. 何処を変更したか**
* 変更: `modules/home/darwin/sunshine.nix`

**2. 何故変更したか**
* BetterDisplay の仮想ディスプレイが HiDPI（`scaling:on`）だったため、macOS 上の論理座標（例: `2304x1440`）に対して Sunshine が物理ピクセルサイズ（`4608x2880`, `resolution_scale: 100/100`）として座標計算を行い、`Absolute` タッチ入力が 2 倍の座標で送られて右隣の27インチ物理モニターへ着弾していたため。
* アプリ起動からフルスクリーン化までの待機ラグを短くし、元デスクトップが見える時間を最小化するため。

**3. どのように変更したか**
* `sunshine-display-start` の `pick_mode` を変更し、非 HiDPI（`scaling:off` / 1倍等倍）モードを最優先で選択するようにしました（クライアント解像度が一致しない場合でも、現在の仮想ディスプレイ解像度の `scaling:off` モードへ自動切替）。
* `sunshine-launch-app` のウィンドウ出現ポーリング間隔を `0.5s` から `0.2s` へ短縮しました。

## 2026-12-14: Sunshine から macOS 専用フォーク Lumax への移行

**1. 何処を変更したか**
* 新規: `hosts/macbook/lumax.nix`
* 変更: `hosts/macbook/default.nix`, `modules/home/darwin/default.nix`
* 削除: `modules/home/darwin/sunshine.nix`

**2. 何故変更したか**
* 本家 Sunshine 安定版 (`v2026.914`) の macOS マルチディスプレイ時マウス／タッチ誤送信バグ（Issue #5733）およびゲームパッド非対応・BetterDisplay/`displayplacer` 連携の複雑さを解消するため。
* macOS（Apple Silicon）専用フォークである `Lumax`（`saxlamen/Lumax` `v1.0.6`）は、`CGVirtualDisplay` による仮想ディスプレイ自動生成・Core Audio Tap 音声配信・ネイティブ HID ゲームパッド・ScreenCaptureKit ウィンドウ/ディスプレイキャプチャを1つの署名・公証済み macOS メニューバーアプリに統合しているため。

**3. どのように変更したか**
* `hosts/macbook/lumax.nix` を新規作成し、GitHub Releases の `Lumax-macOS-arm64.zip`（`v1.0.6`）を Nix で宣言的に `/Applications/Nix Apps/Lumax.app` として導入する構成にしました。
* `hosts/macbook/default.nix` の `environment.systemPackages` に `lumax.nix` を追加し、不要となった `LizardByte/homebrew` タップ、`sunshine`、`displayplacer`、`betterdisplay` を削除しました。
* 不要となった自作切替スクリプトモジュール `modules/home/darwin/sunshine.nix` を削除し、`modules/home/darwin/default.nix` からインポートを解除しました。

## 2026-12-14: Lumax 向けフルスクリーン起動ヘルパー (lumax-launch-app) の追加

**1. 何処を変更したか**
* 新規: `modules/home/darwin/lumax.nix`
* 変更: `modules/home/darwin/default.nix`

**2. 何故変更したか**
* Lumax で通常アプリ（例: `NEXUS.app`）を起動した際、自動でネイティブフルスクリーン（独立 Space）に入り、他ウィンドウが映らない全画面表示にするため。

**3. どのように変更したか**
* `modules/home/darwin/lumax.nix` を新規作成し、`~/.local/bin/lumax-launch-app` を Home Manager で宣言的に配置しました（`open -a` で起動・前面化し、`AXFullScreen` で確実にフルスクリーン化、5秒タイムアウト付き・トグル誤爆なし）。
* `modules/home/darwin/default.nix` に `./lumax.nix` のインポートを追加しました。

## 2026-12-14: Lumax 起動/終了ヘルパーの iOS ラッパー対応および仮想画面強制移動の強化

**1. 何処を変更したか**
* 変更: `modules/home/darwin/lumax.nix`

**2. 何故変更したか**
* Apple Silicon Mac 上の iOS/iPad 移植アプリ（例: `ドルウェブ.app`, `NEXUS.app`）は `Contents/Info.plist` ではなく `Wrapper/*.app/Info.plist` に本来の Bundle ID やプロセス名（`Dolphin` 等）が格納されており、従来の起動・終了コマンドが対象プロセスを識別できずフルスクリーン化や `Quit` 時の自動終了が失敗していたため。
* 既にフルスクリーン起動中の別アプリがある状態で起動した際、新しいアプリが仮想ディスプレイではない物理モニター側に出てしまうケースがあったため。

**3. どのように変更したか**
* `lumax-launch-app` が `Wrapper/*.app/Info.plist` から `CFBundleIdentifier` とプロセス名を自動解決し、フルスクリーン化前にウィンドウを必ず仮想ディスプレイ（メイン `{0, 25}`）へ移動してから `AXFullScreen` を設定するよう強化しました。
* `lumax-quit-app` を新規追加し、`CFBundleIdentifier` ベースの正規終了（`tell application id ... to quit`）と、ゲーム向け `--force` 時の確実終了（PID 特定による `SIGTERM`）に対応しました。
