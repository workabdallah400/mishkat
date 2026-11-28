# -*- coding: utf-8 -*-
"""مِشكاة — تنزيل مساجد GeoNames لمصر (مصدر مستقل).

المصدر: GeoNames dump — https://download.geonames.org/export/dump/EG.zip
الترخيص: Creative Commons Attribution 4.0 (CC BY 4.0)
         https://creativecommons.org/licenses/by/4.0/
         الإسناد المطلوب: «GeoNames — https://www.geonames.org»

بنفلتر feature class = S (نقاط) و feature code = MSQE (Mosque)، وبنختار
الاسم العربي من عمود alternate names (أو من alternateNamesV2.zip لو طُلب).

المخرجات:
  %TEMP%\\EG.zip                 (لو مش موجود)
  %TEMP%\\geonames_msqe.json     [[name, lat, lon], ...] — يقرأه build_mosques.py

الاستخدام:
  python tools/fetch_geonames.py
  python tools/fetch_geonames.py --with-alternate-names   # أثقل (~400MB)
  python tools/fetch_geonames.py --force                  # إعادة التنزيل

stdlib فقط. شبكة التطبيق مش بتستخدم الملف ده — توليد وقت البناء فقط.
"""
import argparse
import json
import os
import re
import sys
import urllib.request
import zipfile

EG_URL = "https://download.geonames.org/export/dump/EG.zip"
ALT_URL = "https://download.geonames.org/export/dump/alternateNamesV2.zip"
TEMP = os.environ.get("TEMP", ".")
EG_ZIP = os.path.join(TEMP, "EG.zip")
ALT_ZIP = os.path.join(TEMP, "alternateNamesV2.zip")
OUT = os.path.join(TEMP, "geonames_msqe.json")

ARABIC = re.compile(r"[\u0621-\u064A]")
MOSQ = re.compile(r"مسجد|جامع|مصلى|مصلي|زاوية|زاويه|masjid|mosque", re.I)


def opener():
    # WARP/بروكسي البيئة ممكن يمنع urllib؛ GeoNames مش محتاج بروكسي.
    return urllib.request.build_opener(urllib.request.ProxyHandler({}))


def download(url, path, force=False):
    if os.path.exists(path) and not force:
        print(f"exists: {path} ({os.path.getsize(path):,} B)")
        return
    print(f"downloading {url}")
    req = urllib.request.Request(url, headers={"User-Agent": "Mishkat/2.0 (+build script)"})
    with opener().open(req, timeout=120) as r, open(path, "wb") as f:
        while True:
            chunk = r.read(1024 * 256)
            if not chunk:
                break
            f.write(chunk)
    print(f"saved: {path} ({os.path.getsize(path):,} B)")


def arabic_name(row, alt_arabic):
    """أفضل اسم عربي: alternateNamesV2 ثم عمود EG، ويفضَّل اللي فيه كلمة مسجد."""
    candidates = []
    if alt_arabic:
        candidates.extend(alt_arabic)
    candidates.extend(a.strip() for a in (row[3] or "").split(",") if a.strip())
    best = ""
    for name in candidates:
        if not ARABIC.search(name):
            continue
        if MOSQ.search(name):
            return name
        if not best or len(name) > len(best):
            best = name
    return best


def load_alternate_names(path):
    """geonameid -> [أسماء عربية] من alternateNamesV2 (لو اتنزّل)."""
    if not os.path.exists(path):
        return {}
    found = {}
    with zipfile.ZipFile(path) as z:
        inner = next((n for n in z.namelist() if n.endswith(".txt")), None)
        if not inner:
            return {}
        with z.open(inner) as fh:
            for raw in fh:
                cols = raw.decode("utf-8", errors="replace").rstrip("\n").split("\t")
                if len(cols) < 4:
                    continue
                if cols[2] not in ("ar", "arz"):
                    continue
                name = cols[3].strip()
                if name and ARABIC.search(name):
                    found.setdefault(cols[1], []).append(name)
    print(f"alternate names (ar/arz): {sum(len(v) for v in found.values()):,}")
    return found


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--with-alternate-names", action="store_true")
    ap.add_argument("--force", action="store_true")
    args = ap.parse_args()

    download(EG_URL, EG_ZIP, args.force)
    alt = {}
    if args.with_alternate_names:
        download(ALT_URL, ALT_ZIP, args.force)
        alt = load_alternate_names(ALT_ZIP)

    rows = []
    with zipfile.ZipFile(EG_ZIP) as z:
        text = z.read("EG.txt").decode("utf-8", errors="replace")
    for line in text.splitlines():
        c = line.split("\t")
        if len(c) < 15 or c[6] != "S" or c[7] != "MSQE":
            continue
        try:
            lat, lon = float(c[4]), float(c[5])
        except ValueError:
            continue
        name = arabic_name(c, alt.get(c[0]))
        if name:
            rows.append([name, lat, lon])

    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(rows, f, ensure_ascii=False)
    print(f"MSQE with Arabic name: {len(rows):,} -> {OUT}")
    print("license: GeoNames CC BY 4.0 — https://www.geonames.org")
    if not rows:
        print("فشل: مفيش صفوف — راجع التنزيل", file=sys.stderr)
        sys.exit(1)


if __name__ == "__main__":
    main()
