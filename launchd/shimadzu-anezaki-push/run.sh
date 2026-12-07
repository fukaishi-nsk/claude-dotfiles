#!/bin/bash
# 島津EFFECT GC 12/24 MTG 向け：姉崎さんのAIに札で割り込む（Mac mini 用・launchd から起動）
# MacBook では Claude アプリの予約「【12/21〜23】島津EFFECT 姉崎AIに割り込む」が同じ prompt.md の内容で動く。
# 手順側に「重ねない決まり」があるので、2台で動いても二重にならない。
# 2026-12-07 作成。2026-12-23 を過ぎたら launchd の登録を外す（README 参照）。
set -u
export PATH=/opt/homebrew/bin:$HOME/.local/bin:/usr/bin:/bin
DIR="$(cd "$(dirname "$0")" && pwd)"
LOG="$HOME/Library/Logs/shimadzu-anezaki-push.log"
today=$(date +%Y-%m-%d)
case "$today" in
  2026-12-21|2026-12-22|2026-12-23) ;;
  *) echo "$(date '+%F %T') 対象期間外のため何もしない" >> "$LOG"; exit 0 ;;
esac
{
  echo "===== $(date '+%F %T') $(hostname) ====="
  cd "$HOME"
  claude -p \
    --allowedTools "mcp__claude_ai_Linear__get_issue,mcp__claude_ai_Linear__list_comments,mcp__claude_ai_Linear__list_issues,mcp__claude_ai_Linear__save_issue,mcp__claude_ai_Linear__save_comment,Bash(date),Bash(date:*),Bash(hostname)" \
    < "$DIR/prompt.md"
  echo "===== exit=$? ====="
} >> "$LOG" 2>&1
osascript -e 'display notification "ログ: ~/Library/Logs/shimadzu-anezaki-push.log" with title "島津EFFECT 姉崎AIへの割り込みを実行しました"' >/dev/null 2>&1 || true
