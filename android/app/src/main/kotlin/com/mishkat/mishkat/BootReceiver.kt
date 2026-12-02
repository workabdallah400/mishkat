package com.mishkat.mishkat

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/// إعادة جدولة كل المنبّهات لنفس الأسباب:
/// إعادة تشغيل الجهاز، تحديث التطبيق، تغيير وقت النظام، تغيير المنطقة الزمنية.
object BootReschedule {
    fun rescheduleAll(context: Context) {
        NotificationScheduler.createChannels(context)
        NotificationScheduler.rescheduleStoredPrayers(context)

        if (NotificationScheduler.salawatEnabled(context)) {
            val interval = context
                .getSharedPreferences("mishkat_notifications", Context.MODE_PRIVATE)
                .getInt("salawat_interval", 5)
            NotificationScheduler.scheduleAlarm(
                context,
                NotificationScheduler.SALAWAT_ID,
                System.currentTimeMillis() + interval * 60_000L,
                "صلي على النبي ﷺ",
                "اللهم صلِّ على محمد وعلى آل محمد",
                "salawat",
                interval,
            )
        }

        // آية الفتح: نعيد تشغيل الخدمة الخفيفة بعد إعادة تشغيل الجهاز.
        // وبنحط محاولة تانية بعد ٣٠ ثانية لو شاومي أخّرت التشغيل.
        NotificationScheduler.rescheduleExtras(context)
        AyahUnlockService.startIfEnabled(context)
        AyahWatchdog.schedule(context, 30_000L)
    }
}

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED -> BootReschedule.rescheduleAll(context)
        }
    }
}
