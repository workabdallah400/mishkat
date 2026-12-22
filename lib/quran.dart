import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

import 'data.dart';
import 'theme.dart';

/// آية من المصحف الكامل (رسم عثماني — مشروع Tanzil، CC BY 3.0).
class QuranAyah {
  final int surah;
  final int ayah;
  final String text;
  final String surahName;

  const QuranAyah({
    required this.surah,
    required this.ayah,
    required this.text,
    required this.surahName,
  });

  String get reference => '$surahName · ${arabicDigits('$ayah')}';

  Ayah toAyah() => Ayah(text: text, surah: surahName, reference: reference);
}

/// المصحف الكامل: ٦٢٣٦ آية / ١١٤ سورة، محمَّل من `assets/quran.json`.
class Quran {
  final List<QuranAyah> ayat;
  final List<String> surahNames;

  const Quran(this.ayat, this.surahNames);

  int get length => ayat.length;

  QuranAyah at(int index) => ayat[index % ayat.length];

  /// فهرس مبني مرة واحدة لكل نسخة مصحف: نصوص مطبّعة للبحث وبدايات/
  /// أطوال السور — عشان البحث ما يطبّعش ٦٢٣٦ آية مع كل حرف يتكتب.
  /// Expando بيحافظ على const constructor وبيحرّر الفهرس مع النسخة.
  static final Expando<_QuranIndex> _indexes = Expando<_QuranIndex>();

  _QuranIndex get _index => _indexes[this] ??= _QuranIndex.build(this);

  /// أسماء السور مطبّعة (للبحث بالاسم من غير إعادة تطبيع كل مرة).
  List<String> get normalizedSurahNames => _index.normalizedSurahNames;

  /// إرجاع فهرس أول آية تطابق السورة ورقم الآية (١-based).
  int? indexOf(int surah, {int ayah = 1}) {
    final start = _index.surahStart[surah];
    if (start == null) return null;
    final len = _index.surahLengths[surah] ?? 0;
    if (ayah >= 1 && ayah <= len) {
      // الآيات مرتّبة داخل السورة؛ بنتحقق قبل ما نرجّع حساب مباشر.
      final candidate = start + ayah - 1;
      if (candidate < ayat.length &&
          ayat[candidate].surah == surah &&
          ayat[candidate].ayah == ayah) {
        return candidate;
      }
      for (var i = start; i < start + len && i < ayat.length; i++) {
        if (ayat[i].ayah == ayah) return i;
      }
    }
    return start;
  }

  /// عدد الآيات في سورة معيّنة.
  int surahLength(int surah) => _index.surahLengths[surah] ?? 0;

  /// جميع آيات سورة معيّنة بالترتيب مع فهرسها العام في المصحف.
  List<({int index, QuranAyah ayah})> surahAyat(int surah) {
    final start = _index.surahStart[surah];
    if (start == null) return const [];
    final len = _index.surahLengths[surah] ?? 0;
    return [
      for (var i = start; i < start + len && i < ayat.length; i++)
        if (ayat[i].surah == surah) (index: i, ayah: ayat[i]),
    ];
  }

  /// بحث فوري في النص القرآني وأسماء السور بدون حساسية للتشكيل أو الهمزات.
  /// بيقارن ضد النصوص المطبّعة المخزّنة في الفهرس — نفس النتائج والترتيب
  /// زي المسح الخطي القديم، من غير تطبيع متكرر.
  List<({int index, QuranAyah ayah})> search(String query, {int limit = 25}) {
    final q = normalizeArabic(query);
    if (q.isEmpty) return const [];
    final index = _index;
    final out = <({int index, QuranAyah ayah})>[];
    for (var i = 0; i < ayat.length; i++) {
      if (index.normalizedTexts[i].contains(q) ||
          index.normalizedNames[i].contains(q)) {
        out.add((index: i, ayah: ayat[i]));
        if (out.length >= limit) break;
      }
    }
    return out;
  }

  /// تطبيع عربي موحّد للبحث: إزالة التشكيل والتطويل وعلامات الوقف،
  /// وتوحيد الهمزات والألفات والتاء المربوطة والياء. مستخدم في بحث
  /// المصحف والسور والمساجد وحصن المسلم.
  static String normalizeArabic(String input) {
    final buf = StringBuffer();
    for (final rune in input.trim().runes) {
      // إزالة التشكيل وعلامات الوقف (064B..065F, 0670, 06D6..06ED)
      // والتطويل (0640).
      if ((rune >= 0x064B && rune <= 0x065F) ||
          rune == 0x0670 ||
          rune == 0x0640 ||
          (rune >= 0x06D6 && rune <= 0x06ED)) {
        continue;
      }
      switch (rune) {
        case 0x0623: // أ
        case 0x0625: // إ
        case 0x0622: // آ
        case 0x0671: // ٱ
          buf.writeCharCode(0x0627); // ا
          break;
        case 0x0629: // ة
          buf.writeCharCode(0x0647); // ه
          break;
        case 0x0649: // ى
          buf.writeCharCode(0x064A); // ي
          break;
        case 0x0624: // ؤ
          buf.writeCharCode(0x0648); // و
          break;
        case 0x0626: // ئ
          buf.writeCharCode(0x064A); // ي
          break;
        default:
          buf.writeCharCode(rune);
      }
    }
    return buf.toString();
  }

  static Future<Quran> load({String asset = 'assets/quran.json'}) async {
    final raw = await rootBundle.loadString(asset);
    final map = json.decode(raw) as Map<String, dynamic>;
    final names = (map['surahs'] as List)
        .map((e) => (e as Map)['name'] as String)
        .toList(growable: false);
    final ayat = (map['ayat'] as List)
        .map((e) {
          final m = e as Map;
          final s = m['s'] as int;
          return QuranAyah(
            surah: s,
            ayah: m['a'] as int,
            text: m['t'] as String,
            surahName: names[s - 1],
          );
        })
        .toList(growable: false);
    return Quran(ayat, names);
  }
}

/// فهرس بحث/سور مبني مرة واحدة من بيانات المصحف.
class _QuranIndex {
  final List<String> normalizedTexts;
  final List<String> normalizedNames;
  final List<String> normalizedSurahNames;
  final Map<int, int> surahStart;
  final Map<int, int> surahLengths;

  const _QuranIndex({
    required this.normalizedTexts,
    required this.normalizedNames,
    required this.normalizedSurahNames,
    required this.surahStart,
    required this.surahLengths,
  });

  factory _QuranIndex.build(Quran quran) {
    final texts = <String>[];
    final names = <String>[];
    final start = <int, int>{};
    final lengths = <int, int>{};
    // اسم السورة بيتكرر مع كل آية — نطبّعه مرة واحدة لكل سورة.
    final nameCache = <String, String>{};
    for (var i = 0; i < quran.ayat.length; i++) {
      final item = quran.ayat[i];
      texts.add(Quran.normalizeArabic(item.text));
      names.add(
        nameCache.putIfAbsent(
          item.surahName,
          () => Quran.normalizeArabic(item.surahName),
        ),
      );
      start.putIfAbsent(item.surah, () => i);
      lengths[item.surah] = (lengths[item.surah] ?? 0) + 1;
    }
    return _QuranIndex(
      normalizedTexts: texts,
      normalizedNames: names,
      normalizedSurahNames: [
        for (final name in quran.surahNames) Quran.normalizeArabic(name),
      ],
      surahStart: start,
      surahLengths: lengths,
    );
  }
}
