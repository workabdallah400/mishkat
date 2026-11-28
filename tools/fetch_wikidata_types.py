# -*- coding: utf-8 -*-
"""يتحقق من نوع كل عنصر Wikidata (P31/P279* → mosque Q32815).

المدخل: %TEMP%\\wd_band_2.json (نتيجة استعلام Wikidata السابق)
المخرج: %TEMP%\\wd_mosque_ids.txt (QIDs المؤكَّدة كمساجد)

stdlib فقط + تجاوز بروكسي البيئة (اتصال مباشر).
"""
import json
import os
import sys
import time
import urllib.parse
import urllib.request

T = os.environ["TEMP"]
IN = os.path.join(T, "wd_band_2.json")
OUT = os.path.join(T, "wd_mosque_ids.txt")
ENDPOINT = "https://query.wikidata.org/sparql"
CHUNK = 300


def opener():
    return urllib.request.build_opener(urllib.request.ProxyHandler({}))


def query(ids, op):
    values = " ".join("wd:" + i for i in ids)
    q = (
        "SELECT ?m WHERE { VALUES ?m { %s } "
        "?m wdt:P31/wdt:P279* wd:Q32815 . }" % values
    )
    body = urllib.parse.urlencode({"query": q, "format": "json"}).encode()
    req = urllib.request.Request(
        ENDPOINT,
        data=body,
        headers={
            "User-Agent": "MishkatDataAudit/1.0 (offline app; contact: local)",
            "Accept": "application/sparql-results+json",
            "Content-Type": "application/x-www-form-urlencoded",
        },
    )
    with op.open(req, timeout=120) as r:
        return json.load(r)["results"]["bindings"]


def main():
    with open(IN, encoding="utf-8") as f:
        rows = json.load(f)["results"]["bindings"]
    ids = sorted({r["m"]["value"].rsplit("/", 1)[-1] for r in rows})
    print("unique ids:", len(ids), flush=True)
    op = opener()
    found = set()
    if os.path.exists(OUT):
        with open(OUT, encoding="utf-8") as f:
            found = {line.strip() for line in f if line.strip()}
        print("resume with", len(found), flush=True)
    done = 0
    for start in range(0, len(ids), CHUNK):
        batch = [i for i in ids[start : start + CHUNK] if i not in found]
        if not batch:
            continue
        for attempt in range(4):
            try:
                for b in query(batch, op):
                    found.add(b["m"]["value"].rsplit("/", 1)[-1])
                break
            except Exception as exc:  # noqa: BLE001 - retry transient endpoint errors
                print("retry", start, repr(exc)[:120], flush=True)
                time.sleep(2 + attempt * 3)
        else:
            print("FAILED chunk", start, flush=True)
            sys.exit(1)
        done += len(batch)
        if done % 3000 < CHUNK:
            print("checked", done, "mosques", len(found), flush=True)
    with open(OUT, "w", encoding="utf-8") as f:
        f.write("\n".join(sorted(found)))
    print("done. mosque ids:", len(found), "of", len(ids))


if __name__ == "__main__":
    main()
