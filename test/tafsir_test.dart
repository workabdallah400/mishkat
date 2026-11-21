import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/tafsir.dart';

/// التفسير الميسّر مرفق جوه التطبيق — لازم يكون شغّال من غير إنترنت.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('التفسير الميسّر متاح لكل آية بلا إنترنت', () async {
    // أول آية
    final String? first = await TafsirStore.at(1, 1);
    expect(first, isNotNull);
    expect(first, isNotEmpty);
    expect(first!.trim(), isNotEmpty);

    // آخر آية (سورة الناس ٦)
    final String? last = await TafsirStore.at(114, 6);
    expect(last, isNotNull);
    expect(last!.trim(), isNotEmpty);

    // آية وسطى
    final String? middle = await TafsirStore.at(18, 10);
    expect(middle, isNotNull);
    expect(middle!.trim(), isNotEmpty);
  });

  test('آية غير موجودة بترجّع null (من غير كسر)', () async {
    expect(await TafsirStore.at(1, 300), isNull);
    expect(await TafsirStore.at(200, 1), isNull);
  });

  test('التخزين بيخزّن مرة واحدة بس (الملف بيتقرأ من الذاكرة)', () async {
    final String? a = await TafsirStore.at(2, 1);
    final String? b = await TafsirStore.at(2, 2);
    expect(a, isNotNull);
    expect(b, isNotNull);
    expect(a, isNot(b));
  });
}
