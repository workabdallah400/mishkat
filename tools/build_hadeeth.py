# -*- coding: utf-8 -*-
"""بناء بيانات «الأحاديث النبوية» من موسوعة الأحاديث النبوية HadeethEnc.com.

المصادر (رسمية فقط):
  * الـ API:      https://hadeethenc.com/api/v1  (التصنيفات + تفاصيل الأحاديث)
  * التنزيل الرسمي: https://hadeethenc.com/ar/browse/download/ar/sqlite
                   (ar.sqlite — للقائمة الكاملة للمعرّفات والتصنيفات والتحقق)

الخطوات:
  1) تنزيل نسخة SQLite الرسمية (أو استخدام نسخة محلية عبر --sqlite-db) واستخراج ar.sqlite.
  2) جلب شجرة التصنيفات من /categories/list ومطابقتها بالكامل مع SQLite.
  3) جلب تفاصيل كل الأحاديث من /hadeeths/multiple على دفعات، بفاصل زمني
     وإعادة محاولة ونقطة حفظ (api_hadeeths.jsonl) للاستكمال.
  4) تحقق آلي شامل (الأعداد، المعرّفات، العلاقات، مطابقة كل حقل بين الـ API
     والنسخة الرسمية، الحقول الفارغة، أعداد التصنيفات، شجرة التصنيفات).
  5) كتابة assets/hadeeth.json (الكتابة ذرّية: ملف مؤقت ثم استبدال).

التشغيل:
  python tools\\build_hadeeth.py
  python tools\\build_hadeeth.py --verify-only      # فحص الملف المولّد فقط
  python tools\\build_hadeeth.py --refresh          # تجاهل الكاش ونقطة الحفظ
  python tools\\build_hadeeth.py --offline          # بدون شبكة (كاش + نقطة حفظ مكتملين)

المخرجات:
  * assets/hadeeth.json
  * ملفات مؤقتة في مجلد الكاش (افتراضيًا %%TEMP%%\\mishkat_hadeeth_build):
    ar.sqlite · api_hadeeths.jsonl · report.json

stdlib فقط.
"""
import argparse
import hashlib
import json
import os
import sqlite3
import sys
import tempfile
import time
import urllib.error
import urllib.request
import zipfile
from datetime import datetime
from pathlib import Path

ROOT = Path(__file__).resolve().parent.parent
OUT = ROOT / "assets" / "hadeeth.json"

API = "https://hadeethenc.com/api/v1"
SQLITE_ZIP_URL = "https://hadeethenc.com/ar/browse/download/ar/sqlite"
SOURCE_NAME = "موسوعة الأحاديث النبوية HadeethEnc.com"
SOURCE_URL = "https://hadeethenc.com"

EXPECTED_HADITHS = 3582
EXPECTED_CATEGORIES = 493
EXPECTED_ROOTS = 7

# أعداد مرجعية موثّقة في docs/HADEETH.md — تغيّرها يعني تغيّر المصدر
EXPECTED_EMPTY_HINTS = 4
EXPECTED_EMPTY_WORDS = 1036
EXPECTED_EMPTY_REFERENCES = 1
EXPECTED_UNCATEGORIZED = 8

USER_AGENT = "Mishkat-Hadeeth-Builder/1.0 (+offline app data build)"

_last_request_at = 0.0
_verbose = True


def log(message):
    if _verbose:
        print(message, flush=True)


def _wait_for_slot(delay):
    global _last_request_at
    if delay <= 0:
        return
    remaining = delay - (time.monotonic() - _last_request_at)
    if remaining > 0:
        time.sleep(remaining)
    _last_request_at = time.monotonic()


def http_get(url, *, delay=0.0, timeout=60, attempts=5):
    """طلب GET مع إعادة محاولة (تصاعدية) واحترام الفاصل الزمني بين الطلبات."""
    last_error = None
    for attempt in range(attempts):
        _wait_for_slot(delay)
        request = urllib.request.Request(
            url,
            headers={"User-Agent": USER_AGENT, "Accept": "application/json, */*"},
        )
        try:
            with urllib.request.urlopen(request, timeout=timeout) as response:
                return response.read()
        except urllib.error.HTTPError as error:
            last_error = error
            # أخطاء 4xx (غير 429) ما تتكررش — رد الخدمة واضح.
            if 400 <= error.code < 500 and error.code != 429:
                raise RuntimeError(f"فشل الطلب ({error.code}): {url}") from error
        except (urllib.error.URLError, TimeoutError, OSError) as error:
            last_error = error
        if attempt + 1 < attempts:
            backoff = min(20.0, 1.5 * (2 ** attempt))
            log(f"  تعذّر الطلب — إعادة المحاولة {attempt + 1}/{attempts - 1} بعد {backoff:.1f} ث")
            time.sleep(backoff)
    raise RuntimeError(f"فشل الطلب بعد {attempts} محاولات: {url} ({last_error})")


def api_json(url, *, delay=0.4, timeout=60, attempts=5):
    raw = http_get(url, delay=delay, timeout=timeout, attempts=attempts)
    try:
        return json.loads(raw.decode("utf-8"))
    except (UnicodeDecodeError, json.JSONDecodeError) as error:
        raise RuntimeError(f"رد غير صالح كـ JSON من {url}: {error}") from error


# ---------------------------------------------------------------------------
# النسخة الرسمية SQLite
# ---------------------------------------------------------------------------


def ensure_sqlite(cache_dir, *, sqlite_db=None, refresh=False, offline=False):
    """يرجّع مسار ar.sqlite الرسمي (ينزّله من الموقع إن لم يكن في الكاش)."""
    if sqlite_db:
        path = Path(sqlite_db)
        if not path.is_file():
            raise RuntimeError(f"ملف SQLite غير موجود: {path}")
        return path

    db_path = cache_dir / "ar.sqlite"
    if db_path.is_file() and not refresh:
        try:
            with sqlite3.connect(f"file:{db_path.as_posix()}?mode=ro", uri=True) as conn:
                count = conn.execute("SELECT COUNT(*) FROM hadeeths").fetchone()[0]
            if count > 0:
                log(f"SQLite من الكاش: {db_path} (عدد الصفوف {count})")
                return db_path
        except sqlite3.Error:
            log("نسخة SQLite في الكاش تالفة — هتُنزَّل من جديد.")

    if offline:
        raise RuntimeError("مفيش نسخة SQLite في الكاش ووضع --offline مفعّل.")

    log(f"تنزيل النسخة الرسمية SQLite من {SQLITE_ZIP_URL} ...")
    blob = http_get(SQLITE_ZIP_URL, timeout=180, attempts=5)
    cache_dir.mkdir(parents=True, exist_ok=True)
    zip_path = cache_dir / "ar_sqlite.zip"
    zip_path.write_bytes(blob)
    log(f"  تم التنزيل: {len(blob):,} بايت (ZIP)")

    with zipfile.ZipFile(zip_path) as archive:
        names = [n for n in archive.namelist() if n.lower().endswith(".sqlite")]
        if not names:
            raise RuntimeError("الأرشيف الرسمي لا يحتوي على ملف .sqlite")
        member = names[0]
        with archive.open(member) as source, open(db_path, "wb") as target:
            while True:
                chunk = source.read(1024 * 1024)
                if not chunk:
                    break
                target.write(chunk)
    log(f"  تم استخراج: {db_path} ({db_path.stat().st_size:,} بايت)")
    return db_path


def _parse_words(raw):
    if raw is None:
        return []
    if isinstance(raw, str):
        text = raw.strip()
        if not text or text == "null":
            return []
        data = json.loads(text)
    else:
        data = raw
    if not isinstance(data, list):
        raise RuntimeError("صيغة words_meanings غير متوقعة")
    out = []
    for item in data:
        if not isinstance(item, dict):
            raise RuntimeError("مدخل word/meaning ليس كائنًا")
        word = item.get("word") or ""
        meaning = item.get("meaning") or ""
        if not isinstance(word, str) or not isinstance(meaning, str):
            raise RuntimeError("مدخل word/meaning ليس نصًا")
        out.append({"word": word, "meaning": meaning})
    return out


def _parse_hints(raw):
    if raw is None:
        return []
    if isinstance(raw, str):
        text = raw.strip()
        if not text or text == "null":
            return []
        data = json.loads(text)
    else:
        data = raw
    if not isinstance(data, list) or not all(isinstance(x, str) for x in data):
        raise RuntimeError("صيغة hints غير متوقعة")
    return list(data)


def load_sqlite(db_path):
    """يقرأ التصنيفات والأحاديث والعلاقات من ar.sqlite ويعمل فحوصات البنية."""
    uri = f"file:{Path(db_path).as_posix()}?mode=ro"
    conn = sqlite3.connect(uri, uri=True)
    conn.row_factory = sqlite3.Row
    try:
        categories = [
            {
                "id": int(r["id"]),
                "title": r["title"] or "",
                "count": int(r["num"]),
                "parent": int(r["parent_id"] or 0),
            }
            for r in conn.execute(
                "SELECT id, title, num, parent_id FROM categories ORDER BY id"
            )
        ]
        not_current = conn.execute(
            "SELECT COUNT(*) FROM hadeeths WHERE current != 1"
        ).fetchone()[0]
        duplicate_ids = conn.execute(
            "SELECT COUNT(*) FROM (SELECT id, COUNT(*) n FROM hadeeths GROUP BY id HAVING n > 1)"
        ).fetchone()[0]
        if duplicate_ids:
            raise RuntimeError("معرّفات أحاديث مكررة في النسخة الرسمية")

        rows = []
        for r in conn.execute(
            "SELECT rowid AS seq, id, title, hadeeth, explanation, hints, "
            "words_meanings, grade, attribution, reference FROM hadeeths ORDER BY rowid"
        ):
            rows.append(
                {
                    "seq": int(r["seq"]),
                    "id": int(r["id"]),
                    "title": r["title"] or "",
                    "text": r["hadeeth"] or "",
                    "explanation": r["explanation"] or "",
                    "hints": _parse_hints(r["hints"]),
                    "words": _parse_words(r["words_meanings"]),
                    "grade": r["grade"] or "",
                    "attribution": r["attribution"] or "",
                    "reference": r["reference"] or "",
                }
            )

        relations = {}
        duplicate_relations = 0
        for r in conn.execute(
            "SELECT category_id, hadeeth_id FROM category_hadeeth "
            "ORDER BY hadeeth_id, category_id"
        ):
            hid = int(r["hadeeth_id"])
            cid = int(r["category_id"])
            bucket = relations.setdefault(hid, [])
            if cid in bucket:
                duplicate_relations += 1
            else:
                bucket.append(cid)
    finally:
        conn.close()

    if not_current:
        log(f"تنبيه: فيه {not_current} صفوف غير حالية (current != 1) في SQLite.")

    return {
        "categories": categories,
        "hadeeths": rows,
        "relations": relations,
        "duplicate_relations": duplicate_relations,
    }


# ---------------------------------------------------------------------------
# الشجرة والأعداد
# ---------------------------------------------------------------------------


def category_subtree_hadeeths(categories, relations):
    """لكل تصنيف: مجموعة معرّفات الأحاديث في شجرته الفرعية (مباشر + فرعي)."""
    ids = {c["id"] for c in categories}
    children = {}
    for c in categories:
        parent = c["parent"]
        if parent and parent not in ids:
            raise RuntimeError(f"التصنيف {c['id']} يشير لأب غير موجود: {parent}")
        children.setdefault(parent, []).append(c["id"])

    direct = {}
    for hid, cids in relations.items():
        for cid in cids:
            if cid not in ids:
                raise RuntimeError(f"الحديث {hid} مرتبط بتصنيف غير موجود: {cid}")
            direct.setdefault(cid, set()).add(hid)

    memo = {}
    visiting = set()

    def collect(cat_id):
        if cat_id in memo:
            return memo[cat_id]
        if cat_id in visiting:
            raise RuntimeError(f"دورة في شجرة التصنيفات عند {cat_id}")
        visiting.add(cat_id)
        bucket = set(direct.get(cat_id, set()))
        for child in children.get(cat_id, []):
            bucket |= collect(child)
        visiting.remove(cat_id)
        memo[cat_id] = bucket
        return bucket

    for cid in sorted(ids):
        collect(cid)

    roots = children.get(0, [])
    if len(roots) != EXPECTED_ROOTS:
        raise RuntimeError(f"عدد الجذور {len(roots)} != {EXPECTED_ROOTS}")
    reachable = set()

    def mark(cid, depth=0):
        if cid in reachable:
            raise RuntimeError(f"وصول مكرر للتصنيف {cid}")
        reachable.add(cid)
        for child in children.get(cid, []):
            mark(child, depth + 1)

    for root in roots:
        mark(root)
    if reachable != ids:
        raise RuntimeError(f"تصنيفات غير واصلة من الجذور: {sorted(ids - reachable)}")

    return memo, children, roots, direct


def verify_with_sqlite(ctx):
    """تحقق من النسخة الرسمية نفسها: العدد، المعرّفات، العلاقات، أعداد التصنيفات."""
    categories = ctx["categories"]
    rows = ctx["hadeeths"]
    relations = ctx["relations"]

    if len(categories) != EXPECTED_CATEGORIES:
        raise RuntimeError(f"عدد التصنيفات {len(categories)} != {EXPECTED_CATEGORIES}")
    if len(rows) != EXPECTED_HADITHS:
        raise RuntimeError(f"عدد الأحاديث {len(rows)} != {EXPECTED_HADITHS}")
    if ctx["duplicate_relations"]:
        raise RuntimeError("علاقات حديث/تصنيف مكررة في النسخة الرسمية")

    ids = {r["id"] for r in rows}
    if len(ids) != len(rows):
        raise RuntimeError("معرّفات أحاديث مكررة")
    for hid in relations:
        if hid not in ids:
            raise RuntimeError(f"علاقة لحديث غير موجود: {hid}")

    subtree, children, roots, direct = category_subtree_hadeeths(categories, relations)
    mismatched = [
        (c["id"], c["title"], c["count"], len(subtree[c["id"]]))
        for c in categories
        if c["count"] != len(subtree[c["id"]])
    ]
    if mismatched:
        raise RuntimeError(f"أعداد تصنيفات لا تطابق شجرتها: {mismatched[:10]}")

    # كل حديث له تصنيف؟ فيه 8 غير مصنفين في المصدر — نتأكد إن العدد هو المتوقع.
    uncategorized = sorted(ids - set(relations))
    if len(uncategorized) != EXPECTED_UNCATEGORIZED:
        raise RuntimeError(
            f"عدد الأحاديث غير المصنفة {len(uncategorized)} != {EXPECTED_UNCATEGORIZED}: {uncategorized}"
        )

    # الصلاة والصيام تحت فقه العبادات تحت الفقه وأصوله.
    by_id = {c["id"]: c for c in categories}
    for name, cid in (("الصلاة", 134), ("الصيام", 137), ("فقه العبادات", 121)):
        if by_id.get(cid, {}).get("title") != name:
            raise RuntimeError(f"التصنيف المتوقع «{name}» ({cid}) غير موجود أو تغيّر عنوانه")
    if by_id[134]["parent"] != 121 or by_id[137]["parent"] != 121 or by_id[121]["parent"] != 4:
        raise RuntimeError("السلسلة المتوقعة: الصلاة/الصيام ← فقه العبادات ← الفقه وأصوله غير صحيحة")

    return subtree, children, roots, direct, uncategorized


# ---------------------------------------------------------------------------
# جلب الـ API
# ---------------------------------------------------------------------------


def fetch_api_categories(delay, offline=False):
    url = f"{API}/categories/list/?language=ar"
    if offline:
        raise RuntimeError("--offline لا يصلح لجلب التصنيفات من الـ API.")
    log(f"جلب التصنيفات من {url} ...")
    raw = api_json(url, delay=delay)
    if not isinstance(raw, list):
        raise RuntimeError("رد categories/list ليس قائمة")
    categories = []
    for item in raw:
        if not isinstance(item, dict):
            raise RuntimeError("عنصر تصنيف غير صالح")
        categories.append(
            {
                "id": int(item["id"]),
                "title": item.get("title") or "",
                "count": int(item["hadeeths_count"]),
                "parent": int(item["parent_id"]) if item.get("parent_id") is not None else 0,
            }
        )
    return categories


def compare_categories(api_categories, sqlite_categories):
    sql_map = {c["id"]: (c["title"], c["count"], c["parent"]) for c in sqlite_categories}
    api_map = {c["id"]: (c["title"], c["count"], c["parent"]) for c in api_categories}
    if len(api_categories) != EXPECTED_CATEGORIES or len(api_map) != len(api_categories):
        raise RuntimeError(f"عدد تصنيفات الـ API غير متوقع: {len(api_categories)}")
    if set(api_map) != set(sql_map):
        raise RuntimeError(
            f"اختلاف معرّفات التصنيفات بين الـ API وSQLite: "
            f"API فقط {sorted(set(api_map) - set(sql_map))[:10]} · "
            f"SQLite فقط {sorted(set(sql_map) - set(api_map))[:10]}"
        )
    diffs = []
    for cid in sorted(api_map):
        if api_map[cid] != sql_map[cid]:
            diffs.append((cid, api_map[cid], sql_map[cid]))
    if diffs:
        raise RuntimeError(f"اختلاف بيانات التصنيفات بين الـ API وSQLite: {diffs[:10]}")
    log(f"  تطابق التصنيفات: {len(api_categories)} تصنيفًا (العنوان والعدد والأب) بين الـ API وSQLite")


def _record_from_api(item):
    required = ("id", "title", "hadeeth", "attribution", "grade", "explanation")
    for key in required:
        if key not in item:
            raise RuntimeError(f"سجل API ناقص الحقل {key}: {item.get('id')}")
    words = item.get("words_meanings") or []
    if not isinstance(words, list):
        raise RuntimeError(f"words_meanings غير قائمة للحديث {item.get('id')}")
    clean_words = []
    for entry in words:
        if not isinstance(entry, dict):
            raise RuntimeError(f"مدخل word/meaning غير صالح للحديث {item.get('id')}")
        word = entry.get("word") or ""
        meaning = entry.get("meaning") or ""
        if not isinstance(word, str) or not isinstance(meaning, str):
            raise RuntimeError(f"word/meaning ليس نصًا للحديث {item.get('id')}")
        clean_words.append({"word": word, "meaning": meaning})
    hints = item.get("hints") or []
    if not isinstance(hints, list) or not all(isinstance(x, str) for x in hints):
        raise RuntimeError(f"hints غير صالحة للحديث {item.get('id')}")
    categories = item.get("categories") or []
    if not isinstance(categories, list):
        raise RuntimeError(f"categories غير قائمة للحديث {item.get('id')}")
    return {
        "id": str(item["id"]),
        "title": item.get("title") or "",
        "hadeeth": item.get("hadeeth") or "",
        "hadeeth_intro": item.get("hadeeth_intro") or "",
        "attribution": item.get("attribution") or "",
        "grade": item.get("grade") or "",
        "explanation": item.get("explanation") or "",
        "hints": list(hints),
        "words_meanings": clean_words,
        "reference": item.get("reference") or "",
        "categories": [int(c) for c in categories],
    }


def _load_checkpoint(path):
    records = {}
    if not path.is_file():
        return records
    with open(path, "r", encoding="utf-8") as handle:
        for line_no, line in enumerate(handle, 1):
            line = line.strip()
            if not line:
                continue
            try:
                envelope = json.loads(line)
                record = _record_from_api(envelope["record"])
            except Exception as error:  # سطر أخير ناقص بسبب انقطاع سابق
                log(f"  تجاهل سطر غير مكتمل في نقطة الحفظ ({line_no}): {error}")
                continue
            records[record["id"]] = record
    return records


def fetch_all_hadeeths(ids, cache_dir, *, batch_size, delay, refresh=False):
    """يجلب كل الأحاديث على دفعات مع نقطة حفظ؛ يرجّع خريطة id → سجل."""
    cache_dir.mkdir(parents=True, exist_ok=True)
    checkpoint = cache_dir / "api_hadeeths.jsonl"
    if refresh and checkpoint.exists():
        checkpoint.unlink()

    records = _load_checkpoint(checkpoint)
    want = [str(i) for i in ids]
    want_set = set(want)
    # تجاهل أي سجلات قديمة مش من ضمن القائمة الحالية
    records = {hid: rec for hid, rec in records.items() if hid in want_set}
    missing = [hid for hid in want if hid not in records]
    log(f"نقطة الحفظ: {len(records)} حديثًا محفوظًا، المتبقي {len(missing)} من {len(want)}")
    if not missing:
        return records

    with open(checkpoint, "a", encoding="utf-8") as handle:
        total_batches = (len(missing) + batch_size - 1) // batch_size
        for batch_index in range(total_batches):
            batch = missing[batch_index * batch_size : (batch_index + 1) * batch_size]
            url = f"{API}/hadeeths/multiple/?ids={','.join(batch)}&language=ar"
            payload = api_json(url, delay=delay, timeout=120)
            if not isinstance(payload, list):
                raise RuntimeError(f"رد hadeenths/multiple ليس قائمة (دفعة {batch_index + 1})")
            got = {}
            for item in payload:
                if not isinstance(item, dict):
                    raise RuntimeError("عنصر حديث غير صالح في رد الـ API")
                record = _record_from_api(item)
                got[record["id"]] = record
            missing_from_batch = [hid for hid in batch if hid not in got]
            extra = [hid for hid in got if hid not in set(batch)]
            if missing_from_batch or extra:
                raise RuntimeError(
                    f"رد الدفعة {batch_index + 1} لا يطابق المطلوب — "
                    f"ناقص: {missing_from_batch[:5]} · زائد: {extra[:5]}"
                )
            for hid in batch:
                record = got[hid]
                handle.write(
                    json.dumps({"id": hid, "record": record}, ensure_ascii=False) + "\n"
                )
                records[hid] = record
            handle.flush()
            os.fsync(handle.fileno())
            log(
                f"  الدفعة {batch_index + 1}/{total_batches}: {len(batch)} حديثًا "
                f"(الإجمالي {len(records)}/{len(want)})"
            )
    return records


# ---------------------------------------------------------------------------
# تحقق المطابقة والمخرجات
# ---------------------------------------------------------------------------


def _is_known_hints_diff(api_hints, sqlite_hints):
    """الفرق الموثّق الوحيد: الحديث 4523 — فائدة «الصبح» في الـ API مقابل «الظهر» في SQLite."""
    if len(api_hints) != len(sqlite_hints):
        return False
    diffs = [i for i, (a, s) in enumerate(zip(api_hints, sqlite_hints)) if a != s]
    if diffs != [3]:
        return False
    return (
        "بعد صلاتي الصبح والعصر" in api_hints[3]
        and "بعد صلاتي الظهر والعصر" in sqlite_hints[3]
    )


def compare_records(sqlite_rows, relations, api_records):
    """يطابق كل حديث حرفيًا بين رد الـ API والنسخة الرسمية."""
    problems = []
    known_diffs = []
    non_prefix_intro = []
    intro_count = 0
    empty_word_entries = 0

    for row in sqlite_rows:
        hid = str(row["id"])
        api = api_records.get(hid)
        if api is None:
            problems.append(f"الحديث {hid}: غير موجود في رد الـ API")
            continue
        for label, a_val, s_val in (
            ("title", api["title"], row["title"]),
            ("hadeeth", api["hadeeth"], row["text"]),
            ("attribution", api["attribution"], row["attribution"]),
            ("grade", api["grade"], row["grade"]),
            ("explanation", api["explanation"], row["explanation"]),
            ("reference", api["reference"], row["reference"]),
        ):
            if a_val != s_val:
                problems.append(
                    f"الحديث {hid}: اختلاف {label} — API {a_val[:60]!r} · SQLite {s_val[:60]!r}"
                )
        if api["hints"] != row["hints"]:
            # اختلاف واحد معروف بين رد الـ API الحالي (الأصح: «بعد صلاتي الصبح والعصر»)
            # ونسخة SQLite الرسمية (فيها «الظهر»): نعتمد نص الـ API ونوثّق الفرق.
            if _is_known_hints_diff(api["hints"], row["hints"]):
                known_diffs.append(hid)
            else:
                problems.append(f"الحديث {hid}: اختلاف الفوائد (hints)")
        if api["words_meanings"] != row["words"]:
            problems.append(f"الحديث {hid}: اختلاف معاني الكلمات")
        expected_cats = sorted(relations.get(row["id"], []))
        if sorted(api["categories"]) != expected_cats:
            problems.append(
                f"الحديث {hid}: اختلاف التصنيفات — API {sorted(api['categories'])} · SQLite {expected_cats}"
            )
        intro = api["hadeeth_intro"]
        if intro:
            intro_count += 1
            if not api["hadeeth"].startswith(intro):
                non_prefix_intro.append(hid)
        for entry in api["words_meanings"]:
            if not entry["word"].strip() or not entry["meaning"].strip():
                empty_word_entries += 1
        if len(problems) >= 30:
            break

    if problems:
        raise RuntimeError("فشل التحقق من مطابقة الـ API للنسخة الرسمية:\n  " + "\n  ".join(problems))
    log(
        f"  تطابق كل الأحاديث ({len(sqlite_rows)}) حرفيًا بين الـ API وSQLite "
        f"(النصوص والشرح والدرجة والتخريج والفوائد والمعاني والمراجع والتصنيفات)"
    )
    log(
        f"  المقدمات: {intro_count} حديثًا له مقدمة — "
        f"{'كلها بادئة للنص الكامل' if not non_prefix_intro else 'غير بادئة: ' + str(non_prefix_intro[:5])}"
    )
    log(f"  مدخلات معاني كلمات ناقصة في المصدر (كلمة/معنى فارغ): {empty_word_entries}")
    if known_diffs:
        log(
            "  فرق موثّق واحد بين SQLite والـ API: الحديث 4523 في الفوائد "
            "(SQLite: «بعد صلاتي الظهر والعصر» · API: «بعد صلاتي الصبح والعصر») — "
            "المعتمد في التطبيق نص الـ API."
        )
    return intro_count, non_prefix_intro, empty_word_entries, known_diffs


def build_dataset(api_categories, api_records, sqlite_rows, relations, fetched_at):
    categories = sorted(api_categories, key=lambda c: c["id"])
    hadiths = []
    for row in sqlite_rows:
        hid = str(row["id"])
        api = api_records[hid]
        hadiths.append(
            {
                "id": row["id"],
                "title": api["title"],
                "text": api["hadeeth"],
                "intro": api["hadeeth_intro"],
                "attribution": api["attribution"],
                "grade": api["grade"],
                "explanation": api["explanation"],
                "hints": api["hints"],
                "words": api["words_meanings"],
                "reference": api["reference"],
                "categories": sorted(api["categories"]),
            }
        )
    return {
        "source": SOURCE_NAME,
        "source_url": SOURCE_URL,
        "language": "ar",
        "fetched_at": fetched_at,
        "count": len(hadiths),
        "category_count": len(categories),
        "categories": categories,
        "hadeeths": hadiths,
    }


def verify_dataset(dataset):
    """فحص ذاتي للملف النهائي (شغّال حتى بدون SQLite أو شبكة)."""
    categories = dataset["categories"]
    hadiths = dataset["hadeeths"]
    if dataset.get("count") != EXPECTED_HADITHS or len(hadiths) != EXPECTED_HADITHS:
        raise RuntimeError(f"عدد الأحاديث في الملف {len(hadiths)} != {EXPECTED_HADITHS}")
    if dataset.get("category_count") != EXPECTED_CATEGORIES or len(categories) != EXPECTED_CATEGORIES:
        raise RuntimeError(f"عدد التصنيفات في الملف {len(categories)} != {EXPECTED_CATEGORIES}")
    if dataset.get("source") != SOURCE_NAME:
        raise RuntimeError("اسم المصدر مفقود أو مختلف")

    cat_ids = {c["id"] for c in categories}
    if len(cat_ids) != len(categories):
        raise RuntimeError("معرّفات تصنيفات مكررة")
    children = {}
    for c in categories:
        if c["parent"] and c["parent"] not in cat_ids:
            raise RuntimeError(f"تصنيف {c['id']} له أب غير موجود {c['parent']}")
        children.setdefault(c["parent"], []).append(c["id"])
    if len(children.get(0, [])) != EXPECTED_ROOTS:
        raise RuntimeError(f"عدد الجذور {len(children.get(0, []))} != {EXPECTED_ROOTS}")
    seen = set()

    def walk(cid):
        if cid in seen:
            raise RuntimeError(f"دورة/تكرار في الشجرة عند {cid}")
        seen.add(cid)
        for ch in children.get(cid, []):
            walk(ch)

    for root in children.get(0, []):
        walk(root)
    if seen != cat_ids:
        raise RuntimeError("في تصنيفات غير واصلة من الجذور")

    hadith_ids = set()
    direct = {}
    uncategorized = []
    for h in hadiths:
        hid = h["id"]
        if not isinstance(hid, int) or hid in hadith_ids:
            raise RuntimeError(f"معرّف حديث غير صالح أو مكرر: {hid!r}")
        hadith_ids.add(hid)
        if len(set(h["categories"])) != len(h["categories"]):
            raise RuntimeError(f"تصنيفات مكررة داخل الحديث {hid}")
        for cid in h["categories"]:
            if cid not in cat_ids:
                raise RuntimeError(f"الحديث {hid} يشير لتصنيف غير موجود {cid}")
            direct.setdefault(cid, set()).add(hid)
        if not h["categories"]:
            uncategorized.append(hid)
        if not h["text"].strip():
            raise RuntimeError(f"الحديث {hid} بلا نص")
    if len(uncategorized) != EXPECTED_UNCATEGORIZED:
        raise RuntimeError(f"عدد الأحاديث غير المصنفة {len(uncategorized)} != {EXPECTED_UNCATEGORIZED}")

    memo = {}

    def collect(cid):
        if cid in memo:
            return memo[cid]
        bucket = set(direct.get(cid, set()))
        for ch in children.get(cid, []):
            bucket |= collect(ch)
        memo[cid] = bucket
        return bucket

    for c in categories:
        actual = len(collect(c["id"]))
        if actual != c["count"]:
            raise RuntimeError(
                f"عدد التصنيف {c['id']} ({c['title']}) في الملف {c['count']} != المحسوب من الشجرة {actual}"
            )

    by_id = {c["id"]: c for c in categories}
    if not (
        by_id.get(134, {}).get("title") == "الصلاة"
        and by_id.get(137, {}).get("title") == "الصيام"
        and by_id[134]["parent"] == 121
        and by_id[137]["parent"] == 121
        and by_id[121]["parent"] == 4
    ):
        raise RuntimeError("مواضع الصلاة والصيام تحت فقه العبادات غير صحيحة")

    empty = empty_field_counts(dataset["hadeeths"])
    return {
        "count": len(hadiths),
        "categories": len(categories),
        "roots": len(children.get(0, [])),
        "relations": sum(len(h["categories"]) for h in hadiths),
        "uncategorized": uncategorized,
        "empty": empty,
    }


def empty_field_counts(hadiths):
    def blank(value):
        return not (value or "").strip()

    return {
        "title": sum(1 for h in hadiths if blank(h["title"])),
        "text": sum(1 for h in hadiths if blank(h["text"])),
        "intro": sum(1 for h in hadiths if blank(h["intro"])),
        "attribution": sum(1 for h in hadiths if blank(h["attribution"])),
        "grade": sum(1 for h in hadiths if blank(h["grade"])),
        "explanation": sum(1 for h in hadiths if blank(h["explanation"])),
        "hints": sum(1 for h in hadiths if not h["hints"]),
        "words": sum(1 for h in hadiths if not h["words"]),
        "reference": sum(1 for h in hadiths if blank(h["reference"])),
        "categories": sum(1 for h in hadiths if not h["categories"]),
    }


def print_stats(dataset, stats, asset_bytes, sqlite_ctx=None, api_records=None):
    empty = stats["empty"]
    print("\n=== ملخص التحقق ===")
    print(f"المصدر: {dataset['source']} — {dataset['source_url']}")
    print(f"تاريخ الجلب: {dataset['fetched_at']}")
    print(f"عدد الأحاديث: {stats['count']:,}" + (f" (رد الـ API: {len(api_records):,})" if api_records else ""))
    print(f"عدد التصنيفات: {stats['categories']:,} · الجذور: {stats['roots']} · العلاقات: {stats['relations']:,}")
    print(f"أحاديث غير مصنّفة في المصدر ({len(stats['uncategorized'])}): {stats['uncategorized']}")
    if sqlite_ctx:
        by_id = {c["id"]: c for c in dataset["categories"]}
        print(
            "فقه العبادات (121) تحت الفقه وأصوله (4): "
            f"عدد أحاديثه {by_id[121]['count']} · "
            f"الصلاة (134): {by_id[134]['count']} · الصيام (137): {by_id[137]['count']}"
        )
    print("الحقول الفارغة لكل حقل:")
    print(f"  العنوان: {empty['title']} · النص: {empty['text']} · المقدمة: {empty['intro']}")
    print(f"  الدرجة: {empty['grade']} · التخريج: {empty['attribution']} · الشرح: {empty['explanation']}")
    print(f"  الفوائد: {empty['hints']} · معاني الكلمات: {empty['words']} · المراجع: {empty['reference']}")
    print(f"  التصنيفات: {empty['categories']}")
    print(f"حجم assets/hadeeth.json: {len(asset_bytes):,} بايت")
    print(f"SHA-256: {hashlib.sha256(asset_bytes).hexdigest()}")


def write_report(cache_dir, dataset, stats, asset_bytes):
    report = {
        "fetched_at": dataset["fetched_at"],
        "count": stats["count"],
        "categories": stats["categories"],
        "roots": stats["roots"],
        "relations": stats["relations"],
        "uncategorized": stats["uncategorized"],
        "empty_fields": stats["empty"],
        "asset_bytes": len(asset_bytes),
        "asset_sha256": hashlib.sha256(asset_bytes).hexdigest(),
    }
    cache_dir.mkdir(parents=True, exist_ok=True)
    (cache_dir / "report.json").write_text(
        json.dumps(report, ensure_ascii=False, indent=2), encoding="utf-8"
    )


def run(args):
    global _verbose
    _verbose = not args.quiet
    cache_dir = Path(args.cache_dir) if args.cache_dir else Path(tempfile.gettempdir()) / "mishkat_hadeeth_build"
    cache_dir.mkdir(parents=True, exist_ok=True)

    if args.verify_only:
        if not OUT.is_file():
            raise RuntimeError(f"الملف غير موجود: {OUT}")
        dataset = json.loads(OUT.read_text(encoding="utf-8"))
        stats = verify_dataset(dataset)
        asset_bytes = OUT.read_bytes()
        print_stats(dataset, stats, asset_bytes)
        return

    if not args.offline:
        fetched_at = args.fetched_at or datetime.now().strftime("%Y-%m-%d")
        sqlite_path = ensure_sqlite(
            cache_dir,
            sqlite_db=args.sqlite_db,
            refresh=args.refresh,
            offline=False,
        )
        sqlite_ctx = load_sqlite(sqlite_path)
        verify_with_sqlite(sqlite_ctx)
        log(
            f"SQLite سليم: {len(sqlite_ctx['hadeeths']):,} حديثًا · "
            f"{len(sqlite_ctx['categories'])} تصنيفًا · "
            f"{sum(len(v) for v in sqlite_ctx['relations'].values()):,} علاقة"
        )
        api_categories = fetch_api_categories(args.delay, offline=False)
        compare_categories(api_categories, sqlite_ctx["categories"])
        ids = [row["id"] for row in sqlite_ctx["hadeeths"]]
        api_records = fetch_all_hadeeths(
            ids,
            cache_dir,
            batch_size=args.batch_size,
            delay=args.delay,
            refresh=args.refresh,
        )
        if set(api_records) != {str(i) for i in ids}:
            raise RuntimeError("رد الـ API لا يغطي كل المعرّفات")
        (
            intro_count,
            non_prefix_intro,
            empty_word_entries,
            known_diffs,
        ) = compare_records(sqlite_ctx["hadeeths"], sqlite_ctx["relations"], api_records)
        dataset = build_dataset(
            api_categories,
            api_records,
            sqlite_ctx["hadeeths"],
            sqlite_ctx["relations"],
            fetched_at,
        )
        stats = verify_dataset(dataset)
        if stats["empty"]["hints"] != EXPECTED_EMPTY_HINTS:
            raise RuntimeError(f"عدد الأحاديث بلا فوائد تغيّر: {stats['empty']['hints']}")
        if stats["empty"]["words"] != EXPECTED_EMPTY_WORDS:
            raise RuntimeError(f"عدد الأحاديث بلا معاني كلمات تغيّر: {stats['empty']['words']}")
        if stats["empty"]["reference"] != EXPECTED_EMPTY_REFERENCES:
            raise RuntimeError(f"عدد الأحاديث بلا مراجع تغيّر: {stats['empty']['reference']}")
    else:
        # وضع عدم الشبكة: نعتمد على SQLite ونقطة الحفظ الكاملة المخزّنة.
        sqlite_path = ensure_sqlite(cache_dir, sqlite_db=args.sqlite_db, offline=True)
        sqlite_ctx = load_sqlite(sqlite_path)
        verify_with_sqlite(sqlite_ctx)
        api_records = _load_checkpoint(cache_dir / "api_hadeeths.jsonl")
        ids = [row["id"] for row in sqlite_ctx["hadeeths"]]
        if set(api_records) != {str(i) for i in ids}:
            raise RuntimeError("نقطة الحفظ مش كاملة — محتاج اتصال بالشبكة لإكمال الجلب.")
        compare_records(sqlite_ctx["hadeeths"], sqlite_ctx["relations"], api_records)
        categories = [
            {
                "id": c["id"],
                "title": c["title"],
                "count": c["count"],
                "parent": c["parent"],
            }
            for c in sqlite_ctx["categories"]
        ]
        dataset = build_dataset(
            categories,
            api_records,
            sqlite_ctx["hadeeths"],
            sqlite_ctx["relations"],
            args.fetched_at or datetime.now().strftime("%Y-%m-%d"),
        )
        stats = verify_dataset(dataset)

    # كتابة ذرّية: ملف مؤقت في نفس المجلد ثم استبدال.
    raw = json.dumps(dataset, ensure_ascii=False, separators=(",", ":")).encode("utf-8")
    OUT.parent.mkdir(parents=True, exist_ok=True)
    temp_out = OUT.with_suffix(".json.tmp")
    temp_out.write_bytes(raw)
    os.replace(temp_out, OUT)
    log(f"\nتمت كتابة {OUT} ({len(raw):,} بايت)")

    # نعيد قراءة الملف فعليًا ونتحقق منه بعد الكتابة.
    reread = json.loads(OUT.read_text(encoding="utf-8"))
    stats = verify_dataset(reread)
    written = OUT.read_bytes()
    print_stats(reread, stats, written, sqlite_ctx=sqlite_ctx, api_records=api_records)
    write_report(cache_dir, reread, stats, written)


def parse_args(argv):
    parser = argparse.ArgumentParser(
        description="بناء بيانات الأحاديث النبوية من HadeethEnc.com الرسمي"
    )
    parser.add_argument("--verify-only", action="store_true", help="فحص assets/hadeeth.json فقط")
    parser.add_argument("--refresh", action="store_true", help="تجاهل كاش SQLite ونقطة الحفظ")
    parser.add_argument("--offline", action="store_true", help="استخدم الكاش ونقطة الحفظ بدون شبكة")
    parser.add_argument("--cache-dir", default="", help="مجلد الكاش (افتراضيًا مجلد مؤقت)")
    parser.add_argument("--sqlite-db", default="", help="مسار ar.sqlite محلي جاهز بدل التنزيل")
    parser.add_argument("--batch-size", type=int, default=40, help="عدد الأحاديث في كل طلب (افتراضي 40)")
    parser.add_argument("--delay", type=float, default=0.4, help="فاصل الثواني بين طلبات الـ API (افتراضي 0.4)")
    parser.add_argument("--fetched-at", default="", help="تاريخ الجلب YYYY-MM-DD (افتراضيًا اليوم)")
    parser.add_argument("--quiet", action="store_true", help="تقليل السجلات")
    return parser.parse_args(argv)


if __name__ == "__main__":
    try:
        sys.stdout.reconfigure(encoding="utf-8")
        sys.stderr.reconfigure(encoding="utf-8")
    except Exception:
        pass
    try:
        run(parse_args(sys.argv[1:]))
    except Exception as exc:
        print(f"\nفشل البناء: {exc}", file=sys.stderr)
        sys.exit(1)
