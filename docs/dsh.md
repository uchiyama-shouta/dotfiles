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

Home Manager適用後、既存のDSHプロセスを終了してから実行する。

```sh
dsh-install-chatgpt
dsh-install-pstack
```

`dsh-install-pstack` はDSHのプラグイン管理CLIでWeb・ACPに `dsh-pstack@0.5.2` を追加する。
既存のプロファイルマニフェストをテンプレートで置き換えず、他の依存パッケージと認証情報を保持する。
Home Manager適用時のネットワークアクセスは追加しない。プラグイン未導入ならpstack設定も作らない。
インストール途中で失敗した場合は、同じコマンドを再実行する。
`DSH_HOME` を指定した導入にも対応するが、Home Managerが再適用する対象は従来どおり `~/.dsh` のみ。

| コンポーネント | 固定バージョン |
|---|---|
| DSH | 0.2.2-rc.5 |
| DSH専用Node.js | 24.22.1 |
| dsh-pstack | 0.5.2 |
| ChatGPTプラグイン | 0.1.24 |

[dsh-pstack 0.5.2](https://github.com/l246804/dsh-pstack/tree/v0.5.2) はDSH 0.2.2-rc.2以上、
Node.js 24.21.1以上を要求する。Node.js 24.21.1は公式配布に存在しないため、
dsh-pstackの開発環境と同じ24.22.1を公式アーカイブのSHA-256で固定した。
変更対象はDSH専用ランタイムで、共通のNode.jsパッケージは変更しない。

インストール時、pnpmはCordisやDSH APIのmissing peer警告を表示する。
DSHのプロファイルは `autoInstallPeers: false` とし、これらを本体のruntime resolverから共有する構成になっている。
単独の `pnpm peers check` の成功とは分けて、固定した本体とプラグインを組み合わせた実行テストで互換性を確認する。

### 初期設定と役割別モデル

`$DSH_HOME/pstack-models.json` の不足する役割に次の初期値を補う。
既存の役割別ルート、budget、未管理のフィールドは保持する。

| 役割 | プロバイダー / モデル |
|---|---|
| feature, refactoring・bug-fix・perf-issue・hillclimb | openrouter-custom / deepseek/deepseek-v4.1-flash-1214 |
| arena runners・swarm workers | openrouter-custom / deepseek/deepseek-v4.1-flash-1214 |
| judgment and prose・arena cross-judge pool・interrogate reviewers | chatgpt / gpt-6.1-sol（high） |

`gpt-6.1-sol` は検証時にChatGPTアカウントのモデル一覧で確認したID。
別のアカウントで提供されない場合は、Webのpstack設定のRole modelsで利用可能なGPTに変更する。
Skillは `pstack_roles` を参照して委譲先を選ぶ。プリセット名だけでモデルが切り替わるわけではなく、
`pstack_subagent` の `provider`・`model`・`reasoning_effort` で明示的に指定する。
Orcaの通常会話のモデル選択は引き続きOrca側で行う。

`pstack-settings.json` の `potetoDefault` と、両プロファイルの `agent-team.config.defaultEnabled` は
導入・Home Manager再適用時に `false` にする。他の設定は保持する。
通常の依頼にはPoteto workflowを常時注入しない。
必要な会話で `/poteto-mode` と指示し、`skill` ツールで `poteto-mode` を読み込ませる。
Webの会話単位のworkflowスイッチも利用できる。AGENTS.mdにはワークフローを追加しない。

設定は書き込み可能な通常ファイルとして更新し、内容が同じなら置き換えない。
JSONの未対応バージョンやシンボリックリンクは上書きせず失敗する。
旧 `pstack-models.mdc` だけがある場合は、既存のDSHを一度起動してプラグインに移行させてから再実行する。

### ACPの構成と権限

DSH 0.2.2-rc.5の標準ACPにはプリセット登録基盤がないため、導入時に
`@deepseek-ai/dsh-agent-preset-registry` と空の `standard` プリセットを追加する。
ACPの初期化は認証、登録基盤、`pstackPotetoMode` の準備を待つ。
ACPの親は既存のホスト構成のままで、子に `poteto-agent`・`comment-sicko`・`readonly` を明示指定できる。
Webには既存の登録基盤があるため重複追加しない。DSH本体の変更や独自フォークは不要。

レビューを読み取り専用で行う場合は **`readonly`** を指定する。
ファイルツールの書き込みと、シェルによる作業ディレクトリへの書き込みが拒否されることを検証した。
標準ACPでは親から継承した書き込みツールが子の一覧に見える場合もあるが、実行時のsandbox policyが拒否する。
権限昇格の要求は承認しない。`comment-sicko` のシェルには同じread-only policyが設定されないため、
強制的な読み取り専用レビューには使用しない。

プラグインはホストユーザー権限のJavaScriptとして実行され、エージェント用OSサンドボックスの外側にある。
0.5.2のサーバー実装はSkill提供、モデル・役割の列挙、DSHへの委譲、設定・セッション修復を扱う。
修復機能は既存セッションを書き換え得るため、導入処理では呼ばない。
推奨プラグインの一括有効化とAgent Teamsの常時有効化も行わない。

### 自動検証と残る確認

2026-12-26にNixOS上の隔離したDSH_HOMEで次を検証した。

- 固定バージョンのインストールとACP初期化、子プリセット登録。
- 実モデルのDeepSeek 1214からChatGPT `gpt-6.1-sol` の `readonly` 子への委譲と応答取得。
- DSHの `request/context` セッションログに親・子それぞれのprovider/modelが残ること。
- ローカル模擬APIによるPotetoの既定無効、明示したSkillの読み込み、ファイル・シェルの書き込み拒否。
- 同じDSH_HOMEを使う2つのACPクライアントの並列実行。
- Nixの回帰テストによる既存設定・認証ファイルの保持、再適用時の冪等性、不正形式・symlinkの拒否。

模擬APIの統合テストは、プラグイン導入時だけネットワークを使い、テスト時には外部モデルや認証を使わない。

```sh
pstack_test_home=$(mktemp -d)
DSH_HOME="$pstack_test_home" dsh-install-pstack
DSH_HOME="$pstack_test_home" node tests/dsh-pstack-acp-smoke.mjs
```

このテストは一時作業ディレクトリを自動削除する。`DSH_SMOKE_KEEP=1` でログを残せる。
設定保持のテストは `nix build --no-link path:.#checks.x86_64-linux.dsh-profiles` で実行する。

Orcaから既存のDeepSeek・ChatGPTのモデル一覧は取得できた。
新構成を適用したOrca GUI上の操作・複数チャットの並列動作、およびWSLでの実行は未検証。
利用者が外出中のためGUI確認をスキップして実装・自動検証を進めており、
これらを合格済みとは扱わない。Home Managerの実環境への適用も行っていない。
Arona Harness側のskills-only版の削除は、実環境への移行完了後に別Issueで扱う。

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
