import 'dart:math' as math;

/// حساب مواقيت الصلاة فلكيًا على الجهاز — بدون إنترنت.
///
/// الطريقة: الهيئة المصرية العامة للمساحة (الفجر ١٩.٥° / العشاء ١٧.٥°)،
/// والعصر على مذهب الشافعي (ظل × ١).
///
/// الخوارزمية معيارية (Solar declination + Equation of Time + Hour angle)
/// ومتحقَّق منها مقابل Aladhan API في `test/prayer_calc_test.dart`.
///
/// نفس المعادلات والمعاملات منقولة حرفيًا في `PrayerCalc.kt` عشان الجهاز
/// يعيد الحساب لوحده — أي تعديل هنا لازم ينعكس هناك رقمًا برقم.
class PrayerCalc {
  static const double fajrAngle = 19.5;
  static const double ishaAngle = 17.5;

  /// يرجع ساعات اليوم المحلية لكل صلاة (مثل 5.066 = ٥:٠٤).
  ///
  /// [tzOffsetHours] فارغ ⇒ يستخدم فرق توقيت الجهاز للتاريخ المعطى.
  static Map<String, double> hoursFor({
    required DateTime date,
    required double latitude,
    required double longitude,
    double? tzOffsetHours,
    double fajr = fajrAngle,
    double isha = ishaAngle,
  }) {
    final tz = tzOffsetHours ?? date.timeZoneOffset.inMinutes / 60.0;
    final jd = _julian(date.year, date.month, date.day) - longitude / (15 * 24);
    final sun = _sunPosition(jd);
    final lat = _rad(latitude);
    final decl = _rad(sun.declination);

    // equationOfTime بال ساعات، فتُطرح مباشرة (لا قسمة على ٦٠).
    final dhuhr = 12 + tz - longitude / 15 - sun.equationOfTime;

    double hourAngle(double angle) {
      final cosH =
          (-math.sin(_rad(angle)) - math.sin(lat) * math.sin(decl)) /
          (math.cos(lat) * math.cos(decl));
      return math.acos(cosH.clamp(-1.0, 1.0)) * 180 / math.pi / 15;
    }

    // ارتفاع الشمس عند العصر = arccot(shadowFactor + tan|φ−δ|)
    final asrAltitude =
        math.atan(
          1 /
              (1 +
                  math.tan((latitude - sun.declination).abs() * math.pi / 180)),
        ) *
        180 /
        math.pi;

    // نطبّع كل الأوقات على نطاق اليوم (٠–٢٤) بعد حساب معادلة الزمن،
    // عشان أي لفّة حول منتصف الليل ما تطلعش وقت سالب أو يوم تاني.
    return {
      'fajr': _fixHour(dhuhr - hourAngle(fajr)),
      'sunrise': _fixHour(dhuhr - hourAngle(0.833)),
      'dhuhr': _fixHour(dhuhr),
      'asr': _fixHour(dhuhr + hourAngle(-asrAltitude)),
      'maghrib': _fixHour(dhuhr + hourAngle(0.833)),
      'isha': _fixHour(dhuhr + hourAngle(isha)),
    };
  }

  static double _rad(double deg) => deg * math.pi / 180;
  static double _deg(double rad) => rad * 180 / math.pi;

  static double _fixAngle(double a) {
    final r = a % 360;
    return r < 0 ? r + 360 : r;
  }

  static double _fixHour(double h) {
    final r = h % 24;
    return r < 0 ? r + 24 : r;
  }

  static double _julian(int year, int month, int day) {
    var y = year;
    var m = month;
    if (m <= 2) {
      y -= 1;
      m += 12;
    }
    final a = (y / 100).floor();
    final b = 2 - a + (a / 4).floor();
    return (365.25 * (y + 4716)).floor() +
        (30.6001 * (m + 1)).floor() +
        day +
        b -
        1524.5;
  }

  static _Sun _sunPosition(double jd) {
    final d = jd - 2451545.0;
    final g = _fixAngle(357.529 + 0.98560028 * d);
    final q = _fixAngle(280.459 + 0.98564736 * d);
    final l = _fixAngle(
      q + 1.915 * math.sin(_rad(g)) + 0.020 * math.sin(_rad(2 * g)),
    );
    final e = 23.439 - 0.00000036 * d;

    final ra = _fixHour(
      _deg(
            math.atan2(
              math.cos(_rad(e)) * math.sin(_rad(l)),
              math.cos(_rad(l)),
            ),
          ) /
          15,
    );
    // معادلة الزمن = المطلع المستقيم للشمس ناقص المطلع المستقيم المتوسط.
    // الفرق ممكن يلفّ حول ٢٤ ساعة (حوالى الاعتدال الربيعي) فيطلع ٢٣.٨٧
    // بدل -٠.١٣ — من غير التصحيح ده بيضيع يومين في السنة.
    var equation = q / 15 - ra;
    if (equation > 20) equation -= 24;
    if (equation < -20) equation += 24;
    final declination = _deg(math.asin(math.sin(_rad(e)) * math.sin(_rad(l))));
    return _Sun(declination, equation);
  }
}

class _Sun {
  final double declination;
  final double equationOfTime;
  const _Sun(this.declination, this.equationOfTime);
}
