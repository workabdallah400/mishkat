package com.mishkat.mishkat

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context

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

        /// يسجّل المهمة الدورية مرة واحدة (لو مش مسجّلة بالفعل).
        fun ensureScheduled(ctx: Context) {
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
