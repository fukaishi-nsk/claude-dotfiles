---
name: scheduled-publish
description: Vercel などで main への push が本番になるサイトで、PR のマージ（＝公開）を決まった日時に予約する。「公開予約して」「◯日◯時に切り替えて」「0時に反映して」と言われた時に必ず使用。GitHub Actions の時刻指定（schedule）だけに任せない。
---

# scheduled-publish — 公開の予約（PR を決まった時刻にマージする）

## 結論（2026-12-18 GRID GeNom利用規約で実証）

- **時刻ちょうどの公開は、Mac mini の launchd から GitHub Actions を「手で起動」（workflow_dispatch）する形で予約する。** GitHub の時刻指定（schedule）は当てにしない。
- GitHub の時刻指定は、予備として残すのはよい（遅れても、マージ済みなら何もしない作りにしておく）。

## 実際に起きたこと（根拠）

| 仕組み | 予定 | 実際 |
|---|---|---|
| Mac mini の launchd → workflow_dispatch | 12/18 0:00 | 0:00:00 起動 → 0:00:36 マージ → 0:01:31 Vercel 本番 success |
| GitHub の時刻指定（schedule）1本目 | 0:00 | **4:38**（約4時間半遅れ） |
| GitHub の時刻指定 2本目（予備） | 0:30 | **4:50** |

- 12/16 の予行演習でも、時刻指定は「1回きり」も「5分おき」も、約2時間見ていた間に一度も動かなかった（同じ遅れが原因と推定・未確認）。
- **時刻ちょうどが要る公開は、時刻指定だけに任せない。**（混雑時に遅れる・飛ばされることがあるという GitHub の公式の記載は、このとき原文を開いて確かめていない）
- 依頼が「◯日に公開」で時刻の指定が無いなら、時刻指定だけでも間に合った可能性はある。それでも、Mac mini から起動する形を主にする（何時に出るか言えるため）。

## 手順

### 1. ワークフローを main に入れる（PR 1つで）
- `on:` に `workflow_dispatch`（入力 `pr`・必須）と、予備の `schedule` を入れる。cron は **UTC** で書く（JST 0:00 = 前日 15:00 UTC）。
- 中身: 対象の日（JST）でなく、手で起動でもなければ何もしない → PR が OPEN でなければ何もしない → `gh pr merge "$PR" --merge`。
- `permissions: contents: write / pull-requests: write`、`GH_TOKEN: ${{ secrets.GITHUB_TOKEN }}`。
- ⚠ **`gh pr merge --author-email` は付けない。** GITHUB_TOKEN では「Invalid email address」で失敗する（12/16 予行演習で発覚）。作者は github-actions[bot] になるが、Vercel は普通にデプロイした。
- 12/18 に使った実物: grid-web の commit 968dac6 の `.github/workflows/scheduled-merge-genom-terms.yml`（公開後に PR #16 で削除済み・git の履歴で見られる）。

### 2. Mac mini に起動スクリプトと launchd を置く
- SSH: `ssh fukaishi_macmini@100.110.187.46`（Tailscale）。Mac mini は眠らない設定（sleep 0）。
- スクリプト `~/bin/<名前>.sh`: `PATH=/opt/homebrew/bin:...` を通す → 引数なしなら対象の日（JST）以外は何もしない → PR が OPEN か確認 → `gh workflow run <ワークフロー>.yml -R <owner/repo> --ref main -f pr=<番号>`、失敗したら1分おきに3回まで → `~/Library/Logs/<名前>/` にログ。引数で PR 番号を渡すとテスト用に動く。
- plist `~/Library/LaunchAgents/jp.nsketch.<名前>.plist`: `StartCalendarInterval` に Month/Day/Hour/Minute。`launchctl bootstrap gui/$(id -u) <plist>` で読み込み、`launchctl print gui/$(id -u)/<Label>` で時刻を確かめる。
- ⚠ **gh のログインは、SSH から見ると「token is invalid」と出るが、画面側（ログイン中のユーザー＝launchd が動く側）では有効なことがある**（理由はキーチェーンを SSH から開けないためと推定・未確認）。SSH で無効と出ても、すぐ深石さんに再ログインを頼まない。Mac mini の Claude（画面側）で `gh auth status` を確かめる。

### 3. 予行演習（必ずやる）
- テスト用のブランチ（例 `rehearsal/base`）向けにテスト PR を作り、本番（main）に影響しない形で、**Mac mini のスクリプトに PR 番号を渡して**マージさせる。マージ先が main でないことを実行前に確かめる。
- PR が MERGED・ログに `dispatched`・Actions の実行が success、の3つを確かめる。
- ⚠ PR をいくつも作ると、GitHub の通知メール（Vercel のコメント・Claude Code Review の失敗など）が大量に届く（12/16、深石さん「メールがシッチャカメッチャカね」）。**変更は PR 1つにまとめ、テストのやり直しも最小限に。** 届いた通知は Gmail のラベル「GitHub通知」に移して受信トレイから外す。

### 4. 結果の連絡
- Mac mini の Claude の予約タスク（1回きり）で、公開の数分後に PR・デプロイ・本番の表示を確かめ、Slack `#log_fukaishi` に投稿させる。
- ⚠ 12/18 は投稿は来たが「本番サイトの表示は確かめていません」だった。**朝に自分で本番ページの中身（変えた文言があるか・消した文言が無いか）を確かめてから、顧客に報告する。**

### 5. 片付け
- 公開を確かめたら、ワークフローを PR 1つで削除、差し替えブランチを削除、Mac mini の launchd とスクリプトを削除（ログは残す）。KB・Linear に記録。
