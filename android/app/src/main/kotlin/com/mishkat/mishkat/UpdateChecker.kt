package com.mishkat.mishkat

import android.content.Context
import android.os.Build
import org.json.JSONObject
import java.net.HttpURLConnection
import java.net.URL

/// فحص تحديث التطبيق من GitHub Releases بدون أي مكتبة خارجية.
///
/// العقد المتوقع في المستودع: آخر release تاجه بصيغة `vX.Y.Z+N` (N هو رقم
/// النسخة الحقيقي) أو `vX.Y.Z` القديم (تتم المقارنة بالاسم)، وفيه asset اسمه
/// بينتهي بـ`.apk` ورابطه HTTPS من GitHub. أي استثناء أو شبكة فاشلة أو ٤٠٤ أو
/// مفيش asset صالح → null بهدوء (بدون crash وبدون spam).
object UpdateChecker {
    private const val LATEST_URL =
        "https://api.github.com/repos/workabdallah400/mishkat/releases/latest"
    private const val CONNECT_TIMEOUT_MS = 15_000
    private const val READ_TIMEOUT_MS = 20_000

    data class Release(
        val versionName: String,
        /// null لو التاج القديم من غير `+N`؛ ساعتها المقارنة بالاسم.
        val versionCode: Int?,
        val apkUrl: String,
        val notes: String?,
        /// SHA-256 المعلن من GitHub لملف الـAPK (من حقل `digest`)، أو null لو مش متاح.
        val sha256: String? = null,
        /// حجم الـAPK بالبايت من GitHub (0 لو مش معروف).
        val sizeBytes: Long = 0L,
    ) {
        val key: String
            get() = UpdateContract.releaseKey(versionName, versionCode, sha256, apkUrl)
    }

    fun latestRelease(ctx: Context): Release? {
        var conn: HttpURLConnection? = null
        return try {
            conn = (URL(LATEST_URL).openConnection() as HttpURLConnection).apply {
                requestMethod = "GET"
                connectTimeout = CONNECT_TIMEOUT_MS
                readTimeout = READ_TIMEOUT_MS
                setRequestProperty("User-Agent", "mishkat")
                setRequestProperty("Accept", "application/vnd.github+json")
            }
            if (conn.responseCode != HttpURLConnection.HTTP_OK) return null
            val body = conn.inputStream.bufferedReader().use { it.readText() }
            parse(JSONObject(body))
        } catch (_: Exception) {
            null
        } finally {
            try {
                conn?.disconnect()
            } catch (_: Exception) {
            }
        }
    }

    /// يحلّل رد GitHub لـRelease، أو null لو التاج/الـasset مش بالشكل المتوقع.
    private fun parse(json: JSONObject): Release? {
        val tag = UpdateContract.parseTag(json.optString("tag_name")) ?: return null
        val assets = json.optJSONArray("assets") ?: return null
        var apkUrl: String? = null
        var apkSha256: String? = null
        var apkSize = 0L
        for (i in 0 until assets.length()) {
            val asset = assets.optJSONObject(i) ?: continue
            val name = asset.optString("name")
            if (!name.endsWith(".apk", ignoreCase = true)) continue
            val url = asset.optString("browser_download_url")
            if (url.isEmpty()) continue
            // قناة التنزيل لازم HTTPS ومن GitHub نفسه.
            if (!UpdateContract.isTrustedApkUrl(url)) continue
            apkUrl = url
            apkSha256 = parseDigest(asset.optString("digest"))
            apkSize = asset.optLong("size", 0L).coerceAtLeast(0L)
            break
        }
        val url = apkUrl ?: return null
        val notes = json.optString("body").takeIf { it.isNotBlank() }
        return Release(tag.versionName, tag.versionCode, url, notes, apkSha256, apkSize)
    }

    /// حقل `digest` من GitHub بصيغة `sha256:<64 hex>` → الـhex بحروف صغيرة،
    /// وأي شكل تاني → null (يعني نعتمد على فحص التوقيع بس).
    private fun parseDigest(raw: String): String? {
        val value = raw.trim()
        if (!value.startsWith("sha256:", ignoreCase = true)) return null
        val hex = value.substringAfter(':').trim().lowercase()
        if (hex.length != 64) return null
        if (!hex.all { it in '0'..'9' || it in 'a'..'f' }) return null
        return hex
    }

    fun isNewer(release: Release, installedName: String, installedCode: Int): Boolean =
        UpdateContract.isNewer(
            UpdateContract.Tag(release.versionName, release.versionCode),
            installedName,
            installedCode,
        )
}

/// معلومات النسخة المثبّتة حاليًا.
object InstalledVersion {
    fun versionName(ctx: Context): String = try {
        packageInfo(ctx)?.versionName ?: "0"
    } catch (_: Exception) {
        "0"
    }

    @Suppress("DEPRECATION")
    fun versionCode(ctx: Context): Int = try {
        val info = packageInfo(ctx) ?: return 0
        if (Build.VERSION.SDK_INT >= 28) {
            info.longVersionCode.toInt()
        } else {
            info.versionCode
        }
    } catch (_: Exception) {
        0
    }

    private fun packageInfo(ctx: Context) =
        ctx.packageManager.getPackageInfo(ctx.packageName, 0)
}
