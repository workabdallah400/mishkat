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

  /// إرجاع فهرس أول آية تطابق السورة ورقم الآية (١-based).
  int? indexOf(int surah, {int ayah = 1}) {
    for (var i = 0; i < ayat.length; i++) {
      final item = ayat[i];
      if (item.surah == surah && item.ayah == ayah) return i;
    }
    for (var i = 0; i < ayat.length; i++) {
      if (ayat[i].surah == surah) return i;
    }
    return null;
  }

  /// عدد الآيات في سورة معيّنة.
  int surahLength(int surah) {
    var count = 0;
    for (final item in ayat) {
      if (item.surah == surah) count++;
    }
    return count;
  }

  /// جميع آيات سورة معيّنة بالترتيب مع فهرسها العام في المصحف.
  List<({int index, QuranAyah ayah})> surahAyat(int surah) {
    final out = <({int index, QuranAyah ayah})>[];
    for (var i = 0; i < ayat.length; i++) {
      if (ayat[i].surah == surah) {
        out.add((index: i, ayah: ayat[i]));
      }
    }
    return out;
  }

  /// بحث فوري في النص القرآني وأسماء السور بدون حساسية للتشكيل أو الهمزات.
  List<({int index, QuranAyah ayah})> search(String query, {int limit = 25}) {
    final q = _normalizeArabic(query);
    if (q.isEmpty) return const [];
    final out = <({int index, QuranAyah ayah})>[];
    for (var i = 0; i < ayat.length; i++) {
      final item = ayat[i];
      if (_normalizeArabic(item.text).contains(q) ||
          _normalizeArabic(item.surahName).contains(q)) {
        out.add((index: i, ayah: item));
        if (out.length >= limit) break;
      }
    }
    return out;
  }

  static String _normalizeArabic(String input) {
    final buf = StringBuffer();
    for (final rune in input.trim().runes) {
      // إزالة التشكيل وعلامات الوقف (064B..065F, 0670, 06D6..06ED).
      if ((rune >= 0x064B && rune <= 0x065F) ||
          rune == 0x0670 ||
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
