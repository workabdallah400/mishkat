import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/prayer_calc.dart';

void main() {
  // القيم المرجعية من Aladhan API — طريقة الهيئة المصرية (method=5).
  void expectTime(Map<String, double> hours, String key, int hh, int mm) {
    final expected = hh + mm / 60.0;
    expect(
      hours[key]!,
      closeTo(expected, 2 / 60),
      reason: '$key متوقع $hh:$mm',
    );
  }

  test('القاهرة ٢٠٢٦-١٢-٠٥ (توقيت +٢)', () {
    final h = PrayerCalc.hoursFor(
      date: DateTime(2026, 12, 5),
      latitude: 30.0444,
      longitude: 31.2357,
      tzOffsetHours: 2,
    );
    expectTime(h, 'fajr', 5, 4);
    expectTime(h, 'sunrise', 6, 36);
    expectTime(h, 'dhuhr', 11, 46);
    expectTime(h, 'asr', 14, 36);
    expectTime(h, 'maghrib', 16, 55);
    expectTime(h, 'isha', 18, 17);
  });

  test('الإسكندرية ٢٠٢٦-١٢-٠٥ (توقيت +٢)', () {
    final h = PrayerCalc.hoursFor(
      date: DateTime(2026, 12, 5),
      latitude: 31.2001,
      longitude: 29.9187,
      tzOffsetHours: 2,
    );
    expectTime(h, 'fajr', 5, 11);
    expectTime(h, 'sunrise', 6, 44);
    expectTime(h, 'dhuhr', 11, 51);
    expectTime(h, 'asr', 14, 39);
    expectTime(h, 'maghrib', 16, 57);
    expectTime(h, 'isha', 18, 21);
  });

  test('القاهرة ٢٠٢٦-٠٦-٢١ (توقيت صيفي +٣)', () {
    final h = PrayerCalc.hoursFor(
      date: DateTime(2026, 6, 21),
      latitude: 30.0444,
      longitude: 31.2357,
      tzOffsetHours: 3,
    );
    expectTime(h, 'fajr', 4, 8);
    expectTime(h, 'sunrise', 5, 54);
    expectTime(h, 'dhuhr', 12, 57);
    expectTime(h, 'asr', 16, 32);
    expectTime(h, 'maghrib', 19, 59);
    expectTime(h, 'isha', 21, 33);
  });

  test('أسوان ٢٠٢٦-٠٦-٢١ (توقيت صيفي +٣)', () {
    final h = PrayerCalc.hoursFor(
      date: DateTime(2026, 6, 21),
      latitude: 24.0889,
      longitude: 32.8998,
      tzOffsetHours: 3,
    );
    expectTime(h, 'fajr', 4, 25);
    expectTime(h, 'sunrise', 6, 1);
    expectTime(h, 'dhuhr', 12, 50);
    expectTime(h, 'asr', 16, 9);
    expectTime(h, 'maghrib', 19, 39);
    expectTime(h, 'isha', 21, 5);
  });

  test('الترتيب المنطقي للمواقيت', () {
    final h = PrayerCalc.hoursFor(
      date: DateTime(2026, 3, 15),
      latitude: 30.0444,
      longitude: 31.2357,
      tzOffsetHours: 2,
    );
    expect(h['fajr']!, lessThan(h['sunrise']!));
    expect(h['sunrise']!, lessThan(h['dhuhr']!));
    expect(h['dhuhr']!, lessThan(h['asr']!));
    expect(h['asr']!, lessThan(h['maghrib']!));
    expect(h['maghrib']!, lessThan(h['isha']!));
  });

  test('الاعتدال الربيعي ٢٠٢٦-٠٣-٢١ — القاهرة (لفّة معادلة الزمن)', () {
    final h = PrayerCalc.hoursFor(
      date: DateTime(2026, 3, 21),
      latitude: 30.0444,
      longitude: 31.2357,
      tzOffsetHours: 2,
    );
    // المرجع: الظهر ≈ ١٢:٠٤ بتوقيت القاهرة (UTC+2).
    expect(h['dhuhr']!, closeTo(12.04, 2 / 60));
    // لازم يفضل في اليوم نفسه، مش -١١.٩٦.
    expect(h['dhuhr']!, inInclusiveRange(11.5, 12.6667));
  });

  test('مرجع محفوظ — القاهرة وأسوان ٢٠٢٦ (Aladhan method=5)', () {
    final doc = jsonDecode(
      File('test/fixtures/prayer_reference_2026.json').readAsStringSync(),
    ) as Map<String, dynamic>;
    final days = (doc['days'] as List).cast<Map<String, dynamic>>();
    expect(days, hasLength(20), reason: '١٠ أيام × مدينتين');

    double tzFor(DateTime d) {
      // توقيت مصر الصيفي ٢٠٢٦: من آخر جمعة أبريل لآخر خميس أكتوبر.
      final start = DateTime(2026, 4, 24);
      final end = DateTime(2026, 10, 29);
      return (d.isBefore(start) || d.isAfter(end)) ? 2.0 : 3.0;
    }

    for (final day in days) {
      final parts = (day['date'] as String).split('-');
      final date = DateTime(
        int.parse(parts[2]),
        int.parse(parts[1]),
        int.parse(parts[0]),
      );
      final hours = PrayerCalc.hoursFor(
        date: date,
        latitude: (day['lat'] as num).toDouble(),
        longitude: (day['lon'] as num).toDouble(),
        tzOffsetHours: tzFor(date),
      );
      final timings = day['timings'] as Map<String, dynamic>;
      for (final key in const [
        'fajr',
        'sunrise',
        'dhuhr',
        'asr',
        'maghrib',
        'isha',
      ]) {
        final ref = (timings[key] as String).split(':');
        final expected = int.parse(ref[0]) + int.parse(ref[1]) / 60.0;
        expect(
          hours[key]!,
          closeTo(expected, 3 / 60),
          reason:
              '${day['city']} ${day['date']} $key: ${hours[key]} vs ${timings[key]}',
        );
      }
    }
  });

  test('٣٦٦ يوم — القاهرة: الظهر ثابت وكل الأوقات داخل اليوم', () {
    final start = DateTime(2026, 1, 1);
    for (var i = 0; i < 366; i++) {
      final date = start.add(Duration(days: i));
      final h = PrayerCalc.hoursFor(
        date: date,
        latitude: 30.0444,
        longitude: 31.2357,
        tzOffsetHours: 2,
      );
      final dhuhr = h['dhuhr']!;
      expect(
        dhuhr,
        inInclusiveRange(11.5, 12.6667),
        reason: 'dhuhr يوم ${date.toIso8601String()} = $dhuhr',
      );
      for (final entry in h.entries) {
        final value = entry.value;
        expect(value.isNaN, isFalse, reason: '${entry.key} NaN');
        expect(
          value,
          inInclusiveRange(0.0, 24.0),
          reason: '${entry.key} يوم ${date.toIso8601String()} = $value',
        );
      }
    }
  });

  test('٣٦٦ يوم — أسوان: مفيش NaN عند الزوايا الحرجة', () {
    final start = DateTime(2026, 1, 1);
    for (var i = 0; i < 366; i++) {
      final date = start.add(Duration(days: i));
      final h = PrayerCalc.hoursFor(
        date: date,
        latitude: 24.0889,
        longitude: 32.8998,
        tzOffsetHours: 2,
      );
      for (final entry in h.entries) {
        final value = entry.value;
        expect(
          value.isNaN,
          isFalse,
          reason: '${entry.key} NaN يوم ${date.toIso8601String()}',
        );
        expect(
          value,
          inInclusiveRange(0.0, 24.0),
          reason: '${entry.key} يوم ${date.toIso8601String()} = $value',
        );
      }
      expect(
        h['dhuhr']!,
        inInclusiveRange(11.5, 12.6667),
        reason: 'dhuhr أسوان يوم ${date.toIso8601String()} = ${h['dhuhr']}',
      );
    }
  });
}
