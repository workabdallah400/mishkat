import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/data.dart';
import 'package:mishkat/mosques.dart';
import 'package:mishkat/screens/prayer.dart';

void main() {
  group('تحليل JSON المساجد', () {
    test('صف بايظ بيتخطّى وباقي الصفوف تفضل', () {
      final places = parseMosquesJson(
        '{"places":['
        '["مسجد النور",30.04,31.23,"الحي","القاهرة","القاهرة"],'
        '["صف قصير"],'
        '"مش صف أصلًا",'
        '["إحداثيات نصية","x",31.0],'
        '["مسجد الرحمة",31.20,29.91]'
        ']}',
      );
      expect(places.map((p) => p.name), ['مسجد النور', 'مسجد الرحمة']);
      expect(places.first.area, 'الحي');
      expect(places.last.area, '');
    });

    test('إحداثيات بره المدى بتتفلتر', () {
      final places = parseMosquesJson(
        '{"places":['
        '["شمال زيادة",91,31],'
        '["شرق زيادة",30,181],'
        '["نقطة وهمية",0,0],'
        '["سليم",30,31]'
        ']}',
      );
      expect(places.map((p) => p.name), ['سليم']);
    });

    test('وثيقة بايظة الشكل ترجع قائمة فاضية من غير رمي', () {
      expect(parseMosquesJson('[]'), isEmpty);
      expect(parseMosquesJson('{"places":42}'), isEmpty);
    });
  });

  group('شارة القادمة وتعليم الصلاة', () {
    final fajr = PrayerTime(name: 'الفجر', at: DateTime(2026, 12, 19, 5, 10));
    final isha = PrayerTime(name: 'العشاء', at: DateTime(2026, 12, 19, 18, 40));
    final prayers = [fajr, isha];

    test('بعد العشاء فجر النهارده ما ياخدش شارة القادمة', () {
      final now = DateTime(2026, 12, 19, 21, 0);
      final next = nextPrayer(prayers, now);
      expect(next.name, 'الفجر');
      expect(next.at.day, 20);
      expect(isNextPrayerRow(fajr, next, now), isFalse);
      expect(isNextPrayerRow(isha, next, now), isFalse);
    });

    test('قبل العشاء صفها هو القادمة', () {
      final now = DateTime(2026, 12, 19, 17, 0);
      final next = nextPrayer(prayers, now);
      expect(isNextPrayerRow(isha, next, now), isTrue);
    });

    test('التعليم قبل الوقت ممنوع وبعده مسموح والإلغاء دايمًا مسموح', () {
      final before = DateTime(2026, 12, 19, 18, 0);
      final after = DateTime(2026, 12, 19, 18, 41);
      expect(canMarkPrayerDone(isha, before), isFalse);
      expect(canMarkPrayerDone(isha, before, done: true), isTrue);
      expect(canMarkPrayerDone(isha, after), isTrue);
    });
  });
}
