# エラーレポート: error_report_008

## エラー文
```text
[2026-12-14 09:56:51] [start] Saved restore command to /tmp/sunshine-display-restore.cmd
[2026-12-14 09:56:51] [start] Promoting virtual=43B1448D-8D86-4035-9E08-8F4EA19D2339 (cg=29) to main client=1920x1200@60 selected=1920x1200@60(scaling=on)
[2026-12-14 09:56:51] [start] Running displayplacer with 2 display(s)
[2026-12-14 09:58:26] [start] Evacuated windows to secondary display (x>=1920): []
[2026-12-14 09:58:26] [start] Display switch and window evacuation completed.
[2026-12-14 09:58:26] [stop] Restoring original display arrangement...
[2026-12-14 09:58:27] [stop] displayplacer restore failed: Unable to find screen 43B1448D-8D86-4035-9E08-8F4EA19D2339 - skipping changes for that screen
```

## エラーの意味
2つの問題が同時に発生しています。

1. **ウィンドウ退避 AppleScript の長時間ブロック（約95秒）**
   - `sunshine-display-start` に追加した `evacuate_windows_to_secondary` が、起動中の全可視アプリケーションプロセスに対して1つずつウィンドウ一覧・属性（`AXFullScreen`, `position`）を問い合わせた結果、応答しないプロセスまたは権限応答待ちによって約95秒間ブロックし、1ウィンドウも移動できずに終了しました。
2. **`displayplacer` 復元時の仮想ディスプレイ一時未検出**
   - 仮想ディスプレイのメイン切替・解像度変更時に BetterDisplay 側で仮想ディスプレイが再初期化（`Contextual screen id: 29 → 30` に変化）され、直後の `sunshine-display-stop` で保存済みの復元コマンドを実行した際に一時的に `43B1448D-8D86-4035-9E08-8F4EA19D2339` が見つからず復元がスキップされました。
   - その結果、現在も仮想ディスプレイ（`1920x1200`）がメイン画面（`origin:(0,0)`）のままになっています。

## 修正計画（何を、何故、どのように修正するか）

* **何を**:
  1. 現在のディスプレイ配置を元の状態（27インチ外部モニターがメイン `origin:(0,0)`、仮想ディスプレイが `origin:(1920,0)`）へ即座に復元します。
  2. `modules/home/darwin/sunshine.nix` の `sunshine-display-start` / `sunshine-display-stop` を修正し、重く不安定な全ウィンドウ走査を廃止するとともに、復元処理を堅牢化します。

* **何故**:
  - macOS のネイティブフルスクリーン（`--fullscreen`）を使えば、フルスクリーン化されたアプリは独立した専用 Space になり他のウィンドウが一切映らなくなるため、重い全ウィンドウ座標移動ループは不要です（フルスクリーン非対応アプリでも、`sunshine-launch-app` 側で対象アプリ以外の非表示 / Hide Others を使う方が高速かつ安全です）。
  - 復元コマンドは、保存済みコマンドが失敗した場合でも、リトライ＋現在の `displayplacer list` から物理モニター（27インチ）を `origin:(0,0)` へ戻すフォールバックを入れることで、二度と仮想ディスプレイがメインのまま取り残されないようにするためです。

* **どのように**:
  1. 承認後、まず以下のコマンドで27インチ外部モニターをメイン（`origin:(0,0)`）へ復元します：
     ```bash
     displayplacer "id:EB6FA823-9D3E-4B3C-A87B-8DFF99ECB506 res:1920x1080 hz:60 color_depth:8 enabled:true scaling:on origin:(0,0) degree:0" "id:43B1448D-8D86-4035-9E08-8F4EA19D2339 res:2304x1440 hz:60 color_depth:4 enabled:true scaling:on origin:(1920,0) degree:0"
     ```
  2. `modules/home/darwin/sunshine.nix` を以下のように修正します：
     - `sunshine-display-start` から全プロセス走査の `evacuate_windows_to_secondary` を削除（`displayplacer` 切替＋`sleep 1.5` のみにし、確実に約2秒で完了させる）。
     - `sunshine-display-stop` にリトライ処理（最大3回・1秒間隔）と、失敗時は現在の `displayplacer list` を再取得して物理モニターを `origin:(0,0)` に戻すフォールバック処理を追加。
     - すべての `osascript` 呼び出しに明示的な `timeout`（5秒）を設定し、二度とハングしないようにする。
  3. `pre-commit` 検証・`home-manager switch` 適用後、切替と復元が数秒以内に完了することを確認します。
