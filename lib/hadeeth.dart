import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show rootBundle;

import 'quran.dart';

/// كلمة معنى من حديث: الكلمة وشرحها كما وردا في المصدر.
class HadeethWord {
  final String word;
  final String meaning;

  const HadeethWord({required this.word, required this.meaning});
}

/// تصنيف من شجرة تصنيفات الموسوعة (عنوان + عدد الأحاديث في شجرته + الأب).
class HadeethCategory {
  final int id;
  final String title;
  final int count;
  final int parentId;

  const HadeethCategory({
    required this.id,
    required this.title,
    required this.count,
    required this.parentId,
  });
}

/// حديث نبوي كامل بكل حقوله من موسوعة الأحاديث النبوية HadeethEnc.com.
class HadeethEntry {
  final int id;
  final String title;

  /// النص الكامل كما ورد (يشمل [intro] إن وُجدت).
  final String text;

  /// مقدمة الحديث (الإسناد/التمهيد) إن وُجدت؛ بادئة حرفية من [text].
  final String intro;
  final String attribution;
  final String grade;
  final String explanation;
  final List<String> hints;
  final List<HadeethWord> words;
  final String reference;
  final List<int> categories;

  const HadeethEntry({
    required this.id,
    required this.title,
    required this.text,
    required this.intro,
    required this.attribution,
    required this.grade,
    required this.explanation,
    required this.hints,
    required this.words,
    required this.reference,
    required this.categories,
  });

  /// هل المقدمة بادئة فعلية للنص؟ (لو مش موجودة أو مش بادئة نعرض النص كامل).
  bool get hasIntro => intro.trim().isNotEmpty && text.startsWith(intro);

  /// متن الحديث بعد المقدمة (للنص الكامل استخدم [text]).
  String get body => hasIntro ? text.substring(intro.length).trimLeft() : text;
}

/// نص المشاركة/النسخ: العنوان + النص الكامل + الدرجة والتخريج + نسبة المصدر.
String hadithShareText(HadeethEntry entry) {
  final lines = <String>[entry.title.trim()];
  lines.add(entry.text.trim());
  lines.add('الدرجة: ${entry.grade.trim()}');
  lines.add('التخريج: ${entry.attribution.trim()}');
  lines.add('المصدر: موسوعة الأحاديث النبوية HadeethEnc.com');
  return lines.join('\n\n');
}

/// بيانات قسم «الأحاديث النبوية»: التصنيفات + الأحاديث + فهارس محسوبة مرة واحدة.
class HadeethData {
  final String source;
  final String sourceUrl;
  final String language;
  final String fetchedAt;
  final List<HadeethCategory> categories;
  final List<HadeethEntry> hadeeths;

  /// النصوص المطبّعة للبحث (العنوان + النص + الشرح) — كاش يُبنى مرة واحدة.
  final List<String> normalizedSearch;

  final Map<int, HadeethCategory> categoryById;
  final Map<int, int> categoryIndexById;
  final Map<int, int> hadeethIndexById;
  final Map<int, List<int>> childCategoryIds;
  final List<int> rootCategoryIds;

  /// عدد الأحاديث اللي مالهاش تصنيف في المصدر (تظهر في «كل الأحاديث» والبحث).
  final int uncategorizedCount;

  /// لكل تصنيف (بنفس ترتيب [categories]): فهارس الأحاديث في شجرته الفرعية
  /// شاملة الفرعيات بلا تكرار، بترتيب المصدر.
  final List<List<int>> categoryHadeeths;

  HadeethData._({
    required this.source,
    required this.sourceUrl,
    required this.language,
    required this.fetchedAt,
    required this.categories,
    required this.hadeeths,
    required this.normalizedSearch,
    required this.categoryById,
    required this.categoryIndexById,
    required this.hadeethIndexById,
    required this.childCategoryIds,
    required this.rootCategoryIds,
    required this.uncategorizedCount,
    required this.categoryHadeeths,
  });

  int get count => hadeeths.length;

  int get categoryCount => categories.length;

  /// بناء البيانات من خريطة JSON (تُستدعى داخل isolate عند التحميل).
  factory HadeethData.fromMap(Map<String, dynamic> map) {
    final categories = <HadeethCategory>[];
    for (final raw in (map['categories'] as List<dynamic>? ?? const [])) {
      final m = raw as Map<String, dynamic>;
      categories.add(
        HadeethCategory(
          id: (m['id'] as num).toInt(),
          title: _text(m['title']),
          count: (m['count'] as num?)?.toInt() ?? 0,
          parentId: (m['parent'] as num?)?.toInt() ?? 0,
        ),
      );
    }

    final hadeeths = <HadeethEntry>[];
    final normalized = <String>[];
    for (final raw in (map['hadeeths'] as List<dynamic>? ?? const [])) {
      final m = raw as Map<String, dynamic>;
      final hints = <String>[
        for (final h in (m['hints'] as List<dynamic>? ?? const []))
          if (h is String) h,
      ];
      final words = <HadeethWord>[];
      for (final w in (m['words'] as List<dynamic>? ?? const [])) {
        if (w is! Map) continue;
        final word = _text(w['word']);
        final meaning = _text(w['meaning']);
        if (word.isEmpty && meaning.isEmpty) continue;
        words.add(HadeethWord(word: word, meaning: meaning));
      }
      final cats = <int>[
        for (final c in (m['categories'] as List<dynamic>? ?? const []))
          if (c is num) c.toInt(),
      ];
      final entry = HadeethEntry(
        id: (m['id'] as num).toInt(),
        title: _text(m['title']),
        text: _text(m['text']),
        intro: _text(m['intro']),
        attribution: _text(m['attribution']),
        grade: _text(m['grade']),
        explanation: _text(m['explanation']),
        hints: List<String>.unmodifiable(hints),
        words: List<HadeethWord>.unmodifiable(words),
        reference: _text(m['reference']),
        categories: List<int>.unmodifiable(cats),
      );
      hadeeths.add(entry);
      normalized.add(
        Quran.normalizeArabic(
          '${entry.title}\n${entry.text}\n${entry.explanation}',
        ),
      );
    }

    final categoryById = <int, HadeethCategory>{};
    final categoryIndexById = <int, int>{};
    final childCategoryIds = <int, List<int>>{};
    for (var i = 0; i < categories.length; i++) {
      final c = categories[i];
      categoryById[c.id] = c;
      categoryIndexById[c.id] = i;
      childCategoryIds.putIfAbsent(c.parentId, () => <int>[]).add(c.id);
    }
    final roots = List<int>.unmodifiable(
      childCategoryIds[0] ?? const <int>[],
    );

    final hadeesIndexById = <int, int>{
      for (var i = 0; i < hadeeths.length; i++) hadeeths[i].id: i,
    };

    // الأحاديث المباشرة لكل تصنيف ثم دمج الشجرة الفرعية بلا تكرار.
    final direct = <int, List<int>>{};
    for (var i = 0; i < hadeeths.length; i++) {
      for (final cid in hadeeths[i].categories) {
        direct.putIfAbsent(cid, () => <int>[]).add(i);
      }
    }
    final subtree = <int, List<int>>{};
    final visiting = <int>{};
    List<int> collect(int cid) {
      final cached = subtree[cid];
      if (cached != null) return cached;
      if (!visiting.add(cid)) {
        throw const FormatException('دورة في شجرة تصنيفات الأحاديث');
      }
      final bucket = <int>{...?direct[cid]};
      for (final child in childCategoryIds[cid] ?? const <int>[]) {
        bucket.addAll(collect(child));
      }
      visiting.remove(cid);
      final list = bucket.toList()..sort();
      subtree[cid] = list;
      return list;
    }

    for (final c in categories) {
      collect(c.id);
    }
    final perCategory = List<List<int>>.unmodifiable([
      for (final c in categories)
        List<int>.unmodifiable(subtree[c.id] ?? const <int>[]),
    ]);

    return HadeethData._(
      source: _text(map['source']).isEmpty
          ? 'موسوعة الأحاديث النبوية HadeethEnc.com'
          : _text(map['source']),
      sourceUrl: _text(map['source_url']),
      language: _text(map['language']),
      fetchedAt: _text(map['fetched_at']),
      categories: List<HadeethCategory>.unmodifiable(categories),
      hadeeths: List<HadeethEntry>.unmodifiable(hadeeths),
      normalizedSearch: List<String>.unmodifiable(normalized),
      categoryById: Map<int, HadeethCategory>.unmodifiable(categoryById),
      categoryIndexById: Map<int, int>.unmodifiable(categoryIndexById),
      hadeethIndexById: Map<int, int>.unmodifiable(hadeesIndexById),
      childCategoryIds: Map<int, List<int>>.unmodifiable({
        for (final e in childCategoryIds.entries)
          e.key: List<int>.unmodifiable(e.value),
      }),
      rootCategoryIds: roots,
      uncategorizedCount: hadeeths.where((h) => h.categories.isEmpty).length,
      categoryHadeeths: perCategory,
    );
  }

  static String _text(Object? value) =>
      value is String ? value : (value == null ? '' : '$value');

  /// بحث في العنوان والنص والشرح بتطبيع عربي ضد الكاش الجاهز.
  List<int> search(String query, {int limit = 0}) {
    final q = Quran.normalizeArabic(query.trim());
    if (q.isEmpty) return const [];
    final cached = normalizedSearch.length == hadeeths.length;
    final out = <int>[];
    for (var i = 0; i < hadeeths.length; i++) {
      final haystack = cached
          ? normalizedSearch[i]
          : Quran.normalizeArabic(
              '${hadeeths[i].title}\n${hadeeths[i].text}\n${hadeeths[i].explanation}',
            );
      if (haystack.contains(q)) {
        out.add(i);
        if (limit > 0 && out.length >= limit) break;
      }
    }
    return out;
  }

  /// فهارس أحاديث تصنيف ما شاملة الفرعيات بلا تكرار (null لو التصنيف غير موجود).
  List<int>? hadeethIndicesInCategory(int categoryId) {
    final idx = categoryIndexById[categoryId];
    if (idx == null) return null;
    return categoryHadeeths[idx];
  }

  /// الفرعيات المباشرة لتصنيف (فاضية للتصنيفات الورقية).
  List<int> childrenOf(int categoryId) =>
      childCategoryIds[categoryId] ?? const <int>[];

  /// المسار من الجذر للتصنيف (شامل الطرفين) — للفتح من شاشة الحديث وبناء المسار.
  List<int> pathToCategory(int categoryId) {
    final path = <int>[];
    int? current = categoryId;
    final guard = <int>{};
    while (current != null &&
        current != 0 &&
        categoryById.containsKey(current)) {
      if (!guard.add(current)) break;
      path.add(current);
      final parent = categoryById[current]!.parentId;
      current = parent == 0 ? null : parent;
    }
    return path.reversed.toList(growable: false);
  }
}

final Uint8List _emptyBytes = Uint8List(0);

/// يفكّ ترميز الملف ويبني الفهارس داخل isolate منفصل (بعيد عن خيط الواجهة).
HadeethData _parseHadeethBytes(Uint8List bytes) {
  final raw = utf8.decode(bytes);
  final map = json.decode(raw) as Map<String, dynamic>;
  return HadeethData.fromMap(map);
}

/// التحميل الكسول لبيانات الأحاديث: مرة واحدة، وعند أول فتح للقسم فقط.
class Hadeeth {
  static HadeethData? _cache;
  static Future<HadeethData>? _inFlight;

  /// هل البيانات اتحمّلت بالفعل؟ (لاختبار إن التحميل كسول فعلًا)
  static bool get isLoaded => _cache != null;

  /// آخر بيانات محمّلة (أو null قبل أول فتح للقسم).
  static HadeethData? get loaded => _cache;

  static Future<HadeethData> load({String asset = 'assets/hadeeth.json'}) {
    final cached = _cache;
    if (cached != null) return Future.value(cached);
    final pending = _inFlight;
    if (pending != null) return pending;
    final future = _loadOnce(asset);
    _inFlight = future;
    return future;
  }

  static Future<HadeethData> _loadOnce(String asset) async {
    try {
      final data = await rootBundle.load(asset);
      final bytes = data.buffer.asUint8List(
        data.offsetInBytes,
        data.lengthInBytes,
      );
      final parsed = await compute(
        _parseHadeethBytes,
        bytes.isEmpty ? _emptyBytes : bytes,
        debugLabel: 'hadeeth-parse',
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
