# -*- coding: utf-8 -*-
"""فحص مستقل لجودة قاعدة المساجد (v2) — لا يعدّل البيانات.

يُرجع كود خروج 1 لو فشل أي شرط قبول:
  * اسم منتهي برقم
  * اسم بلا حروف عربية كافية
  * اسم/منطقة فيها ضوضاء (مقابر/وحدة صحية/بلوك/كمبوند…)
  * تكرارات > 0.3%
"""
import json
import math
import os
import random
import re
import sys
import unicodedata
from collections import defaultdict

ROOT = r"E:\ديني"
PATH = os.path.join(ROOT, "assets", "mosques_eg.json")
ARABIC = re.compile(r"[\u0600-\u06FF]")
ARABIC_LETTER = re.compile(r"[\u0621-\u064A]")
MOSQ = re.compile(r"مسجد|جامع|مصلى|مصلي|زاوية|زاويه|masjid|mosque", re.I)
NOISE = re.compile(
    r"مقابر|مدافن|جبانه|جبانة|وحده صحيه|وحدة صحية|مستشفى|مدرسه|مدرسة|معهد|"
    r"جمعيه|جمعية|شركه|شركة|مصنع|عزبه|عزبة|نجع|كفر|بلوك|عمارات|كمبوند|"
    r"فيلا|مول|نادي|جراج|مخبز|صيدليه|صيدلية|سوق|محطه|محطة|مكتب|مطعم|فندق|بنك",
    re.I,
)
AREA_NOISE = re.compile(r"بلوك|عمارات|كمبوند|فيلا|compound", re.I)
START = re.compile(r"^(شارع|طريق|ميدان|سوق|محطة|موقف|محل|عمارة|برج)(\s|$)")
GOV_CANON = {
    "القاهرة", "الجيزة", "الإسكندرية", "الدقهلية", "البحر الأحمر", "البحيرة",
    "الفيوم", "الغربية", "الإسماعيلية", "المنوفية", "المنيا", "القليوبية",
    "الوادي الجديد", "الشرقية", "السويس", "أسوان", "أسيوط", "بني سويف",
    "بورسعيد", "دمياط", "جنوب سيناء", "كفر الشيخ", "مطروح", "الأقصر", "قنا",
    "شمال سيناء", "سوهاج",
}
DIGITS = str.maketrans("٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹", "01234567890123456789")


def norm(s):
    s = unicodedata.normalize("NFKC", str(s)).translate(DIGITS)
    s = re.sub(r"[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED]", "", s)
    s = re.sub(r"[إأآٱ]", "ا", s)
    s = re.sub(r"[ىي]", "ي", s)
    s = re.sub(r"ة", "ه", s)
    s = re.sub(r"^\s*ال", "", s)
    s = re.sub(r"[^\w\u0600-\u06FF]+", "", s)
    return s.lower()


def hav(a, b, c, d):
    r = 6371000.0
    p1, p2 = math.radians(a), math.radians(c)
    dp = math.radians(c - a)
    dl = math.radians(d - b)
    x = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(min(1.0, math.sqrt(x)))


def main():
    doc = json.load(open(PATH, encoding="utf-8"))
    rows = doc["places"]
    print("total:", len(rows), "| size MB:", round(os.path.getsize(PATH) / 1048576, 2))
    print("license key:", doc.get("license"))
    print("source:", doc.get("source"))

    problems = []
    end_digit = [r[0] for r in rows if re.search(r"[0-9٠-٩]\s*$", r[0])]
    short = [r[0] for r in rows if len(ARABIC_LETTER.findall(r[0])) < 3]
    noise = [r[0] for r in rows if NOISE.search(r[0]) and not MOSQ.search(r[0])]
    street = [r[0] for r in rows if START.search(r[0]) and not MOSQ.search(r[0])]
    latin = [r[0] for r in rows if not ARABIC.search(r[0])]
    areas = {r[3] for r in rows}
    govs = {r[5] for r in rows}
    bad_areas = [a for a in areas if AREA_NOISE.search(a)]
    glued = [a for a in areas if " " not in a and len(ARABIC_LETTER.findall(a)) > 15]
    zmam = [a for a in areas if "الزمام" in a]
    end_ha = [a for a in areas if a.endswith("ه")]
    bad_govs = [g for g in govs if g not in GOV_CANON]
    print("end-digit:", len(end_digit), end_digit[:5])
    print("short/latin:", len(short), short[:5], "| latin-names:", len(latin))
    print("noise names:", len(noise), noise[:5])
    print("street names:", len(street), street[:5])
    print("areas:", len(areas), "| bad areas:", len(bad_areas), bad_areas[:5])
    print("glued >15:", len(glued), glued[:8])
    print("zmam:", len(zmam), zmam[:5])
    print("areas ending ه:", len(end_ha), end_ha[:5])
    print("governorates:", len(govs), "| non-official:", len(bad_govs), bad_govs[:5])

    cell = 0.002
    grid = defaultdict(list)
    for i, r in enumerate(rows):
        grid[(int(r[1] / cell), int(r[2] / cell))].append(i)
    pairs = []
    keys = [norm(r[0]) for r in rows]
    for i, r in enumerate(rows):
        ci, cj = int(r[1] / cell), int(r[2] / cell)
        for di in (-1, 0, 1):
            for dj in (-1, 0, 1):
                for j in grid.get((ci + di, cj + dj), ()):
                    if j <= i:
                        continue
                    q = rows[j]
                    if hav(r[1], r[2], q[1], q[2]) > 60:
                        continue
                    same = keys[i] == keys[j]
                    generic = keys[i] == "مسجد" or keys[j] == "مسجد"
                    if same or generic:
                        pairs.append((r[0], q[0], round(hav(r[1], r[2], q[1], q[2]))))
    print("duplicate pairs <=60m:", len(pairs), "| ratio %.3f%%" % (100 * len(pairs) / len(rows)))
    print("samples:", pairs[:8])

    for label, bad in (
        ("end-digit", end_digit),
        ("short/latin", short),
        ("noise", noise),
        ("street", street),
        ("areas", bad_areas),
        ("glued", glued),
        ("zmam", zmam),
        ("governorates", bad_govs),
    ):
        if bad:
            problems.append(label)
    if len(pairs) > 0.003 * len(rows):
        problems.append("duplicates")

    random.seed(7)
    print("\nعيّنة أسماء/مناطق:")
    for r in random.sample(rows, 10):
        print(" -", r[0], "|", r[3], "|", r[1], r[2])

    counts = defaultdict(int)
    for r in rows:
        counts[r[3]] += 1
    print("\nأكبر 10 مناطق:")
    for a, c in sorted(counts.items(), key=lambda kv: -kv[1])[:10]:
        print(f"  {a}: {c}")

    if problems:
        print("\nFAILED:", problems)
        sys.exit(1)
    print("\nOK — كل شروط القبول مستوفاة.")


if __name__ == "__main__":
    main()
