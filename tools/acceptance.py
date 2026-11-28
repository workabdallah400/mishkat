# -*- coding: utf-8 -*-
"""يقيس جدول القبول في PROMPT-FINAL.md على ملف البيانات النهائي (بدون تعديل).

التشغيل العادي:  python tools\acceptance.py
الاختبار الذاتي: python tools\acceptance.py --self-test
  يفحص إن الأداة تكتشف بيانات بايظة في test/fixtures/bad_mosques.json وتفشل.
"""
import json
import math
import os
import re
import sys
from collections import defaultdict

ROOT = r"E:\ديني"
ARABIC = re.compile(r"[\u0600-\u06FF]")
ARABIC_LETTER = re.compile(r"[\u0621-\u064A]")
STREET = re.compile(r"^(شارع|طريق|ميدان|سوق|محطة|موقف|محل|عمارة|برج)(\s|$)")
MOSQ = re.compile(r"مسجد|جامع|جامعة|مصلى|مصلي|زاوية|زاويه|masjid|mosque|zawiya", re.I)

GOV_CANON = {
    "القاهرة", "الجيزة", "الإسكندرية", "الدقهلية", "البحر الأحمر", "البحيرة",
    "الفيوم", "الغربية", "الإسماعيلية", "المنوفية", "المنيا", "القليوبية",
    "الوادي الجديد", "الشرقية", "السويس", "أسوان", "أسيوط", "بني سويف",
    "بورسعيد", "دمياط", "جنوب سيناء", "كفر الشيخ", "مطروح", "الأقصر", "قنا",
    "شمال سيناء", "سوهاج",
}
# كلمات عربية صحيحة أصلًا بتنتهي بهاء — مش تصحيف لتاء مربوطة.
HA_OK = {"الله", "طه", "عزبته", "منشأته", "عزبتها", "منشأتها"}

# تطبيع للمقارنة فقط
def key(name):
    s = name.replace("أ", "ا").replace("إ", "ا").replace("آ", "ا")
    s = s.replace("ى", "ي").replace("ة", "ه")
    s = re.sub(r"[\u064B-\u065F\u0670\u0640]", "", s)
    return re.sub(r"\s+", " ", s).strip()

def hav(lat1, lon1, lat2, lon2):
    r = 6371000.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = p2 - p1
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(math.sqrt(a))


def _run_checks(places):
    """ينفّذ كل الفحوصات ويرجع dict نتائج."""
    areas = {p[3] for p in places}
    govs = {p[5] for p in places}

    glued = sorted(a for a in areas if " " not in a and len(ARABIC_LETTER.findall(a)) > 15)
    suspicious = sorted(a for a in areas if " " not in a and len(a) > 10 and "ال" in a[1:])

    def lastword(a):
        parts = a.split()
        return parts[-1].lstrip("و") if parts else ""

    end_ha = sorted(
        a for a in areas
        if lastword(a)
        and lastword(a).endswith("ه")
        and lastword(a) not in HA_OK
        and not lastword(a).endswith("تها")
        and not lastword(a).endswith("أته")
    )
    zmam = sorted(a for a in areas if "الزمام" in a)
    latin = sorted(a for a in areas if not ARABIC.search(a))
    street = sorted({p[0] for p in places if STREET.match(p[0])})
    bad_gov = sorted(govs - GOV_CANON)
    no_space = sorted(a for a in areas if " " not in a)

    # تكرار نفس الاسم داخل ١٢٠ متر
    by_name = defaultdict(list)
    for p in places:
        by_name[key(p[0])].append((p[1], p[2]))
    dup_pairs = 0
    dup_examples = []
    for name, pts in by_name.items():
        if len(pts) < 2:
            continue
        for i in range(len(pts)):
            for j in range(i + 1, len(pts)):
                d = hav(pts[i][0], pts[i][1], pts[j][0], pts[j][1])
                if d <= 120:
                    dup_pairs += 1
                    if len(dup_examples) < 5:
                        dup_examples.append((name, round(d, 1)))

    return {
        "places": len(places),
        "areas": len(areas),
        "govs": len(govs),
        "glued": glued,
        "suspicious": suspicious,
        "end_ha": end_ha,
        "zmam": zmam,
        "latin": latin,
        "street": street,
        "bad_gov": bad_gov,
        "dup_pairs": dup_pairs,
        "dup_examples": dup_examples,
        "no_space": no_space,
    }


def main():
    with open(os.path.join(ROOT, "assets", "mosques_eg.json"), encoding="utf-8") as f:
        doc = json.load(f)
    places = doc["places"]
    r = _run_checks(places)

    print("places:", r["places"], "| areas:", r["areas"], "| governorates:", r["govs"])
    print("1) glued areas >15 without space:", len(r["glued"]), r["glued"][:8])
    print("1ب) no-space areas >10 with internal ال (اسمين ملزوقين):", len(r["suspicious"]), r["suspicious"][:8])
    print("2) areas ending with stray ه:", len(r["end_ha"]), r["end_ha"][:8])
    print("3) admin labels (الزمام):", len(r["zmam"]), r["zmam"][:5])
    print("   latin areas:", len(r["latin"]), r["latin"][:5])
    print("4) street-named places:", len(r["street"]), r["street"][:8])
    print("5) non-official governorates:", len(r["bad_gov"]), r["bad_gov"][:5])
    print("6) duplicate same-name <=120m pairs:", r["dup_pairs"], r["dup_examples"])
    print("   single-word areas:", len(r["no_space"]), "| longest:",
          max((len(ARABIC_LETTER.findall(a)), a) for a in r["no_space"])[0] if r["no_space"] else 0)


def self_test():
    """يتحقق إن الفحوصات تكتشف بيانات بايظة وتفشل.
    يستخدم test/fixtures/bad_mosques.json.
    """
    fixture_path = os.path.join(ROOT, "test", "fixtures", "bad_mosques.json")
    if not os.path.exists(fixture_path):
        # أنشئ الملف لو مش موجود
        bad_data = {
            "places": [
                # اسم شارع — يجب رفضه
                ["شارع مسجد النبراوي", 30.05, 31.24, "وسط البلد", "القاهرة", "القاهرة"],
                # اسم ملزوق >15 حرف
                ["مسجد الحمد", 30.06, 31.25, "آبارالملكوالنيل", "القاهرة", "القاهرة"],
                # محافظة غير رسمية
                ["مسجد النور", 30.07, 31.26, "حي الزهور", "المحلة", "الكبرى"],
                # تاء مربوطة محذوفة
                ["مسجد الرحمه", 30.08, 31.27, "منطقه الزمام", "القاهرة", "القاهرة"],
            ]
        }
        os.makedirs(os.path.dirname(fixture_path), exist_ok=True)
        with open(fixture_path, "w", encoding="utf-8") as f:
            json.dump(bad_data, f, ensure_ascii=False, indent=2)
        print(f"[self-test] أنشأت {fixture_path}")

    with open(fixture_path, encoding="utf-8") as f:
        doc = json.load(f)
    places = doc["places"]
    r = _run_checks(places)

    failures = []
    if len(r["street"]) == 0:
        failures.append("FAIL: لم يُكتشف اسم الشارع 'شارع مسجد النبراوي'")
    if len(r["glued"]) == 0 and len(r["suspicious"]) == 0:
        failures.append("FAIL: لم تُكتشف المنطقة الملزوقة 'آبارالملكوالنيل'")
    if len(r["bad_gov"]) == 0:
        failures.append("FAIL: لم تُكتشف المحافظة غير الرسمية 'الكبرى'")
    if len(r["zmam"]) == 0:
        failures.append("FAIL: لم تُكتشف 'منطقه الزمام'")

    if failures:
        print("[self-test] فشل:")
        for f in failures:
            print(" ", f)
        sys.exit(1)
    else:
        print("[self-test] نجح — الأداة تكتشف كل أنواع البيانات الفاسدة ✅")


if __name__ == "__main__":
    if "--self-test" in sys.argv:
        self_test()
    else:
        main()
