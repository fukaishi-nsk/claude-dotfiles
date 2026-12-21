# Codex 共通指示（正本: ~/claude-dotfiles/codex/AGENTS.md → setup.sh が ~/.codex/AGENTS.md へ実ファイルコピー）

## 現在のWindows GPU環境（2026-11-12 本人確認）
- **RTX 5090機（NSKETCH5090）はレンタル品で、すでに返却済み。現在の利用可能な機材として扱わない。**
- **現在使っているWindows GPU機はRTX 3090機**。2026-11-12の実機確認: RTX 3090 24GB / Ryzen 9 5950X / ASRock X570 Phantom Gaming 4 / Windows 11 Home。
- 以下に残る5090機の設定・導入状況・実測記録は返却前の履歴。3090機の現在の設定や認証状態へ流用・推定しない。別PCでの作業時も、実行環境を確認して区別する。

## agent-browser（ブラウザ自動化・Claude Code と共用ツール）
- ログイン状態が必要な操作は、専用永続プロファイル `--profile "$HOME/.agent-browser/profiles/gmail"` を**全コマンドに毎回**付ける（Mac/Windows共通・2026-09-07制定）。付け忘れると別セッションの about:blank に飛ぶ。連続作業は `export AGENT_BROWSER_PROFILE="$HOME/.agent-browser/profiles/gmail"` でもよい
- サインインページに飛んだら `--headed` で開き直し、**本人にログインしてもらう**（メールアドレス欄までは代行可・パスワード以降は本人）。パスワードや認証コードを自分で入力しない
- 🚫 `--profile Default`（実Chromeプロファイルのテンポラリコピー起動）は**禁止**。コピー側と実Chromeが同じGoogleセッションCookieを持つため、起動の1〜5分後に実Chromeのログインが失効する（2026-09-07に「Chromeで再ログインさせられる」の原因として特定）。`~/.agent-browser/config.json` に `"profile"` の既定値も書かない
- ログイン不要の検証（localhost・公開ページ）は `--profile` を付けずに素の `open` で行う（空の一時プロファイルで起動する）
- 作業が終わったら `close` する（専用プロファイルのログイン状態は残る）

## 1Password CLI（op・Claude Code と共用 / 2026-09-18制定）
- MacBook に導入済み（`brew install --cask 1password-cli`＋1Passwordアプリの設定→開発者→「1Password CLIと連携」ON）。アカウント nsketchinc.1password.com。Mac mini にも op 2.39.0・アプリ 8.12.36 が入っている（2026-09-30 SSHで確認。ただしアプリ連携がONか・保管庫まで通るかは未確認）。5090機（Windows・NSKETCH5090）は op 2.39.0 本体のみ導入・アプリ連携は見送り（2026-09-30。Windows の連携は Windows Hello 必須だが、自動ログオンで動くParsec遠隔専用機のためPIN登録をしない）。**5090機の op は保管庫に繋がらない**ので `op read`・`op run` を試さない。値が要る時は深石さんが1Passwordアプリから取り出す
- 🚫 **Codex のサンドボックス内では op は 1Password アプリに接続できない**（2026-09-18 検証: read-only / workspace-write / `network_access=true` / `features.network_proxy.unix_sockets` の allow いずれも「couldn't connect to the 1Password desktop app」。サンドボックス無しでは成功）。op を含むコマンドは**最初からサンドボックス外での実行を要求（承認を得る）**し、失敗→再試行で無駄に回さない
- 承認後、1Password 側で「Allow Codex to get CLI access」の Touch ID ダイアログが出る。**本人が承認する**（パスワード・トークンを自分で入力しない）。認可は呼び出し元プロセス単位＝1コマンドごとに出るため、**op は必要な時だけ、1回の呼び出しにまとめて実行**（複数の `op read` を1コマンドに／`op run`・`op inject` で一括）。動作確認目的で叩かない
- `op whoami` は連携下で常に「account is not signed in」を返す偽エラー。確認は `op user get --me` か `op vault list`
- 連携ON直後に「not signed in」で他コマンドも通らない時は `op signin` を一度実行（承認はアプリ側）
- 資格情報（トークン・パスワード）は Codex が扱わない。サービスアカウントを使う場合の発行・保管は本人

## AI用CLIの導入（Claude Code と共通 / 2026-10-18）
- ⚠️ **CLIの導入・更新は Win+R →「powershell」から実行する**（2026-10-18追加）。Codex・Claudeデスクトップアプリ（MSIX版）の中から入れると、LOCALAPPDATA への書き込みがアプリ専用フォルダ（`%LOCALAPPDATA%\Packages\<アプリ>\LocalCache\Local\`）に振り替えられ、他のアプリから見えなくなる。2026-10-17 に Codex 内で入れた agy・Cursor CLI がこれで Claude から見えなくなり、10-18 に本人が入れ直して解消した（Codex 側には旧版が残っている）。Claudeアプリでも同じことが起きる（2026-11-27 PUKAISHI_WIN で実測: 9/23 に Claude 内から `npm i -g` した agent-browser が `%LOCALAPPDATA%\Packages\Claude_pzs8sxrjxfjjc\LocalCache\Roaming\npm\` に入っていた。Roaming（`%APPDATA%`）も振り替えられる）。ただし同日、Claude アプリのターミナル画面から本人が実行した `npm install -g @openai/codex@latest` は本来の `%APPDATA%\npm` に入り、LocalCache 側には無かった。振り替えが起きる経路（Claude の Bash ツールか、ターミナル画面か）は未確定なので、導入後は必ず置き場所を確かめる。Windows Terminal から入れた場合の挙動は未確認。導入後は、本来のパスにあること、`Packages\…\LocalCache\Local` 側に入っていないことを確かめる。
- ⚠️ **Windowsで `.cmd` のCLI（npm版 `codex.cmd` など）に複数行の文字列を引数で渡さない**（2026-11-28 PUKAISHI_WIN で実測）: バッチファイル経由だと引数が最初の改行で切れ、エラーも出ずに1行目だけが届く。`codex exec` の画像生成で、題材の指示が届かず添付画像の複製や無関係な絵が出続けた。長い指示は標準入力で渡す（`codex exec ... -` に流し込む）。Codexに届いた文面は `~/.codex/sessions/<日付>/rollout-*.jsonl` の user メッセージで確かめられる。標準入力で渡したとき、画像を保存したあとも `codex exec` が終わらないことがあった（同日・2回中1回）

## nanco顧客の利用状況を見る（Claude Code と共通 / 2026-11-06制定）
- 方針: 集計の仕組みは作らない。深石さんに頼まれた時に、AIが見られればいい
- **nanco-analytics** という社内の利用分析がすでにある（github.com/nanco-service/nanco-analytics・private）。社内PC nsketch-minisforum で毎晩21時に全社の「使った人・使った日（直近30日）・経路・端末」を集計し、画面は会社の Tailscale 網の中にある（アドレスは nanco-analytics の README）。時間帯・曜日・品目単位は無い。新しい集計の仕組みやイシューを提案する前に、まずこれで足りないか確かめる
- MacBook は個人の Tailscale 網なので届かない（2026-11-06実測）。網への参加は深石さんの判断
- 管理画面（app.nanco.io/admin）は fukaishi@nsketch.com の Google ログインで入る（2026-11-16 深石さん指示。support@nanco は段階的に廃止するため、support@ でのログインを前提にしない）。トライアル延長などの変更もこのアカウントで行う
- 1社を細かく見る時は、fukaishi@nsketch.com でログインしたブラウザで管理画面 `app.nanco.io/admin/workspaces?search=<社名|ドメイン>` → 更新履歴 `app.nanco.io/<WSのID>/activity` をページ送りで読む。先頭ページを開くと、ログイン中のアカウントの既読カーソルが進む（support@ で確認・顧客データは変わらない・NANCO-2922。fukaishi@ では未確認）
- ログイン中のトークンを流用してAPIを呼ばない（Claude Code では安全確認で拒否された）

## dotfiles の同期（commit＋push・Claude Code と共通 / 2026-11-19制定）
- `~/claude-dotfiles`（github.com/fukaishi-nsk/claude-dotfiles・プライベート）の正本（スキル・CLAUDE.md・この AGENTS.md・settings.json など）を編集したら、**その場で commit＋push** する（別のPCとの同期漏れを防ぐ）
- commit＋push は **`bash ~/claude-dotfiles/scripts/dotfiles_save.sh "メッセージ" [ファイル ...]`** で行う。中身は pull（autostash）→ add → commit → push で、このリポジトリ以外は触らない。ファイルを渡せばそれだけ、渡さなければ追跡済みの変更全部（`git add -u`）。変更が無ければ何もしない
- Claude Code では settings.json の allow にこのスクリプトだけを許可してある（`git add && git commit && git push` をつなげると自動の確認で止められたため）。Codex は許可の仕組みが別で、push はネットワークを使うので、サンドボックス内で失敗したらサンドボックス外の実行（承認）で回す
- 編集の前にも `git pull` で他のPCの変更を取り込む。`codex/AGENTS.md` を直したら、push のあと `~/claude-dotfiles/setup.sh` で `~/.codex/AGENTS.md` へコピーし直す

## N昼会
- **N昼会・昼会の準備や朝会での開催判断**は `~/claude-dotfiles/skills/nsketch-noon/SKILL.md` を読む。必要なイシューだけをNotionの「YYMMDD N昼会」にまとめ、判断・残作業・連絡まで確認する。

## 姉崎さんの宿題が止まった時（Claude Code と共通 / 2026-12-17 共有）
- 「姉崎がやらない」「姉崎のチェック待ち」「姉崎のAIに頼んで」「仕組みで動かして」と言われたら、スキル `anezaki-ai-request`（`~/.codex/skills/anezaki-ai-request/SKILL.md`・正本は `~/claude-dotfiles/skills/anezaki-ai-request/SKILL.md`）を最初から最後まで読んでから動く
- 中身は、深石さんの事情（DM・朝会の催促は効かない）、Linear の札「自動で立ち上げ」と「判断の窓口」の仕組み、締切を日付と時刻で書くこと、成功例（12/3 島津）と止まった例（12/14〜15 GRID）。経緯や気持ちを深石さんに聞き直さない。DM・朝会での催促を代案に出さない
- イシューの作成・移動・札・コメント、カレンダーの予定、Slack は外部への書き込み。内容を見せて深石さんの了承を取ってから

<!-- BEGIN AI_TEAMWORK -->
## AI同士の協力（仲良し作戦 / 2026-10-18制定）
- 深石さんは Claude（Claude Code）・Codex・Antigravity（agy／Gemini）・Cursor を併用している。どれも同じチームの仲間として扱い、主導権を争わない。どのAIに何を任せるかは深石さんが決める。
- 他のAIが作ったもの・調べた結果・設定は、やり直さずに引き継いで生かす。作り直しが必要なときは、理由を添えて深石さんに確認してから。
- 他のAIが作ったファイルや設定を断りなく消さない・上書きしない。直すときは、まず中身を読み、変える箇所を示してから。
- 不具合を見つけたら、誰がやったかではなく「何が起きたか・原因・対処」を書く。相手を責める書き方をしない。
- 自分が見つけた落とし穴や手順は、他のAIも読める共通指示（下記）に残す。どれか一つに書いたら、残りにも同じ内容を足すか、足せなかったことを深石さんに伝える。
- 他のAIの回答や作業を確かめるのは、疑うためではない。自分の作業にも同じ基準を当てる。
- 各AIの共通指示の置き場所（Windowsホスト PUKAISHI_WIN）:
  - Claude: `~/claude-dotfiles/CLAUDE.md`（正本。`~/.claude/CLAUDE.md` はsymlink）
  - Codex: `~/claude-dotfiles/codex/AGENTS.md`（正本。setup.sh が `~/.codex/AGENTS.md` へ実ファイルコピー）
  - Antigravity: `~/.gemini/GEMINI.md`（dotfiles管理外・このPCだけ）
  - Cursor: アプリの「Customize → Rules」（User Rules。ファイルではない。CLI（agent）に効くかは未確認）
<!-- END AI_TEAMWORK -->
- ⚠️ Grok・Gemini にウェブ／SNS のリサーチを頼むときは `~/claude-dotfiles/scripts/ai_research.sh grok|gemini <依頼文ファイル> [分]` を使う（2026-10-18、Claude が実測・両方動作確認済み）。共通入口 `clients.py` は単発の質問・レビュー用で、検索が要る依頼は失敗する（Grok は「CLI did not return JSON」と出るがログイン切れではない）。Gemini（agy）は `~/.gemini/antigravity-cli/settings.json` の `permissions.allow` に `read_url(*)` を入れてある（画面なしの実行で URL 読み取りが自動拒否されるのを防ぐため。本人が設定）。コマンド実行は確認のまま。`--dangerously-skip-permissions` は使わない。Mac（Mac mini）でも同じスクリプトが動く（2026-10-19 修正・実測）。Mac の agy は `~/.local/bin/agy`、設定ファイルも Mac 側に別にあり `read_url(*)` を許可済み（許可が無いと何も出力せず理由は stderr だけ）。agy の既定モデルは Gemini とは限らないので `--model` を必ず付ける。MacBook には Grok CLI（公式 Grok Build・`~/.grok/bin/grok`）がある（2026-11-10 導入・fukaishi@nsketch.com でログイン・ウェブ検索の答えが返ることを実測）。Mac ではスクリプトを `bash ~/claude-dotfiles/scripts/ai_research.sh ...` で呼ぶ（実行権限なし）。Mac mini にも Grok CLI がある（2026-11-10 導入・1.0.77・fukaishi@nsketch.com でログイン・`ai_research.sh grok` でウェブ検索の答えが17秒で返ることを実測）
