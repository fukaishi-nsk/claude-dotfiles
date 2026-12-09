#!/bin/bash
# AI系のCLIとアプリを最新にする（Mac 用）。定期実行 ai-apps-daily-update から呼ばれる。手でも叩ける。
#   bash ~/claude-dotfiles/scripts/ai_update.sh              … CLI更新＋更新待ちのアプリを再起動
#   bash ~/claude-dotfiles/scripts/ai_update.sh --no-restart … CLI更新だけ。アプリは「更新待ち」を報告するだけ
#
# 決まり（2026-11-12 深石さんと決めた）:
#   ・agent-browser は 0.34.0 固定運用なので更新しない
#   ・アプリを再起動するのは「起動中」かつ「更新待ちのプロセスがいる」ものだけ（無駄に落とさない）
#   ・ただし ChatGPT は起動していなくても、裏で起動→更新を取り込む→閉じる（2026-12-09 深石さん「起動して更新させる」）
#   ・HyperFrames は対象から外した（2026-12-09 深石さん「不要」）
#   ・Claude デスクトップは定期実行そのものが中で動くので再起動しない（更新待ちを報告するだけ）
#   ・claude remote-control はここでは再起動しない。旧版のままなら報告だけして、再起動は
#     launchd/rc-restart-on-update（10分ごと・作業中でない時だけ）に任せる（2026-11-26〜）
# 出力: 1行1件。先頭の語で種別が分かる（更新 / 変化なし / 再起動 / 更新待ち / 注意 / 失敗）。終了コードは常に 0。
# macOS の bash 3.2 で動く書き方にしてある。

export PATH="/opt/homebrew/bin:$HOME/.local/bin:$HOME/.grok/bin:/usr/bin:/bin:/usr/sbin:/sbin:$PATH"
[ "$(uname)" = Darwin ] || { echo "失敗: このスクリプトは Mac 用"; exit 0; }

RESTART=1
[ "$1" = "--no-restart" ] && RESTART=0

ver() {  # コマンドの版番号（数字.数字… の最初の1つ）
  command -v "$1" >/dev/null 2>&1 || { echo "なし"; return; }
  "$1" --version 2>/dev/null | grep -Eo '[0-9]+(\.[0-9]+)+' | head -1
}

update_cli() {  # 名前 コマンド 更新コマンド…
  local name="$1" cmd="$2"; shift 2
  local before after out
  before=$(ver "$cmd")
  if [ "$before" = "なし" ]; then echo "注意: $name は入っていない（飛ばした）"; return; fi
  if out=$("$@" 2>&1); then
    after=$(ver "$cmd")
    if [ "$before" != "$after" ]; then echo "更新: $name $before → $after"; CLAUDE_CHANGED_NAME="$CLAUDE_CHANGED_NAME $name"
    else echo "変化なし: $name $before"; fi
  else
    echo "失敗: $name の更新（$before のまま）: $(echo "$out" | tail -2 | tr '\n' ' ' | cut -c1-200)"
  fi
}

update_npm() {  # 名前 コマンド パッケージ名
  # 新しい版がある時だけ npm i する（2026-12-09〜）。npm i -g @latest は同じ版でも入れ直して
  # package.json の日時だけ新しくし、それを rc-restart-on-update が「旧版」と見て
  # remote-control を毎朝ムダに再起動していた（11/28・12/3・12/8・12/9 は版が変わっていない）。
  local name="$1" cmd="$2" pkg="$3" before latest
  before=$(ver "$cmd")
  if [ "$before" = "なし" ]; then echo "注意: $name は入っていない（飛ばした）"; return; fi
  latest=$(npm view "$pkg" version 2>/dev/null)
  if [ -z "$latest" ]; then echo "失敗: $name の最新版を npm で調べられなかった（$before のまま）"; return; fi
  if [ "$latest" = "$before" ]; then echo "変化なし: $name $before"; return; fi
  update_cli "$name" "$cmd" npm i -g "$pkg@latest"
}

CLAUDE_CHANGED_NAME=""
echo "== CLI =="
update_npm "Claude Code" claude @anthropic-ai/claude-code
update_npm "Gemini CLI"  gemini @google/gemini-cli
brew update >/dev/null 2>&1
if brew outdated --cask 2>/dev/null | grep -q '^codex'; then
  update_cli "Codex CLI" codex brew upgrade --cask codex
else
  echo "変化なし: Codex CLI $(ver codex)"
fi
update_cli "agy"  agy  agy update
update_cli "Grok CLI" grok grok update

# remote-control が旧版のまま動いていないか（起動時刻が claude-code の入れ替えより前なら旧版）
pkg="/opt/homebrew/lib/node_modules/@anthropic-ai/claude-code/package.json"
if [ -f "$pkg" ]; then
  pkg_t=$(stat -f %m "$pkg")
  for pid in $(pgrep -f "claude remote-control"); do
    st=$(ps -o lstart= -p "$pid" 2>/dev/null)
    [ -n "$st" ] || continue
    st_t=$(date -j -f "%a %b %d %T %Y" "$st" +%s 2>/dev/null) || continue
    if [ "$st_t" -lt "$pkg_t" ]; then
      echo "注意: claude remote-control（pid $pid・$(date -r "$st_t" '+%m/%d %H:%M') 起動）は旧版のまま（rc-restart-on-update が作業の切れ目で再起動する）"
    fi
  done
fi

echo "== アプリ =="
app_ver() { defaults read "/Applications/$1.app/Contents/Info.plist" CFBundleShortVersionString 2>/dev/null; }
# -a: macOS の pgrep は自分の親を結果から外す。定期実行は Claude デスクトップの中で動くので、
#     -a が無いと Claude 本体が「起動していない」に見える（2026-12-09 実測）
app_running() { pgrep -a -f "^/Applications/$1.app/Contents/MacOS/" >/dev/null 2>&1; }
app_pending() {  # 更新待ちのプロセス（Squirrel の ShipIt / Sparkle の Autoupdate）がいるか
  pgrep -f "ShipIt $2.ShipIt" >/dev/null 2>&1 || pgrep -f "Autoupdate $2 " >/dev/null 2>&1
}

app_quit_wait() {  # アプリを終了させ、更新の適用が終わるまで待つ（最長120秒）。終わらなければ 1
  local name="$1" id="$2" i=0
  osascript -e "tell application id \"$id\" to quit" >/dev/null 2>&1
  while [ $i -lt 40 ]; do
    if ! app_running "$name" && ! app_pending "$name" "$id"; then return 0; fi
    sleep 3; i=$((i+1))
  done
  ! app_running "$name"
}

wake_update() {  # 起動していないアプリを裏で起動→更新の確認と取り込みを待つ→終了（更新は終了時に入る）→元どおり閉じておく
  local name="$1" id="$2" before="$3" after
  open -g -a "/Applications/$name.app" >/dev/null 2>&1
  sleep 90   # 起動時の更新確認とダウンロードを待つ（Sparkle は更新を「終了時に入れる」ので待機プロセスが見えないことがある）
  if ! app_quit_wait "$name" "$id"; then
    echo "失敗: $name を起動して更新を待ったが、終了しなかった（起動したまま・版は $(app_ver "$name")）"; return
  fi
  sleep 5
  after=$(app_ver "$name")
  if [ "$before" != "$after" ]; then echo "更新: $name $before → $after（起動して更新し、閉じた）"
  else echo "変化なし: $name $before（起動して確かめた・更新なし・閉じた）"; fi
}

handle_app() {  # 表示名 バンドルID 再起動してよいか(1/0) [起動していなければ起動して更新するか(1/0)]
  local name="$1" id="$2" may="$3" wake="${4:-0}" before after i round
  [ -d "/Applications/$name.app" ] || return
  before=$(app_ver "$name")
  if ! app_pending "$name" "$id"; then
    if app_running "$name"; then echo "変化なし: $name $before（更新待ちなし）"
    elif [ "$wake" = 1 ] && [ "$RESTART" = 1 ]; then wake_update "$name" "$id" "$before"
    else echo "注意: $name $before は起動していないので、更新が出ているかは確かめていない"; fi
    return
  fi
  if [ "$may" != 1 ] || [ "$RESTART" != 1 ]; then echo "更新待ち: $name $before（再起動していない）"; return; fi
  if ! app_running "$name"; then echo "更新待ち: $name $before（起動していないので触っていない）"; return; fi
  # 起動し直した直後に次の版が届くことがある（12/9 Grok Bot: 1.9.0 で起動した36秒後に 1.10.0 が待機）。
  # 起動後90秒は様子を見て、また更新待ちになったらもう一度入れる（最大3回）。
  round=0
  while app_pending "$name" "$id" && [ $round -lt 3 ]; do
    round=$((round+1))
    if ! app_quit_wait "$name" "$id"; then
      echo "失敗: $name が終了しなかった（$(app_ver "$name") のまま・保存の確認画面が出ている可能性）"; return
    fi
    open -g -a "/Applications/$name.app" >/dev/null 2>&1
    sleep 8
    if ! app_running "$name"; then echo "失敗: $name を起動し直せなかった（版は $(app_ver "$name")）"; return; fi
    i=0
    while [ $i -lt 30 ] && ! app_pending "$name" "$id"; do sleep 3; i=$((i+1)); done
  done
  after=$(app_ver "$name")
  if [ "$before" != "$after" ]; then echo "再起動: $name $before → $after"
  else echo "再起動: $name $before のまま（更新は入らなかった）"; fi
  if app_pending "$name" "$id"; then echo "更新待ち: $name $after（3回入れてもまだ次の更新が待っている）"; fi
}

handle_app "ChatGPT"     com.openai.codex               1 1   # 起動していなくても起動して更新する（2026-12-09 深石さん）
handle_app "Grok Bot"    com.anysphere.sand             1
handle_app "Nani"        jp.kiok.nani                   1
handle_app "Antigravity" com.google.antigravity         1
handle_app "Claude"      com.anthropic.claudefordesktop 0
exit 0
