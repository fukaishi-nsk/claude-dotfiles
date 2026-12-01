---
name: slack-file-dl
description: Slackに投稿された画像・ファイルの原本をローカルに回収する（LINE転写ボット経由の顧客画像を含む）。Slack画像の保存・ダウンロード・Linear添付・Drive格納の依頼で必ず使用（SlackコネクタMCPにはファイル実体の取り出し機能が無い）。
---

# slack-file-dl — Slack画像・ファイルの原本回収

## 前提（なぜ普通のやり方が全部ダメか・2026-08-06に実測）

Slackの `slack_read_file` はAIの画面に画像を**描画するだけ**で、バイト列をファイルに落とせない。そして files.slack.com は以下すべてで**認証を突破できない**：

| 試した方法 | 結果 |
|---|---|
| `curl` で `files-pri/<team>-<fileID>/<name>` を直叩き | HTTP 200 だが中身は**HTMLログインページ**（magic `3c2144`＝`<!D`） |
| `files-tmb/...` のサムネイルURL（トークン付き）を直叩き | 同上。トークンがあっても認証必須 |
| `agent-browser cookies get` → Cookieヘッダでcurl | **失敗**。認証cookie `d` は httpOnly で取り出せない |
| ページに `<a href="files.slack.com..." download>` を注入して `download` | **失敗**。クロスオリジンでは download 属性が無視され、コマンドも無応答のままハング |
| Slack Web UIのダウンロードボタンをクリック | ブラウザ版は「デスクトップアプリにリダイレクトしました」の壁で到達しづらい |

## 正解の手順（実証済み・原本バイト一致）

1. **Slack Web版を認証済みで開く**（専用永続プロファイル `--profile "$HOME/.agent-browser/profiles/gmail"` を毎回付ける。→ [[gmail-attachment-dl]] と同じ運用。このプロファイルでSlackに未ログインなら `--headed` で開いて本人にログインしてもらう。旧 `--profile Default` は実Chromeを失効させるため2026-09-07廃止）
   ```
   agent-browser --profile "$HOME/.agent-browser/profiles/gmail" open "https://nsketchinc.slack.com/messages/<CHANNEL_ID>/p<ts_no_dot>"
   ```
   - `/archives/...` や `/files/...` は**デスクトップアプリ誘導ページで止まる**。`/messages/...` 形式だと `app.slack.com/client/<TEAM_ID>/<CHANNEL_ID>` に着地してWeb版が開く
   - TEAM_IDはこの着地URLから拾える（Nスケッチは `T08ML4BM5`）

2. **ページ内 fetch でバイト列を掴む**（app.slack.com のオリジンなら cookie が効く）
   ```js
   window.__grab=async function(u){var r=await fetch(u,{credentials:"include"});
     var b=new Uint8Array(await r.arrayBuffer());window.__b=b;return b.length};
   window.__chunk=function(s,e){var b=window.__b.subarray(s,e);var t="";
     for(var i=0;i<b.length;i++)t+=String.fromCharCode(b[i]);return btoa(t)};
   ```
   URLは `https://files.slack.com/files-pri/<TEAM_ID>-<FILE_ID>/<元ファイル名>`。
   FILE_IDと元ファイル名は `slack_read_channel` の `Files:` 行に出ている（例 `625903470687813752.jpg (ID: F0BN33BSUD8, image/jpeg, 368.9 KB)`）

3. **base64をシェルにリダイレクトしてファイル化**（⚠ここが肝。標準出力に出すとAIのコンテキストを食い潰す＝**必ず `>` でファイルへ**）
   ```bash
   i=0; s=0
   while [ $s -lt $N ]; do
     e=$((s+60000)); [ $e -gt $N ] && e=$N
     agent-browser --profile "$HOME/.agent-browser/profiles/gmail" --max-output 200000 eval "window.__chunk($s,$e)" > "$S/p_$i.b64" 2>/dev/null
     i=$((i+1)); s=$e
   done
   ```
   - 1チャンク60000バイト＝base64 80000文字。`--max-output 200000` を付けないと切り捨てられる
   - `String.fromCharCode.apply` は引数上限があるので**for文で回す**（applyは使わない）

4. **結合してデコード＋検証**：各 `.b64` はJSON文字列なので前後の `"` を剥がしてから連結→`base64.b64decode`。
   **サイズがSlack表示のKB表記と一致すること**（例 368.9KB → 377,797 B）と**ファイル種別のマジックバイト**（JPEG=`ffd8` / PNG=`89504e47`）を必ず確認する

5. **格納**：スクラッチパッド→検証→顧客フォルダへ `cp`。Nanco顧客なら `00_File_from/YYMMDD_LINE_話者_HHMM_内容.jpg`（既存の命名例に合わせる）。**会議中の画面共有スクショなら `06_Recording/YYMMDD_会議名/` フォルダに `YYMMDD_HHMM_会議スクショN.png`**（APAで2026-08-06実証、PNG 2.7MB/3.2MBで手順そのまま成功）。**さらに会議スクショは必ずその会議のNotion議事録ページにも画像として貼る**（深石さん指示 2026-08-07「これからも」→下記「Notion議事録ページへの埋め込み」）。Driveマウントに置いたら**Drive API側でファイルID・サイズ一致を実体確認**してからリンクを配る

6. **後始末**：`agent-browser --profile "$HOME/.agent-browser/profiles/gmail" close`／中間 `.b64` は消す

## Notion議事録ページへの埋め込み（会議スクショは必須・2026-08-07 深石さん指示「これからも」）

会議スクショはDrive格納に加えて、**その会議のNotion議事録ページ（MTG・議事録DB＝1会議1ページ）に画像として埋め込む**。NotionコネクタMCPで実証済み（artience 2026-08-07・PNG 750KB×3枚）：

1. `notion-create-file-upload {filename: "….png"}` → `upload_url`＋`authorization`ヘッダが返る（**5分で失効・1ファイルごとに発行**）
2. `curl -sS -X POST <upload_url> -H "authorization: Bearer …" -F "file=@<path>;type=image/png"` → レスポンスの `status:"uploaded"` と `content_length` が元ファイルのバイト数と一致することを確認
3. `notion-update-page`（insert_content・position end）で `<image src="file-upload://<file_upload_id>"></image>` を挿入。直前にキャプション行（撮影時刻＋内容の1行）。複数枚は「## 会議スクショ」セクションにまとめる
4. **fetchでページを再取得し、`file-upload://` が実URL（prod-files-secure…）の画像ブロックに変わったことを確認してから完了報告**（API 200≠ユーザーに見えている）

## Linearへ添付する場合の必須事項

- 添付手順そのものは [[reference_linear_attachment_upload]]（prepare→60秒内PUT→finalize）
- ⚠ **`create_attachment_from_upload` は添付リンク行を作るだけで、本文には画像が表示されない**。人が見て「貼られていない」と感じるのはこれ。**イシュー本文に `![説明](assetUrl)` を書いて埋め込む**こと（保存されるとLinear側が署名付きURLに書き換える＝認識された証拠）
- 完了報告は **APIの200やレスポンスではなく、実際の画面表示を見てから**。API成功＝ユーザーに見えている、ではない（→ [[feedback_verify_at_message_level]]）
- **その目視確認のやり方（2026-08-06 実証）**：
  1. `linear.app/<team>/issue/<ID>` を直接開くと **Slackと同型の壁**「Link opened in the Linear app」で止まる（`bodyLen` が146程度で本文が来ない）。DOMから `Open here instead` を含む `a,button` を探して `click()` すると本体が開く
  2. さらに **agent-browser のプロファイルがLinear未ログインのことがある**（ログイン画面が出る）。ログイン操作はAIがやらない＝ユーザーに実Chromeでログインしてもらい、**次の `open` で新しいプロファイルコピーに反映される**
  3. 開けたら次で機械判定できる。添付行だけなのか本文にレンダリング済みなのかが確実に分かる
  ```js
  [...document.querySelectorAll("img")]
    .filter(i => i.src.includes("uploads.linear.app") && i.naturalWidth > 400)
    .map(i => ({w: i.naturalWidth, h: i.naturalHeight, complete: i.complete}))
  // 原寸が返り complete:true なら本文に表示されている（添付サムネは192x192程度で別物）
  ```
  ※ SPAの描画待ちは `setInterval` で「本文テキスト＋画像」が揃うまでポーリングし、Promiseで返すと1コマンドで済む

## Slack Connect（外部ワークスペースの人の投稿ファイル）の場合（2026-08-12 GRID案件で実証）

共有チャンネルで**外部組織のユーザーが上げたファイルは、チームIDが相手ワークスペースのもの**になる（GRID＝`T31C46MV5`）。自社ID（`T08ML4BM5-<FILE_ID>`）でfiles-priを叩くと認証済みでも「リクエストされたファイルが見つかりませんでした」になる。ハマったらまずこれを疑う：

1. **正しいチームIDはスレッドDOMから拾う**：スレッド付きパーマリンク（`/messages/<CH>/p<ts>?thread_ts=<親ts>&cid=<CH>`）で開き、`img[src]`・`a[href]` から `files-tmb/T…-F…-hash/` または `files-pri/T…-F…/` を探す（遅延ロードなので該当メッセージが描画されている必要あり）
2. **日本語ファイル名はサニタイズ名でないと404**：files-priのパスは元名のUTF-8**バイト数ぶんのアンダースコア**になる（`生産計画.png`→`____________.png`＝12バイト分）。encodeURIComponentした日本語名はNG
3. **app.slack.comからのクロスオリジンfetchが `Failed to fetch` で落ちるケースがある**（2026-08-12時点）。回避策＝**タブ自体を files-pri URLへ遷移**（files-origin.slack.com にリダイレクトされ画像が表示される）→ その同一オリジンで `fetch(location.href,{credentials:"include"})` → チャンク取り出し。⚠遷移するとヘルパーは消えるので**ファイルごとに再注入**
4. `eval` に**トップレベル `await` は書けない**（SyntaxError）。Promiseを返せば自動awaitされる
5. チャンクは**120000バイト**（base64 160000文字・`--max-output 200000`内）でも欠損なし＝60000比でコール数半減（5ファイル計9.4MBで全ファイルバイト一致を確認）
6. **PDFの場合（2026-09-25 千葉大e・井上さんのSlack Connect投稿 6.4MBで実証・バイト一致）**：
   - チームIDは `img[src]`・`a[href]` には出ない（`a[href]` は `https://<相手ws>.slack.com/files/<自分のUID>/<FILE_ID>/<サニタイズ名>` だけ）。**PDFのサムネは CSS の `background-image: url(".../files-tmb/T…-F…-hash/…_thumb_pdf.png")`** にあるので、`document.documentElement.outerHTML` を FILE_ID で正規表現検索して拾う
   - direct fetch も、サムネURL（files.slack.com）へ遷移してからの同一オリジンfetchも `Failed to fetch`。**タブを files-pri のPDF URLへ遷移すると `https://slack-files.com/files-pri-safe/T…-F…/<名>.pdf?c=…` に着地し PDF が表示される**→ そこでヘルパー注入 → `fetch(location.href)` で取得できた（`document.contentType` が `application/pdf`、先頭 `%PDF-`）。`open` はPDF表示で戻りが遅いことがあるのでバックグラウンド起動＋待機で回した
   - 検証は**サイズ一致＋先頭 `%PDF-`＋末尾 `%%EOF`**、仕上げに `pdfinfo` でページ数。⚠バッチスクリプトはPNG/JPEGのマジックしか通さない（PDFは `.BAD` になる）ので、PDFは手順1〜4を手で回す

7. **スレッドのDOMにサムネが出ない時のチームIDの拾い方**（2026-12-01 レディクル・フロンティア柴田さんのSlack Connect投稿PDFで実証）：スレッドを開いても `files-tmb`/`files-pri` がHTMLに無く、`a[href]` は `https://<相手ws>.slack.com/files/<自分のUID>/<FILE_ID>/<サニタイズ名>` だけだった。このURLを `open` →「Redirecting…」ページの「ブラウザで開く」リンクを `click()` → `app.slack.com/client/.../<CH>` のファイル表示に着地し、HTMLに `files-pri/T…-F…/download/…` が出る（フロンティア＝`T01GESE7WEM`）。あとはバッチスクリプトの4番目の引数にそのチームIDを渡せば、PDFも自動の「files-priへ遷移」モードで取れた（2.4MB/360KB・バイト一致）

## バッチ回収スクリプト（2026-09-08 島津第六回で実証: 24枚・65.9MBを1分17秒で全件バイト一致）

- 上の手順1〜4をそのまま `~/claude-dotfiles/skills/slack-file-dl/scripts/slack_files_batch_dl.sh` に定型化した（⚠️`~/.claude/skills/slack-file-dl/` はSKILL.mdだけのsymlinkなので、スクリプトは正本パスで呼ぶ）。**枚数が多いときはまずこれ**（引数＝`/messages/`形式パーマリンク・リストファイル（`FILE_ID<TAB>保存名[<TAB>元ファイル名]`）・出力先）。direct fetchが落ちたら自動で「タブをfiles-priへ遷移」モードに切り替え、各ファイルをサイズ一致＋PNG/JPEGマジックで検証してから保存する（不一致は `.BAD` 付きで残す）
- **保存名の時刻は `slack_search_public_and_private`（`content_types=files`）の Created を使う**＝各ファイルの貼り付け時刻。1メッセージに10枚まとめて貼られても1枚ずつ時刻が付くので、`slack_read_channel` のメッセージ投稿時刻より細かい（第五回の投稿時刻ベース命名より正確）
- **PDFも通る**（2026-11-09 島津GW第4回事前資料 PDF 2点・4.8MB/138KBで実証・md5一致）。検証は先頭 `%PDF`＋末尾1KB内の `%%EOF`。自社WSの投稿でも PDF は direct fetch が落ち、自動の「files-priへ遷移」モードで取れた。日本語名は `slack_search_public_and_private` の Permalink 末尾のサニタイズ名（`___…`）をそのまま3列目に入れればよい
- 実測: direct fetchで1ファイル2〜3秒（2.5MB・120KBチャンク×21）。フォールバックは不要だった。実行はバックグラウンド（`run_in_background`）で回し、ログの `OK=True` 行数で完了を判定する

## 落とし穴

- LINE転写ボット経由の画像は **2026-08-04 18時以降の投稿のみ**Slackに存在する。それ以前はLINE実機から（→ [[reference_line_desktop_image_capture]]）
- `agent-browser download` が無応答になったらバックグラウンドに落ちて残るので、次の操作前に `eval '1+1'` でデーモンの生死を確認する
- **Mac mini の `gmail` プロファイルは Slack・LINE OAM・Linear のログインが切れることがある**（2026-11-26 実測: 3つとも未ログイン）。Slack は `--headed open` で開くと Google のアカウント選択まで自動で進むので、本人に選んでもらい、`location.href` が `app.slack.com/client` になるまで待つ。Linear は未ログインのまま＝画面での目視ができない時は、保存後の本文で `![](…)` が `<linear-image>`（動画は `<linear-embed node-type="video">`）の署名付き URL に置き換わったことを確かめ、報告に「画面では未確認」と書く
- **別のタブが前に出ていると、バッチスクリプトが「NOT on app.slack.com」で止まる**（2026-11-26: 先に開いた chat.line.biz のタブに eval が当たった）。`agent-browser … tab` で一覧を見て、余計なタブを `tab close tN` してからやり直す
- **動画（mp4）は、バッチスクリプトの検証で `.BAD` になるが中身は正しい**（PNG・JPEG・PDF の頭しか見ていないため）。サイズの一致と先頭 `ftyp`（4〜8 バイト目）を自分で確かめて名前を戻す。中身は `ffmpeg -vf fps=1` でコマに分けて見る。Linear へは `prepare_file_upload`（video/mp4）で上げて本文に `![](assetUrl)` と書けば、動画の埋め込みになる（NANCO-3419 で実証）
- 学びが出たらこのファイルに追記して型を育てる
