package com.mishkat.mishkat

import android.app.AlarmManager
import android.app.PendingIntent
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.util.Log

/// حارس خدمة آية الفتح.
///
/// شاومي (وبعض الشركات) بتقتل الخدمة الأمامية لما تسحب التطبيق من قائمة
/// التطبيقات الأخيرة، ووقتها `USER_PRESENT` مابيوصلش حد. الحل: منبّه دوري
/// خفيف كل ٤٥ دقيقة يشيك إن الخدمة شغّالة ويشغّلها تاني لو اتقتلت.
/// المنبّه بيفضل مجدول بعد إعادة التشغيل (BootReceiver) وبعد أي إغلاق.
/// الفاصل ٣٠–٦٠ دقيقة (مش exact) عشان البطارية وسياسات Play.
object AyahWatchdog {
    private const val TAG = "MishkatAyah"
    private const val REQUEST = 720001
    private const val ACTION = "com.mishkat.mishkat.AYAH_WATCHDOG"
    private const val INTERVAL_MS = 45 * 60_000L

    fun schedule(context: Context, afterMs: Long = INTERVAL_MS) {
        if (!AyahUnlockService.isEnabled(context)) {
            cancel(context)
            return
        }
        val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val whenMs = System.currentTimeMillis() + afterMs.coerceAtLeast(5_000L)
        val pi = pending(context)
        try {
            if (Build.VERSION.SDK_INT >= 23) {
                // غير دقيق عمدًا: النظام يجمّعه مع منبّهات تانية، وده مقبول
                // (المطلوب إن الخدمة ترجع خلال أقل من ساعة، مش في ثانية محددة).
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, whenMs, pi)
            } else {
                am.set(AlarmManager.RTC_WAKEUP, whenMs, pi)
            }
            Log.d(TAG, "watchdog in ${afterMs}ms")
        } catch (e: SecurityException) {
            try {
                am.set(AlarmManager.RTC_WAKEUP, whenMs, pi)
            } catch (ignored: Exception) {
                Log.e(TAG, "watchdog schedule failed", e)
            }
        } catch (e: Exception) {
            Log.e(TAG, "watchdog schedule failed", e)
        }
    }

    fun cancel(context: Context) {
        try {
            val am = context.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            am?.cancel(pending(context))
        } catch (_: Exception) {
        }
    }

    private fun pending(context: Context): PendingIntent = PendingIntent.getBroadcast(
        context,
        REQUEST,
        Intent(context, AyahWatchdogReceiver::class.java).setAction(ACTION),
        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
    )
}

class AyahWatchdogReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        try {
            if (AyahUnlockService.isEnabled(context)) {
                Log.d("MishkatAyah", "watchdog tick — restarting service")
                AyahUnlockService.start(context)
            }
        } catch (e: Throwable) {
            Log.e("MishkatAyah", "watchdog start failed", e)
        }
        AyahWatchdog.schedule(context)
    }
}
