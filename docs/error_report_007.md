# エラーレポート: error_report_007

## エラー文
```text
Tapping lizardbyte/homebrew
...
Installing lizardbyte/homebrew/sunshine
Failed to install lizardbyte/homebrew/sunshine: Refusing to load formula lizardbyte/homebrew/sunshine from untrusted tap lizardbyte/homebrew.
Run `brew trust --formula lizardbyte/homebrew/sunshine` or `brew trust lizardbyte/homebrew` to trust it.
Using sikarugir
`brew bundle` failed! 1 Brewfile dependency failed to install
```

## エラーの意味
Homebrew 6.0 以降で導入されたセキュリティ機能「**Tap Trust**」により、公式（`homebrew/core` / `homebrew/cask`）以外のサードパーティ Tap に含まれる Formula/Cask（インストール時に任意の Ruby コードが実行される可能性があるため）は、ユーザーが明示的に信頼（`brew trust`）しない限り読み込み・インストールが拒否されるようになりました。

今回新しく追加した LizardByte 公式のサードパーティ Tap（`lizardbyte/homebrew`）がまだ信頼登録されていないため、`nix-darwin` が内部で実行する `brew bundle` による `lizardbyte/homebrew/sunshine` のインストールがブロックされています。

## 修正計画（何を、何故、どのように修正するか）

* **何を**:
  ローカル環境の Homebrew に対して `lizardbyte/homebrew/sunshine` Formula を信頼対象（trusted）として登録します。（`hosts/macbook/default.nix` の設定自体は正しいため変更は不要です）

* **何故**:
  環境変数 `HOMEBREW_NO_REQUIRE_TAP_TRUST=1` 等で Tap Trust チェック自体を無効化する方法もありますが、Homebrew 公式ではセキュリティ保護の観点から非推奨（かつ将来的に廃止予定）とされています。対象 Formula のみを `brew trust --formula` で最小権限で信頼登録するのが、セキュリティと宣言的管理を両立する最も安全な方法です。

* **どのように**:
  1. 承認後、以下のコマンドで `lizardbyte/homebrew/sunshine` Formula を信頼登録します。
     ```bash
     brew trust --formula lizardbyte/homebrew/sunshine
     ```
  2. その後、再度 `nix run . -- macbook` を実行して `sunshine` のインストールおよび常駐サービスの起動を完了させます。
