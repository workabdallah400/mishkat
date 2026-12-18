import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/data.dart';
import 'package:mishkat/notifications.dart';
import 'package:mishkat/quran.dart';

void main() {
  test('دورة المسبحة ٣٣ مش ٣٤', () {
    var cycle = 0;
    for (var i = 0; i < 33; i++) {
      cycle = nextTasbihCycle(cycle);
    }
    expect(cycle, 33);
    expect(nextTasbihCycle(33), 1);
    expect(nextTasbihCycle(0), 1);
  });

  test('تطبيع البحث العربي: تشكيل وتطويل وهمزات وتاء مربوطة', () {
    expect(Quran.normalizeArabic('الرَّحْمَٰن'), 'الرحمن');
    expect(Quran.normalizeArabic('أحمد'), 'احمد');
    expect(Quran.normalizeArabic('إسماعيل'), 'اسماعيل');
    expect(Quran.normalizeArabic('آدم'), 'ادم');
    expect(Quran.normalizeArabic('قـــرآن'), 'قران');
    expect(Quran.normalizeArabic('رحمة'), 'رحمه');
    expect(Quran.normalizeArabic('مؤمن'), 'مومن');
    expect(Quran.normalizeArabic('مئة'), 'ميه');
  });

  test('أيام الجدولة تقويمية ومش بتتكرر حول تغيير التوقيت', () {
    final start = DateTime(2026, 10, 27, 12);
    final days = [
      for (var d = 0; d < 8; d++) NotificationService.calendarDayOf(start, d),
    ];
    final seen = <String>{};
    for (var i = 1; i < days.length; i++) {
      final prev = days[i - 1];
      final cur = days[i];
      final key = '${cur.year}-${cur.month}-${cur.day}';
      expect(seen.add(key), isTrue, reason: 'اليوم $key اتكرر');
      final delta = DateTime.utc(cur.year, cur.month, cur.day)
          .difference(DateTime.utc(prev.year, prev.month, prev.day))
          .inDays;
      expect(delta, 1, reason: 'الأيام لازم تكون متتالية تقويميًا');
    }
    // عبور رأس السنة.
    final nyd = NotificationService.calendarDayOf(DateTime(2026, 12, 30, 23), 3);
    expect((nyd.year, nyd.month, nyd.day), (2027, 1, 2));
  });

  test('فجر الغد بيحافظ على الساعة والتاريخ التقويمي', () {
    final prayers = buildTodayPrayers(DateTime(2026, 3, 5, 12));
    final fajr = prayers.firstWhere((p) => p.name == 'الفجر');
    final next = nextPrayer(prayers, DateTime(2026, 3, 5, 23, 30));
    expect(next.name, 'الفجر');
    expect(next.at.day, fajr.at.day + 1);
    expect(next.at.hour, fajr.at.hour);
    expect(next.at.minute, fajr.at.minute);
  });
}