"""يولّد assets/mosques_eg.json من OpenStreetMap عبر Overpass.

الاستخدام:
    python tools/fetch_mosques.py

المتطلبات: Python 3.9+ فقط (مكتبة قياسية).
الترخيص: البيانات © OpenStreetMap contributors — ODbL 1.0.
"""

from __future__ import annotations

import json
import os
import re
import unicodedata
import urllib.parse
import urllib.request

ENDPOINT = "https://overpass-api.de/api/interpreter"
# مرايا بديلة لو الأول مش متاح:
#   https://maps.mail.ru/osm/tools/overpass/api/interpreter
#   https://overpass.kumi.systems/api/interpreter

BBOX = (22.0, 24.7, 31.7, 36.9)  # جنوب، غرب، شمال، شرق — مصر
OUT = os.path.join(os.path.dirname(os.path.dirname(os.path.abspath(__file__))), "assets", "mosques_eg.json")

QUERY = f"""
[out:json][timeout:300];
(
  nwr["amenity"="place_of_worship"]["religion"="muslim"]({BBOX[0]},{BBOX[1]},{BBOX[2]},{BBOX[3]});
  nwr["building"="mosque"]({BBOX[0]},{BBOX[1]},{BBOX[2]},{BBOX[3]});
  nwr["amenity"="place_of_worship"]["name"~"جامع|مسجد",i]({BBOX[0]},{BBOX[1]},{BBOX[2]},{BBOX[3]});
);
out center tags;
"""


def fetch() -> dict:
    body = urllib.parse.urlencode({"data": QUERY}).encode("utf-8")
    req = urllib.request.Request(
        ENDPOINT,
        data=body,
        headers={"User-Agent": "MishkatApp/0.1 (offline mosque dataset)"},
    )
    with urllib.request.urlopen(req, timeout=360) as resp:
        return json.load(resp)


def coord(el: dict) -> tuple[float, float] | None:
    if "lat" in el and "lon" in el:
        return el["lat"], el["lon"]
    center = el.get("center")
    if center:
        return center["lat"], center["lon"]
    return None


def clean(value: str | None) -> str | None:
    if not value:
        return None
    value = unicodedata.normalize("NFKC", value).strip()
    value = re.sub(r"\s+", " ", value)
    # أسماء فيها ملاحظات بين أقواس — نقصّها.
    value = re.split(r"\s*[\(\[]", value)[0].strip()
    if not value or "?" in value or "\ufffd" in value:
        return None
    if len(value) < 2 or len(value) > 90:
        return None
    if not re.search(r"[\w\u0600-\u06FF]", value):
        return None
    return value


def pick_name(tags: dict) -> str:
    for key in ("name:ar", "name", "name:en"):
        name = clean(tags.get(key))
        if name:
            return name
    return "مسجد"


def pick_area(tags: dict) -> str:
    for key in (
        "addr:city",
        "addr:town",
        "addr:village",
        "addr:district",
        "addr:suburb",
        "addr:neighbourhood",
    ):
        area = clean(tags.get(key))
        if area:
            return area
    return ""


def main() -> None:
    doc = fetch()
    places: dict[tuple[str, float, float], list] = {}
    for el in doc.get("elements", []):
        point = coord(el)
        if not point:
            continue
        lat, lon = point
        if not (BBOX[0] <= lat <= BBOX[2] and BBOX[1] <= lon <= BBOX[3]):
            continue
        tags = el.get("tags", {})
        name = pick_name(tags)
        key = (name, round(lat, 4), round(lon, 4))
        if key in places:
            continue
        places[key] = [name, round(lat, 5), round(lon, 5), pick_area(tags)]

    rows = sorted(places.values(), key=lambda r: (r[3], r[0]))
    out = {
        "source": "OpenStreetMap contributors",
        "license": "ODbL 1.0",
        "generated": doc.get("osm3s", {}).get("timestamp_osm_base", ""),
        "note": "Mosques in Egypt extracted from OpenStreetMap (Overpass), coordinates rounded to 5 decimals.",
        "places": rows,
    }
    with open(OUT, "w", encoding="utf-8") as f:
        json.dump(out, f, ensure_ascii=False, separators=(",", ":"))
    print(f"wrote {len(rows)} places to {OUT}")


if __name__ == "__main__":
    main()
