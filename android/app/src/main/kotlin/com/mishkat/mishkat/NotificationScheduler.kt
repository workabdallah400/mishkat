package com.mishkat.mishkat

import android.app.AlarmManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.os.Build
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import org.json.JSONArray
import org.json.JSONObject
import java.util.Calendar
import java.util.TimeZone
import kotlin.math.ceil

/// جدولة إشعارات الأذان والصلاة على النبي بدون أي حزمة خارجية.
object NotificationScheduler {
    const val CHANNEL_AZAN = "azan"

    /// قناة الأذان الصوتية: بتشغّل تسجيل أذان كامل (CC0) على مسار المنبّه،
    /// عشان يسمّع حتى لو الجهاز صامت أو على الاهتزاز.
    const val CHANNEL_AZAN_VOICE = "azan_voice"
    const val CHANNEL_SALAWAT = "salawat_voice"
    const val CHANNEL_AYAH = "ayah"
    const val CHANNEL_SERVICE = "service"

    /// إشعار الخدمة الأمامية أثناء تشغيل الأذان (بدون صوت).
    const val CHANNEL_ADHAN_PLAYING = "adhan_playing"

    /// قناة *الملء الشاشة* للأذان.
    ///
    /// أندرويد يشترط إن إشعار الـfull-screen intent يكون على قناة
    /// importance = HIGH أو أعلى، وإلا ما فتحش الشاشة الأصلاً
    /// (مرجع: Notification.Builder#setFullScreenIntent).
    /// فبنفصلها عن قناة الخدمة الأمامية اللي IMPORTANCE_LOW عشان ما
    /// نعملش اهتزاز أو صوت إضافي فوق صوت الأذان.
    const val CHANNEL_ADHAN_FULLSCREEN = "adhan_fullscreen"
    private const val PREFS = "mishkat_notifications"
    private const val KEY_PRAYERS = "prayers"
    private const val KEY_SALAWAT_ENABLED = "salawat_enabled"
    private const val KEY_SALAWAT_INTERVAL = "salawat_interval"
    private const val KEY_QUIET_HOURS = "quiet_hours"
    private const val KEY_QUIET_START = "quiet_start"
    private const val KEY_QUIET_END = "quiet_end"
    private const val KEY_SALAWAT_LOUD = "salawat_loud"
    private const val KEY_SALAWAT_NEXT = "salawat_next"
    private const val SALAWAT_PREFS = "mishkat_salawat"
    const val SALAWAT_ID = 900001
    const val KAHF_ID = 900010
    const val ADHKAR_MORNING_ID = 900011
    const val ADHKAR_EVENING_ID = 900012
    private const val KEY_KAHF_ENABLED = "kahf_enabled"
    private const val KEY_ADHKAR_ENABLED = "adhkar_enabled"
    private const val KEY_ADHAN_VIBRATION = "adhan_vibration"
    private const val KEY_ADHAN_VIBRATION_MINUTES = "adhan_vibration_minutes"

    // إعدادات حساب المواقيت أصليةً (ع٢): Dart بيخزّنها عند كل جدولة عشان
    // الجهاز يعيد الحساب لوحده بعد ٣٠ يوم أو تغيير المنطقة الزمنية.
    private const val KEY_PRAYER_ENABLED = "prayer_config_enabled"
    private const val KEY_PRAYER_LATITUDE = "prayer_latitude"
    private const val KEY_PRAYER_LONGITUDE = "prayer_longitude"
    private const val KEY_PRAYER_AREA_NAME = "prayer_area_name"
    private const val KEY_PRAYER_PRE_ALERT = "prayer_pre_alert"
    private const val KEY_PRAYER_PRE_ALERT_MINUTES = "prayer_pre_alert_minutes"
    private const val KEY_PRAYER_DAYS = "prayer_days"
    private const val KEY_PRAYER_TIMEZONE = "prayer_timezone_id"

    /// آخر خطأ جدولة (م١٠) — في نفس تفضيلات الإشعارات، وشاشة التشخيص
    /// بتقراه من خريطة diagnostics بمفتاحي lastScheduleErrorTime/Message.
    const val KEY_LAST_SCHEDULE_ERROR_TIME = "last_schedule_error_time"
    const val KEY_LAST_SCHEDULE_ERROR_MESSAGE = "last_schedule_error_message"

    fun createChannels(ctx: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as NotificationManager
        val azan = NotificationChannel(
            CHANNEL_AZAN,
            "الأذان",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "تنبيه وقت الصلاة"
            enableVibration(true)
        }
        val salawat = NotificationChannel(
            CHANNEL_SALAWAT,
            "الصلاة على النبي",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "تذكير الصلاة على النبي ﷺ — كل ٥ دقائق، بالصوت المسموع"
            // الصوت بيطلع من SalawatVoice (تسجيلك أو النطق العربي)، فالقناة نفسها
            // ساكتة عشان مايبقاش في صوتين ورا بعض. الاهتزاز بديل لو الصوت مش متاح.
            enableVibration(true)
            setSound(null, null)
        }
        // صوت الأذان بيتعزف من AdhanService على مسار المنبّه (USAGE_ALARM)،
        // فالقناة نفسها ساكتة عشان مايبقاش في صوتين ورا بعض.
        val adhan = NotificationChannel(
            CHANNEL_AZAN_VOICE,
            "الأذان — صوت",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "أذان كامل عند وقت كل صلاة — يسمّع حتى في الوضع الصامت"
            setSound(null, null)
            enableVibration(false)
            setShowBadge(false)
        }
        val adhanPlaying = NotificationChannel(
            CHANNEL_ADHAN_PLAYING,
            "الأذان قيد التشغيل",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "إشعار صغير أثناء تشغيل الأذان — بدون صوت"
            setSound(null, null)
            enableVibration(false)
            setShowBadge(false)
        }
        // قناة الملء الشاشة: IMPORTANCE_HIGH شرط أساسي لازم تفتح
        // شاشة الأذان تلقائيًا. الصوت هنا ساكت (الصوت من AdhanService على
        // مسار المنبّه) والاهتزاز مقفول عشان ما يتكررش الصوت.
        val adhanFullscreen = NotificationChannel(
            CHANNEL_ADHAN_FULLSCREEN,
            "الأذان — شاشة كاملة",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "يفتح شاشة الأذان تلقائيًا عند بدء الأذان"
            setSound(null, null)
            enableVibration(false)
            setShowBadge(false)
            lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
        }
        val ayah = NotificationChannel(
            CHANNEL_AYAH,
            "آية عند فتح الجهاز",
            NotificationManager.IMPORTANCE_HIGH,
        ).apply {
            description = "آية تظهر عند فتح الجهاز — بدون صوت"
            setSound(null, null)
            enableVibration(false)
            lockscreenVisibility = android.app.Notification.VISIBILITY_PUBLIC
        }
        val service = NotificationChannel(
            CHANNEL_SERVICE,
            "خدمة آية الفتح",
            NotificationManager.IMPORTANCE_LOW,
        ).apply {
            description = "إشعار دائم صغير عشان الآية تظهر مع كل فتح للجهاز"
            setSound(null, null)
            enableVibration(false)
            setShowBadge(false)
        }
        nm.createNotificationChannel(azan)
        nm.createNotificationChannel(adhan)
        nm.createNotificationChannel(adhanPlaying)
        nm.createNotificationChannel(adhanFullscreen)
        nm.createNotificationChannel(salawat)
        nm.createNotificationChannel(ayah)
        nm.createNotificationChannel(service)
    }

    fun canExact(ctx: Context): Boolean {
        if (Build.VERSION.SDK_INT < 31) return true
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        return am.canScheduleExactAlarms()
    }

    private fun prefs(ctx: Context) =
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /// يسجّل آخر خطأ جدولة (وقت + رسالة) بدل ما يتبلع بصمت (م١٠).
    fun recordScheduleError(ctx: Context, where: String, error: Throwable) {
        try {
            prefs(ctx).edit()
                .putLong(KEY_LAST_SCHEDULE_ERROR_TIME, System.currentTimeMillis())
                .putString(
                    KEY_LAST_SCHEDULE_ERROR_MESSAGE,
                    "$where: ${error.javaClass.simpleName}: ${error.message ?: ""}",
                )
                .apply()
        } catch (_: Exception) {
            // تسجيل الخطأ نفسه فشل — مفيش مكان تاني نبلّغ فيه.
        }
    }

    /// آخر خطأ جدولة لشاشة التشخيص (عبر خريطة diagnostics في الجسر).
    fun lastScheduleError(ctx: Context): Map<String, Any?> {
        val p = prefs(ctx)
        return mapOf(
            "lastScheduleErrorTime" to p.getLong(KEY_LAST_SCHEDULE_ERROR_TIME, 0L),
            "lastScheduleErrorMessage" to
                p.getString(KEY_LAST_SCHEDULE_ERROR_MESSAGE, null),
        )
    }

    /// عنوان تنبيه قبل الصلاة من اسمها (ص١) — العنوان المخزّن «حان وقت
    /// الفجر» ما ينفعش يتلزق بعد بادئة فيطلع «اقترب وقت صلاة حان وقت الفجر».
    fun prePrayerTitle(title: String): String {
        val name = title.removePrefix("حان وقت ").trim()
        return if (name.isEmpty()) "اقترب وقت الصلاة" else "اقترب وقت $name"
    }

    fun kahfEnabled(ctx: Context): Boolean =
        prefs(ctx).getBoolean(KEY_KAHF_ENABLED, false)

    fun adhkarEnabled(ctx: Context): Boolean =
        prefs(ctx).getBoolean(KEY_ADHKAR_ENABLED, false)

    fun schedulePrayers(
        ctx: Context,
        prayers: List<Map<String, Any?>>,
        config: Map<String, Any?>? = null,
    ) {
        // نخزّن إعدادات الحساب أصليةً الأول (ع٢) عشان إعادة الحساب بعدين
        // ما تعتمدش على فتح التطبيق.
        if (config != null) savePrayerConfig(ctx, config)
        schedulePrayerList(ctx, prayers)
    }

    private fun savePrayerConfig(ctx: Context, config: Map<String, Any?>) {
        // الدقائق هي المصدر الأساسي؛ العَلم القديم يُستخدم كترحيل فقط.
        val minutes = (config["preAlertMinutes"] as? Number)?.toInt()
            ?: if ((config["preAlert"] as? Boolean) == false) 0 else 10
        val editor = prefs(ctx).edit()
            .putBoolean(KEY_PRAYER_ENABLED, config["enabled"] as? Boolean ?: false)
            .putBoolean(KEY_PRAYER_PRE_ALERT, config["preAlert"] as? Boolean ?: true)
            .putInt(KEY_PRAYER_PRE_ALERT_MINUTES, minutes.coerceIn(0, 30))
            .putInt(
                KEY_PRAYER_DAYS,
                ((config["days"] as? Number)?.toInt() ?: 30).coerceIn(1, 60),
            )
            .putString(KEY_PRAYER_TIMEZONE, TimeZone.getDefault().id)
        // الإحداثيات كنص عشان الدقة الكاملة (SharedPreferences مفيهاش Double).
        (config["latitude"] as? Number)?.let {
            editor.putString(KEY_PRAYER_LATITUDE, it.toDouble().toString())
        }
        (config["longitude"] as? Number)?.let {
            editor.putString(KEY_PRAYER_LONGITUDE, it.toDouble().toString())
        }
        (config["areaName"] as? String)?.let {
            editor.putString(KEY_PRAYER_AREA_NAME, it)
        }
        editor.apply()
    }

    private fun cancelStoredPrayers(ctx: Context) {
        val old = prefs(ctx).getString(KEY_PRAYERS, null) ?: return
        try {
            val previous = JSONArray(old)
            for (i in 0 until previous.length()) {
                val pid = previous.getJSONObject(i).getInt("id")
                cancel(ctx, pid)
                cancel(ctx, pid + 10_000)
            }
        } catch (e: Exception) {
            recordScheduleError(ctx, "cancelStoredPrayers", e)
        }
    }

    private fun schedulePrayerList(ctx: Context, prayers: List<Map<String, Any?>>) {
        // نلغي أي جدولة قديمة الأول، عشان إيقاف الأذان يشتغل فعليًا.
        cancelStoredPrayers(ctx)

        val preAlertMinutes =
            prefs(ctx).getInt(KEY_PRAYER_PRE_ALERT_MINUTES, 10).coerceIn(0, 30)
        val arr = JSONArray()
        val now = System.currentTimeMillis()
        for (p in prayers) {
            val id = (p["id"] as? Number)?.toInt() ?: continue
            val time = (p["timeMillis"] as? Number)?.toLong() ?: continue
            val preTime = (p["preTimeMillis"] as? Number)?.toLong()
            val title = p["title"] as? String ?: "الصلاة"
            val body = p["body"] as? String ?: ""
            val preTitle = (p["preTitle"] as? String)?.takeIf { it.isNotBlank() }
                ?: prePrayerTitle(title)
            val obj = JSONObject()
                .put("id", id)
                .put("timeMillis", time)
                .put("title", title)
                .put("body", body)
                .put("preTitle", preTitle)
            if (preTime != null) obj.put("preTimeMillis", preTime)
            arr.put(obj)
            scheduleAlarm(ctx, id, time, title, body, "prayer", 0)
            if (preTime != null && preTime > now) {
                val label = if (preAlertMinutes >= 30) "نصف ساعة"
                else "${arabicDigits(preAlertMinutes.toString())} دقائق"
                scheduleAlarm(
                    ctx,
                    id + 10_000,
                    preTime,
                    preTitle,
                    "باقي $label على الأذان",
                    "pre_prayer",
                    0,
                )
            }
        }
        prefs(ctx).edit().putString(KEY_PRAYERS, arr.toString()).apply()
    }

    /// تجديد جدولة الأذان أصليةً (ع٢): لو الإعدادات مخزّنة والمفعّلة،
    /// نعيد حساب المواقيت في Kotlin من اليوم لعدد الأيام المخزّن — عند
    /// الإقلاع/تغيير المنطقة الزمنية ([force])، أو لما التغطية المخزّنة
    /// تقرب تخلص، أو المنطقة الزمنية اتغيرت. كده الأذان ما يقفش بعد
    /// ٣٠ يوم حتى لو التطبيق ما اتفتحش. من غير إعدادات مخزّنة (تثبيت
    /// قديم لسه ما اتفتحش بعد التحديث) نرجع للسلوك القديم: إعادة
    /// تسجيل المخزّن بس، من غير ما نخترع إحداثيات.
    fun refreshPrayers(ctx: Context, force: Boolean = false) {
        val p = prefs(ctx)
        if (!p.contains(KEY_PRAYER_ENABLED)) {
            rescheduleStoredPrayers(ctx)
            return
        }
        if (!p.getBoolean(KEY_PRAYER_ENABLED, false)) {
            // الأذان مقفول فعليًا — ما نرجّعوش من المخزّن.
            cancelStoredPrayers(ctx)
            p.edit().remove(KEY_PRAYERS).apply()
            return
        }
        val days = p.getInt(KEY_PRAYER_DAYS, 30).coerceIn(1, 60)
        val now = System.currentTimeMillis()
        val timezoneChanged =
            p.getString(KEY_PRAYER_TIMEZONE, null) != TimeZone.getDefault().id
        val coverageLow =
            storedPrayerCoverageEnd(ctx) < now + (days / 2).coerceAtLeast(1) * 86_400_000L
        if (force || timezoneChanged || coverageLow) {
            try {
                val generated = generatePrayers(ctx, days)
                if (!generated.isNullOrEmpty()) {
                    schedulePrayerList(ctx, generated)
                    p.edit()
                        .putString(KEY_PRAYER_TIMEZONE, TimeZone.getDefault().id)
                        .apply()
                    return
                }
                recordScheduleError(
                    ctx,
                    "refreshPrayers",
                    IllegalStateException("توليد المواقيت رجع فاضي أو إحداثيات غير صالحة"),
                )
            } catch (e: Exception) {
                recordScheduleError(ctx, "refreshPrayers", e)
            }
        }
        rescheduleStoredPrayers(ctx)
    }

    private fun storedPrayerCoverageEnd(ctx: Context): Long {
        val stored = prefs(ctx).getString(KEY_PRAYERS, null) ?: return 0L
        var best = 0L
        try {
            val arr = JSONArray(stored)
            for (i in 0 until arr.length()) {
                val time = arr.getJSONObject(i).optLong("timeMillis", 0L)
                if (time > best) best = time
            }
        } catch (e: Exception) {
            recordScheduleError(ctx, "storedPrayerCoverageEnd", e)
        }
        return best
    }

    /// توليد قائمة الصلوات بنفس صيغة Dart بالضبط: نفس المعرّفات
    /// (100 + اليوم×10 + ترتيب الصلاة في قائمة اليوم شاملة الشروق)،
    /// نفس العناوين والنصوص، ونفس التقريب لأعلى لدقيقة كاملة.
    private fun generatePrayers(ctx: Context, days: Int): List<Map<String, Any?>>? {
        val p = prefs(ctx)
        val latitude = p.getString(KEY_PRAYER_LATITUDE, null)?.toDoubleOrNull()
        val longitude = p.getString(KEY_PRAYER_LONGITUDE, null)?.toDoubleOrNull()
        if (latitude == null || longitude == null ||
            latitude !in -90.0..90.0 || longitude !in -180.0..180.0
        ) {
            return null
        }
        val preAlert = p.getBoolean(KEY_PRAYER_PRE_ALERT, true)
        val preAlertMinutes =
            p.getInt(KEY_PRAYER_PRE_ALERT_MINUTES, 10).coerceIn(0, 30)
        // ترتيب الصلاة في قائمة اليوم (الشروق ١ مش صلاة وبيتخطى).
        val definitions = listOf(
            Triple(0, "fajr", "الفجر"),
            Triple(2, "dhuhr", "الظهر"),
            Triple(3, "asr", "العصر"),
            Triple(4, "maghrib", "المغرب"),
            Triple(5, "isha", "العشاء"),
        )
        val now = System.currentTimeMillis()
        val out = ArrayList<Map<String, Any?>>()
        for (d in 0 until days) {
            // يوم تقويمي (مش ٢٤ ساعة مطلقة) عشان التوقيت الصيفي.
            val day = Calendar.getInstance().apply {
                add(Calendar.DAY_OF_YEAR, d)
                set(Calendar.HOUR_OF_DAY, 0)
                set(Calendar.MINUTE, 0)
                set(Calendar.SECOND, 0)
                set(Calendar.MILLISECOND, 0)
            }
            // فرق توقيت النظام في التاريخ ده نفسه (صيفي/شتوي/سفر).
            val tzOffsetHours = day.timeZone.getOffset(day.timeInMillis) / 3_600_000.0
            val hours = PrayerCalc.hoursFor(
                year = day.get(Calendar.YEAR),
                month = day.get(Calendar.MONTH) + 1,
                day = day.get(Calendar.DAY_OF_MONTH),
                latitude = latitude,
                longitude = longitude,
                tzOffsetHours = tzOffsetHours,
            )
            for ((index, key, name) in definitions) {
                val totalMinutes = ceil(hours.getValue(key) * 60).toInt()
                val at = (day.clone() as Calendar).apply {
                    set(Calendar.HOUR_OF_DAY, (totalMinutes / 60) % 24)
                    set(Calendar.MINUTE, totalMinutes % 60)
                    set(Calendar.SECOND, 0)
                    set(Calendar.MILLISECOND, 0)
                }
                if (at.timeInMillis <= now) continue
                val item = HashMap<String, Any?>()
                item["id"] = 100 + d * 10 + index
                item["timeMillis"] = at.timeInMillis
                item["title"] = "حان وقت $name"
                item["body"] = "$name — ${timeLabel(at)}. تقبّل الله."
                item["preTitle"] = "اقترب وقت $name"
                val preTime = at.timeInMillis - preAlertMinutes * 60_000L
                if (preAlert && preAlertMinutes > 0 && preTime > now) {
                    item["preTimeMillis"] = preTime
                }
                out.add(item)
            }
        }
        return out
    }

    /// نفس `timeLabel` في Dart: ساعة ١٢ بأرقام عربية و«ص»/«م».
    private fun timeLabel(at: Calendar): String {
        val h24 = at.get(Calendar.HOUR_OF_DAY)
        val h = if (h24 % 12 == 0) 12 else h24 % 12
        val minute = at.get(Calendar.MINUTE).toString().padStart(2, '0')
        val suffix = if (h24 < 12) "ص" else "م"
        return "${arabicDigits(h.toString())}:${arabicDigits(minute)} $suffix"
    }

    private fun arabicDigits(text: String): String =
        text.map { c -> if (c in '0'..'9') '٠' + (c - '0') else c }.joinToString("")

    fun setSalawat(ctx: Context, enabled: Boolean, intervalMinutes: Int) {
        val p = prefs(ctx)
        val wasEnabled = p.getBoolean(KEY_SALAWAT_ENABLED, false)
        val oldInterval = p.getInt(KEY_SALAWAT_INTERVAL, 0)
        val existingNext = p.getLong(KEY_SALAWAT_NEXT, 0L)
        val now = System.currentTimeMillis()
        p.edit()
            .putBoolean(KEY_SALAWAT_ENABLED, enabled)
            .putInt(KEY_SALAWAT_INTERVAL, intervalMinutes)
            .apply()
        if (enabled) {
            // إذا كان هناك منبّه قادم لنفس الفاصل الزمني، لا نؤجله عند كل فتح للتطبيق.
            val next = if (wasEnabled && oldInterval == intervalMinutes && existingNext > now) {
                existingNext
            } else {
                now + intervalMinutes * 60_000L
            }
            scheduleAlarm(
                ctx,
                SALAWAT_ID,
                next,
                "صلي على النبي ﷺ",
                "اللهم صلِّ على محمد وعلى آل محمد",
                "salawat",
                intervalMinutes,
            )
        } else {
            cancel(ctx, SALAWAT_ID)
        }
    }

    fun salawatEnabled(ctx: Context): Boolean =
        prefs(ctx).getBoolean(KEY_SALAWAT_ENABLED, false)

    /// يتأكد إن منبّه الصلاة على النبي مسجّل فعلًا عند النظام.
    /// لو فيه موعد قادم محفوظ ولسه في المستقبل، نعيد تسجيله عليه (من غير ما
    /// نأجّله)؛ ولو مفيش، نجدوله من الآن + الفاصل. بيتنادى من شبكة الأمان
    /// الدورية (MishkatHealJobService) عشان التذكير ما يقفش لو النظام لغاه.
    fun ensureSalawatScheduled(ctx: Context) {
        if (!salawatEnabled(ctx)) return
        val interval = prefs(ctx).getInt(KEY_SALAWAT_INTERVAL, 5).coerceAtLeast(1)
        val now = System.currentTimeMillis()
        val saved = prefs(ctx).getLong(KEY_SALAWAT_NEXT, 0L)
        val target = if (saved > now) saved else now + interval * 60_000L
        scheduleAlarm(
            ctx,
            SALAWAT_ID,
            target,
            "صلي على النبي ﷺ",
            "اللهم صلِّ على محمد وعلى آل محمد",
            "salawat",
            interval,
        )
    }

    /// «صوّت حتى في الوضع الصامت» — افتراضيًا مفعّل.
    fun setSalawatLoud(ctx: Context, enabled: Boolean) {
        prefs(ctx).edit().putBoolean(KEY_SALAWAT_LOUD, enabled).apply()
    }

    fun isSalawatLoud(ctx: Context): Boolean =
        prefs(ctx).getBoolean(KEY_SALAWAT_LOUD, true)

    /// اهتزاز الأذان: مفتاح ومدّة قصوى بالدقائق (١–٣٠).
    fun setAdhanVibration(ctx: Context, enabled: Boolean, minutes: Int) {
        prefs(ctx).edit()
            .putBoolean(KEY_ADHAN_VIBRATION, enabled)
            .putInt(KEY_ADHAN_VIBRATION_MINUTES, minutes.coerceIn(1, 30))
            .apply()
    }

    fun isAdhanVibration(ctx: Context): Boolean =
        prefs(ctx).getBoolean(KEY_ADHAN_VIBRATION, false)

    fun adhanVibrationMinutes(ctx: Context): Int =
        prefs(ctx).getInt(KEY_ADHAN_VIBRATION_MINUTES, 30).coerceIn(1, 30)

    /// أوقات الهدوء: توقف صوت التذكير فقط بين [start] و[end] (افتراضيًا ١١م – ٦ص).
    fun setQuietHours(ctx: Context, enabled: Boolean) {
        prefs(ctx).edit().putBoolean(KEY_QUIET_HOURS, enabled).apply()
    }

    fun setQuietWindow(ctx: Context, startHour: Int, endHour: Int) {
        prefs(ctx).edit()
            .putInt(KEY_QUIET_START, startHour.coerceIn(0, 23))
            .putInt(KEY_QUIET_END, endHour.coerceIn(0, 23))
            .apply()
    }

    fun quietStart(ctx: Context): Int = prefs(ctx).getInt(KEY_QUIET_START, 23)
    fun quietEnd(ctx: Context): Int = prefs(ctx).getInt(KEY_QUIET_END, 6)

    fun quietEnabled(ctx: Context): Boolean =
        prefs(ctx).getBoolean(KEY_QUIET_HOURS, true)

    fun isQuietHours(ctx: Context): Boolean = quietEnabled(ctx) && quietNow(ctx)

    private fun quietNow(ctx: Context): Boolean {
        val hour = java.util.Calendar.getInstance().get(java.util.Calendar.HOUR_OF_DAY)
        val start = quietStart(ctx)
        val end = quietEnd(ctx)
        return if (start == end) {
            false
        } else if (start > end) {
            hour >= start || hour < end
        } else {
            hour in start until end
        }
    }

    fun nextSalawatTime(ctx: Context): Long? {
        val next = prefs(ctx).getLong(KEY_SALAWAT_NEXT, 0L)
        return if (next > System.currentTimeMillis()) next else null
    }

    fun scheduleKahfReminder(ctx: Context, enabled: Boolean) {
        prefs(ctx).edit().putBoolean(KEY_KAHF_ENABLED, enabled).apply()
        if (!enabled) {
            cancel(ctx, KAHF_ID)
            return
        }
        val cal = java.util.Calendar.getInstance().apply {
            set(java.util.Calendar.HOUR_OF_DAY, 10)
            set(java.util.Calendar.MINUTE, 0)
            set(java.util.Calendar.SECOND, 0)
            set(java.util.Calendar.MILLISECOND, 0)
            while (get(java.util.Calendar.DAY_OF_WEEK) != java.util.Calendar.FRIDAY ||
                timeInMillis <= System.currentTimeMillis()
            ) {
                add(java.util.Calendar.DAY_OF_YEAR, 1)
            }
        }
        scheduleAlarm(
            ctx,
            KAHF_ID,
            cal.timeInMillis,
            "جمعة مباركة · سورة الكهف",
            "نور ما بين الجمعتين — افتح المصحف واقرأ سورة الكهف.",
            "kahf",
            0,
        )
    }

    fun scheduleAdhkarReminders(ctx: Context, enabled: Boolean) {
        prefs(ctx).edit().putBoolean(KEY_ADHKAR_ENABLED, enabled).apply()
        if (!enabled) {
            cancel(ctx, ADHKAR_MORNING_ID)
            cancel(ctx, ADHKAR_EVENING_ID)
            return
        }
        val now = System.currentTimeMillis()
        val morning = java.util.Calendar.getInstance().apply {
            set(java.util.Calendar.HOUR_OF_DAY, 7)
            set(java.util.Calendar.MINUTE, 0)
            set(java.util.Calendar.SECOND, 0)
            set(java.util.Calendar.MILLISECOND, 0)
            if (timeInMillis <= now) add(java.util.Calendar.DAY_OF_YEAR, 1)
        }
        scheduleAlarm(
            ctx,
            ADHKAR_MORNING_ID,
            morning.timeInMillis,
            "أذكار الصباح",
            "أصبحنا وأصبح الملك لله — حصّن يومك بأذكار الصباح.",
            "adhkar_morning",
            0,
        )
        val evening = java.util.Calendar.getInstance().apply {
            set(java.util.Calendar.HOUR_OF_DAY, 17)
            set(java.util.Calendar.MINUTE, 0)
            set(java.util.Calendar.SECOND, 0)
            set(java.util.Calendar.MILLISECOND, 0)
            if (timeInMillis <= now) add(java.util.Calendar.DAY_OF_YEAR, 1)
        }
        scheduleAlarm(
            ctx,
            ADHKAR_EVENING_ID,
            evening.timeInMillis,
            "أذكار المساء",
            "أمسينا وأمسى الملك لله — لا تنسَ أذكار المساء.",
            "adhkar_evening",
            0,
        )
    }

    fun rescheduleExtras(ctx: Context) {
        // ما نفترضش التفعيل (م١٦): غياب المفتاح = مش مفعّل، والمقفول
        // فعليًا بنلغي أي منبّه باقي له بدل ما نرجّعه.
        if (kahfEnabled(ctx)) {
            scheduleKahfReminder(ctx, true)
        } else {
            cancel(ctx, KAHF_ID)
        }
        if (adhkarEnabled(ctx)) {
            scheduleAdhkarReminders(ctx, true)
        } else {
            cancel(ctx, ADHKAR_MORNING_ID)
            cancel(ctx, ADHKAR_EVENING_ID)
        }
    }

    /// يعيد تسجيل كل منبّهات الصلوات المستقبلية المخزّنة — بيتنادى بعد كل
    /// أذان وبعد إعادة التشغيل/تحديث التطبيق/تغيير الوقت.
    fun rescheduleStoredPrayers(ctx: Context) {
        val stored = prefs(ctx).getString(KEY_PRAYERS, null) ?: return
        val now = System.currentTimeMillis()
        try {
            val arr = JSONArray(stored)
            for (i in 0 until arr.length()) {
                val o = arr.getJSONObject(i)
                val time = o.getLong("timeMillis")
                if (time <= now) continue
                val pid = o.getInt("id")
                val title = o.getString("title")
                scheduleAlarm(
                    ctx,
                    pid,
                    time,
                    title,
                    o.getString("body"),
                    "prayer",
                    0,
                )
                val preTime = o.optLong("preTimeMillis", 0L)
                if (preTime > now) {
                    scheduleAlarm(
                        ctx,
                        pid + 10_000,
                        preTime,
                        o.optString("preTitle").takeIf { it.isNotBlank() }
                            ?: prePrayerTitle(title),
                        "باقي ١٠ دقائق على الأذان",
                        "pre_prayer",
                        0,
                    )
                }
            }
        } catch (e: Exception) {
            recordScheduleError(ctx, "rescheduleStoredPrayers", e)
        }
    }

    fun nextPrayerTime(ctx: Context): Long? {
        val stored = prefs(ctx).getString(KEY_PRAYERS, null) ?: return null
        val now = System.currentTimeMillis()
        var best: Long? = null
        try {
            val arr = JSONArray(stored)
            for (i in 0 until arr.length()) {
                val time = arr.getJSONObject(i).getLong("timeMillis")
                if (time > now && (best == null || time < best!!)) best = time
            }
        } catch (e: Exception) {
            recordScheduleError(ctx, "nextPrayerTime", e)
        }
        return best
    }

    /// آخر نتيجة لتشغيل صوت التذكير — تظهر في شاشة التشخيص.
    fun recordSalawatResult(ctx: Context, status: String, reason: String) {
        ctx.getSharedPreferences(SALAWAT_PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString("last_status", status)
            .putString("last_reason", reason)
            .putLong("last_time", System.currentTimeMillis())
            .apply()
    }

    fun lastSalawat(ctx: Context): Map<String, Any?> {
        val p = ctx.getSharedPreferences(SALAWAT_PREFS, Context.MODE_PRIVATE)
        return mapOf(
            "lastStatus" to p.getString("last_status", null),
            "lastReason" to p.getString("last_reason", null),
            "lastTime" to p.getLong("last_time", 0L),
        )
    }

    fun scheduleAlarm(
        ctx: Context,
        id: Int,
        timeMillis: Long,
        title: String,
        body: String,
        type: String,
        intervalMinutes: Int,
    ) {
        try {
            scheduleAlarmInternal(ctx, id, timeMillis, title, body, type, intervalMinutes)
        } catch (e: Exception) {
            // فشل منبّه واحد ما يوقعش بقية الجدولة، بس يتسجّل للتشخيص (م١٠).
            recordScheduleError(ctx, "scheduleAlarm/$type/$id", e)
        }
    }

    private fun scheduleAlarmInternal(
        ctx: Context,
        id: Int,
        timeMillis: Long,
        title: String,
        body: String,
        type: String,
        intervalMinutes: Int,
    ) {
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(ctx, AlarmReceiver::class.java).apply {
            putExtra("id", id)
            putExtra("title", title)
            putExtra("body", body)
            putExtra("type", type)
            putExtra("interval", intervalMinutes)
        }
        val pi = PendingIntent.getBroadcast(
            ctx,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        if (Build.VERSION.SDK_INT >= 21 && (Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms())) {
            val showIntent = ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)?.let { launch ->
                PendingIntent.getActivity(
                    ctx,
                    id,
                    launch,
                    PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                )
            }
            am.setAlarmClock(AlarmManager.AlarmClockInfo(timeMillis, showIntent), pi)
        } else {
            am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, timeMillis, pi)
        }
        if (type == "salawat") {
            prefs(ctx).edit().putLong(KEY_SALAWAT_NEXT, timeMillis).apply()
        }
    }

    fun cancel(ctx: Context, id: Int) {
        try {
            val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
            val intent = Intent(ctx, AlarmReceiver::class.java)
            val pi = PendingIntent.getBroadcast(
                ctx,
                id,
                intent,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
            am.cancel(pi)
        } catch (e: Exception) {
            recordScheduleError(ctx, "cancel/$id", e)
        }
        if (id == SALAWAT_ID) {
            prefs(ctx).edit().remove(KEY_SALAWAT_NEXT).apply()
        }
    }

    fun cancelAll(ctx: Context) {
        // نلغي كل المنبّهات بما فيها الكهف/الأذكار (ص١٨)، ونقفل حالات
        // التفعيل عشان شبكة الأمان ما ترجّعهاش — من غير ما نمسح تفضيلات
        // الهدوء أو الفاصل أو إعدادات الحساب بلا داعٍ.
        cancelStoredPrayers(ctx)
        cancel(ctx, SALAWAT_ID)
        cancel(ctx, KAHF_ID)
        cancel(ctx, ADHKAR_MORNING_ID)
        cancel(ctx, ADHKAR_EVENING_ID)
        prefs(ctx).edit()
            .remove(KEY_PRAYERS)
            .remove(KEY_SALAWAT_NEXT)
            .putBoolean(KEY_PRAYER_ENABLED, false)
            .putBoolean(KEY_SALAWAT_ENABLED, false)
            .putBoolean(KEY_KAHF_ENABLED, false)
            .putBoolean(KEY_ADHKAR_ENABLED, false)
            .apply()
    }

    fun postNotification(ctx: Context, id: Int, title: String, body: String) {
        createChannels(ctx)
        val launch = ctx.packageManager.getLaunchIntentForPackage(ctx.packageName)?.apply {
            if (id == SALAWAT_ID) putExtra("mishkat_open", "salawat")
            addFlags(Intent.FLAG_ACTIVITY_SINGLE_TOP or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val pi = if (launch != null) {
            PendingIntent.getActivity(
                ctx,
                id,
                launch,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
            )
        } else {
            null
        }
        val channel = if (id == SALAWAT_ID) CHANNEL_SALAWAT else CHANNEL_AZAN_VOICE
        val builder = NotificationCompat.Builder(ctx, channel)
            .setSmallIcon(R.drawable.ic_stat_mishkat)
            .setContentTitle(title)
            .setContentText(body)
            .setStyle(NotificationCompat.BigTextStyle().bigText(body))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setAutoCancel(true)
            .setContentIntent(pi)
        if (id != SALAWAT_ID && Build.VERSION.SDK_INT < 26) {
            // قبل أندرويد ٨ مفيش قنوات: الاهتزاز هنا، والصوت من AdhanService
            // (عشان مايبقاش في صوتين ورا بعض).
            builder.setVibrate(longArrayOf(0, 300, 150, 300))
        }
        try {
            NotificationManagerCompat.from(ctx).notify(id, builder.build())
        } catch (e: SecurityException) {
            recordScheduleError(ctx, "postNotification/$id", e)
        }
    }
}
