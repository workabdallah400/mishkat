package com.mishkat.mishkat

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/// يستقبل المنبّه في وقت الصلاة/التذكير ويعرض الإشعار،
/// ثم يعيد جدولة التذكير أو بقية الصلوات.
class AlarmReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        // أي بث بيوصلك معناه إن التطبيق لسه مش مقفول بالقوة — نتأكد إن
        // شبكة الأمان الدورية مسجّلة من غير ما نستنى فتح التطبيق.
        MishkatHealJobService.ensureScheduled(context)
        val id = intent.getIntExtra("id", 0)
        val title = intent.getStringExtra("title") ?: "مِشكاة"
        val body = intent.getStringExtra("body") ?: ""
        val type = intent.getStringExtra("type") ?: "prayer"
        val interval = intent.getIntExtra("interval", 0)

        val quiet = type == "salawat" && NotificationScheduler.isQuietHours(context)
        val shownBody = if (quiet) {
            val end = NotificationScheduler.quietEnd(context)
            val label = if (end < 12) "$end صباحًا" else if (end == 12) "١٢ ظهرًا" else "${end - 12} مساءً"
            "$body\nالصوت متوقف مؤقتًا لحد $label"
        } else {
            body
        }

        // إذا كان الأذان يشتغل الآن، نؤجل تنبيه الصلاة على النبي ٥ دقائق ولا نعرضه فوقه.
        if (type == "salawat" && AdhanService.isPlaying) {
            val delay = maxOf(5, interval)
            NotificationScheduler.scheduleAlarm(
                context,
                id,
                System.currentTimeMillis() + delay * 60_000L,
                title,
                body,
                "salawat",
                interval,
            )
            return
        }

        // الإشعار بيوصل دايمًا — أوقات الهدوء توقف الصوت بس.
        NotificationScheduler.postNotification(context, id, title, shownBody)

        if (type == "salawat") {
            if (quiet) {
                NotificationScheduler.recordSalawatResult(
                    context,
                    "quiet",
                    "أوقات الهدوء — الصوت اتوقف والإشعار وصل",
                )
            } else {
                val pending = goAsync()
                SalawatVoice.play(context) { pending.finish() }
            }

            if (interval > 0 && NotificationScheduler.salawatEnabled(context)) {
                NotificationScheduler.scheduleAlarm(
                    context,
                    id,
                    System.currentTimeMillis() + interval * 60_000L,
                    title,
                    body,
                    "salawat",
                    interval,
                )
            }
        } else if (type == "prayer") {
            // الأذان الكامل على مسار المنبّه — يكمّل في الخلفية حتى لو الجهاز صامت.
            AdhanService.play(context, title = title)
            // الأذان ما يقفش بعد ٣٠ يوم (ع٢): كل منبّه بيجدّد الجدولة،
            // ولو التغطية قربت تخلص بيعيد الحساب أصليةً من الإعدادات.
            NotificationScheduler.refreshPrayers(context)
        } else if (type == "kahf") {
            // نحترم حالة التفعيل المخزّنة فعليًا (م١٦): لو اتقفل بعد
            // الجدولة وقبل الاستلام، الاستلام ما يرجّعوش.
            if (NotificationScheduler.kahfEnabled(context)) {
                NotificationScheduler.scheduleKahfReminder(context, true)
            } else {
                NotificationScheduler.cancel(
                    context,
                    NotificationScheduler.KAHF_ID,
                )
            }
        } else if (type == "adhkar_morning" || type == "adhkar_evening") {
            if (NotificationScheduler.adhkarEnabled(context)) {
                NotificationScheduler.scheduleAdhkarReminders(context, true)
            } else {
                NotificationScheduler.cancel(
                    context,
                    NotificationScheduler.ADHKAR_MORNING_ID,
                )
                NotificationScheduler.cancel(
                    context,
                    NotificationScheduler.ADHKAR_EVENING_ID,
                )
            }
        }
    }
}
