# 島津EFFECT GC：姉崎さんのAIに割り込む（2026-12-21〜23）

- 中身（手順）: `prompt.md`。MacBook の Claude アプリの予約「【12/21〜23】島津EFFECT 姉崎AIに割り込む」（shimadzu-effect-gc-anezaki-push-1221）も同じ文面。片方を直したら、もう片方も同じに直す
- Mac mini: launchd `com.nsketch.shimadzu-anezaki-push`（12/21〜23 の 9:35 と 14:35）→ `run.sh` → `claude -p`（Linear の5つの道具と date・hostname だけ許可）。ログ `~/Library/Logs/shimadzu-anezaki-push.log`
- MacBook: 同じ日の 9:05 と 14:05 ごろ。2台で動くのは、どちらかが寝ていても進めるため。手順の「重ねない決まり」で二重にならない
- 入れ方（Mac mini）: `cp com.nsketch.shimadzu-anezaki-push.plist ~/Library/LaunchAgents/ && launchctl bootstrap gui/$(id -u) ~/Library/LaunchAgents/com.nsketch.shimadzu-anezaki-push.plist`
- 12/24 以降に外す: `launchctl bootout gui/$(id -u)/com.nsketch.shimadzu-anezaki-push && rm ~/Library/LaunchAgents/com.nsketch.shimadzu-anezaki-push.plist`（run.sh は期間外なら何もしないので、外し忘れても書き込みはしない）
