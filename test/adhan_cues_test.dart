import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/adhan_cues.dart';

/// جدول يحاكي تسجيل «calm» بالظبط (نفس نوافذ `AdhanCues.kt`).
///
/// فيه تداخل بين آخر «حي على الفلاح» (ينتهي ١٢٢٥٣٠) وبداية «الله أكبر»
/// (يبدأ ١٢٣٣٩٠)، وتداخل ٢٨٠ مللي بين آخر «الله أكبر» (ينتهي ١٣٧٧٦٠)
/// وبداية «لا إله إلا الله» (يبدأ ١٣٨٣٨٠).
const AdhanCueTable calm = AdhanCueTable(<AdhanCue>[
  AdhanCue(start: 890, end: 9200, text: 'الله أكبر'),
  AdhanCue(start: 9200, end: 16160, text: 'الله أكبر'),
  AdhanCue(start: 18010, end: 22860, text: 'الله أكبر'),
  AdhanCue(start: 22860, end: 30710, text: 'الله أكبر'),
  AdhanCue(start: 31750, end: 42680, text: 'أشهد أن لا إله إلا الله'),
  AdhanCue(start: 43740, end: 57360, text: 'أشهد أن لا إله إلا الله'),
  AdhanCue(start: 58600, end: 68920, text: 'أشهد أن محمدا رسول الله'),
  AdhanCue(start: 69980, end: 81510, text: 'أشهد أن محمدا رسول الله'),
  AdhanCue(start: 82780, end: 90870, text: 'حي على الصلاة'),
  AdhanCue(start: 91940, end: 101470, text: 'حي على الصلاة'),
  AdhanCue(start: 102400, end: 111580, text: 'حي على الفلاح'),
  AdhanCue(start: 112590, end: 122530, text: 'حي على الفلاح'),
  AdhanCue(start: 123390, end: 130640, text: 'الله أكبر'),
  AdhanCue(start: 130640, end: 137760, text: 'الله أكبر'),
  AdhanCue(start: 138380, end: 152650, text: 'لا إله إلا الله'),
]);

void main() {
  group('اختيار العبارة الجارية', () {
    test('قبل بداية النطق مفيش عبارة جارية', () {
      expect(calm.activeIndex(0), -1);
      expect(calm.active(500), isNull);
    });

    test('في جوة العبارة بيرجعها', () {
      expect(calm.activeIndex(5000), 0);
      expect(calm.active(5000)!.text, 'الله أكبر');
      expect(calm.activeIndex(40000), 4);
      expect(calm.active(40000)!.text, 'أشهد أن لا إله إلا الله');
    });

    test('العبارة الأحدث بدايةً هي الجارية عند التداخل', () {
      // ١٢٣٤٠٠: «الله أكبر» بدأت ١٢٣٣٩٠، و«حي على الفلاح» انتهت ١٢٢٥٣٠،
      // فمهلة ٩٠٠ بتغطي بداية «الله أكبر» — لازم الأحدث هي اللي تتعلّم.
      expect(calm.activeIndex(123400), 12);
      expect(calm.active(123400)!.text, 'الله أكبر');

      // ١٣٨٥٠٠: «لا إله إلا الله» بدأت ١٣٨٣٨٠، بينما «الله أكبر» انتهت
      // ١٣٧٧٦٠ (مهلة لحد ١٣٨٦٦٠) — بدون الإصلاح كانت «الله أكبر» هتضل
      // المعروضة لـ٢٨٠ مللي بعد بداية الكلام الجديد.
      expect(calm.activeIndex(138500), 14);
      expect(calm.active(138500)!.text, 'لا إله إلا الله');
    });

    test('العبارة بتتبدّل في لحظة بدايتها بالظبط', () {
      // آخر لحظة قبل بداية «لا إله إلا الله».
      expect(calm.active(138379)!.text, 'الله أكبر');
      // أول لحظة بعدها.
      expect(calm.active(138380)!.text, 'لا إله إلا الله');
    });

    test('العبارة تفضل معروضة شوية بعد آخرها (مهلة ٩٠٠ مللي)', () {
      // آخر «الله أكبر» انتهت ١٣٧٧٦٠، فالمهلة لحد ١٣٨٦٦٠ — لكن «لا إله إلا
      // الله» بدأت ١٣٨٣٨٠ فبقت هي الجارية من ١٣٨٣٨٠.
      expect(calm.activeIndex(137760), 13);
      expect(calm.activeIndex(138379), 13);
      expect(calm.activeIndex(138380), 14);
    });

    test('في السكتات الطويلة مفيش عبارة جارية', () {
      // آخر عبارة في الجدول انتهت ١٥٢٦٥٠ + مهلة = ١٥٣٥٥٠.
      expect(calm.activeIndex(153551), -1);
      expect(calm.active(153551), isNull);
    });

    test('toMaps بيرجّع المفاتيح المتوقعة للطبقة الأصلية', () {
      final List<Map<String, dynamic>> maps = calm.toMaps();
      expect(maps.length, calm.cues.length);
      expect(maps.first.keys.toSet(), <String>{'start', 'end', 'text'});
      expect(maps.first['start'], 890);
      expect(maps.first['end'], 9200);
      expect(maps.first['text'], 'الله أكبر');
    });

    test('التكرار موجود في الجدول زي ما هو (عبارة لكل نافذة)', () {
      final int akbar = calm.cues
          .where((AdhanCue c) => c.text == 'الله أكبر')
          .length;
      expect(akbar, 6);
    });
  });
}
