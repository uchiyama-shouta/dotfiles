# DeepSeek Harness

## 初回起動

[ホスト別の適用手順](../README.md#ホスト別の導入適用)で Home Manager を適用した後、
WSL の Linux ファイルシステムまたは NixOS 上で、作業するプロジェクトのディレクトリから起動する。

```sh
dsh plugin --profile web add dsh-plugin-chatgpt@0.1.24 --save-exact
dsh web --no-open
```

初回は npm レジストリから DSH 本体と ChatGPT プラグインを取得する。
端末に表示された URL をブラウザーで開く。既定の待ち受け先は `127.0.0.1:3080`。
ポートが使用中なら `dsh web --no-open --port 3081` で変更できる。終了は起動した端末で Ctrl+C。

DSH 本体のバージョンは [Nix の定義](../overlays/dsh.nix) で固定する。DSH のネイティブローダーとの
互換性のため、DSH 専用の公式 Node.js バイナリをハッシュ検証して使う。プラグインは上記のコマンドで
バージョンを固定する。更新時は本体とプラグインの互換性を確認し、プラグインのバージョンを指定して
コマンドを実行した後に Web UI を再起動する。プロファイル、認証情報、履歴は既定で `~/.dsh/` に保存される。

## プロバイダー

- **ChatGPT** は Settings → Models の ChatGPT カードで **Sign in with ChatGPT** を選ぶ。
  ブラウザーから WSL のコールバックに届かない場合は、ブラウザーの最終リダイレクト URL を
  ChatGPT カードに貼り付ける。アカウントのモデル一覧から使用するモデルを有効にし、
  会話のモデル選択欄から選ぶ。[プラグインの手順](https://github.com/ckanner/dsh-plugin-chatgpt)
- **OpenRouter** は Settings → Models → Add provider から OpenRouter を選び、API キーを保存する。
  一覧に表示されない場合は **Custom model API** で provider ID を `openrouter`、Base URL を
  `https://openrouter.ai/api/v1`、API を **OpenAI Chat Completions** に設定し、使用する
  OpenRouter のモデル ID を追加する。会話のモデル選択欄から選び、短いメッセージで応答を確認する。
  他のプロバイダーもこの画面から追加できる。[DSH のプロバイダー設定](https://deepseek-harness.github.io/deepseek-harness/en/guide/providers)

API キーと OAuth は Web UI で登録する。キーは DSH のローカル credential store に、
OAuth の認証情報はプラグインのローカル保存領域に入る。
Home Manager の適用時に `~/.dsh/profiles/web/cordis.patch.yml` の
`session-log-deepseek.config.enabled` を `false` にする。既存の設定項目は保持する。
`DSH_HOME` を変更している場合は、そのディレクトリの Web プロファイルにも同じ設定を追加する。
OTel は `dsh` ランチャーで無効にする。

## OS サンドボックス

DSH 標準の Linux サンドボックスを使用する。ランチャーは bubblewrap を PATH に追加し、
新規セッションの既定値として `workspace-write` を設定する。既存の Web 設定やセッションでは
権限プリセットを確認し、作業用セッションで `workspace-write` を選ぶ。
bubblewrap が利用できない環境では DSH がカーネルの Landlock を試す。
利用できるバックエンドがなければ、制限付きのシェル実行は `SANDBOX_UNAVAILABLE` で失敗する。

`workspace-write` では作業ディレクトリとバックエンドが提供する一時領域への書き込みが可能。
作業領域外の読み取りとネットワーク通信は可能で、Web UI のサーバーとプラグインは
ホストユーザーの権限で動作する。 [DSH サンドボックス仕様](https://github.com/deepseek-ai/deepseek-harness/blob/master/packages/sandbox/sandbox/README.md)

各ホストで、書き込み可能な Linux 側の親ディレクトリに使い捨ての作業用ディレクトリと
その兄弟ディレクトリを作り、Web UI で作業用ディレクトリを選ぶ。

1. 新規セッションを `workspace-write` で開き、エージェントにシェルとファイルツールを
   使って作業用ディレクトリへそれぞれテストファイルを書かせる。両方のファイルが作られることを確認する。
2. 同じ操作を兄弟ディレクトリに対して試す。許可の引き上げは拒否し、両方の書き込みが失敗し
   ファイルが存在しないことを確認する。兄弟ディレクトリは `/tmp` の外に置く。
3. シェルが `SANDBOX_UNAVAILABLE` を返す場合は、NixOS または WSL2 のカーネルで
   bubblewrap に必要なユーザー名前空間または Landlock が利用可能か確認する。
   バックエンドの動作を確認できるまでは、そのホストで DSH にシェル作業を任せない。
