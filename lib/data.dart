import 'dart:math' as math;

import 'prayer_calc.dart';
import 'theme.dart';

/// ساعة قابلة للاستبدال في الاختبارات (goldens) — الافتراضي ساعة الجهاز.
DateTime Function() appNow = DateTime.now;

class Ayah {
  final String text;
  final String surah;
  final String reference;
  const Ayah({
    required this.text,
    required this.surah,
    required this.reference,
  });
}

/// نصوص قرآنية ثابتة (تحتاج مراجعة مصدر نهائية قبل النشر — راجع APP-SPEC §16)
const List<Ayah> demoAyahs = [
  Ayah(
    text: 'وَمَن يَتَّقِ اللَّهَ يَجْعَل لَّهُ مَخْرَجًا',
    surah: 'الطلاق',
    reference: 'الطلاق · ٢',
  ),
  Ayah(
    text: 'فَإِنَّ مَعَ الْعُسْرِ يُسْرًا',
    surah: 'الشرح',
    reference: 'الشرح · ٥',
  ),
  Ayah(
    text: 'أَلَا بِذِكْرِ اللَّهِ تَطْمَئِنُّ الْقُلُوبُ',
    surah: 'الرعد',
    reference: 'الرعد · ٢٨',
  ),
  Ayah(
    text: 'وَقُل رَّبِّ زِدْنِي عِلْمًا',
    surah: 'طه',
    reference: 'طه · ١١٤',
  ),
  Ayah(
    text: 'إِنَّ اللَّهَ مَعَ الصَّابِرِينَ',
    surah: 'البقرة',
    reference: 'البقرة · ١٥٣',
  ),
  Ayah(
    text: 'وَهُوَ مَعَكُمْ أَيْنَ مَا كُنتُمْ',
    surah: 'الحديد',
    reference: 'الحديد · ٤',
  ),
  Ayah(
    text: 'فَاذْكُرُونِي أَذْكُرْكُمْ',
    surah: 'البقرة',
    reference: 'البقرة · ١٥٢',
  ),
  Ayah(
    text: 'وَاذْكُر رَّبَّكَ إِذَا نَسِيتَ',
    surah: 'الكهف',
    reference: 'الكهف · ٢٤',
  ),
];

class PrayerTime {
  final String name;
  final DateTime at;
  final bool isPrayer;
  const PrayerTime({
    required this.name,
    required this.at,
    this.isPrayer = true,
  });
}

/// الموقع الافتراضي (القاهرة) لو المستخدم رفض الموقع أو مفيش قراءة متاحة.
const double defaultLatitude = 30.0444;
const double defaultLongitude = 31.2357;

/// مراكز محافظات مصر — بديل واضح لو GPS مش متاح أو مش دقيق.
class EgyptArea {
  final String name;
  final double lat;
  final double lon;

  const EgyptArea(this.name, this.lat, this.lon);
}

const List<EgyptArea> egyptAreas = [
  EgyptArea('القاهرة', 30.0444, 31.2357),
  EgyptArea('الجيزة', 30.0131, 31.2089),
  EgyptArea('الإسكندرية', 31.2001, 29.9187),
  EgyptArea('الدقهلية', 31.0409, 31.3785),
  EgyptArea('البحر الأحمر', 27.2579, 33.8116),
  EgyptArea('البحيرة', 31.0341, 30.4682),
  EgyptArea('الفيوم', 29.3084, 30.8428),
  EgyptArea('الغربية', 30.7865, 31.0004),
  EgyptArea('الإسماعيلية', 30.5965, 32.2715),
  EgyptArea('المنوفية', 30.5556, 31.0090),
  EgyptArea('المنيا', 28.0871, 30.7618),
  EgyptArea('القليوبية', 30.4660, 31.1848),
  EgyptArea('الوادي الجديد', 25.4514, 30.5464),
  EgyptArea('السويس', 29.9668, 32.5498),
  EgyptArea('أسوان', 24.0889, 32.8998),
  EgyptArea('أسيوط', 27.1809, 31.1837),
  EgyptArea('بني سويف', 29.0661, 31.0994),
  EgyptArea('بورسعيد', 31.2653, 32.3019),
  EgyptArea('دمياط', 31.4165, 31.8133),
  EgyptArea('الشرقية', 30.5877, 31.5020),
  EgyptArea('جنوب سيناء', 28.2410, 33.6222),
  EgyptArea('كفر الشيخ', 31.1107, 30.9388),
  EgyptArea('مطروح', 31.3543, 27.2373),
  EgyptArea('الأقصر', 25.6872, 32.6396),
  EgyptArea('قنا', 26.1551, 32.7160),
  EgyptArea('شمال سيناء', 31.1316, 33.7984),
  EgyptArea('سوهاج', 26.5591, 31.6957),
];

/// يرجع المحافظة الأقرب لنقطة معيّنة — حساب مسافة تقريبي في الذاكرة فقط.
/// لا يُخزَّن الموقع ولا يُرسَل؛ الاختيار بيتحوّل لاسم محافظة.
EgyptArea nearestEgyptArea(double lat, double lon) {
  final latRad = lat * math.pi / 180;
  var best = egyptAreas.first;
  var bestDistance = double.infinity;
  for (final area in egyptAreas) {
    final dLat = (area.lat - lat) * math.pi / 180;
    final dLon = (area.lon - lon) * math.pi / 180 * math.cos(latRad);
    final distance = dLat * dLat + dLon * dLon;
    if (distance < bestDistance) {
      bestDistance = distance;
      best = area;
    }
  }
  return best;
}

/// يبحث عن محافظة بالاسم؛ يرجع null لو الاسم مش معروف.
EgyptArea? egyptAreaByName(String? name) {
  if (name == null || name.isEmpty) return null;
  for (final area in egyptAreas) {
    if (area.name == name) return area;
  }
  return null;
}

/// مواقيت اليوم. [area] تحدد إحداثيات الحساب؛ من غيرها نستخدم القاهرة.
List<PrayerTime> buildTodayPrayers([DateTime? now, EgyptArea? area]) {
  final d = now ?? DateTime.now();
  final hours = PrayerCalc.hoursFor(
    date: DateTime(d.year, d.month, d.day),
    latitude: area?.lat ?? defaultLatitude,
    longitude: area?.lon ?? defaultLongitude,
  );
  DateTime at(String key) {
    // تقريب لأعلى: الأذان ما يسبقش دخول الوقت بأجزاء من الثانية.
    final total = (hours[key]! * 60).ceil();
    final hh = (total ~/ 60) % 24;
    final mm = total % 60;
    return DateTime(d.year, d.month, d.day, hh, mm);
  }

  return [
    PrayerTime(name: 'الفجر', at: at('fajr')),
    PrayerTime(name: 'الشروق', at: at('sunrise'), isPrayer: false),
    PrayerTime(name: 'الظهر', at: at('dhuhr')),
    PrayerTime(name: 'العصر', at: at('asr')),
    PrayerTime(name: 'المغرب', at: at('maghrib')),
    PrayerTime(name: 'العشاء', at: at('isha')),
  ];
}

PrayerTime nextPrayer(List<PrayerTime> prayers, DateTime now) {
  for (final p in prayers) {
    if (p.isPrayer && p.at.isAfter(now)) return p;
  }
  final fajr = prayers.firstWhere((p) => p.name == 'الفجر');
  // يوم تقويمي، مش ٢٤ ساعة مطلقة — عشان التوقيت الصيفي ما يزحلقش الفجر.
  final tomorrow = DateTime(
    fajr.at.year,
    fajr.at.month,
    fajr.at.day + 1,
    fajr.at.hour,
    fajr.at.minute,
  );
  return PrayerTime(name: fajr.name, at: tomorrow);
}

PrayerTime? lastPrayer(List<PrayerTime> prayers, DateTime now) {
  PrayerTime? found;
  for (final p in prayers) {
    if (p.isPrayer && p.at.isBefore(now)) found = p;
  }
  return found;
}

String timeLabel(DateTime t) {
  final h24 = t.hour;
  final h = h24 % 12 == 0 ? 12 : h24 % 12;
  final suffix = h24 < 12 ? 'ص' : 'م';
  return '${arabicDigits('$h')}:${arabicDigits(pad2(t.minute))} $suffix';
}

/// دورة المسبحة: ٣٣ تسبيحة. ٠ = لسه مابدأتش، وبعد ٣٣ يرجع لـ ١.
int nextTasbihCycle(int cycle) => cycle >= 33 ? 1 : cycle + 1;

String countdownLabel(Duration d) {
  final h = d.inHours;
  final m = d.inMinutes % 60;
  final s = d.inSeconds % 60;
  if (h > 0) return arabicDigits('$h:${pad2(m)}:${pad2(s)}');
  return arabicDigits('${pad2(m)}:${pad2(s)}');
}

class Mosque {
  final String name;
  final int meters;
  final String area;
  final bool lesson;
  final bool womenSection;
  final double angle;
  final double dx;
  final double dy;
  const Mosque({
    required this.name,
    required this.meters,
    required this.area,
    required this.lesson,
    required this.womenSection,
    required this.angle,
    required this.dx,
    required this.dy,
  });
}

const List<Mosque> demoMosques = [
  Mosque(
    name: 'مسجد النور',
    meters: 180,
    area: 'شارع التحرير',
    lesson: true,
    womenSection: true,
    angle: -0.6,
    dx: 0.62,
    dy: 0.34,
  ),
  Mosque(
    name: 'جامع الرحمة',
    meters: 420,
    area: 'ميدان الساعة',
    lesson: true,
    womenSection: false,
    angle: -0.2,
    dx: 0.30,
    dy: 0.46,
  ),
  Mosque(
    name: 'مسجد الصحابة',
    meters: 750,
    area: 'حي الزهور',
    lesson: false,
    womenSection: true,
    angle: 0.35,
    dx: 0.74,
    dy: 0.62,
  ),
  Mosque(
    name: 'جامع الفرقان',
    meters: 1200,
    area: 'الشارع الرئيسي',
    lesson: true,
    womenSection: true,
    angle: 0.9,
    dx: 0.40,
    dy: 0.74,
  ),
  Mosque(
    name: 'مسجد الإيمان',
    meters: 2400,
    area: 'المنطقة الشرقية',
    lesson: false,
    womenSection: false,
    angle: 1.4,
    dx: 0.18,
    dy: 0.24,
  ),
];

String distanceLabel(int meters) {
  if (meters < 1000) return '${arabicDigits('$meters')} م';
  final km = (meters / 1000).toStringAsFixed(1).replaceAll('.', '٫');
  return '${arabicDigits(km)} كم';
}

String walkLabel(int meters) {
  final mins = (meters / 80).ceil();
  final n = arabicDigits('$mins');
  if (mins == 1) return 'دقيقة مشي';
  if (mins == 2) return 'دقيقتين مشي';
  if (mins >= 3 && mins <= 10) return '$n دقائق مشي';
  return '$n دقيقة مشي';
}

const String salawatText =
    'اللَّهُمَّ صَلِّ عَلَى مُحَمَّدٍ وَعَلَى آلِ مُحَمَّدٍ، كَمَا صَلَّيْتَ عَلَى إِبْرَاهِيمَ وَعَلَى آلِ إِبْرَاهِيمَ، إِنَّكَ حَمِيدٌ مَجِيدٌ.';
