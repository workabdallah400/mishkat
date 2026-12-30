package com.mishkat.mishkat

import android.app.AlarmManager
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.media.AudioManager
import android.os.Build
import android.util.Log

/// «حوّل الموبايل لاهتزاز بعد الأذان» — اختيار من المستخدم بمدّة أقصاها ٣٠ دقيقة،
/// وبعدها يرجع لوضعه الطبيعي (اللي كان عليه قبل الأذان).
///
/// تغيير وضع الرنين (AudioManager.setRingerMode) من أندرويد ٦ محتاج إذن
/// «الوصول إلى عدم الإزعاج» (ACCESS_NOTIFICATION_POLICY) — بنقرأ حالته
/// ونوجّه المستخدم للإعدادات وقت اللزوم.
object AdhanRinger {
    private const val TAG = "MishkatAdhan"
    private const val PREFS = "mishkat_adhan"
    private const val KEY_ENABLED = "vibrate_after_adhan"
    private const val KEY_MINUTES = "vibrate_after_adhan_minutes"
    private const val KEY_SAVED_MODE = "ringer_saved_mode"
    private const val KEY_RESTORE_AT = "ringer_restore_at"
    private const val REQ_RESTORE = 710020

    const val MIN_MINUTES = 1
    const val MAX_MINUTES = 30
    const val DEFAULT_MINUTES = 10

    private fun prefs(ctx: Context) =
        ctx.applicationContext.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun isEnabled(ctx: Context): Boolean = prefs(ctx).getBoolean(KEY_ENABLED, false)

    fun minutes(ctx: Context): Int =
        prefs(ctx).getInt(KEY_MINUTES, DEFAULT_MINUTES).coerceIn(MIN_MINUTES, MAX_MINUTES)

    fun set(ctx: Context, enabled: Boolean, minutes: Int) {
        val app = ctx.applicationContext
        val m = minutes.coerceIn(MIN_MINUTES, MAX_MINUTES)
        prefs(app).edit()
            .putBoolean(KEY_ENABLED, enabled)
            .putInt(KEY_MINUTES, m)
            .apply()
        // لو المستخدم قفل الاختيار وفيه مؤقّت شغّال، نرجّع الوضع فورًا.
        if (!enabled) restore(app)
    }

    /// هل التطبيق مسموح له يغيّر وضع الرنين؟ (إذن «الوصول إلى عدم الإزعاج»)
    fun canChangeRinger(ctx: Context): Boolean {
        return try {
            val nm = ctx.applicationContext
                .getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
            nm?.isNotificationPolicyAccessGranted ?: false
        } catch (_: Exception) {
            false
        }
    }

    /// هل فيه مؤقّت تحويل شغّال دلوقتي؟
    fun isActive(ctx: Context): Boolean =
        prefs(ctx).getInt(KEY_SAVED_MODE, -1) != -1

    /// يتنادى لما الأذان يخلص طبيعيًا: يحوّل الجهاز لاهتزاز ويجدول الرجوع للوضع الأصلي.
    fun onAdhanCompleted(ctx: Context) {
        val app = ctx.applicationContext
        if (!isEnabled(app)) return
        if (!canChangeRinger(app)) {
            Log.w(TAG, "ringer: notification policy access not granted — skipped")
            return
        }
        val am = app.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
        val p = prefs(app)
        try {
            val current = am.ringerMode
            val saved = p.getInt(KEY_SAVED_MODE, -1)
            if (current == AudioManager.RINGER_MODE_VIBRATE) {
                // الجهاز أصلاً على الاهتزاز: مفيش حاجة نعملها ولا نحجز مؤقّت.
                if (saved == -1) return
            } else {
                if (saved == -1) p.edit().putInt(KEY_SAVED_MODE, current).apply()
                am.ringerMode = AudioManager.RINGER_MODE_VIBRATE
            }
            val delayMs = minutes(app) * 60_000L
            scheduleRestore(app, delayMs)
            Log.d(TAG, "ringer: switched to vibrate for ${minutes(app)} min")
        } catch (e: Exception) {
            Log.w(TAG, "ringer switch failed", e)
        }
    }

    private fun restorePending(app: Context): PendingIntent {
        val i = Intent(app, RingerRestoreReceiver::class.java)
            .setAction(RingerRestoreReceiver.ACTION_RESTORE)
        return PendingIntent.getBroadcast(
            app,
            REQ_RESTORE,
            i,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    private fun scheduleRestore(app: Context, delayMs: Long) {
        val at = System.currentTimeMillis() + delayMs
        prefs(app).edit().putLong(KEY_RESTORE_AT, at).apply()
        val am = app.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
        val pi = restorePending(app)
        try {
            if (Build.VERSION.SDK_INT >= 23) {
                am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, at, pi)
            } else {
                am.set(AlarmManager.RTC_WAKEUP, at, pi)
            }
        } catch (e: Exception) {
            try {
                am.set(AlarmManager.RTC_WAKEUP, at, pi)
            } catch (_: Exception) {
            }
        }
    }

    /// يرجع وضع الرنين للوضع اللي كان عليه قبل الأذان (عادي/صامت).
    fun restore(ctx: Context) {
        val app = ctx.applicationContext
        val p = prefs(app)
        val saved = p.getInt(KEY_SAVED_MODE, -1)
        try {
            val am = app.getSystemService(Context.ALARM_SERVICE) as? AlarmManager
            am?.cancel(restorePending(app))
        } catch (_: Exception) {
        }
        p.edit().remove(KEY_SAVED_MODE).remove(KEY_RESTORE_AT).apply()
        if (saved == -1) return
        if (!canChangeRinger(app)) {
            Log.w(TAG, "ringer restore: notification policy access not granted")
            return
        }
        try {
            val audio = app.getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
            audio.ringerMode = saved
            Log.d(TAG, "ringer restored to $saved")
        } catch (e: Exception) {
            Log.w(TAG, "ringer restore failed", e)
        }
    }

    /// عند إعادة التشغيل/تحديث التطبيق: نرجّع الوضع المحفوظ لو كان فيه تحويل شغّال.
    fun restoreOnBoot(ctx: Context) {
        if (isActive(ctx)) restore(ctx)
    }

    /// حالة للواجهة/Dart.
    fun state(ctx: Context): Map<String, Any?> {
        val app = ctx.applicationContext
        return hashMapOf(
            "enabled" to isEnabled(app),
            "minutes" to minutes(app),
            "allowed" to canChangeRinger(app),
            "active" to isActive(app),
            "restoreAt" to prefs(app).getLong(KEY_RESTORE_AT, 0L),
        )
    }
}
