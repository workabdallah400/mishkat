package com.mishkat.mishkat

/// قواعد استرجاع/نبضة شبكة الأمان (بدون أندرويد) قابلة للاختبار على الـJVM.
object RecoveryPolicy {
    /// نسترجع بس لما الجهاز يكون خارج توفير الطاقة والـDoze فعلًا.
    fun shouldRecover(powerSaveMode: Boolean, deviceIdleMode: Boolean): Boolean =
        !powerSaveMode && !deviceIdleMode

    /// النبضة لسه مجدولة؟ لازم يفضل لها أكتر من [minRemainingMs] بالوقت الحقيقي،
    /// ومش أكبر من الفترة (يعني الرقم مش من تشغيل سابق للجهاز = اتمسحت).
    fun heartbeatStillPending(
        dueWall: Long,
        dueElapsed: Long,
        nowWall: Long,
        nowElapsed: Long,
        heartbeatMs: Long,
        minRemainingMs: Long,
    ): Boolean {
        if (dueWall <= nowWall + minRemainingMs) return false
        val remaining = dueElapsed - nowElapsed
        return remaining > minRemainingMs && remaining <= heartbeatMs + minRemainingMs
    }
}
