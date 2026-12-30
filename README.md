# dotfiles

NixでツールとNeovimプラグインを固定し、Home Managerでユーザー設定を管理する。
対象はx86_64-linuxのWSL、NixOS。旧PC環境のUbuntuフォールバックは廃止した。
tmuxと独自clipboard設定は提供しない。
Codex、OpenCode、htop、Git、Neovim、Node/Rust、Docker CLI/Composeは共通設定で導入する。
GUI・配信サービスはホスト固有設定とし、Windows端末のフォント設定はdotfilesの管理対象外とする。

Codex CLI と共通設定を `codex/default.nix` の `programs.codex` で管理する。
`mutableSettings = true` により、Home Manager 適用時に宣言した設定を
書き込み可能な `~/.codex/config.toml` へ反映する。通常の `codex` コマンドで利用できる。
Nix に宣言していないプロジェクトの信頼設定などは保持し、Codex 自身に保存させる。
プロジェクト名・パス・信頼設定・認証情報・会話履歴は公開設定に含めない。

入力欄は Enter で改行、Alt+Enter で送信し、ステータス欄にコンテキスト残量を表示する。
共通設定の変更は Nix ファイルを編集して Home Manager を適用し、Codex を再起動する。
TUI で変更した宣言済みの項目は、次の適用で Nix の値に戻る。
Nix の宣言から項目を外しても配置先の値は自動削除されない。配置先のコメントや整形は保持されない。
Windows Terminal の Alt+Enter が端末操作と競合する場合は、端末側の割り当て解除が必要。

読み取り専用 config.toml から初めて移行する場合は、適用前にリポジトリ外へバックアップし、
その内容を保持した通常ファイルに戻しておく。ローカルの信頼設定を失わずに移行できる。
以前の対話 zsh の起動関数を読み込んでいる場合は、適用後に新しいシェルを起動する。

OpenCode と共通設定を `opencode/default.nix` の `programs.opencode` で管理する。
パッケージはflake.lockで固定したnixpkgsの`opencode`を使い、Home Managerのモジュールが
WSL・NixOSの共通設定でこのOpenCode v2を導入する。バージョンはロックファイルで再現できる。
`mutableSettings = true`にして、モデル・プロバイダー・テーマ・認証をNixで固定しない。
モデル・プロバイダー・テーマはOpenCode自身の保存先(`~/.config/opencode/`以下の
書き込み可能なファイル)に保持され、TUIでの変更も保持される。
宣言した共通設定は`OPENCODE_CONFIG`で読み込まれるレイヤに書き出され、
ユーザーのグローバル設定より優先され、プロジェクト設定には優先されない。

`opencode`コマンドで起動する。モデルとプロバイダーの接続は初回起動後に
`opencode auth login`で設定する。認証情報はHome Managerの管理外に保存され、
`opencode models`で利用可能なモデルを確認できる。`opencode upgrade`はflakeで固定した
バージョンと競合するため使わず、バージョン更新はflake.lockのnixpkgs更新で行う。

権限ポリシーは`settings.permission`で宣言し、Home Manager生成時に
パッケージ同梱の設定スキーマ(`validateFiles.config`)で検証される。
リポジトリ内の閲覧・編集は許可し、`.env`系ファイルの読み取りは確認を求める。
shellコマンドは、gitの読み取り操作を含めて複合コマンドやオプション付き実行が
確認から漏れないよう、すべて`ask`とし自動許可を置かない。
`sudo`、`nixos-rebuild switch`、`home-manager switch`は`deny`とし、
エージェントは実行できない。作業ディレクトリ外のアクセスとURL取得
(`webfetch`)も`ask`とする。

この権限はコマンド文字列のパターンマッチであってOSレベルの拘束力はない。
複合コマンドや`sh -c`経由の実行で回避される可能性があり、秘密情報の完全な保護や
ネットワーク通信の分離を保証しない。`--auto`起動時は`deny`以外の`ask`を
自動承認する。プロジェクトの`opencode.json`はこの共通設定より優先されるため、
権限を緩める変更はプロジェクト側でも行わないこと。OSレベルの隔離
(bubblewrapラッパー)は未実装であり、別の段階で設計・検証する。

### DeepSeek Harness

NixOS と WSL の共通設定に DSH を導入する。適用後に `dsh-install-chatgpt` で
Web と ACP にプラグインを導入し、`dsh web --no-open` で Web UI を起動する。
ネイティブ版pstackは `dsh-install-pstack` で追加する。実装にDeepSeek 1214、判断・レビューにGPTを使い、
Poteto workflowとAgent Teamsは既定で無効にする。
グローバル指示は `~/.dsh/AGENTS.md` に配備する。`DSH_HOME` を変更する場合は手動でコピーする。
ChatGPT OAuth、OpenRouter、pstack、OS サンドボックスの使い方は [DSH 導入ガイド](docs/dsh.md) を参照。

### Orca（NixOS）

NixOS で `orca-ide` を起動する。GNOME のスクリーンリーダーの `orca` とは別のコマンド。
Nix は [Orca のパッケージ定義](overlays/orca.nix)で固定した Linux AppImage を展開し、
アプリランチャーも配置する。Orca の設定からランチャーを再登録する必要はない。

Orca で **DeepSeek Harness Chat** を選ぶと、Orca は PATH 上の `dsh` を `--profile acp` で起動する。
Terminal モードのコマンド欄は Chat の起動には使われない。モデル一覧は `orca-ide agent models --agent dsh` でも確認できる。
Orca のワークスペースやセッションは Orca に保存し、dotfiles では管理しない。

### APIキー管理（fnox + age、NixOS）

NixOS に `fnox` と `age` を導入する。WSL には導入しない。
可変設定、暗号化済みの値、age 秘密鍵は端末ローカルに置き、dotfiles リポジトリや
Home Manager の管理に含めず、Git と Nix store にも入れない。
Orca と DSH のプロバイダ認証は変更せず、fnox は明示的な `fnox exec` のときだけ
対象コマンドへ値を渡す。

初回は `~/.config/fnox` を用意する。既存の `age.txt` と `config.toml` は上書きせず、
内容を確認して再利用する。ディレクトリは 700、秘密鍵と設定は 600 にする。
`age-keygen -y` が出力する公開鍵（`age1...`）だけを `config.toml` に書き、
秘密鍵は設定ファイルへ書かない。

```sh
mkdir -p ~/.config/fnox
chmod 700 ~/.config/fnox
test -e ~/.config/fnox/age.txt || age-keygen -o ~/.config/fnox/age.txt
chmod 600 ~/.config/fnox/age.txt
age-keygen -y ~/.config/fnox/age.txt
```

`~/.config/fnox/config.toml` がなければ作成し、600 にする。`recipients` には
`age-keygen -y` の出力だけを入れる。`env = "exec"` で通常のシェルには注入せず、
`if_missing = "error"` で登録した値を解決できないときはコマンドを起動しない。
CLI のオプションと挙動は [fnox v1.39.0 の CLI ドキュメント](https://github.com/jdx/fnox/tree/v1.39.0/docs/cli) を参照する。

```toml
default_provider = "age"
env = "exec"
if_missing = "error"

[providers.age]
type = "age"
recipients = ["age1..."]
```

登録と更新は、値の引数もシェル履歴も残さない非表示の対話入力で行う。
`-c` で同じグローバル設定を明示し、作業ディレクトリの `fnox.toml` を使わない。
`--global` は `~/.config/fnox/config.toml` の `[profiles.arona-harness.secrets]` に
暗号化して保存する。

```sh
fnox -c "$HOME/.config/fnox/config.toml" -P arona-harness \
  set --global --provider age ARONA_API_KEY
```

利用はグローバル設定とプロファイルを明示し、トップレベルの設定値を取り込まない。
テストコマンドは `fnox exec` の後ろに置き、値は表示せず環境変数として使う。
Orca 経由の DSH（ACP）でも同じコマンドを使い、プロジェクトごとに設定や暗号文をコピーしない。

```sh
fnox -c "$HOME/.config/fnox/config.toml" -P arona-harness --no-defaults \
  exec -- <テストコマンド>
```

`--no-defaults` はトップレベルの設定値を外すだけで、親シェルに既に export されている
環境変数は消さない。`ARONA_API_KEY` を手動で export しない。

`FNOX_CONFIG_DIR` や `XDG_CONFIG_HOME` を替える場合は、age 鍵の自動検出もその設定ディレクトリを
参照するため、登録・更新・利用・削除で同じディレクトリを使う。

有効期限と利用金額の上限を設定した検証専用キーだけを使う。値は端末、ログ、会話へ出力しない。
使い終わったら発行元で先にキーを失効させ、その後で設定から削除する。

```sh
fnox -c "$HOME/.config/fnox/config.toml" -P arona-harness \
  remove --global ARONA_API_KEY
```

fnox は保存時の暗号化と実行時の受け渡しを担当し、同一ユーザー権限で動くエージェントから
秘密情報を隔離しない。DSH のプロバイダ認証や Orca の設定は fnox へ移さない。

### Docker Sandboxes（検証中）

WSL と NixOS 向け Home Manager に `sbx` を導入し、Nix 開発環境用 Kit を
`~/.config/sbx/nix-kit` に配置する。Kit は Nix 2.35.4 の配布物をハッシュ検証して
Sandbox 内に導入する。ホストのプロジェクトを共有せず、共有 Skills を無効にして作成する：

初回のホスト設定（設定を変更した場合は daemon の再起動が必要）：

```sh
sbx settings set ssh.agentForwardingEnabled false
sbx daemon restart
sbx policy init deny-all
```

以後の作成は `sandbox-create my-sandbox` で実行する。リポジトリも準備する場合は、
global secret の登録後に `sandbox-create my-sandbox OWNER/REPOSITORY` と指定すると
Sandbox 内の `/home/agent/workspace/project` に clone する。SSH Agent 転送と全体の
deny-all を確認し、ホストの workspace を共有せずに作成する。Kit の一時コピーは
コマンドが作成・削除する。既存の全体ポリシーに追加された許可ルールは別途確認する。
`policy init` は未初期化の場合の一度限りの操作。OpenCode Kit は `deny-all` の上に
OpenRouterを含む複数の通信先を許可する。
Nix Kit はNixの配布・キャッシュを許可し、未選択のモデルプロバイダーを明示的に拒否する。
`sbx policy ls my-sandbox --wide --type network` で実際のルールを確認する。
別のプロバイダーを使う場合は Kit の拒否ルールを見直し、Sandbox を作り直す。
`sbx run opencode` は作業ディレクトリを既定で共有するため、上記の作成手順を使う。

非公開リポジトリには、対象リポジトリに限定した GitHub の fine-grained token を使う。
`Contents: read` と `Issues: read` を付け、書き込み権限は付けない。ホストの個人用
書き込み認証を渡さない。読み取り用 token と OpenRouter API key は、初回に一度だけ
global secret として対話入力する。コマンド引数・シェル履歴・設定ファイルには書かない：

```sh
sbx secret set github
sbx secret set openrouter
```

global secret は全 Sandbox がプロキシ経由で利用できる。Sandbox 固有の secret がある
場合はそちらが優先される。Secret Service がない場合、`sbx` はホスト上のファイルに
保存し、ファイル権限で保護する。登録後は Sandbox ごとに再入力せず利用できる：

```sh
sandbox-create --clone-only my-sandbox OWNER/REPOSITORY
sbx exec my-sandbox gh issue view ISSUE_NUMBER --repo OWNER/REPOSITORY
sandbox-opencode my-sandbox
```

`--clone-only` は既存 Sandbox に clone するためのコマンドで、clone 失敗後の再試行にも使える。
既に `project` が存在する場合は削除・上書きしない。状態を確認してから再試行する。

プロジェクトが `apm.yml` と `apm.lock.yaml` で外部 Skill を管理している場合、内容を
確認したうえで `sandbox-restore-skills my-sandbox` を実行すると、Sandbox 内で
flake.lock の llm-agents.nix に固定した APM を Nix 経由で実行し、`install --frozen` と
`audit --ci` を行う。復元は明示的に実行し、Sandbox 作成時には自動実行しない。
このコマンドは APM の初回ビルドに必要な `pypi.io` と `files.pythonhosted.org` を
対象 Sandbox のみに許可する。追加ルールは Sandbox の削除まで維持される。
APM による追加の接続先はプロジェクトの依存関係によって異なる。
初回は Nix の依存物取得に容量と時間を要する。APM が外部ポリシー取得に失敗した場合は、
監査が成功してもポリシー適用の警告を確認する。
Kit の通信ルールは新規作成時に適用され、作成済み Sandbox には自動反映されない。

次のようにSandbox内のプロジェクトflakeを
`nix develop`へ引き継いでOpenCodeを起動する。プロジェクトのdevShellに
`opencode`が含まれない場合でも、Kitイメージに含まれるOpenCodeを利用する。

```sh
sandbox-opencode my-sandbox run \
  --model openrouter/deepseek/deepseek-v4.1-flash-1017 \
  "Issueの実装内容"
```

`sandbox-opencode` は端末から実行した場合にTTYを割り当てる。Codexからの利用では
`sandbox-workflow` Skill が作成・起動・成果物回収の手順を案内する。

`sandbox-opencode` から起動した OpenCode の Web 検索は既定で有効。検索語は Exa に送られる。ページ取得は通信先の許可が
必要で、Kit は GitHub、Nix、Rust、Playwright の公式ドキュメントのホストを許可する。
許可されていないサイトが必要な場合は、必要性を確認し、その Sandbox にのみ追加できる：

```sh
sbx policy allow network --sandbox my-sandbox example.org:443
```

許可したホストには Sandbox 内の他のプログラムも通信でき、情報の送信先にもなりうる。
すべての Web サイトへの通信を許可するものではない。
検証した Sandbox 内 OpenCode は 1.19.5。バージョン変更時は検索設定を再確認する。

GitHub の認証は proxy が扱う。Sandbox 内でブランチとコミットを作ったら、次のように
bundle にまとめてホストへ取り出す。`BRANCH` は Sandbox 内のローカルブランチ名、
`SANDBOX` は Sandbox 名を指定する。出力先ディレクトリは存在しないものを指定する。
Sandbox 内の `/tmp` に作成した一時 bundle は残る。bundle には Git 履歴が含まれるため、
ホスト上でも非公開リポジトリと同様に扱う：

```sh
sandbox-bundle SANDBOX BRANCH ./sandbox-result
```

ホスト側の隔離したレビュー用 clone で bundle を `git fetch` し、差分とテストを確認してから
ホストの認証で作業ブランチを push・PR 作成する。ホストの元の作業ツリーに直接 fetch する必要はない。
bundle を直接 clone する場合は、既定の HEAD が含まれないことがあるため、
`git clone --branch BRANCH ./sandbox-result/result.bundle review-clone` のようにブランチを指定する。
読み取り専用 token の Push は `--dry-run` で 403 を確認したが、GitHub の個別設定や token の
権限は実際に使用するものを確認する。Sandbox に入るコードや Issue は使用するモデルへ送信される。

これは実験段階の構成。OpenCode の無料モデルは利用上限に達する場合がある。
Rust の registry と crate 配布先 `index.crates.io` / `static.crates.io` は Kit で許可する。
Playwright のブラウザ取得は CDN とリダイレクト先が必要で、Kit に含まれていない。
検証用 Sandbox では `cdn.playwright.dev` と `storage.googleapis.com` を許可して取得できたが、
ダウンロード版 Chromium は共有ライブラリ不足で起動できなかった。Nix 版 Chromium は起動したが、
arona-desktop のブラウザテスト 3 件中 2 件が失敗しており、原因は未特定。
WSL 上の Tauri は EGL エラーで描画を確認できていない。
arona-desktop の `pnpm check:local --dry-run` は Actrun の固定依存
`moonbit-community/yaml` 0.0.6 の取得元が 404 を返し、未完了。
Kit による Nix 環境の作成・非公開リポジトリと Issue の読み取り・コミット回収は検証済みだが、
複数 Issue の並列実行やプロバイダー変更後の構成は未検証。

## Playwright MCP

Codex / OpenCode に Playwright MCP を登録する。通常は Playwright MCP がブラウザを
起動し、Web サイトやローカルの Web アプリを操作する。ブラウザが未導入の場合は
Playwright のブラウザを別途インストールする必要がある。初回起動時には `npx` が
`@playwright/mcp@latest` を取得するためネットワークが必要で、MCP のバージョンは
flake.lock の管理外となる。

既存の Chromium 系ブラウザや Electron アプリへの接続には、対象をデバッグポート付きで
起動し、MCP の起動引数に `--cdp-endpoint http://127.0.0.1:9222` を追加する。
Electron の操作対象は renderer の Web UI で、main process や OS のネイティブ
ダイアログは対象外。デバッグポートは外部に公開しない。WSL と Windows、または
Sandbox をまたぐ場合は loopback が同じ接続先を指すとは限らない。

## 検証

作業中の新規ファイルも評価するため、以下は`path:.`を使用する。

```sh
nix run path:.#formatter.x86_64-linux -- --ci
nix develop path:. --command stylua --check neovim/nvim tests
nix develop path:. --command statix check -o errfmt .
nix flake check path:. --no-write-lock-file
nix build --no-link path:.#homeConfigurations.shouta-wsl.activationPackage
nix build --no-link path:.#nixosConfigurations.shota-nixos.config.system.build.toplevel
```

`nix fmt`でNix、`nix develop --command stylua neovim/nvim tests`でLuaを整形する。
CIは2ホストの評価Warning、ビルド、必須CLI導入、隔離したNeovim・SSH署名・シェル・fnox・DSHプロファイル・Codex/OpenCode設定の実動作、Orcaのパッケージ配置を検証する。

## ホスト別の導入・適用

WSLではNixのmulti-user環境を先に導入する。ユーザー名とHOMEはホスト設定に合わせる。
WSLは`/etc/wsl.conf`に以下を設定し、Windows側で`wsl --shutdown`して再起動する。

```ini
[boot]
systemd=true
```

`systemctl --user status`が使えることを確認する。WSLのlocaleはOS設定を継承する。
`locale -a`で必要なlocaleを確認し、必要なら`sudo locale-gen ja_JP.UTF-8 en_US.UTF-8`を実行する。

```sh
# WSL (user: shouta)
home-manager switch --flake path:.#shouta-wsl
# NixOS (user: shota)
sudo nixos-rebuild switch --flake path:.#shota-nixos
```

Home Managerが未導入なら、同じflakeに固定された実行ファイルを使う：

```sh
nix run --inputs-from path:. home-manager -- switch --flake path:.#shouta-wsl
```

適用後はログアウト・ログインする。NixOS新規導入では実機のhardware設定を生成し、ローカルコンソールで
`sudo passwd shota`を実行する。SSH serverは既定で有効にしない。
`system.stateVersion = "25.11"`と`home.stateVersion = "23.05"`は更新時にも変更しない。

### WSLでのシェルとuser serviceの準備

Home Managerはzshを導入・設定するが、OSアカウントのログインシェルは変更しない。
初回switch後、導入したzshをログインシェルに設定する：

```sh
dotfiles_zsh="$(command -v zsh)"
grep -Fxq "$dotfiles_zsh" /etc/shells || printf '%s\n' "$dotfiles_zsh" | sudo tee -a /etc/shells
chsh -s "$dotfiles_zsh"
```

WSLのセッションを終了し、Windows側で`wsl --shutdown`して起動し直す。
端末側でbashを明示起動している場合は、その起動設定も見直す。
次でzshとsystemd user sessionを確認する：

```sh
getent passwd "$USER"
ps -p $$ -o comm=
systemctl --user status ssh-agent.service
command -v codex opencode htop nvim git docker
codex --version
opencode --version
```

SSH鍵はWSL側にも配置し、初回の対話zshで解除する。GitHub認証はホストごとに`gh auth login`で設定する。
Docker daemonの準備は後述の手順に従う。GUI autostartがないWSL端末でも、鍵解除はTTYから実行できる。

## SSH認証とGit署名

自分の秘密鍵と公開鍵を`~/.ssh/id_ed25519_github`、`~/.ssh/id_ed25519_github.pub`に配置する。
秘密鍵はリポジトリに入れない。`.ssh`は700、秘密鍵は600にする。

systemd userの`ssh-agent.service`を使い、GUI・端末が`$XDG_RUNTIME_DIR/ssh-agent`を共有する。
GUIはログイン時、端末のみの環境は初回の対話シェルでパスフレーズを入力する。
agent停止まで鍵を保持する。入力キャンセル後は`ssh-unlock`で再試行する。

```sh
ssh-unlock
ssh-add -l
git verify-commit HEAD
```

既存のkeychain agentは自動終了しない。切り替えは再ログインで行う。
SSH署名はHTTPSの`gh auth login`とは別に鍵解除が必要。
allowed signersファイルは公開鍵から`~/.local/state/git/allowed_signers`に生成する。

## Docker

NixOSではdaemonとユーザーのdockerグループ所属を宣言済み。適用後の再ログインが必要。
UbuntuベースのWSLでは[Docker公式のUbuntu導入手順](https://docs.docker.com/engine/install/ubuntu/)に従い、
`docker-ce`、`docker-ce-cli`、`containerd.io`、`docker-buildx-plugin`、`docker-compose-plugin`を導入する。

```sh
sudo systemctl enable --now docker
sudo usermod -aG docker "$USER"
# 再ログイン後
docker info
docker compose version
```

WSLはLinux側Engineを標準とし、Docker Desktopと二重管理しない。既にDesktopを使う場合は移行前に
コンテナ・volumeを退避する。Nix側はクライアントを提供し、WSLのdaemonはOS側で管理する。
dockerグループはホスト管理権限相当なので、追加対象は自分の開発ユーザーに限定する。

`dc`=`docker compose`、`dcup`=起動、`dcdown`=通常停止。
`dcex SERVICE [COMMAND [ARG...]]`は省略時に`sh`を起動する。
volume/imageの削除は確認付き`dcpurge`だけで行う。

## Sunshine (NixOS)

GUIログイン時に起動。KMS captureのためCAP_SYS_ADMINとuinputを使用する。
配信は192.168.3.0/24のみ、管理画面は`https://localhost:47990`のみ、UPnPは無効。
LANが変わった場合はホスト設定の許可ネットワークを更新する。

適用前に`~/.config/sunshine`を権限700のバックアップディレクトリへコピーする。
宣言設定が優先されるため、従来の`sunshine.conf`で変更していた項目はNix設定へ移す。
アプリ一覧とpairing情報は既存のユーザーディレクトリを維持する。
適用後、Moonlightから映像・音声・入力を確認する。

## 開発ツールとロールバック

プロジェクトの`nix develop`、ローカルNode依存、`rust-toolchain.toml`を優先する。
グローバルツールは補助用。asdfは管理しない。Neovimの詳細は[playbook](docs/neovim-nix-playbook.md)を参照。

適用前の世代を`home-manager generations`または`sudo nix-env --list-generations -p /nix/var/nix/profiles/system`で記録する。
Home Managerは前世代の`activate`を実行、NixOSは`sudo nixos-rebuild switch --rollback`で戻す。
起動に失敗した場合はboot menuから前世代を選択する。

2026-10-07時点の監査と対応状況は[監査レポート](docs/dotfiles-audit-2026-10-07.md)に記録する。
