package com.mishkat.mishkat

import android.app.AlarmManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.os.Build
import android.os.PowerManager
import java.util.concurrent.atomic.AtomicBoolean

/// إعادة جدولة كل المنبّهات لنفس الأسباب:
/// إعادة تشغيل الجهاز، تحديث التطبيق، تغيير وقت النظام، تغيير المنطقة الزمنية،
/// أو منح إذن «المنبّهات الدقيقة» من الإعدادات.
object BootReschedule {
    private val lock = Any()

    fun rescheduleAll(
        context: Context,
        forceRegeneratePrayers: Boolean = false,
        forceHeartbeat: Boolean = false,
    ) {
        // لو أكتر من استدعاء وصلوا مع بعض (بث طاقة متكرر + نبضة + مهمة دورية)
        // بننفّذهم واحد ورا التاني بدل ما يتداخلوا.
        synchronized(lock) {
            // شبكة الأمان الأول: لو أي خطوة بعد كده وقعت تفضل النبضة والمهمة
            // الدورية شغّالة. و[forceHeartbeat] بجدّد النبضة فورًا بعد الإقلاع/
            // الخروج من توفير الطاقة (النظام بيمسح المنبّهات القديمة في الحالتين).
            step(context, "healEnsure") {
                MishkatHealJobService.ensureScheduled(context, forceHeartbeat = forceHeartbeat)
            }
            step(context, "channels") { NotificationScheduler.createChannels(context) }
            // عند الإقلاع/تغيير الوقت أو المنطقة الزمنية بنعيد حساب المواقيت
            // أصليةً بتوقيت النظام الحالي (ع٢)؛ شبكة الأمان الدورية بتجدّد
            // بس لما التغطية تقرب تخلص أو المنطقة الزمنية تتغير.
            step(context, "prayers") {
                NotificationScheduler.refreshPrayers(context, forceRegeneratePrayers)
            }
            step(context, "salawat") { NotificationScheduler.ensureSalawatScheduled(context) }

            // آية الفتح: نعيد تشغيل الخدمة الخفيفة بعد إعادة تشغيل الجهاز.
            // وبنحط محاولة تانية بعد ٣٠ ثانية لو شاومي أخّرت التشغيل.
            step(context, "extras") { NotificationScheduler.rescheduleExtras(context) }
            step(context, "ayahService") { AyahUnlockService.startIfEnabled(context) }
            step(context, "ayahWatchdog") { AyahWatchdog.schedule(context, 30_000L) }
        }
    }

    /// كل خطوة لوحدها: فشل خطوة ما يمنعش الباقي ويتسجّل للتشخيص (م١٠).
    private fun step(context: Context, where: String, block: () -> Unit) {
        try {
            block()
        } catch (e: Exception) {
            NotificationScheduler.recordScheduleError(context, "reschedule/$where", e)
        }
    }
}

/// استرجاع فوري بعد ما الجهاز يخرج من «توفير الطاقة» (العادي/الفائق) أو الـDoze.
///
/// مهم: على أندرويد ٨+ البثّين `POWER_SAVE_MODE_CHANGED` و`DEVICE_IDLE_MODE_CHANGED`
/// مش من البثوث المعفاة من قيود الـmanifest، فمش مضمون يوصلوا والتطبيق مقفول.
/// عشان كده نفس الاسترجاع بيتنادى كمان من:
///  - MishkatHealJobService (JobScheduler دوري كل ١٥ دقيقة، persisted) — بيشتغل
///    أول ما النظام يسمح تاني بعد التقييد/الـDoze.
///  - HealHeartbeatReceiver (نبضة AlarmManager كل ٤٥ دقيقة).
///  - MainActivity (مستقبِل runtime للبثّين طول ما التطبيق في الذاكرة).
/// وكلهم بينادوا BootReschedule.rescheduleAll اللي idempotent: إعادة تسجيل
/// نفس الـPendingIntent بنفس المواعيد ما بتكرّرش حاجة.
object PowerRecovery {
    const val ACTION_POWER_SAVE_MODE_CHANGED = "android.os.action.POWER_SAVE_MODE_CHANGED"
    const val ACTION_DEVICE_IDLE_MODE_CHANGED = "android.os.action.DEVICE_IDLE_MODE_CHANGED"

    private val inFlight = AtomicBoolean(false)

    /// هل الجهاز خرج فعلًا من وضع توفير الطاقة والـDoze؟
    fun shouldRecover(context: Context): Boolean {
        val pm = context.getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return true
        return try {
            val idle = Build.VERSION.SDK_INT >= 23 && pm.isDeviceIdleMode
            RecoveryPolicy.shouldRecover(pm.isPowerSaveMode, idle)
        } catch (_: Exception) {
            true
        }
    }

    /// ينفّذ الاسترجاع مرة واحدة بس لو أكتر من بث وصل مع بعض (POWER_SAVE مع
    /// DEVICE_IDLE، أو بث مكرر). لو في استرجاع شغّال بالفعل الاستدعاء التاني
    /// بيتجاهل بأمان لأن الشغل اللي شغّال بيقرأ نفس الحالة الحالية.
    /// يرجع true لو نفّذ استرجاع.
    fun recoverNow(context: Context): Boolean {
        if (!inFlight.compareAndSet(false, true)) return false
        try {
            val app = context.applicationContext
            BootReschedule.rescheduleAll(
                app,
                forceRegeneratePrayers = false,
                forceHeartbeat = true,
            )
            RecoveryLog.recordPowerRecovery(app)
            return true
        } finally {
            inFlight.set(false)
        }
    }
}

/// تواريخ آخر إصلاح/استرجاع لسطر التشخيص (نفس تفضيلات النبضة).
object RecoveryLog {
    private const val PREFS = "mishkat_heal"
    private const val KEY_LAST_HEAL = "last_heal_at"
    private const val KEY_LAST_POWER_RECOVERY = "last_power_recovery_at"

    fun recordHeal(ctx: Context) = put(ctx, KEY_LAST_HEAL)

    fun recordPowerRecovery(ctx: Context) = put(ctx, KEY_LAST_POWER_RECOVERY)

    fun lastHeal(ctx: Context): Long = get(ctx, KEY_LAST_HEAL)

    fun lastPowerRecovery(ctx: Context): Long = get(ctx, KEY_LAST_POWER_RECOVERY)

    private fun put(ctx: Context, key: String) {
        try {
            ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit()
                .putLong(key, System.currentTimeMillis())
                .apply()
        } catch (_: Exception) {
        }
    }

    private fun get(ctx: Context, key: String): Long = try {
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getLong(key, 0L)
    } catch (_: Exception) {
        0L
    }
}

class BootReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        when (intent.action) {
            Intent.ACTION_BOOT_COMPLETED,
            Intent.ACTION_MY_PACKAGE_REPLACED,
            Intent.ACTION_TIME_CHANGED,
            Intent.ACTION_TIMEZONE_CHANGED,
            // بعض أجهزة شاومي/أتش تي سي بتبعت بث إقلاع سريع باسم مختلف.
            "android.intent.action.QUICKBOOT_POWERON",
            "com.htc.intent.action.QUICKBOOT_POWERON",
            // لما المستخدم يفعّل «المنبّهات والتذكيرات» من إعدادات النظام بعد ما
            // كان مقفول — نعيد تسجيل المنبّهات فورًا بالطريقة الدقيقة بدل الدقيقة المؤجّلة.
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED -> {
                try {
                    // بعد الإقلاع كل منبّهات النظام (حتى النبضة) بتتمسح — فبنجدّدها force.
                    BootReschedule.rescheduleAll(
                        context.applicationContext,
                        forceRegeneratePrayers = true,
                        forceHeartbeat = true,
                    )
                } catch (e: Exception) {
                    NotificationScheduler.recordScheduleError(context, "bootReschedule", e)
                }
                try {
                    // لو كان فيه «اهتزاز بعد الأذان» شغّال قبل الإقلاع/التحديث،
                    // نرجّع وضع الرنين الطبيعي بدل ما يفضل معلّق.
                    AdhanRinger.restoreOnBoot(context.applicationContext)
                } catch (_: Exception) {
                }
            }
            // الخروج من «توفير الطاقة»/الـDoze (على الأجهزة/الإصدارات اللي بتبعتها
            // للـmanifest — شوف ملاحظة PowerRecovery).
            PowerRecovery.ACTION_POWER_SAVE_MODE_CHANGED,
            PowerRecovery.ACTION_DEVICE_IDLE_MODE_CHANGED -> onPowerStateChanged(context)
        }
    }

    /// بنرجّع الردّ فورًا (goAsync) وننفّذ إعادة التسجيل في خيط خلفي عشان
    /// ما نعلّقش الـmain thread لو البث وصل والجهاز لسه صاحي من التوفير.
    private fun onPowerStateChanged(context: Context) {
        val app = context.applicationContext
        if (!PowerRecovery.shouldRecover(app)) return
        val pending = try {
            goAsync()
        } catch (_: Exception) {
            null
        }
        val work = Runnable {
            try {
                PowerRecovery.recoverNow(app)
            } catch (e: Exception) {
                NotificationScheduler.recordScheduleError(app, "powerRecovery", e)
            } finally {
                try {
                    pending?.finish()
                } catch (_: Exception) {
                }
            }
        }
        try {
            Thread(work, "mishkat-power-recovery").start()
        } catch (_: Throwable) {
            work.run()
        }
    }
}
