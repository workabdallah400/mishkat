import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/hisn.dart';
import 'package:mishkat/quran.dart';
import 'package:mishkat/widgets/glass.dart';

void main() {
  group('صيغ العدّ العربية', () {
    test('الدقائق: مفرد ومثنى وجمع وتمييز', () {
      expect(arabicMinutes(1), 'دقيقة');
      expect(arabicMinutes(2), 'دقيقتين');
      expect(arabicMinutes(5), '٥ دقائق');
      expect(arabicMinutes(10), '١٠ دقائق');
      expect(arabicMinutes(15), '١٥ دقيقة');
      expect(arabicMinutes(60), '٦٠ دقيقة');
    });

    test('الأيام والآيات والأذكار والأبواب', () {
      expect(arabicDays(7), '٧ أيام');
      expect(arabicDays(30), '٣٠ يومًا');
      expect(arabicDays(1), 'يوم');
      expect(arabicDays(2), 'يومين');
      expect(arabicAyat(5), '٥ آيات');
      expect(arabicAyat(286), '٢٨٦ آية');
      expect(arabicAdhkar(3), '٣ أذكار');
      expect(arabicAdhkar(290), '٢٩٠ ذكرًا');
      expect(arabicChapters(133), '١٣٣ بابًا');
    });
  });

  group('بحث القرآن بالكاش', () {
    final quran = Quran(
      const [
        QuranAyah(surah: 1, ayah: 1, text: 'بِسْمِ اللَّهِ الرَّحْمَٰنِ', surahName: 'الفاتحة'),
        QuranAyah(surah: 1, ayah: 2, text: 'الْحَمْدُ لِلَّهِ رَبِّ الْعَالَمِينَ', surahName: 'الفاتحة'),
        QuranAyah(surah: 2, ayah: 1, text: 'الم', surahName: 'البقرة'),
        QuranAyah(surah: 2, ayah: 2, text: 'ذَٰلِكَ الْكِتَابُ لَا رَيْبَ فِيهِ', surahName: 'البقرة'),
      ],
      const ['الفاتحة', 'البقرة'],
    );

    test('نفس نتائج البحث من غير تشكيل أو همزات', () {
      expect(quran.search('الرحمن').map((r) => r.index), [0]);
      expect(quran.search('الحمد').map((r) => r.index), [1]);
      // اسم السورة بيطابق كل آياتها.
      expect(quran.search('البقره').map((r) => r.index), [2, 3]);
      expect(quran.search(''), isEmpty);
      expect(quran.search('غير موجود'), isEmpty);
    });

    test('حد النتائج وفهارس السور', () {
      expect(quran.search('ال', limit: 2).length, 2);
      expect(quran.surahLength(1), 2);
      expect(quran.surahLength(2), 2);
      expect(quran.surahLength(114), 0);
      expect(quran.indexOf(2, ayah: 2), 3);
      expect(quran.indexOf(2, ayah: 99), 2);
      expect(quran.indexOf(114), isNull);
      expect(quran.surahAyat(2).map((e) => e.index), [2, 3]);
      expect(quran.normalizedSurahNames, ['الفاتحه', 'البقره']);
    });
  });

  group('بحث حصن المسلم بالكاش', () {
    HisnData build({required bool cached}) {
      const categories = [
        HisnCategory(
          name: 'أذكار الصباح',
          items: [HisnItem(id: '1', text: 'أَصْبَحْنَا وَأَصْبَحَ الْمُلْكُ لِلَّهِ', count: 1)],
        ),
        HisnCategory(
          name: 'أذكار المساء',
          items: [HisnItem(id: '2', text: 'أَمْسَيْنَا وَأَمْسَى الْمُلْكُ لِلَّهِ', count: 1)],
        ),
      ];
      return HisnData(
        source: 'حصن المسلم',
        via: '',
        review: '',
        categories: categories,
        normalizedNames: cached
            ? [for (final c in categories) Quran.normalizeArabic(c.name)]
            : const [],
        normalizedTexts: cached
            ? [
                for (final c in categories)
                  [for (final i in c.items) Quran.normalizeArabic(i.text)],
              ]
            : const [],
      );
    }

    test('الكاش وعدمه بيدّوا نفس النتائج', () {
      for (final cached in [true, false]) {
        final data = build(cached: cached);
        expect(data.searchCategories(''), [0, 1]);
        expect(data.searchCategories('الصباح'), [0]);
        expect(data.searchCategories('أصبحنا'), [0]);
        expect(data.searchCategories('الملك'), [0, 1]);
        expect(data.searchCategories('غير موجود'), isEmpty);
      }
    });
  });
}
