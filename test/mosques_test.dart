import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/data.dart';
import 'package:mishkat/mosques.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('بيانات المساجد: أكثر من ٥٠٠٠٠ مسجد داخل مصر وكلها بمنطقة', () async {
    final index = await MosqueIndex.load();

    expect(index.places.length, greaterThan(50000));
    expect(index.places.every((m) => m.lat >= 22 && m.lat <= 31.9), isTrue);
    expect(index.places.every((m) => m.lon >= 24.6 && m.lon <= 37.2), isTrue);
    expect(index.places.every((m) => m.name.trim().isNotEmpty), isTrue);
    expect(index.places.every((m) => !m.name.contains('?')), isTrue);
    expect(
      index.places.every((m) => !RegExp(r'^Q\d+$').hasMatch(m.name)),
      isTrue,
    );
    expect(
      index.places.where((m) => RegExp(r'[0-9٠-٩]\s*$').hasMatch(m.name)),
      isEmpty,
      reason:
          'أسماء المساجد لازم تكون من غير لاحقة رقمية (مسجد34 / ...الخطاب٢)',
    );
    expect(
      index.places.where((m) => !RegExp(r'[\u0600-\u06FF]').hasMatch(m.name)),
      isEmpty,
      reason: 'كل الأسماء عربية — ممنوع اسم لاتيني فقط',
    );
    expect(index.places.every((m) => m.area.trim().isNotEmpty), isTrue);
    expect(index.places.every((m) => m.city.trim().isNotEmpty), isTrue);
    expect(index.places.every((m) => m.gov.trim().isNotEmpty), isTrue);
    expect(
      index.places.every(
        (m) => !RegExp(r'^\d+\s*[A-Za-z\u0600-\u06FF]?$').hasMatch(m.area),
      ),
      isTrue,
    );
    expect(
      index.places.where(
        (m) => RegExp(
          r'بلوك|عمارات|كمبوند|فيلا|compound',
          caseSensitive: false,
        ).hasMatch(m.area),
      ),
      isEmpty,
      reason: 'أسماء المناطق من حدود CAPMAS — ممنوع بلوكات/عمارات/كمبوند',
    );
  });

  test('أسماء المناطق: مسافات صحيحة بلا لزق ولا تسميات إدارية', () async {
    final index = await MosqueIndex.load();
    final areas = index.places.map((m) => m.area).toSet();
    final arabicLetters = RegExp(r'[\u0621-\u064A]');

    final glued = areas
        .where(
          (a) => !a.contains(' ') && arabicLetters.allMatches(a).length > 15,
        )
        .toList();
    expect(
      glued,
      isEmpty,
      reason: 'أسماء ملزوقة بلا مسافات (أطول من ١٥ حرف): ${glued.take(8)}',
    );

    final zmam = areas.where((a) => a.contains('الزمام')).toList();
    expect(
      zmam,
      isEmpty,
      reason: '«داخل/خارج الزمام» لازم تتحوّل لأقرب مركز: $zmam',
    );

    final latin = areas.where((a) => RegExp(r'[A-Za-z]').hasMatch(a)).toList();
    expect(latin, isEmpty, reason: 'أسماء مناطق لاتينية: $latin');
  });

  test('كل محافظة بالتهجئة الرسمية (٢٧ محافظة)', () async {
    final index = await MosqueIndex.load();
    const official = {
      'القاهرة',
      'الجيزة',
      'الإسكندرية',
      'الدقهلية',
      'البحر الأحمر',
      'البحيرة',
      'الفيوم',
      'الغربية',
      'الإسماعيلية',
      'المنوفية',
      'المنيا',
      'القليوبية',
      'الوادي الجديد',
      'الشرقية',
      'السويس',
      'أسوان',
      'أسيوط',
      'بني سويف',
      'بورسعيد',
      'دمياط',
      'جنوب سيناء',
      'كفر الشيخ',
      'مطروح',
      'الأقصر',
      'قنا',
      'شمال سيناء',
      'سوهاج',
    };
    final govs = index.places.map((m) => m.gov).toSet();
    expect(official.length, 27);
    expect(
      govs.difference(official),
      isEmpty,
      reason: 'محافظات بتهجئة غير رسمية: ${govs.difference(official)}',
    );
    expect(govs.length, greaterThanOrEqualTo(27));
  });

  test('مفيش «مسجد» اسمه شارع أو سوق', () async {
    final index = await MosqueIndex.load();
    final street = RegExp(
      r'^(شارع|طريق|ميدان|سوق|محطة|موقف|محل|عمارة|برج)(\s|$)',
    );
    // أي اسم بيبدأ بكلمة شارع/طريق/ميدان… هو اسم شارع حتى لو جواه «مسجد»
    // (زي «طريق المسجد» و«شارع مسجد النور») — مفيش استثناء بكلمة مسجد.
    final bad = index.places
        .where((m) => street.hasMatch(m.name))
        .map((m) => m.name)
        .toList();
    expect(
      bad,
      isEmpty,
      reason: 'أسماء مساجد بتبدأ بكلمة شارع/سوق: ${bad.take(8)}',
    );
  });

  test('المساجد موجودة في القرى مش المدن بس', () async {
    final index = await MosqueIndex.load();
    // طرفا البلد — قرية في المنيا
    final near = index.nearest(28.3853, 30.6271, limit: 10, maxKm: 10);
    expect(near, isNotEmpty);
    expect(near.first.distanceMeters(28.3853, 30.6271), lessThan(10000));
  });

  test('أقرب المساجد حول القاهرة مرتبة بالمسافة', () async {
    final index = await MosqueIndex.load();
    final near = index.nearest(30.0444, 31.2357, limit: 10, maxKm: 25);

    expect(near, isNotEmpty);
    expect(near.length, lessThanOrEqualTo(10));
    var previous = -1.0;
    for (final m in near) {
      final d = m.distanceMeters(30.0444, 31.2357);
      expect(d, lessThanOrEqualTo(25000));
      expect(d, greaterThanOrEqualTo(previous));
      previous = d;
    }
  });

  test('حساب المسافة (haversine) مضبوط', () {
    // القاهرة → الإسكندرية ≈ ١٨٠ كم
    final d = haversineMeters(30.0444, 31.2357, 31.2001, 29.9187);
    expect(d / 1000, closeTo(180, 6));

    // نفس النقطة = صفر
    expect(haversineMeters(30.0, 31.0, 30.0, 31.0), 0);
  });

  test('دقائق المشي بصيغة عربية صحيحة', () {
    expect(walkLabel(40), 'دقيقة مشي');
    expect(walkLabel(160), 'دقيقتين مشي');
    expect(walkLabel(240), '٣ دقائق مشي');
    expect(walkLabel(800), '١٠ دقائق مشي');
    expect(walkLabel(880), '١١ دقيقة مشي');
  });
}
