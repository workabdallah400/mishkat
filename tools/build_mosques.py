# -*- coding: utf-8 -*-
"""مِشكاة — بناء قاعدة المساجد وأسماء المناطق (v2).

المصادر:
  * OpenStreetMap (ODbL 1.0)     — %TEMP%\\osm_eg_base.json
  * Wikidata (CC0 1.0)           — %TEMP%\\wd_band_2.json + wd_mosque_ids.txt
  * GeoNames (CC BY 4.0)         — %TEMP%\\EG.zip  (feature class S / MSQE)
  * COD-AB Egypt / CAPMAS        — %TEMP%\\codab_egy.zip (CC BY-IGO)
  * حدود مصر                     — %TEMP%\\egypt_boundary.json

المخرجات:
  * assets/mosques_eg.json
  * assets/map/areas.js
  * %TEMP%\\mishkat_audit_v2.json (تقرير المراجعة، لا يُشحن)

stdlib فقط.
"""
import difflib
import json
import math
import os
import re
import sys
import unicodedata
import zipfile
from collections import defaultdict

ROOT = r"E:\ديني"
T = os.environ["TEMP"]
OSM = os.path.join(T, "osm_eg_base.json")
WD = os.path.join(T, "wd_band_2.json")
WD_IDS = os.path.join(T, "wd_mosque_ids.txt")
GEONAMES = os.path.join(T, "EG.zip")
CODAB = os.path.join(T, "codab_egy.zip")
BOUNDARY = os.path.join(T, "egypt_boundary.json")
OUT = os.path.join(ROOT, "assets", "mosques_eg.json")
AREAS_JS = os.path.join(ROOT, "assets", "map", "areas.js")
AUDIT = os.path.join(T, "mishkat_audit_v2.json")

ARABIC = re.compile(r"[\u0600-\u06FF]")
ARABIC_LETTER = re.compile(r"[\u0621-\u064A]")
MOSQ = re.compile(r"مسجد|جامع|جامعة|مصلى|مصلي|زاوية|زاويه|masjid|mosque|zawiya", re.I)
GENERIC = {"مسجد", "mosque", "masjid", "masjed", "جامع", "masjid.", "mosque."}
# أسماء بتبدأ بكلمة شارع/طريق/ميدان… = أسماء شوارع وميادين، مش مساجد.
# كلمة «مسجد» جوه اسم الشارع (زي «طريق المسجد» أو «شارع مسجد النور») مش دليل
# إن العنصر نفسه مسجد؛ دي شوارع اتسمّت باسم جامع. عشان كده بنستبعد أي اسم
# بيبدأ بكلمة من دول، حتى لو فيه كلمة مسجد/جامع — ده شرط القبول: صفر أسماء
# مساجد بتبدأ بكلمة شارع/طريق.
STREET = re.compile(r"^(شارع|طريق|ميدان|سوق|محطة|موقف|محل|عمارة|برج)(\s|$)")


def street_noise(name):
    return bool(STREET.match(name))

# عائلات مش مساجد — تُرفض فقط لو مفيش دليل مسجد في الاسم.
NOISE = re.compile(
    r"مقابر|مدافن|جبانه|جبانة|وحده صحيه|وحدة صحية|مستشفى|مدرسه|مدرسة|معهد|"
    r"جمعيه|جمعية|شركه|شركة|مصنع|عزبه|عزبة|نجع|كفر|بلوك|بلوكات|عمارات|"
    r"كمبوند|فيلا|مول|نادي|جراج|مخبز|صيدليه|صيدلية|سوق|محطه|محطة|"
    r"مكتب|بقاله|بقالة|مطعم|كافيه|كافية|فندق|بنك|مغسله|مغسلة",
    re.I,
)
# ضوضاء أسماء المناطق فقط (كفر/نجع/عزبة أسماء قرى شرعية).
AREA_NOISE = re.compile(r"بلوك|عمارات|كمبوند|فيلا|compound", re.I)

DIGITS = str.maketrans("٠١٢٣٤٥٦٧٨٩۰۱۲۳۴۵۶۷۸۹", "01234567890123456789")


def norm(s):
    """تطبيع للمقارنة: NFKC + تشكيل + أ/إ/آ→ا + ى→ي + ة→ه + ال بادئة."""
    s = unicodedata.normalize("NFKC", str(s))
    s = s.replace("\u0640", "")
    s = re.sub(r"[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED]", "", s)
    s = s.replace("\u200e", "").replace("\u200f", "")
    s = s.translate(DIGITS)
    s = re.sub(r"[إأآٱ]", "ا", s)
    s = re.sub(r"[ىي]", "ي", s)
    s = re.sub(r"ة", "ه", s)
    s = re.sub(r"^\s*ال", "", s)
    s = re.sub(r"[^\w\u0600-\u06FF]+", "", s)
    return s.strip().lower()


def clean(name):
    """تنظيف اسم المسجد للعرض + إزالة اللواحق الرقمية."""
    s = unicodedata.normalize("NFKC", str(name))
    s = s.replace("\u0640", "")
    s = re.sub(r"[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED]", "", s)
    s = s.replace("\u200e", "").replace("\u200f", "").replace("\ufeff", "")
    s = s.translate(DIGITS)
    s = re.sub(r"\s+", " ", s).strip(" .،-*")
    # «مقابر حشيش رقم ٢٥ و٢٦» / «مسجد رقم 3»
    s = re.sub(r"\s*رقم\s*[0-9\s,،\-/و.]+$", "", s).strip(" .،-")
    # «مسجد 4/11» / «مسجد34» / «مسجد عقبة2» / «...الخطاب٢» / «ك 3.5»
    s = re.sub(
        r"\s*[-/]?\s*[0-9]+(?:\s*[.,/\-]\s*[0-9]+)*\s*[.،,]*$", "", s
    ).strip(" .،-/")
    # ملحق بين قوسين في آخر الاسم
    s = re.sub(r"\s*\([^)]*\)\s*$", "", s).strip(" .،-")
    s = re.sub(r"\s+", " ", s)
    return s


def arabic_count(s):
    return len(ARABIC_LETTER.findall(s))


def hav(lat1, lon1, lat2, lon2):
    r = 6371000.0
    p1, p2 = math.radians(lat1), math.radians(lat2)
    dp = math.radians(lat2 - lat1)
    dl = math.radians(lon2 - lon1)
    a = math.sin(dp / 2) ** 2 + math.cos(p1) * math.cos(p2) * math.sin(dl / 2) ** 2
    return 2 * r * math.asin(max(-1.0, min(1.0, math.sqrt(a))))


def rings_of(geom):
    if not geom:
        return []
    if geom["type"] == "Polygon":
        return [geom["coordinates"][0]]
    if geom["type"] == "MultiPolygon":
        return [poly[0] for poly in geom["coordinates"]]
    return []


def inside(lat, lon, ring):
    hit = False
    j = len(ring) - 1
    for i in range(len(ring)):
        xi, yi = ring[i][0], ring[i][1]
        xj, yj = ring[j][0], ring[j][1]
        if ((yi > lat) != (yj > lat)) and (
            lon < (xj - xi) * (lat - yi) / ((yj - yi) or 1e-12) + xi
        ):
            hit = not hit
        j = i
    return hit


# ------------------------------------------------------------------ الحدود
with open(BOUNDARY, encoding="utf-8") as f:
    EGYPT = rings_of(json.load(f)[0]["geojson"])


def in_egypt(lat, lon):
    return any(inside(lat, lon, ring) for ring in EGYPT)


# ------------------------------------------------------------ حدود إدارية
class PolyIndex:
    """فهرس شبكي للمضلعات (bbox) مع ray-casting عند التحقق."""

    CELL = 0.05

    def __init__(self):
        self.items = []
        self.grid = defaultdict(list)

    def add(self, name, rings, center=None):
        lons = [c[0] for r in rings for c in r]
        lats = [c[1] for r in rings for c in r]
        bbox = (min(lats), max(lats), min(lons), max(lons))
        idx = len(self.items)
        self.items.append({"n": name, "rings": rings, "bbox": bbox, "c": center})
        i0, i1 = int(bbox[0] / self.CELL), int(bbox[1] / self.CELL)
        j0, j1 = int(bbox[2] / self.CELL), int(bbox[3] / self.CELL)
        for i in range(i0, i1 + 1):
            for j in range(j0, j1 + 1):
                self.grid[(i, j)].append(idx)

    def find(self, lat, lon, smallest=False):
        cands = self.grid.get((int(lat / self.CELL), int(lon / self.CELL)), ())
        hits = []
        for idx in cands:
            a = self.items[idx]
            b = a["bbox"]
            if not (b[0] <= lat <= b[1] and b[2] <= lon <= b[3]):
                continue
            if any(inside(lat, lon, ring) for ring in a["rings"]):
                if not smallest:
                    return a["n"]
                hits.append((abs((b[1] - b[0]) * (b[3] - b[2])), a["n"]))
        if hits:
            return min(hits)[1]
        return None


def load_codab():
    z = zipfile.ZipFile(CODAB)
    layers = {}
    for level in (1, 2, 3):
        g = json.loads(z.read(f"egy_admin{level}.geojson").decode("utf-8"))
        idx = PolyIndex()
        for feat in g["features"]:
            p = feat["properties"]
            name = (p.get(f"adm{level}_name1") or p.get(f"adm{level}_name2") or "").strip()
            rings = rings_of(feat.get("geometry"))
            if not name or not rings:
                continue
            center = None
            try:
                center = (float(p.get("center_lat")), float(p.get("center_lon")))
            except (TypeError, ValueError):
                pass
            idx.add(name, rings, center)
        layers[level] = idx
        print(f"COD-AB admin{level}: {len(idx.items)} polygons", flush=True)
    return layers


# ---------------------------------------------------------------- الأسماء
# أسماء المحافظات بالتهجئة الرسمية (٢٧) — التطبيع للمقارنة فقط،
# والعرض دايمًا بالتهجئة دي.
GOV_CANON = [
    "القاهرة", "الجيزة", "الإسكندرية", "الدقهلية", "البحر الأحمر", "البحيرة",
    "الفيوم", "الغربية", "الإسماعيلية", "المنوفية", "المنيا", "القليوبية",
    "الوادي الجديد", "الشرقية", "السويس", "أسوان", "أسيوط", "بني سويف",
    "بورسعيد", "دمياط", "جنوب سيناء", "كفر الشيخ", "مطروح", "الأقصر", "قنا",
    "شمال سيناء", "سوهاج",
]
GOV_BY_KEY = {norm(g): g for g in GOV_CANON}
# بعض ملفات CAPMAS بتكتب «مدينة الأقصر»، وناقص الهمزات في أسماء قليلة.
GOV_ALIASES = {
    "مدينه الاقصر": "الأقصر",
    "الاقصر": "الأقصر",
    "بنيسويف": "بني سويف",
    "الوادي الجديد": "الوادي الجديد",
    "الوادى الجديد": "الوادي الجديد",
    "البحر الاحمر": "البحر الأحمر",
}

TASHKEEL = re.compile(r"[\u0610-\u061A\u064B-\u065F\u0670\u06D6-\u06ED\u0640]")
ALEFS = "إأآٱ"
# كلمات تنتهي بهاء أصلية — مانلمسهاش وهي قليلة جدًا.
KEEP_HA = {"الله", "طه"}
# كلمات إدارية بتتكرر في الأسماء بس مش جزء من اسم القرية.
ADMIN_PREFIX = re.compile(r"^(مركز|قسم|حي|مدينة|مدينه|قرية|بندر|شياخة|ناحية)\s+")
MONTHS = {"اكتوبر": "أكتوبر"}

# مفردات تفكيك الأسماء الملزوقة: كل كلمة معروفة من أسماء CAPMAS
# (محافظات + مراكز + قرى) + كلمات شائعة في أسماء القرى المصرية.
TOKEN_PREFIX = {}
TOKEN_SET = set()


def _key_char(ch):
    if ch in ALEFS:
        return "ا"
    if ch == "ى":
        return "ي"
    if ch == "ة":
        return "ه"
    return ch


def key_text(text):
    """مفتاح مطابقة بنفس عدد الحروف (بدون تشكيل) — للمقارنة فقط."""
    out = []
    for ch in unicodedata.normalize("NFKC", str(text)):
        if TASHKEEL.match(ch) or ch in "\u200e\u200f\ufeff":
            continue
        if ch in "_?":
            out.append(" ")
            continue
        out.append(_key_char(ch))
    return re.sub(r"\s+", " ", "".join(out)).strip()


def display_base(name):
    """تنظيف خفيف للعرض — من غير أي تطبيع بيغيّر الحروف."""
    s = unicodedata.normalize("NFKC", str(name))
    s = TASHKEEL.sub("", s)
    s = s.replace("\u200e", "").replace("\u200f", "").replace("\ufeff", "")
    s = s.replace("_", " ").replace("?", " ")
    s = re.sub(r"\s*\([^)]*\)\s*", " ", s)
    s = re.sub(r"\s*\*+\s*", " ", s)
    s = re.sub(r"[_\s]*تشمل\b.*$", "", s)
    s = re.sub(r"^(مركز|قسم|حي|مدينة|مدينه|قرية|بندر|شياخة|ناحية)\s+", "", s)
    s = re.sub(r"^عزبة\s+", "عزبة ", s)
    s = re.sub(r"\b(\S{3,})\s+\1\b", r"\1", s)
    s = re.sub(r"\s+", " ", s).strip(" .،-*")
    return s


def _add_token(word):
    w = display_base(ADMIN_PREFIX.sub("", word))
    if not w or len(ARABIC_LETTER.findall(w)) < 3 or len(w) > 15:
        return
    k = key_text(w)
    if not k or " " in k:
        return
    TOKEN_SET.add(k)
    TOKEN_PREFIX.setdefault(k[:3], []).append(k)


def build_token_vocab(*layers):
    """مفردات من كل الأسماء الإدارية الرسمية + كلمات شائعة."""
    for layer_index, layer in enumerate(layers):
        for item in layer.items:
            name = display_base(item["n"])
            words = name.split()
            # أسماء admin3 الملزوقة نفسها مش مكوّنات — لو أضفناها بتطابق
            # الاسم كله وتمنع فكّه (كل اسم بيطابق نفسه).
            if layer_index == 2 and len(words) == 1 and len(name) > 10:
                continue
            for word in words:
                _add_token(word)
    for word in (
        "كفر", "منشأة", "منشية", "عزبة", "أولاد", "أبو", "بني", "سيدي",
        "الشيخ", "الحاج", "البلد", "البحرية", "البحري", "القبلية", "القبلي",
        "الشرقية", "الشرقي", "الغربية", "الغربي", "الوسطى", "الجديدة",
        "الجديد", "القديمة", "القديم", "الكوم", "الترعة", "السكة", "الحصة",
        "ومساكن", "وعزبة", "ومنشأتها", "ومنشأة", "التابعة", "وتوابعها",
        "عزبته", "عزبتها", "منشأته", "منشأتها", "وعزبته", "ومنشأته",
        "أولاد", "الطويلة", "القصيرة", "الكبيرة", "الصغيرة",
    ):
        _add_token(word)
    for k in list(TOKEN_PREFIX):
        TOKEN_PREFIX[k].sort(key=len, reverse=True)


def _match_at(key, i):
    for tok in TOKEN_PREFIX.get(key[i : i + 3], ()):
        if key.startswith(tok, i):
            return tok
    return None


def segment_glued(text):
    """يفكّ الاسم الملزوق لكلمات معروفة. الحروف الأصلية بتتحفظ كما هي."""
    key_chars, index = [], []
    for i, ch in enumerate(text):
        k = _key_char(ch)
        if TASHKEEL.match(ch) or ch in "\u200e\u200f\ufeff":
            continue
        key_chars.append(k)
        index.append(i)
    key = "".join(key_chars)
    out, i, n = [], 0, len(key)
    while i < n:
        if key[i] == " ":
            i += 1
            continue
        hit = _match_at(key, i)
        if hit:
            j = i + len(hit)
            out.append(text[index[i] : index[j - 1] + 1])
            i = j
            continue
        j = i + 1
        while j < n and key[j] != " " and not _match_at(key, j):
            j += 1
        out.append(text[index[i] : index[j - 1] + 1])
        i = j
    # «السنابسةوعزبة»: واو العطف بتتعلق بالكلمة اللي بعدها مش اللي قبلها.
    for k in range(len(out) - 1):
        w = out[k]
        if len(ARABIC_LETTER.findall(w)) >= 3 and w.endswith("و"):
            out[k] = w[:-1]
            out[k + 1] = "و" + out[k + 1]
    return out


def _split_conjunction(text):
    """لو اسم طويل فضل ملزوق، نفصله عند أول واو عطف (بعد ٣ حروف)."""
    if len(ARABIC_LETTER.findall(text)) <= 15:
        return [text]
    for i, ch in enumerate(text):
        if i >= 3 and ch == "و" and len(ARABIC_LETTER.findall(text[i + 1 :])) >= 3:
            return [text[:i], text[i:]]
    return [text]


def _split_al(word):
    """آخر حل: اسم طويل ملزوق وفيه «ال» في النص — ابدأ كلمة جديدة عندها."""
    if " " in word or len(word) <= 10:
        return [word]
    start = 1
    while True:
        i = word.find("ال", start)
        if i < 0:
            return [word]
        if i >= 3 and len(word) - i >= 4:
            return [word[:i], word[i:]]
        start = i + 1


def _fix_taa(word):
    """يرجّع التاء المربوطة اللي ضاعت في المصدر (الغربيه ← الغربية)."""
    if (
        len(word) > 2
        and word.endswith("ه")
        and word not in KEEP_HA
        and not word.endswith("ته")  # «عزبته / منشأته» هاء أصلية
    ):
        return word[:-1] + "ة"
    return word


def _fix_numbers(text):
    # «23يوليو» ← «٢٣ يوليو» · «6اكتوبر» ← «٦ أكتوبر»
    m = re.match(r"^([0-9٠-٩]+)\s*([^\s0-9].*)$", text)
    if not m:
        return text
    digits = m.group(1).translate(DIGITS)
    if not re.fullmatch(r"[0-9]+", digits):
        return text
    arabic = "".join("٠١٢٣٤٥٦٧٨٩"[int(d)] for d in digits)
    rest = m.group(2).strip()
    rest = MONTHS.get(key_text(rest), rest)
    return f"{arabic} {rest}"


def display_area(name):
    """اسم العرض: نص CAPMAS الأصلي + إصلاح التاء المربوطة وفك الأسماء الملزوقة."""
    s = display_base(name)
    if not s:
        return s
    words = []
    for token in s.split():
        if len(ARABIC_LETTER.findall(token)) > 2:
            parts = segment_glued(token)
        else:
            parts = [token]
        for part in parts:
            words.extend(_split_conjunction(part))
    words = [piece for w in words for piece in _split_al(w)]
    words = [_fix_taa(w) for w in words]
    return _fix_numbers(" ".join(w for w in words if w))


def display_gov(name):
    """اسم المحافظة بالتهجئة الرسمية (٢٧) — مفيش أي شكل آخر."""
    k = key_text(name)
    canonical = GOV_BY_KEY.get(k) or GOV_ALIASES.get(k)
    if canonical:
        return canonical
    fixed = re.sub(r"ه$", "ة", display_base(name))
    for gov in GOV_CANON:
        if key_text(gov) == key_text(fixed):
            return gov
    return fixed


# ---------------------------------------------------------------- GeoNames
GN_JSON = os.path.join(T, "geonames_msqe.json")


def geonames_rows():
    # سكربت tools/fetch_geonames.py بيكتب الملف ده (اختياري).
    if os.path.exists(GN_JSON):
        with open(GN_JSON, encoding="utf-8") as f:
            rows = json.load(f)
        out = [(name, float(lat), float(lon), "geonames") for name, lat, lon in rows]
        print(f"GeoNames (fetch_geonames.py): {len(out)}", flush=True)
        return out
    z = zipfile.ZipFile(GEONAMES)
    raw = z.read("EG.txt").decode("utf-8", errors="replace")
    out = []
    for line in raw.splitlines():
        c = line.split("\t")
        if len(c) < 15:
            continue
        if c[6] != "S" or c[7] != "MSQE":
            continue
        try:
            lat, lon = float(c[4]), float(c[5])
        except ValueError:
            continue
        arabic = ""
        for alt in (c[3] or "").split(","):
            alt = alt.strip()
            if ARABIC_LETTER.search(alt):
                if MOSQ.search(alt):
                    arabic = alt
                    break
                if not arabic or len(alt) > len(arabic):
                    arabic = alt
        if not arabic:
            continue
        out.append((arabic, lat, lon, "geonames"))
    return out


# ------------------------------------------------------------------ الدمج
class Merger:
    CELL = 0.002  # ~222 م — يضمن إن أي نقطتين بينهم ≤١٢٠م داخل الخلايا المجاورة
    SAME_NAME = 120.0  # نفس الاسم مرتين خلال ١٢٠ م = تكرار
    SIMILAR = 60.0
    TOUCH = 25.0

    def __init__(self):
        self.rows = []
        self.grid = defaultdict(list)
        self.merged = 0
        self.by_src = defaultdict(int)

    def _cands(self, lat, lon):
        ci, cj = int(lat / self.CELL), int(lon / self.CELL)
        for i in (ci - 1, ci, ci + 1):
            for j in (cj - 1, cj, cj + 1):
                for idx in self.grid.get((i, j), ()):
                    yield idx

    @staticmethod
    def _score(name):
        low = name.lower()
        return (
            1 if MOSQ.search(low) else 0,
            arabic_count(name),
            len(name),
            -len(re.findall(r"\d", name)),
        )

    def add(self, name, lat, lon, src):
        key = norm(name)
        if not key:
            return False
        best = None
        best_d = 1e12
        for idx in self._cands(lat, lon):
            row = self.rows[idx]
            d = hav(lat, lon, row["lat"], row["lon"])
            same = row["key"] == key
            generic = key in GENERIC or row["key"] in GENERIC
            sim = difflib.SequenceMatcher(None, key, row["key"]).ratio()
            if same:
                limit = self.SAME_NAME
            elif generic or sim >= 0.85:
                limit = self.SIMILAR
            else:
                limit = self.TOUCH
            if d > limit:
                continue
            if d < best_d:
                best, best_d = row, d
        if best is not None:
            self.merged += 1
            if src not in best["sources"]:
                best["sources"].append(src)
            if self._score(name) > self._score(best["name"]):
                best["name"] = name
            return True
        row = {
            "name": name,
            "lat": round(lat, 6),
            "lon": round(lon, 6),
            "key": key,
            "source": src,
            "sources": [src],
            "area": "",
        }
        idx = len(self.rows)
        self.rows.append(row)
        self.grid[(int(lat / self.CELL), int(lon / self.CELL))].append(idx)
        self.by_src[src] += 1
        return True


def main():
    rejected = []
    reason_counts = defaultdict(int)

    def reject(name, lat, lon, src, reason):
        reason_counts[reason] += 1
        if len(rejected) < 2000:
            rejected.append({"name": name, "lat": lat, "lon": lon, "src": src, "reason": reason})

    merger = Merger()

    # 1) OpenStreetMap (أسماء ميدانية أدق، إحداثيات أدق)
    with open(OSM, encoding="utf-8") as f:
        osm_rows = json.load(f).get("places", [])
    for row in osm_rows:
        try:
            raw_name, lat, lon = str(row[0]), float(row[1]), float(row[2])
        except (TypeError, ValueError, IndexError):
            continue
        if not in_egypt(lat, lon):
            continue
        name = clean(raw_name)
        if not name:
            name = "مسجد"
        if arabic_count(name) < 3:
            reject(raw_name, lat, lon, "osm", "no-arabic")
            continue
        if NOISE.search(name) and not MOSQ.search(name):
            reject(raw_name, lat, lon, "osm", "noise")
            continue
        if street_noise(name):
            reject(raw_name, lat, lon, "osm", "street")
            continue
        merger.add(name, lat, lon, "osm")

    # 2) Wikidata (بعد تأكيد P31/P279* → Q32815)
    mosque_ids = set()
    if os.path.exists(WD_IDS):
        with open(WD_IDS, encoding="utf-8") as f:
            mosque_ids = {line.strip() for line in f if line.strip()}
    with open(WD, encoding="utf-8") as f:
        rows = json.load(f)["results"]["bindings"]
    wd_total = 0
    for r in rows:
        qid = r["m"]["value"].rsplit("/", 1)[-1]
        if mosque_ids and qid not in mosque_ids:
            reject(r.get("mLabel", {}).get("value", ""), 0, 0, "wikidata", "not-p31-mosque")
            continue
        name = clean(r.get("mLabel", {}).get("value", ""))
        m = re.match(r"Point\(([-\d.]+) ([-\d.]+)\)", r["coord"]["value"])
        if not m or not name:
            reject(name, 0, 0, "wikidata", "bad-row")
            continue
        lon, lat = float(m.group(1)), float(m.group(2))
        if not in_egypt(lat, lon):
            continue
        wd_total += 1
        if re.fullmatch(r"Q\d+", name) or "?" in name or "\ufffd" in name:
            reject(name, lat, lon, "wikidata", "bad-name")
            continue
        if arabic_count(name) < 3:
            reject(name, lat, lon, "wikidata", "no-arabic")
            continue
        if NOISE.search(name) and not MOSQ.search(name):
            reject(name, lat, lon, "wikidata", "noise")
            continue
        if street_noise(name):
            reject(name, lat, lon, "wikidata", "street")
            continue
        merger.add(name, lat, lon, "wikidata")

    # 3) GeoNames (CC BY 4.0)
    gn_total = 0
    for name, lat, lon, src in geonames_rows():
        if not in_egypt(lat, lon):
            continue
        gn_total += 1
        name = clean(name)
        if arabic_count(name) < 3:
            reject(name, lat, lon, "geonames", "no-arabic")
            continue
        if NOISE.search(name) and not MOSQ.search(name):
            reject(name, lat, lon, "geonames", "noise")
            continue
        if street_noise(name):
            reject(name, lat, lon, "geonames", "street")
            continue
        merger.add(name, lat, lon, "geonames")

    rows = merger.rows
    # تمريرة أمان أخيرة: أي اسم لسه منتهي برقم يتم تنظيفه (لو جاء من مسار دمج)،
    # وأي اسم بقى «شارع/طريق…» بعد الدمج يتم استبعاده.
    kept = []
    for r in rows:
        fixed = clean(r["name"])
        if fixed:
            r["name"] = fixed
        if street_noise(r["name"]):
            reject(r["name"], r["lat"], r["lon"], "merged", "street")
            continue
        kept.append(r)
    rows = kept
    print("OSM in:", len(osm_rows), "| Wikidata in:", wd_total, "| GeoNames in:", gn_total)
    print("merged duplicates:", merger.merged, "| total:", len(rows))
    print("by first source:", dict(merger.by_src))

    # 4) المناطق من الحدود الإدارية
    layers = load_codab()
    build_token_vocab(layers[1], layers[2], layers[3])
    print("area vocab tokens:", len(TOKEN_SET))
    fallback_centers = []
    for a in layers[1].items:
        if a["c"] and a["c"][0] is not None:
            fallback_centers.append((a["n"], a["c"][0], a["c"][1]))
    area_counts = defaultdict(int)
    used_areas = defaultdict(int)
    used_cities = defaultdict(int)
    used_govs = defaultdict(int)
    zmam_fixed = 0
    for row in rows:
        lat, lon = row["lat"], row["lon"]
        a3 = layers[3].find(lat, lon, smallest=True)
        a2 = layers[2].find(lat, lon, smallest=True)
        a1 = layers[1].find(lat, lon, smallest=True)
        area = a3
        if area:
            area_counts["admin3"] += 1
        else:
            area = a2
            if area:
                area_counts["admin2"] += 1
            else:
                area = a1
                if area:
                    area_counts["admin1"] += 1
                else:
                    area = min(fallback_centers, key=lambda c: hav(lat, lon, c[1], c[2]))[0]
                    area_counts["nearest-admin1"] += 1
        # «خارج/داخل الزمام» مش اسم قرية — أقرب مركز إداري هو الصح.
        if "الزمام" in area and a2:
            area = a2
            zmam_fixed += 1
        if "الزمام" in area and a1:
            area = a1
            zmam_fixed += 1
        gov_raw = a1 or min(fallback_centers, key=lambda c: hav(lat, lon, c[1], c[2]))[0]
        row["gov"] = display_gov(gov_raw)
        area_text = display_area(area)
        if not ARABIC.search(area_text):
            # اسم إداري رقمي/لاتيني — نرجع لأقرب مركز، وبعده المحافظة.
            area_text = display_area(a2 or "") if a2 else ""
            if not ARABIC.search(area_text):
                area_text = row["gov"]
        row["area"] = area_text or "مصر"
        city_text = display_area(a2 or a1 or area)
        if not ARABIC.search(city_text):
            city_text = row["gov"]
        row["city"] = city_text or row["area"]
        used_areas[row["area"]] += 1
        used_cities[row["city"]] += 1
        used_govs[row["gov"]] += 1

    print("zmam fixed:", zmam_fixed)

    print("area assignment:", dict(area_counts))
    print("areas used:", len(used_areas), "| cities:", len(used_cities), "| governorates:", len(used_govs))

    # 5) التحقق النهائي
    end_digit = bad_end = [r for r in rows if re.search(r"[0-9٠-٩]\s*$", r["name"])]
    no_ar = [r for r in rows if arabic_count(r["name"]) < 3]
    noise_left = [r for r in rows if NOISE.search(r["name"]) and not MOSQ.search(r["name"])]
    street_left = [r for r in rows if street_noise(r["name"])]
    end_ha = [a for a in used_areas if a.endswith("ه")]
    glued_areas = [a for a in used_areas if " " not in a and len(ARABIC_LETTER.findall(a)) > 15]
    zmam_left = [a for a in used_areas if "الزمام" in a]
    bad_govs = [g for g in used_govs if g not in GOV_CANON]
    latin_areas = [a for a in used_areas if not ARABIC.search(a)]
    noise_areas = [a for a in used_areas if AREA_NOISE.search(a)]
    latin_cities = [a for a in used_cities if not ARABIC.search(a)]
    noise_cities = [a for a in used_cities if AREA_NOISE.search(a)]
    print("end-digit names:", len(bad_end), [r["name"] for r in bad_end[:5]])
    print("no-arabic names:", len(no_ar), [r["name"] for r in no_ar[:5]])
    print("noise names left:", len(noise_left), [r["name"] for r in noise_left[:8]])
    print("street-start names left:", len(street_left), [r["name"] for r in street_left[:8]])
    print("areas ending with ه:", len(end_ha), end_ha[:8])
    print("glued areas >15:", len(glued_areas), glued_areas[:8])
    print("zmam areas left:", len(zmam_left), zmam_left[:5])
    print("non-official govs:", len(bad_govs), bad_govs[:5])
    print("latin areas:", len(latin_areas), "| noise areas:", len(noise_areas), noise_areas[:5])
    print("latin cities:", len(latin_cities), "| noise cities:", len(noise_cities), noise_cities[:5])

    rows.sort(key=lambda r: (r["area"], r["name"]))
    doc = {
        "source": "Wikidata (CC0 1.0) + GeoNames (CC BY 4.0) + OpenStreetMap contributors (ODbL 1.0)",
        "license": "Wikidata CC0 1.0 · GeoNames CC BY 4.0 · OpenStreetMap ODbL 1.0 · COD-AB/CAPMAS CC BY-IGO",
        "generated": "2026-12-06",
        "note": "مساجد مصر داخل الحدود الرسمية — الاسم والإحداثيات من Wikidata وGeoNames وOSM، والمناطق من حدود CAPMAS (COD-AB).",
        "places": [[r["name"], r["lat"], r["lon"], r["area"], r["city"], r["gov"]] for r in rows],
    }
    tmp = OUT + ".tmp"
    with open(tmp, "w", encoding="utf-8", newline="\n") as f:
        json.dump(doc, f, ensure_ascii=False, separators=(",", ":"))
    os.replace(tmp, OUT)
    print("wrote", OUT, round(os.path.getsize(OUT) / 1048576, 2), "MB")

    # 6) areas.js
    labels = []
    seen = set()
    for level, kind in ((2, 1), (3, 3)):
        for a in layers[level].items:
            name = display_area(a["n"])
            if not name or not ARABIC.search(name) or AREA_NOISE.search(name):
                continue
            if a["c"] and a["c"][0] is not None:
                la, lo = float(a["c"][0]), float(a["c"][1])
            else:
                la = (a["bbox"][0] + a["bbox"][1]) / 2
                lo = (a["bbox"][2] + a["bbox"][3]) / 2
            if not in_egypt(la, lo):
                continue
            key = (name, round(la, 3), round(lo, 3))
            if key in seen:
                continue
            seen.add(key)
            labels.append({"n": name, "la": round(la, 5), "lo": round(lo, 5), "k": kind})
    with open(AREAS_JS, "w", encoding="utf-8", newline="\n") as f:
        f.write("window.MISHKAT_AREAS=")
        json.dump(labels, f, ensure_ascii=False, separators=(",", ":"))
        f.write(";\n")
    kinds = defaultdict(int)
    for a in labels:
        kinds[a["k"]] += 1
    print("areas.js:", len(labels), dict(kinds), round(os.path.getsize(AREAS_JS) / 1024, 1), "KB")

    audit = {
        "counts": {
            "osm_input": len(osm_rows),
            "wikidata_input": wd_total,
            "geonames_input": gn_total,
            "merged": merger.merged,
            "total": len(rows),
            "by_first_source": dict(merger.by_src),
            "areas_used": len(used_areas),
            "area_assignment": dict(area_counts),
        },
        "validation": {
            "end_digit_names": len(end_digit),
            "no_arabic_names": len(no_ar),
            "noise_names_left": len(noise_left),
            "street_names_left": len(street_left),
            "areas_ending_ha": len(end_ha),
            "glued_areas_over_15": len(glued_areas),
            "zmam_areas": len(zmam_left),
            "non_official_govs": len(bad_govs),
            "latin_areas": len(latin_areas),
            "noise_areas": len(noise_areas),
            "latin_cities": len(latin_cities),
            "noise_cities": len(noise_cities),
        },
        "rejections": dict(reason_counts),
        "rejected_samples": rejected[:50],
        "entries": [{"n": r["name"], "la": r["lat"], "lo": r["lon"], "src": r["source"],
                     "srcs": r["sources"]} for r in rows],
    }
    with open(AUDIT, "w", encoding="utf-8", newline="\n") as f:
        json.dump(audit, f, ensure_ascii=False)
    print("wrote audit", AUDIT, round(os.path.getsize(AUDIT) / 1048576, 2), "MB")


if __name__ == "__main__":
    try:
        main()
    except BrokenPipeError:
        sys.exit(0)
