"""يبني assets/hisn.json من بيانات open-azkar (حصن المسلم) — CC0.

الاستخدام:
    python -I tools/build_hisn.py <1_athkar.json> assets/hisn.json

التنظيف: NFKC (يحوّل الحروف بأشكال العرض العربية لأحرف قياسية)،
حذف التطويل (U+0640)، وتوحيد المسافات. النص والتشكيل كما هما.
"""

import json
import re
import sys
import unicodedata

TATWEEL = "ـ"
SPACES = re.compile(r"[ \t ]+")


def clean(text: str) -> str:
    text = unicodedata.normalize("NFKC", text)
    text = text.replace(TATWEEL, "")
    text = SPACES.sub(" ", text)
    return text.strip()


def main(src: str, dst: str) -> None:
    with open(src, encoding="utf-8") as f:
        data = json.load(f)

    categories = []
    total = 0
    for name, items in data.items():
        name = clean(name)
        out_items = []
        for item in items:
            text = clean(item.get("text", ""))
            if not text:
                continue
            count = item.get("counter", 1)
            try:
                count = int(count)
            except (TypeError, ValueError):
                count = 1
            out_items.append(
                {
                    "id": item.get("id", ""),
                    "text": text,
                    "count": max(1, count),
                }
            )
        if not out_items:
            continue
        total += len(out_items)
        categories.append({"name": name, "items": out_items})

    payload = {
        "source": "حصن المسلم — سعيد بن علي بن وهف القحطاني",
        "via": "open-azkar (CC0) — https://github.com/ModatherAli/open-azkar",
        "review": "التخريج التفصيلي لكل ذكر قيد المراجعة البشرية.",
        "categories": categories,
    }
    with open(dst, "w", encoding="utf-8") as f:
        json.dump(payload, f, ensure_ascii=False, separators=(",", ":"))

    print(f"categories={len(categories)} items={total} bytes={len(json.dumps(payload, ensure_ascii=False))}")


if __name__ == "__main__":
    main(sys.argv[1], sys.argv[2])