package com.mishkat.mishkat

import android.app.AlarmManager
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/// إعادة جدولة كل المنبّهات لنفس الأسباب:
/// إعادة تشغيل الجهاز، تحديث التطبيق، تغيير وقت النظام، تغيير المنطقة الزمنية،
/// أو منح إذن «المنبّهات الدقيقة» من الإعدادات.
object BootReschedule {
    fun rescheduleAll(context: Context, forceRegeneratePrayers: Boolean = false) {
        NotificationScheduler.createChannels(context)
        // عند الإقلاع/تغيير الوقت أو المنطقة الزمنية بنعيد حساب المواقيت
        // أصليةً بتوقيت النظام الحالي (ع٢)؛ شبكة الأمان الدورية بتجدّد
        // بس لما التغطية تقرب تخلص أو المنطقة الزمنية تتغير.
        NotificationScheduler.refreshPrayers(context, forceRegeneratePrayers)
        NotificationScheduler.ensureSalawatScheduled(context)

        // آية الفتح: نعيد تشغيل الخدمة الخفيفة بعد إعادة تشغيل الجهاز.
        // وبنحط محاولة تانية بعد ٣٠ ثانية لو شاومي أخّرت التشغيل.
        NotificationScheduler.rescheduleExtras(context)
        AyahUnlockService.startIfEnabled(context)
        AyahWatchdog.schedule(context, 30_000L)
        // شبكة أمان دورية تعيد تسجيل المنبّهات لو النظام/الشركة لغتها.
        MishkatHealJobService.ensureScheduled(context)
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
            AlarmManager.ACTION_SCHEDULE_EXACT_ALARM_PERMISSION_STATE_CHANGED ->
                BootReschedule.rescheduleAll(context, forceRegeneratePrayers = true)
        }
    }
}
