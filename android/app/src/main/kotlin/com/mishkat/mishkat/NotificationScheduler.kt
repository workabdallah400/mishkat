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

    fun schedulePrayers(ctx: Context, prayers: List<Map<String, Any?>>) {
        // نلغي أي جدولة قديمة الأول، عشان إيقاف الأذان يشتغل فعليًا.
        val old = prefs(ctx).getString(KEY_PRAYERS, null)
        if (old != null) {
            try {
                val previous = JSONArray(old)
                for (i in 0 until previous.length()) {
                    val pid = previous.getJSONObject(i).getInt("id")
                    cancel(ctx, pid)
                    cancel(ctx, pid + 10_000)
                }
            } catch (_: Exception) {
            }
        }

        val arr = JSONArray()
        val now = System.currentTimeMillis()
        for (p in prayers) {
            val id = (p["id"] as? Number)?.toInt() ?: continue
            val time = (p["timeMillis"] as? Number)?.toLong() ?: continue
            val preTime = (p["preTimeMillis"] as? Number)?.toLong()
            val title = p["title"] as? String ?: "الصلاة"
            val body = p["body"] as? String ?: ""
            val obj = JSONObject()
                .put("id", id)
                .put("timeMillis", time)
                .put("title", title)
                .put("body", body)
            if (preTime != null) obj.put("preTimeMillis", preTime)
            arr.put(obj)
            scheduleAlarm(ctx, id, time, title, body, "prayer", 0)
            if (preTime != null && preTime > now) {
                scheduleAlarm(
                    ctx,
                    id + 10_000,
                    preTime,
                    "اقترب وقت صلاة $title",
                    "باقي ١٠ دقائق على الأذان",
                    "pre_prayer",
                    0,
                )
            }
        }
        prefs(ctx).edit().putString(KEY_PRAYERS, arr.toString()).apply()
    }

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

    /// «صوّت حتى في الوضع الصامت» — افتراضيًا مفعّل.
    fun setSalawatLoud(ctx: Context, enabled: Boolean) {
        prefs(ctx).edit().putBoolean(KEY_SALAWAT_LOUD, enabled).apply()
    }

    fun isSalawatLoud(ctx: Context): Boolean =
        prefs(ctx).getBoolean(KEY_SALAWAT_LOUD, true)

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
        val p = prefs(ctx)
        if (p.getBoolean(KEY_KAHF_ENABLED, true)) scheduleKahfReminder(ctx, true)
        if (p.getBoolean(KEY_ADHKAR_ENABLED, true)) scheduleAdhkarReminders(ctx, true)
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
                        "اقترب وقت صلاة $title",
                        "باقي ١٠ دقائق على الأذان",
                        "pre_prayer",
                        0,
                    )
                }
            }
        } catch (_: Exception) {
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
        } catch (_: Exception) {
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
        val am = ctx.getSystemService(Context.ALARM_SERVICE) as AlarmManager
        val intent = Intent(ctx, AlarmReceiver::class.java)
        val pi = PendingIntent.getBroadcast(
            ctx,
            id,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        am.cancel(pi)
        if (id == SALAWAT_ID) {
            prefs(ctx).edit().remove(KEY_SALAWAT_NEXT).apply()
        }
    }

    fun cancelAll(ctx: Context) {
        val stored = prefs(ctx).getString(KEY_PRAYERS, null)
        if (stored != null) {
            try {
                val arr = JSONArray(stored)
                for (i in 0 until arr.length()) {
                    val pid = arr.getJSONObject(i).getInt("id")
                    cancel(ctx, pid)
                    cancel(ctx, pid + 10_000)
                }
            } catch (_: Exception) {
            }
        }
        cancel(ctx, SALAWAT_ID)
        prefs(ctx).edit().clear().apply()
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
        } catch (_: SecurityException) {
        }
    }
}
