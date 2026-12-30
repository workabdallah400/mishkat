package com.mishkat.mishkat

import android.app.AlarmManager
import android.app.PendingIntent
import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.BroadcastReceiver
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.SharedPreferences
import android.os.Build
import android.os.SystemClock
import android.util.Log

/// شبكة أمان دورية خفيفة (JobScheduler — بدون أي حزمة خارجية).
///
/// المشكلة اللي بتحلها: على شاومي/HyperOS وبعض الشركات، لما تسحب التطبيق
/// من قائمة التطبيقات الأخيرة أو تفعّل «توفير الطاقة الفائق» النظام ممكن
/// يلغي المنبّهات المسجّلة عند AlarmManager. المهمة دي بتشتغل كل ~١٥ دقيقة
/// (في أقل تقدير يسمح به النظام) وتتأكد إن منبّهات الصلاة والصلاة على النبي
/// وأذكار الصباح/المساء لسه مسجّلة، ولو مش موجودة ترجّعها من غير ما
/// المستخدم يفتح التطبيق.
class MishkatHealJobService : JobService() {
    companion object {
        private const val JOB_ID = 710020
        private const val PERIOD_MS = 15 * 60_000L
        private const val HEARTBEAT_REQUEST = 710021
        private const val HEARTBEAT_MS = 45 * 60_000L
        private const val HEARTBEAT_PREFS = "mishkat_heal"
        private const val KEY_HEARTBEAT_DUE_WALL = "heartbeat_due_wall"
        private const val KEY_HEARTBEAT_DUE_ELAPSED = "heartbeat_due_elapsed"

        // هامش صغير: المنبّه ممكن يوصل قبل ميعاده بلحظات؛ ما نعتبرهوش «لسه مجدول»
        // إلا لو باقي له أكتر من دقيقة.
        private const val HEARTBEAT_MIN_REMAINING_MS = 60_000L

        /// يسجّل المهمة الدورية (لو مش مسجّلة) وبيتأكد من النبضة.
        /// [forceHeartbeat] = true يجدّد النبضة فورًا (بعد الإقلاع/الخروج من توفير
        /// الطاقة). غير كده ما نأجّلش نبضة لسه مجدولة.
        fun ensureScheduled(ctx: Context, forceHeartbeat: Boolean = false) {
            ensureHeartbeat(ctx, forceHeartbeat)
            try {
                val js = ctx.getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler ?: return
                if (hasPendingJob(js)) return
                val info = JobInfo.Builder(
                    JOB_ID,
                    ComponentName(ctx, MishkatHealJobService::class.java),
                )
                    .setPeriodic(PERIOD_MS)
                    .setPersisted(true)
                    .build()
                val result = js.schedule(info)
                if (result != JobScheduler.RESULT_SUCCESS) {
                    NotificationScheduler.recordScheduleError(
                        ctx,
                        "healJobSchedule",
                        IllegalStateException("JobScheduler result=$result"),
                    )
                }
            } catch (e: Exception) {
                NotificationScheduler.recordScheduleError(ctx, "healJobSchedule", e)
            }
        }

        private fun hasPendingJob(js: JobScheduler): Boolean = try {
            js.getPendingJob(JOB_ID) != null
        } catch (_: Throwable) {
            false
        }

        fun isScheduled(ctx: Context): Boolean = try {
            val js = ctx.getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler
            if (js == null) false else hasPendingJob(js)
        } catch (_: Throwable) {
            false
        }

        /// نبضة مستقلة (AlarmManager) تعيد تسجيل المهمة الدورية والمنبّهات لو
        /// النظام لغاها. المهمة الدورية نفسها ممكن تُلغى على شاومي/HyperOS لما
        /// المستخدم يسحب التطبيق — والمنبّه هنا مش مربوط بيها فبيرجّعها.
        ///
        /// إصلاح مهم: قبل كده كانت كل نداء بيعيد جدولة النبضة من الآن +٤٥ دقيقة،
        /// وAlarmReceiver بينادي ensureScheduled مع كل منبّه (الصلاة على النبي كل
        /// دقايق) فالنبضة كانت بتتأجّل باستمرار وعمرها ما بتوصل. دلوقتي بنسجّل
        /// ميعادها (حائط + elapsed) وما بنلمسهاش وهي لسه قدّامها أكتر من دقيقة
        /// في نفس تشغيل الجهاز. بعد restart أرقام الـelapsed بتبدأ من الصفر،
        /// فالحسبة دي بتمسك إن النبضة القديمة اتمسحت.
        fun ensureHeartbeat(ctx: Context, force: Boolean = false) {
            val am = ctx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val prefs = ctx.getSharedPreferences(HEARTBEAT_PREFS, Context.MODE_PRIVATE)
            val nowWall = System.currentTimeMillis()
            val nowElapsed = SystemClock.elapsedRealtime()
            if (!force && heartbeatStillPending(prefs, nowWall, nowElapsed)) return
            val whenWall = nowWall + HEARTBEAT_MS
            val whenElapsed = nowElapsed + HEARTBEAT_MS
            val pi = heartbeatPi(ctx)
            try {
                setHeartbeatAlarm(am, whenWall, pi)
                prefs.edit()
                    .putLong(KEY_HEARTBEAT_DUE_WALL, whenWall)
                    .putLong(KEY_HEARTBEAT_DUE_ELAPSED, whenElapsed)
                    .apply()
            } catch (e: Exception) {
                NotificationScheduler.recordScheduleError(ctx, "healHeartbeat", e)
            }
        }

        private fun heartbeatStillPending(
            prefs: SharedPreferences,
            nowWall: Long,
            nowElapsed: Long,
        ): Boolean = RecoveryPolicy.heartbeatStillPending(
            dueWall = prefs.getLong(KEY_HEARTBEAT_DUE_WALL, 0L),
            dueElapsed = prefs.getLong(KEY_HEARTBEAT_DUE_ELAPSED, 0L),
            nowWall = nowWall,
            nowElapsed = nowElapsed,
            heartbeatMs = HEARTBEAT_MS,
            minRemainingMs = HEARTBEAT_MIN_REMAINING_MS,
        )

        /// دقيق لما إذن المنبّهات الدقيقة متاح (التطبيق من فئة المنبّهات وعنده
        /// USE_EXACT_ALARM): setAndAllowWhileIdle في الـDoze ممكن يتأجّل لمدة
        /// طويلة، وكمان أندرويد ١٢+ بيسمح ببدء خدمة أمامية من بث منبّه دقيق.
        /// لو الإذن مش متاح بنرجع لغير الدقيق.
        private fun setHeartbeatAlarm(am: AlarmManager, whenWall: Long, pi: PendingIntent) {
            if (Build.VERSION.SDK_INT >= 23) {
                val canExact = Build.VERSION.SDK_INT < 31 || am.canScheduleExactAlarms()
                if (canExact) {
                    try {
                        am.setExactAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, whenWall, pi)
                        return
                    } catch (_: SecurityException) {
                        // الإذن اتسحب بين الفحص والتنفيذ — نكمل بغير الدقيق.
                    }
                }
                am.setAndAllowWhileIdle(AlarmManager.RTC_WAKEUP, whenWall, pi)
            } else {
                am.set(AlarmManager.RTC_WAKEUP, whenWall, pi)
            }
        }

        private fun heartbeatPi(ctx: Context): PendingIntent = PendingIntent.getBroadcast(
            ctx,
            HEARTBEAT_REQUEST,
            Intent(ctx, HealHeartbeatReceiver::class.java)
                .setAction("com.mishkat.mishkat.HEAL_HEARTBEAT"),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
    }

    override fun onStartJob(params: JobParameters?): Boolean {
        try {
            // النبضة والمهمة الأول عشان ما يضيعوش لو إعادة الجدولة وقعت في النص.
            ensureScheduled(this)
        } catch (_: Exception) {
        }
        Thread {
            try {
                BootReschedule.rescheduleAll(this)
                RecoveryLog.recordHeal(this)
            } catch (e: Exception) {
                NotificationScheduler.recordScheduleError(this, "healJobRun", e)
            } finally {
                try {
                    jobFinished(params, false)
                } catch (_: Exception) {
                }
            }
        }.apply { name = "mishkat-heal-job" }.start()
        return true
    }

    override fun onStopJob(params: JobParameters?): Boolean = true
}

/// مستقبِل النبضة المستقلة: يعيد تسجيل المهمة الدورية والمنبّهات ثم يجدّد
/// نفسه. مستقل عن المهمة الدورية نفسها عشان يفضل شغّال لو النظام لغاها.
class HealHeartbeatReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        val pending = try {
            goAsync()
        } catch (_: Exception) {
            null
        }
        val work = Runnable {
            try {
                Log.d("MishkatHeal", "heartbeat tick")
                app.getSharedPreferences("mishkat_heal", Context.MODE_PRIVATE)
                    .edit()
                    .putLong("heartbeat_last_tick_at", System.currentTimeMillis())
                    .apply()
                // النبضة اتستهلكت دلوقتي: نجددها force قبل أي شغل تاني.
                MishkatHealJobService.ensureScheduled(app, forceHeartbeat = true)
                BootReschedule.rescheduleAll(app)
                RecoveryLog.recordHeal(app)
            } catch (e: Exception) {
                NotificationScheduler.recordScheduleError(app, "healHeartbeatRun", e)
            } finally {
                try {
                    pending?.finish()
                } catch (_: Exception) {
                }
            }
        }
        try {
            Thread(work, "mishkat-heal-heartbeat").start()
        } catch (_: Throwable) {
            work.run()
        }
    }
}
