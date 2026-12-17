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

送信／受信の見分け方（2026-12-17 直し）:
  nanco のお客さまのメールは support@nanco.io の Google グループを通って届く。
  そのとき From は「'◯◯' via nancoカスタマーサポート" <support@nanco.io>」に書き換わり、
  support@ が自分の送信元（sendAs）でもあるため、Gmail は SENT ラベルを付ける。
  SENT だけで判定すると、お客さまの返事を「送信」と数えて見落とす
  （12/17 ミヤガワ 1a281c94b6ec561a で実発生）。
  そこで、グループ経由のメール（X-Original-Sender / X-Original-From がある）は、
  本当の送り主が自分の送信元アドレス（sendAs 一覧）のどれかなら「送信」、それ以外は「受信」とする。
  グループ経由でないメールは、今までどおり SENT ラベルで判定する。
  表示の送り主も、グループ経由なら本当の送り主（X-Original-From）を出す。
"""
import argparse
import datetime as dt
import email.utils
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


def own_addresses(svc):
    """自分の送信元アドレス（sendAs 一覧＋アカウント本体）を小文字で返す。"""
    addrs = {svc.users().getProfile(userId="me").execute()["emailAddress"].lower()}
    for s in svc.users().settings().sendAs().list(userId="me").execute().get("sendAs", []):
        addrs.add(s["sendAsEmail"].lower())
    return addrs


def original_sender(msg):
    """Google グループ経由なら本当の送り主 (表示用の文字列, アドレス) を返す。経由でなければ None。"""
    orig_from = header(msg, "X-Original-From")
    orig_sender = header(msg, "X-Original-Sender")
    if not orig_from and not orig_sender:
        return None
    addr = email.utils.parseaddr(orig_from)[1] or email.utils.parseaddr(orig_sender)[1]
    return (orig_from or orig_sender), addr.lower()


def is_mine(msg, mine):
    orig = original_sender(msg)
    if orig:
        return orig[1] in mine
    return "SENT" in msg.get("labelIds", [])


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
        metadataHeaders=["From", "Subject", "Date", "X-Original-From", "X-Original-Sender"],
    ).execute()
    mine = own_addresses(svc)
    msgs = th.get("messages", [])
    msgs.sort(key=lambda m: int(m.get("internalDate", "0")))
    print(f"スレッド: {a.thread_id}（全{len(msgs)}通）件名: {header(msgs[0], 'Subject') if msgs else ''}")

    def line(m):
        t = dt.datetime.fromtimestamp(int(m["internalDate"]) / 1000, JST).strftime("%m/%d %H:%M")
        kind = "送信" if is_mine(m, mine) else "受信"
        orig = original_sender(m)
        who = f"{orig[0]}（support@ などのグループ経由）" if orig else header(m, "From")
        return f"  {t}  {kind}  {who}  id={m['id']}  {m.get('snippet', '')[:60]}"

    print(f"最後の{min(a.n, len(msgs))}通（古い→新しい）:")
    for m in msgs[-a.n:]:
        print(line(m))

    if a.after:
        ids = [m["id"] for m in msgs]
        if a.after not in ids:
            print(f"結果: 指定のメッセージ {a.after} がこのスレッドにありません")
            sys.exit(2)
        later = msgs[ids.index(a.after) + 1:]
        incoming = [m for m in later if not is_mine(m, mine)]
        if incoming:
            print(f"結果: {a.after} の後に、相手からのメッセージが {len(incoming)} 通あります")
            for m in incoming:
                print(line(m))
            sys.exit(0)
        print(f"結果: {a.after} の後に、相手からのメッセージはまだありません")
        sys.exit(1)


if __name__ == "__main__":
    main()
