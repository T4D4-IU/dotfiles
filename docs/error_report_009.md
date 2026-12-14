# エラーレポート: error_report_009

## 現象・エラーログ
1. **タッチ入力が常に物理モニター（27インチ）側へ飛ぶ**
   - 仮想ディスプレイをメイン画面（`origin:(0,0)`）＋ `scaling:off` にし、Artemis 側を `Absolute` にしても改善せず。
   - 導入中の安定版バージョン：`Sunshine version: 2026.914.233613`（2026年9月14日ビルド）
2. **一度フルスクリーン化したシノネクが通常サイズへ戻る**
   ```text
   [2026-12-14 10:24:08] [launch] Fitting window for candidates=['NEXUS'] on virtual display origin=(0,0) size=2304x1440 (fullscreen=True)
   [2026-12-14 10:24:11] [launch] Window placement result: ok_fullscreen_shortcut
   ```
3. **Artemis 側に普段の作業ウィンドウ（Antigravity 等）が表示される**
   - 仮想ディスプレイをメイン画面へ昇格させる回避策をとっていたため、macOS の仕様で Desktop 1 のウィンドウ群が仮想ディスプレイ側へ移動していた。

## 原因の意味
1. **Sunshine 安定版 `v2026.914` の既知の公式バグ（Issue #5733）**
   - `LizardByte/Sunshine` の macOS 入力実装を `libvirtualhid` へ移行した際のバグ（GitHub Issue #5733: *"macOS mouse on wrong monitor"*）により、マルチディスプレイ環境でマウス／タッチ入力が誤ったモニターへ飛ぶ問題が発生していました。
   - このバグは **2026年10月8日に PR #5739 で修正済み** であり、同公式 Homebrew Tap の `sunshine-beta`（`v2026.1213.143913`＝2026年12月13日ビルド）には修正が取り込まれています。
2. **`sunshine-launch-app` のフルスクリーン判定タイミングバグ**
   - `AXFullScreen` を `true` にした後、アニメーション完了前（`0.4秒`後）に状態を読み直したため `false` と誤認し、フォールバックの `Ctrl+Cmd+F`（フルスクリーン解除トグル）を送って自分で解除してしまっていました。

## 修正計画（何を、何故、どのように修正するか）

* **何を**:
  1. `hosts/macbook/default.nix` の Sunshine を安定版（`sunshine`）から PR #5739 修正済みのベータ版（`sunshine-beta`）へ切り替えます。
  2. `modules/home/darwin/sunshine.nix` を修正し、`Ctrl+Cmd+F` の誤爆を削除するとともに、メインディスプレイ（27インチ）を一切動かさない構成へ戻します。
  3. `~/.config/sunshine/sunshine.conf` で仮想ディスプレイを配信対象（`output_name`）に指定します。

* **何故**:
  - `sunshine-beta`（`v2026.1213`）では macOS マルチモニター時のマウス／タッチ誤送信バグ（Issue #5733 / PR #5739）が修正されているため、27インチモニターをメインのまま維持して普段の作業ウィンドウを一切動かさずに、仮想ディスプレイだけを配信＆タッチ操作できるようになるためです。
  - `AXFullScreen` 単体で正常にフルスクリーン化できていたため、トグル誤爆の原因となる `Ctrl+Cmd+F` フォールバックを削除して安定させるためです。

* **どのように**:
  1. `hosts/macbook/default.nix` の `homebrew.brews` で `"lizardbyte/homebrew/sunshine"` を `"lizardbyte/homebrew/sunshine-beta"` に変更します。
  2. `modules/home/darwin/sunshine.nix` で：
     - `sunshine-display-start` / `sunshine-display-stop` を「メインディスプレイを動かさず、仮想ディスプレイの解像度（`scaling:off` 優先）のみ変更・復元する」動作に戻します。
     - `sunshine-launch-app` から `Ctrl+Cmd+F` 送信を削除し、`AXFullScreen` のみでフルスクリーン化します。
  3. 旧 `sunshine` サービスを停止・アンインストールし、`brew trust --formula lizardbyte/homebrew/sunshine-beta` を実行した上で、`nix run . -- macbook` で `sunshine-beta` と更新済みスクリプトを適用します。
  4. `sunshine-beta` の起動ログから仮想ディスプレイの `device_id` を確認して `sunshine.conf` の `output_name` に設定し、再起動後に仮想ディスプレイが選択されていることを確認します。
