package com.mishkat.mishkat

import org.junit.Assert.assertEquals
import org.junit.Assert.assertFalse
import org.junit.Assert.assertNotEquals
import org.junit.Assert.assertNotNull
import org.junit.Assert.assertNull
import org.junit.Assert.assertTrue
import org.junit.Test

/// اختبارات منطق التحديث الخفيف (بدون أندرويد) على الـJVM.
class UpdateContractTest {
    @Test
    fun parseTag_acceptsExplicitVersionCode() {
        val tag = UpdateContract.parseTag("v1.0.5+6")
        assertNotNull(tag)
        assertEquals("1.0.5", tag!!.versionName)
        assertEquals(6, tag.versionCode)
    }

    @Test
    fun parseTag_acceptsLegacySemverWithoutCode() {
        val tag = UpdateContract.parseTag("v1.0.4")
        assertNotNull(tag)
        assertEquals("1.0.4", tag!!.versionName)
        assertNull(tag.versionCode)
    }

    @Test
    fun parseTag_rejectsMalformedTags() {
        assertNull(UpdateContract.parseTag("1.0.4+5"))
        assertNull(UpdateContract.parseTag("v1.0"))
        assertNull(UpdateContract.parseTag("v1.0.4+0"))
        assertNull(UpdateContract.parseTag("v1.0.4+abc"))
        assertNull(UpdateContract.parseTag("v1.0.4+"))
        assertNull(UpdateContract.parseTag(""))
    }

    @Test
    fun explicitContract_comparesRealVersionCode() {
        // v1.0.4+5 على تطبيق 1.0.4+5 = نفس النسخة، مفيش تنزيل.
        val same = UpdateContract.parseTag("v1.0.4+5")!!
        assertFalse(UpdateContract.isNewer(same, "1.0.4", 5))
        val newer = UpdateContract.parseTag("v1.0.5+6")!!
        assertTrue(UpdateContract.isNewer(newer, "1.0.4", 5))
        val older = UpdateContract.parseTag("v1.0.3+4")!!
        assertFalse(UpdateContract.isNewer(older, "1.0.4", 5))
    }

    @Test
    fun legacyTag_sameVersionName_isNotNewer() {
        // سبب الحلقة القديمة: v1.0.4 كان بيتحوّل 10004 > 5 رغم إن الـAPK كوده 5.
        val legacySame = UpdateContract.parseTag("v1.0.4")!!
        assertFalse(UpdateContract.isNewer(legacySame, "1.0.4", 5))
        val legacyNewer = UpdateContract.parseTag("v1.0.5")!!
        assertTrue(UpdateContract.isNewer(legacyNewer, "1.0.4", 5))
        val legacyOlder = UpdateContract.parseTag("v1.0.3")!!
        assertFalse(UpdateContract.isNewer(legacyOlder, "1.0.4", 5))
    }

    @Test
    fun releaseKey_changesWithVersionOrHash() {
        val a = UpdateContract.releaseKey("1.0.5", 6, "aa", "https://github.com/a/b.apk")
        val b = UpdateContract.releaseKey("1.0.5", 6, "aa", "https://github.com/a/b.apk")
        val c = UpdateContract.releaseKey("1.0.5", 6, "bb", "https://github.com/a/b.apk")
        val d = UpdateContract.releaseKey("1.0.6", 7, "aa", "https://github.com/a/b.apk")
        assertEquals(a, b)
        assertNotEquals(a, c)
        assertNotEquals(a, d)
    }

    @Test
    fun trustedApkUrl_requiresHttpsGithubAndApk() {
        assertTrue(
            UpdateContract.isTrustedApkUrl(
                "https://github.com/workabdallah400/mishkat/releases/download/v1.0.5%2B6/mishkat.apk",
            ),
        )
        assertTrue(
            UpdateContract.isTrustedApkUrl(
                "https://objects.githubusercontent.com/abc/mishkat.apk",
            ),
        )
        assertFalse(
            UpdateContract.isTrustedApkUrl(
                "http://github.com/workabdallah400/mishkat/releases/download/v1/mishkat.apk",
            ),
        )
        assertFalse(UpdateContract.isTrustedApkUrl("https://evil.com/mishkat.apk"))
        assertFalse(UpdateContract.isTrustedApkUrl("https://github.com.evil.com/mishkat.apk"))
        assertFalse(UpdateContract.isTrustedApkUrl("https://github.com@evil.com/mishkat.apk"))
        assertFalse(
            UpdateContract.isTrustedApkUrl("https://github.com/workabdallah400/mishkat/readme.txt"),
        )
        assertFalse(UpdateContract.isTrustedApkUrl("not a url"))
    }

    @Test
    fun apkFileName_decodesGithubEncodedPlus() {
        assertEquals(
            "mishkat-1.0.5+6.apk",
            UpdateContract.apkFileName(
                "https://github.com/workabdallah400/mishkat/releases/download/" +
                    "v1.0.5%2B6/mishkat-1.0.5%2B6.apk",
                "1.0.5",
                6,
            ),
        )
        assertEquals(
            "mishkat-1.0.5+6.apk",
            UpdateContract.apkFileName("https://github.com/a/b/mishkat-1.0.5+6.apk?x=1", "1.0.5", 6),
        )
        assertEquals(
            "mishkat-1.0.6+7.apk",
            UpdateContract.apkFileName("https://github.com/a/b/download", "1.0.6", 7),
        )
    }

    @Test
    fun throttle_isDueOncePerTwelveHoursEvenOnOpen() {
        val now = 5_000_000_000L
        val interval = UpdatePolicy.CHECK_INTERVAL_MS
        assertTrue(UpdatePolicy.isCheckDue(0L, now, force = false))
        assertFalse(UpdatePolicy.isCheckDue(now - interval + 1, now, force = false))
        assertTrue(UpdatePolicy.isCheckDue(now - interval, now, force = false))
        // الفحص اليدوي يتخطى الخنق.
        assertTrue(UpdatePolicy.isCheckDue(now - 1_000, now, force = true))
        // ساعة الجهاز رجعت لورا: ما نفضلش مخنوقين.
        assertTrue(UpdatePolicy.isCheckDue(now + interval, now, force = false))
    }

    @Test
    fun lastDownloaded_isOnlyReadyFile() {
        assertEquals("mishkat.apk", UpdatePolicy.lastDownloaded("ready", "mishkat.apk"))
        assertNull(UpdatePolicy.lastDownloaded("available", "mishkat.apk"))
        assertNull(UpdatePolicy.lastDownloaded("downloading", "mishkat.apk"))
        assertNull(UpdatePolicy.lastDownloaded("failed", "mishkat.apk"))
        assertNull(UpdatePolicy.lastDownloaded("ready", null))
        assertNull(UpdatePolicy.lastDownloaded("ready", " "))
    }

    @Test
    fun meteredDownload_requiresExplicitConsent() {
        assertTrue(UpdatePolicy.requiresMeteredConsent(metered = true, allowMetered = false))
        assertFalse(UpdatePolicy.requiresMeteredConsent(metered = true, allowMetered = true))
        assertFalse(UpdatePolicy.requiresMeteredConsent(metered = false, allowMetered = false))
    }
}
