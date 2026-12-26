import 'dart:convert';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show rootBundle;

import 'quran.dart';

/// ذكر/دعاء من «حصن المسلم» — بدون تخريج تفصيلي بعد (قيد المراجعة البشرية).
class HisnItem {
  final String id;
  final String text;
  final int count;

  const HisnItem({required this.id, required this.text, required this.count});
}

/// باب من أبواب «حصن المسلم».
class HisnCategory {
  final String name;
  final List<HisnItem> items;

  const HisnCategory({required this.name, required this.items});
}

class HisnData {
  final String source;
  final String via;
  final String review;
  final List<HisnCategory> categories;

  /// كاش النصوص المطبّعة للبحث — بيتبني مرة واحدة وقت التحميل عشان
  /// البحث ما يطبّعش كل الأذكار مع كل حرف. فاضي لو البيانات اتبنت يدويًا
  /// (اختبارات) وساعتها البحث بيطبّع عند الحاجة.
  final List<String> normalizedNames;
  final List<List<String>> normalizedTexts;

  const HisnData({
    required this.source,
    required this.via,
    required this.review,
    required this.categories,
    this.normalizedNames = const [],
    this.normalizedTexts = const [],
  });

  int get itemCount =>
      categories.fold<int>(0, (sum, c) => sum + c.items.length);

  bool get _hasCache =>
      normalizedNames.length == categories.length &&
      normalizedTexts.length == categories.length;

  /// فهارس الأبواب المطابقة لبحث (اسم الباب أو أي ذكر فيه) — نفس نتائج
  /// المسح القديم، لكن ضد الكاش المطبّع.
  List<int> searchCategories(String query) {
    final q = Quran.normalizeArabic(query.trim());
    if (q.isEmpty) return [for (var i = 0; i < categories.length; i++) i];
    final cached = _hasCache;
    final out = <int>[];
    for (var i = 0; i < categories.length; i++) {
      final name = cached
          ? normalizedNames[i]
          : Quran.normalizeArabic(categories[i].name);
      if (name.contains(q)) {
        out.add(i);
        continue;
      }
      final texts = cached
          ? normalizedTexts[i]
          : [
              for (final item in categories[i].items)
                Quran.normalizeArabic(item.text),
            ];
      if (texts.any((t) => t.contains(q))) out.add(i);
    }
    return out;
  }
}

/// يفكّ ترميز الملف ويبني الأبواب وكاش البحث داخل isolate منفصل
/// (بعيد عن خيط الواجهة) — الملف كبير والتحليل على الخيط الرئيسي بيجمّد
/// أول فتح للقسم.
HisnData _parseHisnJson(String raw) {
  final map = json.decode(raw) as Map<String, dynamic>;
  final cats = <HisnCategory>[];
  for (final c in (map['categories'] as List<dynamic>? ?? const [])) {
    final cm = c as Map<String, dynamic>;
    final items = <HisnItem>[];
    for (final i in (cm['items'] as List<dynamic>? ?? const [])) {
      final im = i as Map<String, dynamic>;
      final text = (im['text'] as String? ?? '').trim();
      if (text.isEmpty) continue;
      items.add(
        HisnItem(
          id: im['id'] as String? ?? '',
          text: text,
          count: (im['count'] as num?)?.toInt() ?? 1,
        ),
      );
    }
    if (items.isEmpty) continue;
    cats.add(
      HisnCategory(name: cm['name'] as String? ?? '', items: items),
    );
  }

  return HisnData(
    source: map['source'] as String? ?? 'حصن المسلم',
    via: map['via'] as String? ?? '',
    review: map['review'] as String? ?? '',
    categories: cats,
    normalizedNames: [
      for (final c in cats) Quran.normalizeArabic(c.name),
    ],
    normalizedTexts: [
      for (final c in cats)
        [for (final item in c.items) Quran.normalizeArabic(item.text)],
    ],
  );
}

/// تحميل بيانات «حصن المسلم» المضمّنة (assets/hisn.json) مرة واحدة.
class Hisn {
  static HisnData? _cache;
  static Future<HisnData>? _inFlight;

  static Future<HisnData> load() async {
    final cached = _cache;
    if (cached != null) return cached;
    final pending = _inFlight;
    if (pending != null) return pending;
    final future = _loadOnce();
    _inFlight = future;
    return future;
  }

  static Future<HisnData> _loadOnce() async {
    try {
      final raw = await rootBundle.loadString('assets/hisn.json');
      final parsed = await compute(
        _parseHisnJson,
        raw,
        debugLabel: 'hisn-parse',
      );
      _cache = parsed;
      return parsed;
    } finally {
      _inFlight = null;
    }
  }

  /// تصفير الكاش — للاختبارات فقط.
  static void debugReset() {
    _cache = null;
    _inFlight = null;
  }
}