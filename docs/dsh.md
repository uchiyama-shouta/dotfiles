# DeepSeek Harness

## 初回起動

[ホスト別の適用手順](../README.md#ホスト別の導入適用)で Home Manager を適用した後、
WSL の Linux ファイルシステムまたは NixOS 上で、作業するプロジェクトのディレクトリから起動する。

```sh
dsh-install-chatgpt
dsh web --no-open
```

`dsh-install-chatgpt` は DSH の CLI を使い、Web と ACP の両方に固定バージョンのプラグインを入れる。
Home Manager の適用中に npm へ接続したり、既存のプロファイルマニフェストを置き換えたりはしない。
初回は npm レジストリから DSH 本体と ChatGPT プラグインを取得する。
グローバル指示は [agents/AGENTS.md](../agents/AGENTS.md) を `~/.dsh/AGENTS.md` に配備する。
`DSH_HOME` を変更する場合はこのファイルを新しい保存先へ手動でコピーする。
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
- **OpenRouter** と **OpenRouter Custom** は Settings → Models でそれぞれ API キーを保存する。
  `openrouter-custom` には `DeepSeek: DeepSeek V4.1 Flash 1214` を定義済み。
  会話のモデル選択欄から選び、短いメッセージで応答を確認する。
  他のプロバイダーもこの画面から追加できる。[DSH のプロバイダー設定](https://deepseek-harness.github.io/deepseek-harness/en/guide/providers)

API キーと OAuth は Web UI で登録する。同じ `DSH_HOME` の Web と ACP は、DSH の
ローカル credential store と ChatGPT プラグインの OAuth 状態を共有する。dotfiles はキーの参照名だけを管理する。

Home Manager は `~/.dsh/profiles/{web,acp}/cordis.patch.yml` に不足するモデル設定とプロバイダーを追加する。
既存の既定モデル、プロバイダー設定、他のパッチは保持する。Web のセッションログ送信は引き続き無効にし、
ACP では保存済み認証情報を読み込んでから最初のモデル一覧を返すようにする。ACP の起動モデルは変更しない。
`DSH_HOME` を変えた場合、そのディレクトリのプロファイルは Home Manager の適用対象外。
OTel は `dsh` ランチャーで無効にする。

NixOS の Orca で **DeepSeek Harness Chat** を開き、モデルを選ぶ。OpenRouter、1214、ChatGPT の候補は
`orca-ide agent models --agent dsh` でも確認できる。既存のチャットが古い候補を表示している場合は、新しいチャットを開く。

## ネイティブ版pstack

Home Manager適用後、DSHを終了してから実行する。

```sh
dsh-install-chatgpt
dsh-install-pstack
```

[dsh-pstack](https://github.com/l246804/dsh-pstack) をWeb・ACPに追加する。
DSH本体、DSH専用Node.js、ChatGPTプラグインとpstackプラグインのバージョンは
[versions.nix](../dsh/versions.nix) で管理する。
ダウンロードはこの導入コマンドで行い、Home Manager適用時には行わない。
別の保存先を使う場合は `DSH_HOME` に絶対パスを指定する。Home Managerの管理対象は `~/.dsh` のみ。

役割別モデルは `pstack-models.json` がない場合だけ初期配置する。
既存のJSONや旧 `pstack-models.mdc` は上書きせず、編集・移行はpstackに任せる。

| 役割 | 初期モデル |
|---|---|
| 実装・不具合修正・性能改善・arena runners・swarm workers | openrouter-custom / deepseek/deepseek-v4.1-flash-1214 |
| judgment and prose・arena cross-judge pool・interrogate reviewers | chatgpt / gpt-6.1-sol（high） |

通常会話のモデルはOrcaで選択する。Skillは `pstack_roles` を参照し、
`pstack_subagent` の `provider`・`model` で委譲先を指定する。
GPTの提供状況が異なる場合はWebのRole modelsで変更する。

Poteto workflowとAgent Teamsは本体の既定値で無効。
保存済みの設定は保持し、Home Manager再適用時にも書き戻さない。
必要な会話で `/poteto-mode` と指示し、`skill` ツールで読み込ませる。

ACPに不足するプリセット登録基盤だけをプロファイルパッチへ追加する。
Webは既存の基盤を使い、ACPの親エージェントは従来の構成を使う。
ACPの起動はpstackのサービスに依存させない。以前追加した `agentPresets`・`pstackPotetoMode` の
`inject` は再適用時に除去し、pstackの無効化・削除後もACPを起動できるようにする。
読み取り専用レビューには `readonly` を指定し、権限昇格を承認しない。
`comment-sicko` のシェルには同じread-only policyがない。
プラグイン自体はホストユーザー権限で動作する。

隔離環境で実モデルのDeepSeek→GPT委譲、使用モデルのログ記録、
書き込み拒否、Potetoの既定無効・明示読み込み、ACPクライアント2つの並列実行を確認した。
配置と既存設定保持の回帰テストは `nix build --no-link path:.#checks.x86_64-linux.dsh-profiles`。
実環境への適用、適用後のOrca GUI、WSLでの実動作は未確認。
Arona Harness側のskills-only版削除は移行完了後に別Issueで扱う。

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
