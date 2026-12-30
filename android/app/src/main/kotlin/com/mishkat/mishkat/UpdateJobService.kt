package com.mishkat.mishkat

import android.app.job.JobInfo
import android.app.job.JobParameters
import android.app.job.JobScheduler
import android.app.job.JobService
import android.content.ComponentName
import android.content.Context

/// فحص التحديث الدوري على أي شبكة إنترنت متاحة (JobScheduler، persisted عبر
/// إعادة التشغيل). الفحص نفسه بينفّذ عبر UpdateEngine (خنق ١٢ ساعة + علم
/// checkInFlight واحد + Wi‑Fi افتراضيًا).
class UpdateJobService : JobService() {
    override fun onStartJob(params: JobParameters?): Boolean {
        val app = applicationContext
        Thread({
            runCheck(app, params)
        }, "mishkat-update-check").start()
        // الشغل في خيط خلفي → نرجع true وننادي jobFinished عند الانتهاء.
        return true
    }

    override fun onStopJob(params: JobParameters?): Boolean = true

    private fun runCheck(app: Context, params: JobParameters?) {
        try {
            UpdateEngine.runCheckBlocking(app, "job", force = false)
        } catch (e: Exception) {
            NotificationScheduler.recordScheduleError(app, "updateJob", e)
        } finally {
            try {
                jobFinished(params, false)
            } catch (_: Exception) {
            }
        }
    }

    companion object {
        private const val JOB_ID = 7001
        private const val EVERY_MS = UpdatePolicy.CHECK_INTERVAL_MS

        /// يسجّل المهمة الدورية مرة واحدة، وما يعيدش جدولتها لو لسه موجودة
        /// (عشان فتح التطبيق ما يصفّرش عدّاد الـ١٢ ساعة).
        fun ensureScheduled(ctx: Context) {
            try {
                val js = ctx.getSystemService(Context.JOB_SCHEDULER_SERVICE) as? JobScheduler
                    ?: return
                val existing = try {
                    js.getPendingJob(JOB_ID)
                } catch (_: Throwable) {
                    null
                }
                if (existing == null) {
                    val job = JobInfo.Builder(
                        JOB_ID,
                        ComponentName(ctx, UpdateJobService::class.java),
                    )
                        .setRequiredNetworkType(JobInfo.NETWORK_TYPE_ANY)
                        .setPeriodic(EVERY_MS)
                        .setPersisted(true)
                        .build()
                    js.schedule(job)
                }
                val pending = try {
                    js.getPendingJob(JOB_ID) != null
                } catch (_: Throwable) {
                    false
                }
                UpdateState.setScheduled(ctx, pending)
            } catch (e: Exception) {
                NotificationScheduler.recordScheduleError(ctx, "updateJobSchedule", e)
            }
        }

        /// عند فتح التطبيق: فحص تلقائي مخنوق (مرة كل ١٢ ساعة) ولو فيه إنترنت.
        fun maybeCheckNow(ctx: Context) {
            if (!UpdateNetwork.isOnline(ctx)) return
            UpdateEngine.requestCheck(ctx, "open")
        }
    }
}
