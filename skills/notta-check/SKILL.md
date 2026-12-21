---
name: notta-check
description: Google Meet・Rimo・Nottaの会議の文字起こしを確認・回収する。「会議終わった」「Rimoから持ってきて」「nottaから持ってきて」「文字起こしある？」と言われたら使用。録画予約と全文の区別、案件別の保存手順を含む。
---

# 会議の文字起こしの確認・回収（NSK全案件共通）

## Rimoの全文を取得する（2026-12-21追加）

- Rimoを指定されたら直接Rimoを確認。指定がないときはGoogle Meet開催なら下記のMeet原本を優先し、未着・空の場合や先方のZoom・TeamsではRimoも直接探す。過去のNotta記録の探し方は後述。RimoからNotta_Inboxへの自動転送を前提にしない。
- 公式CLIは `rimo`（MacBookでは `~/.local/bin/rimo`）。ローカルMCPの `rimo mcp` と同じ認証を使う。別端末の認証を推定しない。必要なら `rimo auth status` でアカウントを確認。未認証なら `rimo auth login` を対話端末で直接実行し、深石さんがブラウザで認可する。出力をパイプに通すとコード貼り付け方式になった。認証URLやコードは共有しない。
- 一覧は `rimo note list --today`、別日は `rimo note list --since YYYY-MM-DD --until 翌日の日付`（JST、終了日は除外）。開催日時・カレンダーの会議名で照合し、必要なら次ページや `rimo note list --attended` も確認。MCPでは `note_list`、`note_list_attended`。検索結果だけで会議の内容を判断しない。
- `RECORDING_SCHEDULED` は予約。処理中・失敗・完了を区別し、`ASR_DONE` でも本文が空なら取得済みとしない。録画予定のノートでは全文の取得に成功しても空になることを確認した。
- 全文は `rimo note transcript get <ノートIDまたはURL> --timestamps`。MCPでは `note_read` に `note_id`、`format="transcript"`、`timestamps=true` を指定（既定は要約）。冒頭から末尾まで読む。長文はCLIで一時ファイルに取り、分けて全て読む。話者不明の発言を断定しない。報告に確認元と未確認の範囲を明記する。
- 回収時は会議日で `YYMMDD_会議名.txt` とし、対象案件の保存先（通常 `06_Recording`）・共有範囲・既存原本を照合する。空ファイルや重複を作らない。参照だけの依頼では、録画・共有設定の変更、ファイル配布、Slack投稿は行わない。

## Nottaの既存記録

Nottaの従来の経路は Notta → Zapier(v2) → Googleドライブの
`~/Library/CloudStorage/GoogleDrive-fukaishi@nsketch.com/My Drive/Notta_Inbox/`
への自動保存（NSKワークスペース全案件共通の受け皿）。

## ⚠️ 先にGoogle Meetの成果物を確認する会議（2026-08-12 深石さん指示）

**Google Meetの会議（N朝会などの社内定例・Meet開催の顧客MTG）は、まず `My Drive/Google Meet/` の配下を確認**し、無かったらRimo、従来の記録はNottaも確認する。
- **置き場所（2026-09-24 実物で確認。MacBook・Mac mini とも同じ構成）**:
  - ⚠️ マイドライブ直下の `My Drive/Meet Recordings/` は**もう無い**。2026-08-26 に `My Drive/Google Meet/` が作られ、`Meet Recordings` はその配下にある（フォルダIDは従来と同じ `1FeGWMGQgOc6TsDNptpjQ7T-mYlv_Nhmd`）
  - **定例** → `Google Meet/<会議名> (recurring)/`（例: `N朝会 (recurring)/`・`Nクリエイティブチェック (recurring)/`・`湯本電機_定例 (recurring)/`）
  - **単発** → 1回ごとのフォルダ `Google Meet/<会議名> - YYYY MM DD HH:MM JST/`（例: `[artience]グーポン相談 - 2026 09 01 15:00 JST/`）。会議名の代わりに会議コードが名前のフォルダもある（例: `kei-etjw-dfx - 2026 09 18 10:59 JST/`）
  - **`Google Meet/Meet Recordings/`** → 2026-08-25分までのGeminiメモ・録画（会議別フォルダができる前の分）と、下記の秒付きタイムスタンプgdoc（8/26以降もここに着弾し続けている）
  - ⚠️ **2026-10-01 19:06 に、マイドライブ直下へ2つ目の「Google Meet」フォルダが作られた**（ローカル表示は `Google Meet (1)`・MacBook/Mac mini とも同名・Drive id `1SnCFtkyqkarrNBsGHANhlw8r_s2OS_SB`。元の「Google Meet」は id `1AjNV0b5jnpHF8UESpIG0-ouPyESwu1_R`）。**それ以降の会議別フォルダ・録画・Geminiメモはこちらに着弾**（実例: 10/1 【nanco】週次MTGの録画 19:10着・吉原さん相談の録画・10/2 ヤマシタ様のGeminiメモ）。同じ会議の文字起こしは元の「Google Meet」、録画は `(1)` 側、と分かれることもある
  - ⚠️ **さらに 2026-10-02 11:20 に3つ目ができた**（ローカル表示 `Google Meet (2)`・Drive id `16masgN5PLTLh2xuI--c5KUxrcrHuocuH`。10/6 山下さん相談のTranscriptはここ）。**原因: Google Meet の保存フォルダの権限を変えると、Meet が新しい「Google Meet」フォルダを作り直す**（2026-10-06 深石さん）→ **`Google Meet*` を全部探す**（下の find はワイルドカードで全フォルダを拾う形）。Drive MCP なら `title = 'Google Meet' and mimeType = 'application/vnd.google-apps.folder' and owner = 'me'` で全IDを列挙する
  - ⚠️ 2時間超の会議は**録画の着弾が会議終了から約3時間後**（10/1週次MTG: 16:12頃終了→19:10着・約1.9GB）。録画・メモとも**通知メールが来ないことがある**。「無い」と断定する前に時間を置いて両フォルダを取り直す
- 探し方の例（会議フォルダの中にサブフォルダは無い）:
  ```bash
  MD="$HOME/Library/CloudStorage/GoogleDrive-fukaishi@nsketch.com/My Drive"
  find "$MD"/Google\ Meet* -maxdepth 3 -mtime -2 2>/dev/null   # 直近2日の着弾。全Google Meetフォルダ・定例・単発・Meet Recordings をまとめて拾える
  find "$MD"/Google\ Meet* -maxdepth 2 \( -name "*N朝会*2026 09 18*" -o -name "*N朝会*2026-09-18*" \) 2>/dev/null   # 会議名＋日付。日付は「2026 09 18」と「2026-09-18」の2形式がある
  ```
  Drive MCP で探すときはフォルダ名でなく `title contains '会議名'` で検索すれば両方にヒットする
- Meetの成果物＝`会議名 - YYYY MM DD HH:MM JST - Gemini によるメモ.gdoc`（Geminiメモ＋文字起こし）・`会議名 - YYYY MM DD HH:MM JST～Recording`（録画）・`会議名 - YYYY MM DD HH:MM JST～Transcript.gdoc`（Meetの文字起こし）。`～` は全角チルダ（U+FF5E）で波ダッシュ `〜` ではない → grep は `Recording$`・`Transcript\.gdoc$` のように末尾で当てる
- **Geminiメモ・録画が無く `～Transcript.gdoc` だけの会議もある**（2026-09-24時点で11件: nancoオンライン相談・そら植物園の一部・会議コード名の会議など）。中身がほぼ空の例もある（9/10 `[湯本電機]インナー作業`）→ 下記の秒付きタイムスタンプgdoc・Notta_Inboxも見る
- `.gdoc` は175バイトのポインタファイル。`cat` して `doc_id` を取り、**Google Drive MCPの `read_file_content`（fileId=doc_id）で本文を取得**できる（Geminiメモの.gdocは、メモと全文文字起こしが1ドキュメントに入っている）。Drive MCP上のタイトルは日付がスラッシュ区切り（例: `N朝会 - 2026/09/24 10:01 JST - Gemini によるメモ`）で、ローカルのファイル名（`2026 09 24`）と表記が違う
- Geminiメモの話者ラベルもNotta同様に誤りうる。文脈と矛盾する発言は断定しない
- 従来の使い分け（2026-08-12 深石さん、Rimo導入前）: **Nスケッチ主催＝Google Meet**（文字起こし・録画は `Google Meet/` 配下へ）／**クライアント主催・クライアント都合＝Nottaを参加させる**（Notta_Inboxへ着弾）
- **同じ会議が両方に記録されることがある**。実例: `260810_[湯本]相談`・`GSI棚卸し_260803_*` はNotta_Inboxの.txtと `Google Meet/Meet Recordings/` 側の同名.gdocの両方にある。逆に社内のN朝会の文字起こしがNotta_Inbox側に着弾している例もある → 見つからない・判断に迷うときは両方を確認する
- **`会議名 - YYYY-MM-DD HH:MM:SS.gdoc`（秒までのタイムスタンプ形式）は `Google Meet/Meet Recordings/` に着弾する**（2026-08-28 島津第五回で確認。2026-08-26の会議別フォルダ化の後も、このgdocは会議別フォルダではなくここに来る・9/18分まで確認）。これはGeminiメモとは別物で、**Notta形式（⏰日時・分数・実名話者）の文字起こしDoc**。**Teams会議でも生成され**、Notta_Inboxの.txtより早い（実例: 会議終了5分後にgdoc着弾、.txtは1時間後も未着）。読み方は同じ（catでdoc_id→read_file_content）。Notta_Inboxに.txtが無くてもこちらに全文があることがある
- **⚠️ .txtは永久に来ないことがある（2026-08-28 島津第五回で実証・Zapier実機調査済み）**: Notta_Inboxへの.txtを作るZap「Create Google Drive files from new Notta transcripts」のトリガーは**Instant（Webhook）型**。NottaからのWebhookが欠落するとその回の.txtは**再送されず二度と来ない**（第五回はNottaワークスペースに文字起こしが存在し、gdocルートは17:05に着弾したのに、Zapは未発火のままだった。Zap自体はON・同日14:03の別会議では正常発火）。→ **.txtが数十分待っても来なければ、上のタイムスタンプgdocルートから回収するのが正**（同一ソースなので突合も不要）
- **日付プレフィックス自動付与は2026-08-28からGAS版（Drive API改名・毎時）が担当**: 正本=dotfiles `gas/notta-inbox-datestamp/`（fukaishiアカウントのApps Script「notta-inbox-datestamp」）。旧launchd版はlaunchd文脈のmvがFile Provider側で巻き戻り機能していなかった（詳細: dotfiles `launchd/notta-inbox-datestamp/README.md`。当面並走中）。日付なしファイルを見つけたら従来どおりセッション内で手動改名してよい（GAS版は最大1時間遅れのため）

## ⚠️ 探し方の鉄則（2026-08-28 島津第四回の見落としから）

- **検索語は「カレンダーの会議名」を最優先にする**。ボット録音は会議イベント名で命名される（例: `260805_【打ち合わせ】プロダクトデザインへの生成AI活用（第四回）.txt`）。エクスポート後の別名ファイルや議題の内容語（「七原則」等）で探して「無い」と結論しない
- **Notta_Inboxは `ls | grep 会議名/日付` で全量を確認する**。`ls -t | head` の最新数件だけ見て不在と判断しない（実例: 8/5会議分が日付付与バッチ後もInboxに残り、8/28まで見落とされた）
- 手動録音の分割エクスポート（内容ベースの題名・話者N表記）と、ボット録音のフル版（会議名・実名話者）が**同じ会議に両方存在しうる**。フル版が一次情報の本命。片方を見つけても他方を探す

## ⚠️ 読むのは必ず全文（2026-12-15 深石さん「文字起こしは、メモではなく全文を必ず読んで、情報量が違う」）

- Gemini のまとめ（メモの要約）・Notta の Summary・Slack への過去の要約は根拠にしない。**文字起こしの全文を最初から最後まで読む**。Gemini メモの .gdoc はまとめと全文が別のタブに入っているので、必ず「文字起こし」のタブを読む
- **Notta の Web 版（app.notta.ai）には、Inbox や Gemini メモより先に全文が出る**（2026-12-15 実測: 9:58 開始の N朝会。11:04 時点で Notta_Inbox に無く、Gemini メモの .gdoc は中身が空だったが、Web 版には 50 分の全文があった）。Inbox・Meet に無くても「まだ無い」と言わず、実Chrome（claude-in-chrome）で app.notta.ai のダッシュボードを開き、録音を開いて `get_page_text` で全文を取る
- N朝会の .txt は 2026-10-29 を最後に Notta_Inbox へ届いていない（2026-12-15 確認）
- Notta の Web 版の全文は、途中から話し手の名前が付かないことがある（12/15 は冒頭数分だけ名前つき）。名前の無い区間の発言を特定の人と断定しない（推定と書く）
- **Notta の Web 版で読んだあとも、Google Meet の文字起こしが届いたら必ず読み直す**（2026-12-15 深石さん「meetの文字起こしは確認できた？」）。12/15 N朝会では Meet の全文（Gemini メモの .gdoc の「文字起こし」タブ・546 行・会議の約 1 時間後に中身が入った）に、Notta に無かったものがあった: ①全区間の話し手の名前（Notta で「誰か分からない」とした「10回目ぐらい以上言ってる…不誠実な気がする」は藤波さん、「AIにも相談していただけると」は深石さん）②Notta で抜けていた発言（姉崎さんの「それはやっときます」・32〜38 分の姉崎さんの作業報告の一部）。報告には、どちらの文字起こしで確かめたかを書く
- Gemini メモの .gdoc を Google Docs の read_doc で読むと 30 万字を超えて保存ファイルになる。tabs を辿り、タブ名ごとに textRun をつないでテキストに書き出してから Read で全部読む

## Notta_Inboxの確認手順

1. `Notta_Inbox` を見る。着弾は `Nottaタイトル.txt`（2026-08-10にZap側で `.txt` 付与を実装済み。それ以前の旧ファイルは拡張子なし）
2. さらにGAS版（毎時・Drive API改名）が新着へ `YYMMDD_`（着弾日ベース＝Drive作成日のJST）を自動前置する（正本: dotfiles `gas/notta-inbox-datestamp/`。2026-08-28〜。旧Mac mini launchd版は機能していない→上の「日付プレフィックス自動付与」）。付与まで最大1時間かかる（2026-09-24確認: 8/28以降の着弾は全件付与済み）。⚠着弾日ベースのため長時間録音の翌日処理では会議日と1日ズレることがある→仕分け時に会議文脈で補正する
3. 拡張子なし・日付なしのファイルを見つけたら、その場で付与する（末尾空白は除去。深石さん指示 2026-08-10）
4. 着弾は会議終了から数分〜数十分遅れ（Teams会議も対応。終了2分後の実績あり）。無ければ時間を置いて再確認する
5. 該当ファイルを各案件フォルダの `06_Recording/YYMMDD_会議名.txt` へ移動・リネームする（日付は**会議日**。着弾日プレフィックスとズレていればここで正す）
   - ⚠️ 元ファイルの削除（rm）は権限確認で止まることがある（2026-10-22）。その時は `cp -p` → `cmp` で一致確認 → コピーで済ませ、Notta_Inboxに元が残ったことを深石さんに伝える
6. **移したら案件のSlackチャンネルに置き場所を投稿する**（2026-10-22 深石さん指示・事前承認済み。「文字起こしどこ？」と毎回聞かれるため）
   - 投稿先は案件チャンネル（チャンネル名は案件番号で `slack_search_channels`。同じ案件で複数あれば、メンバーが普段質問しているほう）
   - ⚠️ 外部の人がいる Slack Connect チャンネル（例: 千葉大e の #2605_千葉大eラーニン・井上さん在籍）には MCP から送信できない（2026-12-16「mcp_not_allowed_in_external」）。`slack_send_message_draft` で同じ文面を下書きにし、深石さんに送ってもらう
   - ⚠️ **投稿の形（2026-10-22 深石さん指示）**：「こういうのは書いても読まれない」「スレッドにしないで、埋もれるから」→ **チャンネル直下（thread_tsなし）に、文字起こしのDriveリンクを直接貼る。前置き・置き場所のパス・canvasの案内は書かない**。文面は「◯/◯ ◯◯の文字起こし」＋改行＋リンクだけ（複数あれば同じ形で並べる）。悪い例＝「canvasにまとめました…あわせて…→ `共有ドライブ nsketch/…`」（https://nsketchinc.slack.com/archives/C0C5LJRL7DX/p1792628464352019 ）
   - リンクはDrive MCPの `search_files`（`title contains '<ファイル名の一部>'`）で取る。⚠Notta_Inbox側の元ファイルも同名でヒットするので、**owner欄が無い（＝共有ドライブ）方・parentIdがNotta_Inbox（`1GKIiPsh_…`）でない方**の viewUrl を使う（末尾の `?usp=drivesdk` は外してよい）
   - ⚠️ `cp -p` でコピーしたファイルに `xattr -p 'com.google.drivefs.item-id#S'` を当てると、**コピー元（Notta_Inbox側）のIDが返る**（2026-11-17 島津第1回で実測。コピーの数分後に取り直しても同じID。Drive上のコピー先は別IDだった）。コピー先のリンクは xattr でなく、必ず上の `search_files` で取る
   - 案件チャンネルに**「📝 文字起こし・会議録の場所」canvas**があれば、「会議記録」表に1行足す（文字起こし欄はDriveリンク・`slack_update_canvas`）。無い案件で作るかは深石さんに確認する（canvasの告知投稿は読まれないので、作っても告知はしない）。ひな形＝2610_GalleryWalkのcanvas（https://nsketchinc.slack.com/docs/T08ML4BM5/F0CAZ7K5TR9 ・ #2610_gallerywalk-培地最適化）：①案件フォルダの06_Recording ②まだならNotta_Inbox（カレンダーの会議名で探す・日付は着弾日） ③それでも無ければ深石さん ④この案件の会議記録の表 ⑤話者名は誤ることがある
   - 背景: Notta_Inbox（Drive id `1GKIiPsh_4DwyO72_5H-4Zz-1-PbSdshA`）は深石さんのマイドライブにある。2026-10-22まで共有相手は深石さんだけで、他メンバーは移す前の文字起こしを見られなかった → **2026-10-22 深石さんが「一般的なアクセス＝nsketch.com・閲覧者」に設定済み**（`get_file_permissions` で domain/reader を確認）。リンクを知っている社内メンバーが見られる形なので、canvasにフォルダのリンクを必ず載せる。Drive MCPの share_file は権限変更できない（「The caller does not have permission」・ドメイン共有にも非対応）ので、共有設定を変える時は深石さんに頼む
7. 案件固有の後続処理（Notion議事録・KB反映など）は各案件のナレッジベース・プロジェクトメモリに従う

## フォールバック

- **まず公式CLI `notta` を使う**（2026-11-09 存在を確認・この手順書に未記載だったためブラウザで遠回りした）。`@notta-labs/notta-cli` 1.0.8（MacBookに2026-09-24導入・`/opt/homebrew/bin/notta`）。認証済みでNSKワークスペース（7206228075381755904）に繋がる。`notta auth status` の `expires_at` が過去日でも、検索などの呼び出しは通った（2026-11-09実測）。Mac mini・Windows機に入っているかは未確認
  - 探す: `notta record search "<会議名の一部>"` → record_id
  - 本文: `notta record view <record_id>`
  - 録画・録音を落とす: `notta export create <record_id> --type media` → `notta export status <task_id>` → `notta export download <task_id>`（txt/docx/pdf/srt/excel も可）。**media の書き出しは 2026-11-09 に実行して動いた**（島津10/21キックオフ・78分→ 依頼から10秒以内に status Success・mp4 1280×720・165MB・ダウンロード約1分）。`download -o <パス>` でスクラッチパッドに落とし、案件の `06_Recording/YYMMDD_会議名.mp4` へコピー→`cmp`。Driveに上がったかは `xattr -p 'com.google.drivefs.item-id#S' <ファイル>` でIDが出るかで分かり、そのIDで Drive MCP の get_file_metadata（サイズ照合・viewUrl）
  - ⚠️ `record trash` / `record delete` もあるので、読み取り以外は叩かない
  - Nottaのボット録音は**画面共有の映像つき mp4**（1280×720・音声aac）で残っていることがある（2026-11-09 島津GalleryWalk第3回で確認）。「動画撮ってない？」と聞かれたら Drive だけでなく Notta を見る
- ログイン状態のブラウザで app.notta.ai を開いて本文を取得する（agent-browser の専用永続プロファイル `--profile "$HOME/.agent-browser/profiles/gmail"` を想定。MacはこのプロファイルでNottaログイン済み（2026-09-07・ヘッドレスでdashboard表示を確認）。本文取得の手順自体は未検証。旧 `--profile Default` は2026-09-07廃止）
- ⚠️ **Nottaの業務アカウントは `dev@nsketch.com`**（2026-09-30 深石さん確認）。NSKワークスペース（`https://app.notta.ai/7206228075381755904/dashboard`・Business Plan）はこのアカウントで入る。`fukaishi@nsketch.com` で「Continue with Google」すると個人の「fukaishi’s Workspace（Free Plan）」に入ってしまい、NSKワークスペースURLを開いても個人側へリダイレクトされる。gmailプロファイルには2026-09-30に dev@ でログイン済み（MacBook）。Googleアカウント選択画面の「Notta.ai」はアプリ名表示でアカウントではない

## 手動録音（スマホ等）をNottaで文字起こしする

- Nottaボットが不調で別途録音した場合は、NSKワークスペースの「Upload & transcribe」で音声をアップロードする（2026-09-30 島津来期相談で実施）
- 動画（iPhoneの.MOV等）は音声だけ抜いてから上げる: `ffmpeg -i IMG_xxxx.MOV -vn -map 0:a:0 -c:a copy 出力.m4a`（再エンコードなし・869MB→30MB）
- 当座の保険としてローカルwhisper.cppでも起こせる（話者ラベルなし）: `whisper-cli -m ~/whisper-models/ggml-large-v3-turbo.bin -l ja --vad -vm ~/whisper-models/ggml-silero-v5.1.2.bin -otxt -osrt -of 出力 -f 16kHzモノラル.wav`（24分が約30秒）
- アップロード設定: 言語Japanese・Identify speakers・人数は「I'm not sure」。**アップロード分もZapier経由でNotta_Inboxに着弾する**（2026-09-30実績: 24分音声でアップロードから約10分・ファイル名＝アップロードしたファイル名＋.txt）。話者は「話者1/2/3」表記なので、発言内容から実名や社名に置換して06_Recordingへ

## 注意

- ⚠️ Nottaの話者ラベルは誤ることがある（実績: 別人の発言が藤波さん名義になった例あり）。文脈と矛盾する発言は話者を断定せず「〜と思われる」で記録する
- ⚠️ **Nottaは数字・時刻の聞き取りを誤ることがある。日時をカレンダーに入れる・人に伝える前に、録音で確かめる**（2026-11-17 島津: Nottaは「一時三十分とかにしますか」、録音を whisper で起こし直すと「1時、3時とかにしますか？」で、13:30開始と誤ってカレンダー登録→深石さんの「13時開始じゃないの？」で訂正）。手順: `notta export create <record_id> --type media` → download → `ffmpeg -ss <前> -to <後> -i 録画.mp4 -vn -ac 1 -ar 16000 clip.wav` → `whisper-cli -m ~/whisper-models/ggml-large-v3-turbo.bin -l ja -f clip.wav`（2分なら数十秒）。2つの起こしが食い違う時は、食い違ったまま報告し、どちらかに決めつけない
