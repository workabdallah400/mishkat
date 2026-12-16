package com.mishkat.mishkat

import kotlin.math.acos
import kotlin.math.asin
import kotlin.math.atan
import kotlin.math.atan2
import kotlin.math.cos
import kotlin.math.floor
import kotlin.math.sin
import kotlin.math.tan

/// حساب مواقيت الصلاة فلكيًا على الجهاز — بدون إنترنت.
///
/// نقل حرفي لمعادلات ومعاملات `lib/prayer_calc.dart` (الهيئة المصرية العامة
/// للمساحة: الفجر ١٩.٥° / العشاء ١٧.٥°، والعصر شافعي ظل × ١) عشان الجهاز
/// يقدر يعيد الحساب والجدولة لوحده لو التطبيق ما اتفتحش. أي تعديل في
/// المعادلات هناك لازم ينعكس هنا رقمًا برقم، والعكس.
object PrayerCalc {
    const val FAJR_ANGLE = 19.5
    const val ISHA_ANGLE = 17.5

    private data class Sun(val declination: Double, val equationOfTime: Double)

    /// يرجع ساعات اليوم المحلية لكل صلاة (مثل 5.066 = ٥:٠٤).
    /// [tzOffsetHours] هو فرق توقيت نظام الجهاز في التاريخ المعطى
    /// (يشمل التوقيت الصيفي المصري كما يقرره النظام).
    fun hoursFor(
        year: Int,
        month: Int,
        day: Int,
        latitude: Double,
        longitude: Double,
        tzOffsetHours: Double,
        fajr: Double = FAJR_ANGLE,
        isha: Double = ISHA_ANGLE,
    ): Map<String, Double> {
        val jd = julian(year, month, day) - longitude / (15 * 24)
        val sun = sunPosition(jd)
        val lat = rad(latitude)
        val decl = rad(sun.declination)

        // equationOfTime بالساعات، فتُطرح مباشرة (لا قسمة على ٦٠).
        val dhuhr = 12 + tzOffsetHours - longitude / 15 - sun.equationOfTime

        fun hourAngle(angle: Double): Double {
            val cosH =
                (-sin(rad(angle)) - sin(lat) * sin(decl)) /
                    (cos(lat) * cos(decl))
            return acos(cosH.coerceIn(-1.0, 1.0)) * 180 / Math.PI / 15
        }

        // ارتفاع الشمس عند العصر = arccot(shadowFactor + tan|φ−δ|)
        val asrAltitude =
            atan(
                1 /
                    (1 +
                        tan(kotlin.math.abs(latitude - sun.declination) * Math.PI / 180)),
            ) *
                180 /
                Math.PI

        // نطبّع كل الأوقات على نطاق اليوم (٠–٢٤) بعد حساب معادلة الزمن.
        return mapOf(
            "fajr" to fixHour(dhuhr - hourAngle(fajr)),
            "sunrise" to fixHour(dhuhr - hourAngle(0.833)),
            "dhuhr" to fixHour(dhuhr),
            "asr" to fixHour(dhuhr + hourAngle(-asrAltitude)),
            "maghrib" to fixHour(dhuhr + hourAngle(0.833)),
            "isha" to fixHour(dhuhr + hourAngle(isha)),
        )
    }

    private fun rad(deg: Double): Double = deg * Math.PI / 180
    private fun deg(rad: Double): Double = rad * 180 / Math.PI

    private fun fixAngle(a: Double): Double {
        val r = a % 360
        return if (r < 0) r + 360 else r
    }

    private fun fixHour(h: Double): Double {
        val r = h % 24
        return if (r < 0) r + 24 else r
    }

    private fun julian(year: Int, month: Int, day: Int): Double {
        var y = year
        var m = month
        if (m <= 2) {
            y -= 1
            m += 12
        }
        val a = floor(y / 100.0)
        val b = 2 - a + floor(a / 4)
        return floor(365.25 * (y + 4716)) +
            floor(30.6001 * (m + 1)) +
            day +
            b -
            1524.5
    }

    private fun sunPosition(jd: Double): Sun {
        val d = jd - 2451545.0
        val g = fixAngle(357.529 + 0.98560028 * d)
        val q = fixAngle(280.459 + 0.98564736 * d)
        val l = fixAngle(
            q + 1.915 * sin(rad(g)) + 0.020 * sin(rad(2 * g)),
        )
        val e = 23.439 - 0.00000036 * d

        val ra = fixHour(
            deg(
                atan2(
                    cos(rad(e)) * sin(rad(l)),
                    cos(rad(l)),
                ),
            ) /
                15,
        )
        // معادلة الزمن = المطلع المستقيم للشمس ناقص المطلع المستقيم المتوسط.
        // الفرق ممكن يلفّ حول ٢٤ ساعة فيطلع ٢٣.٨٧ بدل -٠.١٣ — من غير
        // التصحيح ده بيضيع يومين في السنة (نفس تصحيح Dart).
        var equation = q / 15 - ra
        if (equation > 20) equation -= 24
        if (equation < -20) equation += 24
        val declination = deg(asin(sin(rad(e)) * sin(rad(l))))
        return Sun(declination, equation)
    }
}
