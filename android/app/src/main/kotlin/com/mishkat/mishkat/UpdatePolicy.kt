package com.mishkat.mishkat

/// قواعد قرار خفيفة (بدون أندرويد) قابلة للاختبار مباشرة على الـJVM.
object UpdatePolicy {
    const val CHECK_INTERVAL_MS = 12L * 60L * 60L * 1000L

    /// الفحص التلقائي (عند الفتح/المهمة الدورية) مرة كل [intervalMs] على الأكثر.
    /// الفحص اليدوي من المستخدم [force] يتخطى الخنق.
    fun isCheckDue(
        lastCheckMs: Long,
        nowMs: Long,
        force: Boolean,
        intervalMs: Long = CHECK_INTERVAL_MS,
    ): Boolean {
        if (force) return true
        if (lastCheckMs <= 0L) return true
        // لو ساعة الجهاز رجعت لورا، نعتبره مستحق بدل ما نفضل مخنوقين للأبد.
        if (nowMs < lastCheckMs) return true
        return nowMs - lastCheckMs >= intervalMs
    }

    /// «جاهز للتثبيت» لا يُعلن إلا لما يكون فيه ملف APK متحقَّق منه فعلًا.
    fun lastDownloaded(status: String, apkName: String?): String? =
        if (status == "ready") apkName?.takeIf { it.isNotBlank() } else null

    /// التنزيل على Wi‑Fi افتراضيًا؛ بيانات الهاتف تحتاج موافقة صريحة.
    fun requiresMeteredConsent(metered: Boolean, allowMetered: Boolean): Boolean =
        metered && !allowMetered
}
