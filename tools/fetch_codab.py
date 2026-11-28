# -*- coding: utf-8 -*-
"""مِشكاة — تنزيل حدود COD-AB لمصر (CAPMAS) من HDX.

المصدر: HDX — Egypt Subnational Administrative Boundaries
        https://data.humdata.org/dataset/cod-ab-egy
        (البيانات الأصلية: الجهاز المركزي للتعبئة العامة والإحصاء — CAPMAS)
الترخيص: CC BY-IGO — Creative Commons Attribution for Intergovernmental
         Organisations — https://creativecommons.org/licenses/by-igo/4.0/

المخرجات:
  %TEMP%\\codab_egy.zip   يحتوي egy_admin1/2/3.geojson (يقرأه build_mosques.py)

الاستخدام:
  python tools/fetch_codab.py
  python tools/fetch_codab.py --force

stdlib فقط. التطبيق مش بيتصل بـHDX — ده سكربت توليد وقت البناء فقط.
"""
import argparse
import json
import os
import sys
import urllib.request
import zipfile

DATASET = "cod-ab-egy"
API = f"https://data.humdata.org/api/3/action/package_show?id={DATASET}"
TEMP = os.environ.get("TEMP", ".")
OUT = os.path.join(TEMP, "codab_egy.zip")
REQUIRED = {"egy_admin1.geojson", "egy_admin2.geojson", "egy_admin3.geojson"}


def opener():
    return urllib.request.build_opener(urllib.request.ProxyHandler({}))


def get_json(url):
    req = urllib.request.Request(url, headers={"User-Agent": "Mishkat/2.0 (+build script)"})
    with opener().open(req, timeout=120) as r:
        return json.loads(r.read().decode("utf-8"))


def pick_resource(package):
    """نختار مورد GeoJSON المضغوط (فيه admin1/2/3 كملفات منفصلة أو مجلد واحد)."""
    candidates = []
    for res in package.get("resources", []):
        name = (res.get("name") or "").lower()
        fmt = (res.get("format") or "").lower()
        url = res.get("url") or ""
        if not url:
            continue
        if "geojson" in name or fmt in ("geojson", "zip") or url.lower().endswith(".zip"):
            candidates.append((res, name, fmt))
    for res, name, fmt in candidates:
        if "geojson" in name and url_is_zip(res):
            return res
    for res, name, fmt in candidates:
        if url_is_zip(res):
            return res
    return candidates[0][0] if candidates else None


def url_is_zip(res):
    return (res.get("url") or "").lower().endswith(".zip")


def download(url, path, force=False):
    if os.path.exists(path) and not force:
        print(f"exists: {path} ({os.path.getsize(path):,} B)")
        return
    print(f"downloading {url}")
    req = urllib.request.Request(url, headers={"User-Agent": "Mishkat/2.0 (+build script)"})
    with opener().open(req, timeout=300) as r, open(path, "wb") as f:
        while True:
            chunk = r.read(1024 * 512)
            if not chunk:
                break
            f.write(chunk)
    print(f"saved: {path} ({os.path.getsize(path):,} B)")


def main():
    ap = argparse.ArgumentParser()
    ap.add_argument("--force", action="store_true")
    args = ap.parse_args()

    try:
        payload = get_json(API)
    except Exception as exc:  # noqa: BLE001 — رسالة واضحة للمشغّل
        print(f"تعذّر قراءة HDX API: {exc}", file=sys.stderr)
        print(f"افتح {API} ونزّل مورد GeoJSON يدويًا إلى {OUT}", file=sys.stderr)
        sys.exit(1)

    package = payload.get("result") or {}
    print("dataset:", package.get("title"))
    print("license:", package.get("license_title"), "|", package.get("license_id"))
    res = pick_resource(package)
    if not res:
        print("مفيش مورد GeoJSON في الحزمة", file=sys.stderr)
        sys.exit(1)
    print("resource:", res.get("name"), res.get("format"))
    download(res["url"], OUT, args.force)

    with zipfile.ZipFile(OUT) as z:
        names = set(z.namelist())
        missing = REQUIRED - names
        if missing:
            print(f"ملفات ناقصة في الأرشيف: {sorted(missing)}", file=sys.stderr)
            print(f"الموجود: {sorted(names)[:12]}", file=sys.stderr)
            sys.exit(1)
        for level in (1, 2, 3):
            data = json.loads(z.read(f"egy_admin{level}.geojson").decode("utf-8"))
            print(f"admin{level}: {len(data.get('features', [])):,} polygons")

    print("license: CC BY-IGO — https://creativecommons.org/licenses/by-igo/4.0/")
    print("source: CAPMAS via HDX cod-ab-egy")


if __name__ == "__main__":
    main()
