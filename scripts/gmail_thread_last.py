#!/usr/bin/env python3
"""Gmail のスレッドを直接開いて、最後のメッセージを確かめる（返事が来たかの判定用）。

なぜ作ったか（2026-12-07）:
  search_threads（検索）は反映が遅れることがあり、要約表示は最新の1通しか出さない。
  検索に出ないのを見て「返事はまだ来ていない」と誤報告した（9/1・9/3・12/7 の3回）。
  このスクリプトはスレッドを threads.get で直接開くので、検索の遅れに左右されない。

使い方:
  python3 gmail_thread_last.py <threadId> [--n 3] [--after <messageId>]

  --n      最後から何通を表示するか（既定 3）
  --after  このメッセージより後に、自分（fukaishi@ など自分の送信）以外からのメッセージがあるかを判定する。
           あれば終了コード 0、なければ 1。見張りのループで使う:
             until python3 gmail_thread_last.py <thread> --after <自分の送信ID>; do sleep 1800; done

出力の最初の行に「確かめた時刻」（このPCの時計）を出す。報告にはこの時刻とメッセージIDを書く。
認証は gmail_draft.py と同じ ~/.config/claude-gmail/token.json（gmail.readonly を含む）を使う。
"""
import argparse
import datetime as dt
import importlib.util
import os
import sys

HERE = os.path.dirname(os.path.abspath(__file__))
JST = dt.timezone(dt.timedelta(hours=9))


def gmail_service():
    spec = importlib.util.spec_from_file_location("gmail_draft", os.path.join(HERE, "gmail_draft.py"))
    mod = importlib.util.module_from_spec(spec)
    spec.loader.exec_module(mod)
    return mod.service()


def header(msg, name):
    for h in msg.get("payload", {}).get("headers", []):
        if h["name"].lower() == name.lower():
            return h["value"]
    return ""


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("thread_id")
    ap.add_argument("--n", type=int, default=3)
    ap.add_argument("--after", default=None)
    a = ap.parse_args()

    now = dt.datetime.now(JST).strftime("%Y-%m-%d %H:%M:%S")
    print(f"確かめた時刻: {now}（JST・このPCの時計）")

    svc = gmail_service()
    th = svc.users().threads().get(
        userId="me", id=a.thread_id, format="metadata",
        metadataHeaders=["From", "Subject", "Date"],
    ).execute()
    msgs = th.get("messages", [])
    msgs.sort(key=lambda m: int(m.get("internalDate", "0")))
    print(f"スレッド: {a.thread_id}（全{len(msgs)}通）件名: {header(msgs[0], 'Subject') if msgs else ''}")

    def line(m):
        t = dt.datetime.fromtimestamp(int(m["internalDate"]) / 1000, JST).strftime("%m/%d %H:%M")
        labels = m.get("labelIds", [])
        kind = "送信" if "SENT" in labels else "受信"
        return f"  {t}  {kind}  {header(m, 'From')}  id={m['id']}  {m.get('snippet', '')[:60]}"

    print(f"最後の{min(a.n, len(msgs))}通（古い→新しい）:")
    for m in msgs[-a.n:]:
        print(line(m))

    if a.after:
        ids = [m["id"] for m in msgs]
        if a.after not in ids:
            print(f"結果: 指定のメッセージ {a.after} がこのスレッドにありません")
            sys.exit(2)
        later = msgs[ids.index(a.after) + 1:]
        incoming = [m for m in later if "SENT" not in m.get("labelIds", [])]
        if incoming:
            print(f"結果: {a.after} の後に、相手からのメッセージが {len(incoming)} 通あります")
            for m in incoming:
                print(line(m))
            sys.exit(0)
        print(f"結果: {a.after} の後に、相手からのメッセージはまだありません")
        sys.exit(1)


if __name__ == "__main__":
    main()
