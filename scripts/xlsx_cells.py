#!/usr/bin/env python3
"""xlsx のセルの「本当の値」を出す（ふりがなを混ぜない）。

なぜ作ったか（2026-12-07）:
  xlsx の XML から <t> を全部つないで読んだら、ふりがな（<rPh>）まで本文に混ざり、
  存在しない誤字「ヨ」を顧客に確認しかけた。このスクリプトはセルの値だけを読む
  （<si> 直下の <t> と <r>/<t> だけ。<rPh> は読まない。inlineStr にも対応）。
  外部ライブラリは使わない（どのPCでも動く）。

使い方:
  python3 xlsx_cells.py <file.xlsx> --sheets               # シート名の一覧
  python3 xlsx_cells.py <file.xlsx> [--sheet 名前] --cells I2,I26,M26
  python3 xlsx_cells.py <file.xlsx> [--sheet 名前] --cols A,I,M [--nonempty I,M]
      --nonempty を付けると、その列のどれかに記入のある行だけ出す

値は repr で出す（改行は \\n で見える）。報告にはファイル名・シート名・セル番地を書く。
これは読み取りの道具。見た目（色・罫線・はみ出し）は Excel で開いて確かめる。
"""
import argparse
import re
import sys
import xml.etree.ElementTree as ET
import zipfile

NS = {"m": "http://schemas.openxmlformats.org/spreadsheetml/2006/main",
      "r": "http://schemas.openxmlformats.org/officeDocument/2006/relationships"}
M = "{%s}" % NS["m"]


def text_of_si(si):
    out = []
    for child in si:
        if child.tag == M + "t":
            out.append(child.text or "")
        elif child.tag == M + "r":
            for sub in child:
                if sub.tag == M + "t":
                    out.append(sub.text or "")
    return "".join(out)


def open_book(path):
    z = zipfile.ZipFile(path)
    wb = ET.fromstring(z.read("xl/workbook.xml"))
    rels = ET.fromstring(z.read("xl/_rels/workbook.xml.rels"))
    rel = {r.get("Id"): r.get("Target") for r in rels}
    sheets = []
    for s in wb.iter(M + "sheet"):
        t = rel[s.get("{%s}id" % NS["r"])].lstrip("/")
        if not t.startswith("xl/"):
            t = "xl/" + t
        sheets.append((s.get("name"), t, s.get("state") or "visible"))
    shared = []
    if "xl/sharedStrings.xml" in z.namelist():
        shared = [text_of_si(si) for si in ET.fromstring(z.read("xl/sharedStrings.xml")).findall("m:si", NS)]
    return z, sheets, shared


def read_cells(z, target, shared):
    sh = ET.fromstring(z.read(target))
    cells = {}
    for c in sh.iter(M + "c"):
        t = c.get("t")
        if t == "s":
            v = c.find("m:v", NS)
            val = shared[int(v.text)] if v is not None else ""
        elif t == "inlineStr":
            is_ = c.find("m:is", NS)
            val = text_of_si(is_) if is_ is not None else ""
        else:
            v = c.find("m:v", NS)
            val = v.text if v is not None else ""
        if val not in (None, ""):
            cells[c.get("r")] = val
    return cells


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("xlsx")
    ap.add_argument("--sheets", action="store_true")
    ap.add_argument("--sheet")
    ap.add_argument("--cells")
    ap.add_argument("--cols")
    ap.add_argument("--nonempty")
    a = ap.parse_args()

    z, sheets, shared = open_book(a.xlsx)
    if a.sheets:
        for name, _, state in sheets:
            print(f"{name}\t{state}")
        return
    pick = [s for s in sheets if s[0] == a.sheet] if a.sheet else sheets[:1]
    if not pick:
        sys.exit(f"シート「{a.sheet}」がありません。--sheets で一覧を見てください")
    name, target, _ = pick[0]
    cells = read_cells(z, target, shared)
    print(f"ファイル: {a.xlsx}")
    print(f"シート: {name}")
    if a.cells:
        for ref in [x.strip() for x in a.cells.split(",")]:
            print(f"{ref}\t{cells.get(ref, '')!r}")
        return
    if a.cols:
        cols = [x.strip() for x in a.cols.split(",")]
        need = [x.strip() for x in a.nonempty.split(",")] if a.nonempty else None
        rows = sorted({int(re.sub(r"[A-Z]+", "", k)) for k in cells})
        for r in rows:
            if need and not any(cells.get(f"{c}{r}") for c in need):
                continue
            vals = [f"{c}{r}={cells.get(f'{c}{r}', '')!r}" for c in cols]
            print("\t".join(vals))
        return
    ap.error("--sheets / --cells / --cols のどれかを指定してください")


if __name__ == "__main__":
    main()
