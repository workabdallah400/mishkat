package com.mishkat.mishkat

import org.junit.Assert.assertFalse
import org.junit.Assert.assertTrue
import org.junit.Test

/// اختبارات منطق الاسترجاع بعد توفير الطاقة ونبضة شبكة الأمان.
class RecoveryPolicyTest {
    @Test
    fun shouldRecover_onlyOutsidePowerSaveAndDoze() {
        assertTrue(RecoveryPolicy.shouldRecover(powerSaveMode = false, deviceIdleMode = false))
        assertFalse(RecoveryPolicy.shouldRecover(powerSaveMode = true, deviceIdleMode = false))
        assertFalse(RecoveryPolicy.shouldRecover(powerSaveMode = false, deviceIdleMode = true))
        assertFalse(RecoveryPolicy.shouldRecover(powerSaveMode = true, deviceIdleMode = true))
    }

    @Test
    fun heartbeatStillPending_validScheduledHeartbeat() {
        val hb = 45 * 60_000L
        val min = 60_000L
        val nowWall = 1_700_000_000_000L
        val nowElapsed = 100_000L
        assertTrue(
            RecoveryPolicy.heartbeatStillPending(
                dueWall = nowWall + 10 * 60_000L,
                dueElapsed = nowElapsed + 10 * 60_000L,
                nowWall = nowWall,
                nowElapsed = nowElapsed,
                heartbeatMs = hb,
                minRemainingMs = min,
            ),
        )
    }

    @Test
    fun heartbeatStillPending_expiredOrTooSoonIsDueAgain() {
        val hb = 45 * 60_000L
        val min = 60_000L
        val nowWall = 1_700_000_000_000L
        val nowElapsed = 100_000L
        // الميعاد فات.
        assertFalse(
            RecoveryPolicy.heartbeatStillPending(
                dueWall = nowWall - 1_000L,
                dueElapsed = nowElapsed + 10 * 60_000L,
                nowWall = nowWall,
                nowElapsed = nowElapsed,
                heartbeatMs = hb,
                minRemainingMs = min,
            ),
        )
        // باقي أقل من دقيقة.
        assertFalse(
            RecoveryPolicy.heartbeatStillPending(
                dueWall = nowWall + 30_000L,
                dueElapsed = nowElapsed + 30_000L,
                nowWall = nowWall,
                nowElapsed = nowElapsed,
                heartbeatMs = hb,
                minRemainingMs = min,
            ),
        )
    }

    @Test
    fun heartbeatStillPending_deviceRestartResetsElapsedAndReschedules() {
        val hb = 45 * 60_000L
        val min = 60_000L
        val nowWall = 1_700_000_000_000L
        // الأرقام القديمة كانت من تشغيل سابق: الباقي بالـelapsed أكبر من الفترة.
        assertFalse(
            RecoveryPolicy.heartbeatStillPending(
                dueWall = nowWall + 10 * 60_000L,
                dueElapsed = 0L + hb * 2,
                nowWall = nowWall,
                nowElapsed = 1_000L,
                heartbeatMs = hb,
                minRemainingMs = min,
            ),
        )
    }
}
