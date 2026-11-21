import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/quran.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('المصحف الكامل: ٦٢٣٦ آية و١١٤ سورة بلا فراغات', () async {
    final q = await Quran.load();

    expect(q.length, 6236);
    expect(q.surahNames.length, 114);
    expect(q.surahNames.first, 'الفاتحة');
    expect(q.surahNames.last, 'الناس');

    expect(q.ayat.first.surahName, 'الفاتحة');
    expect(q.ayat.first.ayah, 1);
    expect(q.ayat.first.text, contains('بِسْمِ'));

    expect(q.ayat.last.surahName, 'الناس');
    expect(q.ayat.last.ayah, 6);

    expect(q.ayat.every((a) => a.text.trim().isNotEmpty), isTrue);
    expect(q.ayat.every((a) => a.surah >= 1 && a.surah <= 114), isTrue);
  });

  test('الترقيم المتسلسل لكل سورة', () async {
    final q = await Quran.load();
    // أول آية من كل سورة = ١
    final starts = <int, int>{};
    for (final a in q.ayat) {
      if (a.ayah == 1) starts[a.surah] = (starts[a.surah] ?? 0) + 1;
    }
    expect(starts.length, 114);
    expect(starts.values.every((v) => v == 1), isTrue);
  });
}
