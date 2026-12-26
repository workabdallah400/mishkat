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

        /// يسجّل المهمة الدورية مرة واحدة (لو مش مسجّلة بالفعل).
        fun ensureScheduled(ctx: Context) {
            ensureHeartbeat(ctx)
            try {
                val js = ctx.getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler ?: return
                if (js.getPendingJob(JOB_ID) != null) return
                val info = JobInfo.Builder(
                    JOB_ID,
                    ComponentName(ctx, MishkatHealJobService::class.java),
                )
                    .setPeriodic(PERIOD_MS)
                    .setPersisted(true)
                    .build()
                js.schedule(info)
            } catch (e: Exception) {
                NotificationScheduler.recordScheduleError(ctx, "healJobSchedule", e)
            }
        }

        fun isScheduled(ctx: Context): Boolean = try {
            val js = ctx.getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler
            js?.getPendingJob(JOB_ID) != null
        } catch (_: Exception) {
            false
        }

        /// نبضة مستقلة (AlarmManager) تعيد تسجيل المهمة الدورية لو النظام
        /// لغاها. المهمة الدورية نفسها ممكن تُلغى على شاومي/HyperOS لما
        /// المستخدم يسحب التطبيق — والمنبّه هنا مش مربوط بيها فبيرجّعها.
        fun ensureHeartbeat(ctx: Context) {
            val am = ctx.getSystemService(Context.ALARM_SERVICE) as? AlarmManager ?: return
            val whenMs = System.currentTimeMillis() + HEARTBEAT_MS
            try {
                am.setAndAllowWhileIdle(
                    AlarmManager.RTC_WAKEUP,
                    whenMs,
                    heartbeatPi(ctx),
                )
            } catch (e: Exception) {
                try {
                    am.set(AlarmManager.RTC_WAKEUP, whenMs, heartbeatPi(ctx))
                } catch (e2: Exception) {
                    NotificationScheduler.recordScheduleError(ctx, "healHeartbeat", e2)
                }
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
            BootReschedule.rescheduleAll(this)
        } catch (e: Exception) {
            NotificationScheduler.recordScheduleError(this, "healJobRun", e)
        }
        jobFinished(params, false)
        return false
    }

    override fun onStopJob(params: JobParameters?): Boolean = true
}

/// مستقبِل النبضة المستقلة: يعيد تسجيل المهمة الدورية والمنبّهات ثم يجدّد
/// نفسه. مستقل عن المهمة الدورية نفسها عشان يفضل شغّال لو النظام لغاها.
class HealHeartbeatReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        try {
            Log.d("MishkatHeal", "heartbeat tick")
            MishkatHealJobService.ensureScheduled(context)
            BootReschedule.rescheduleAll(context)
        } catch (e: Exception) {
            NotificationScheduler.recordScheduleError(context, "healHeartbeatRun", e)
        }
    }
}
