package com.mishkat.mishkat

import android.content.Context
import java.util.concurrent.atomic.AtomicBoolean

/// حالة التحديث (نسخة واحدة، بدون مكتبات): آخر فحص ونتيجته، هل فيه تحديث،
/// رقم النسخة الحالية والأحدث، مسار الـAPK النازل، وحالة التنزيل. بتقرأها شاشة
/// `mishkat/updater` في Dart عبر UpdateBridge.
///
/// كل الدوال آمنة: أي استثناء → قيمة محايدة (ما ترميش على المستدعي).
object UpdateState {
    private const val PREFS = "mishkat_update"

    private const val KEY_LAST_CHECK = "last_check_ms"
    private const val KEY_LAST_RESULT = "last_result"
    private const val KEY_STATUS = "status"
    private const val KEY_TRIGGER = "trigger"
    private const val KEY_LATEST_NAME = "latest_version_name"
    private const val KEY_LATEST_CODE = "latest_version_code"
    private const val KEY_LATEST_URL = "latest_apk_url"
    private const val KEY_APK_PATH = "apk_path"
    private const val KEY_APK_NAME = "apk_name"
    private const val KEY_DOWNLOAD_ID = "download_id"
    private const val KEY_ERROR = "last_error"
    private const val KEY_SCHEDULED = "job_scheduled"
    private const val KEY_SHA256 = "latest_sha256"
    private const val KEY_SIZE = "latest_apk_size"
    private const val KEY_NEEDS_METERED = "needs_metered_consent"
    private const val KEY_ANNOUNCED_RELEASE = "announced_release"
    private const val KEY_FAILED_RELEASE = "failed_release"

    /// حالة الفحص/التنزيل التي تُعرض لـDart.
    const val STATUS_NONE = "none"
    const val STATUS_CHECKING = "checking"
    const val STATUS_UP_TO_DATE = "upToDate"
    const val STATUS_AVAILABLE = "available"
    const val STATUS_DOWNLOADING = "downloading"
    const val STATUS_READY = "ready"
    const val STATUS_FAILED = "failed"

    /// علم داخل العملية: هل فيه فحص جارٍ الآن (يمنع الازدواج في كل المسارات).
    val checkInFlight = AtomicBoolean(false)

    private fun prefs(ctx: Context) =
        ctx.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    fun setLastCheck(ctx: Context, ms: Long) = put(ctx, KEY_LAST_CHECK, ms)

    fun lastCheckMs(ctx: Context): Long =
        prefs(ctx).getLong(KEY_LAST_CHECK, 0L)

    fun setResult(ctx: Context, result: String) = put(ctx, KEY_LAST_RESULT, result)

    fun lastResult(ctx: Context): String? =
        str(ctx, KEY_LAST_RESULT, "").takeIf { it.isNotEmpty() }

    fun setScheduled(ctx: Context, scheduled: Boolean) = put(ctx, KEY_SCHEDULED, scheduled)

    fun setError(ctx: Context, message: String) {
        try {
            val e = prefs(ctx).edit()
            e.putString(KEY_ERROR, message.take(300))
            // ما نهرتش حالة «جاهز للتثبيت» بسبب خطأ فحص لاحق.
            if (status(ctx) != STATUS_READY) e.putString(KEY_STATUS, STATUS_FAILED)
            e.apply()
        } catch (_: Exception) {
        }
    }

    fun setUpToDate(ctx: Context, latestName: String, installedCode: Int) {
        try {
            val e = prefs(ctx).edit()
            e.putString(KEY_STATUS, STATUS_UP_TO_DATE)
            e.putString(KEY_LATEST_NAME, latestName)
            e.putInt(KEY_LATEST_CODE, installedCode)
            e.remove(KEY_ERROR)
            e.remove(KEY_APK_PATH)
            e.remove(KEY_APK_NAME)
            e.remove(KEY_DOWNLOAD_ID)
            e.remove(KEY_TRIGGER)
            e.remove(KEY_SHA256)
            e.remove(KEY_LATEST_URL)
            e.remove(KEY_SIZE)
            e.remove(KEY_ANNOUNCED_RELEASE)
            e.putBoolean(KEY_NEEDS_METERED, false)
            e.apply()
        } catch (_: Exception) {
        }
    }

    fun setAvailable(
        ctx: Context,
        release: UpdateChecker.Release,
        trigger: String,
    ) {
        try {
            val e = prefs(ctx).edit()
            e.putString(KEY_STATUS, STATUS_AVAILABLE)
            e.putString(KEY_TRIGGER, trigger)
            putRelease(e, release)
            e.putInt(KEY_LATEST_CODE, release.versionCode ?: 0)
            e.putBoolean(KEY_NEEDS_METERED, false)
            e.remove(KEY_ERROR)
            e.remove(KEY_APK_PATH)
            e.remove(KEY_APK_NAME)
            e.remove(KEY_DOWNLOAD_ID)
            e.apply()
        } catch (_: Exception) {
        }
    }

    fun setNeedsMetered(ctx: Context, release: UpdateChecker.Release) {
        try {
            val e = prefs(ctx).edit()
            e.putString(KEY_STATUS, STATUS_AVAILABLE)
            putRelease(e, release)
            e.putInt(KEY_LATEST_CODE, release.versionCode ?: 0)
            e.putBoolean(KEY_NEEDS_METERED, true)
            e.remove(KEY_ERROR)
            e.remove(KEY_APK_PATH)
            e.remove(KEY_APK_NAME)
            e.remove(KEY_DOWNLOAD_ID)
            e.apply()
        } catch (_: Exception) {
        }
    }

    private fun putRelease(e: android.content.SharedPreferences.Editor, release: UpdateChecker.Release) {
        e.putString(KEY_LATEST_NAME, release.versionName)
        if (release.sha256.isNullOrEmpty()) e.remove(KEY_SHA256) else e.putString(KEY_SHA256, release.sha256)
        e.putString(KEY_LATEST_URL, release.apkUrl)
        e.putLong(KEY_SIZE, release.sizeBytes)
    }

    fun needsMeteredConsent(ctx: Context): Boolean =
        status(ctx) == STATUS_AVAILABLE && prefs(ctx).getBoolean(KEY_NEEDS_METERED, false)

    /// SHA-256 المتوقع لملف النسخة الأحدث (أو null لو GitHub ما أعلنهوش).
    fun latestSha256(ctx: Context): String? =
        str(ctx, KEY_SHA256, "").takeIf { it.length == 64 }

    fun latestSize(ctx: Context): Long = try {
        prefs(ctx).getLong(KEY_SIZE, 0L).coerceAtLeast(0L)
    } catch (_: Exception) {
        0L
    }

    fun status(ctx: Context): String =
        str(ctx, KEY_STATUS, STATUS_NONE)

    fun latestVersionCode(ctx: Context): Int =
        prefs(ctx).getInt(KEY_LATEST_CODE, 0)

    /// مفتاح النسخة اللي أعلنّا إنها جاهزة، عشان ما نكرر الإعلان/التنزيل.
    fun announcedRelease(ctx: Context): String? =
        str(ctx, KEY_ANNOUNCED_RELEASE, "").takeIf { it.isNotEmpty() }

    fun setAnnounced(ctx: Context, releaseKey: String) =
        put(ctx, KEY_ANNOUNCED_RELEASE, releaseKey)

    /// مفتاح النسخة اللي فشل التحقق منها — ما نعيدش تنزيلها تلقائيًا (منع الحلقة).
    fun failedRelease(ctx: Context): String? =
        str(ctx, KEY_FAILED_RELEASE, "").takeIf { it.isNotEmpty() }

    fun setDownloading(ctx: Context, release: UpdateChecker.Release, path: String, name: String) {
        try {
            val e = prefs(ctx).edit()
            e.putString(KEY_STATUS, STATUS_DOWNLOADING)
            putRelease(e, release)
            e.putInt(KEY_LATEST_CODE, release.versionCode ?: 0)
            e.putString(KEY_APK_PATH, path)
            e.putString(KEY_APK_NAME, name)
            e.putBoolean(KEY_NEEDS_METERED, false)
            e.remove(KEY_ERROR)
            e.apply()
        } catch (_: Exception) {
        }
    }

    fun setReady(ctx: Context, path: String, name: String) {
        try {
            val e = prefs(ctx).edit()
            e.putString(KEY_STATUS, STATUS_READY)
            e.putString(KEY_APK_PATH, path)
            e.putString(KEY_APK_NAME, name)
            e.putBoolean(KEY_NEEDS_METERED, false)
            e.remove(KEY_ERROR)
            e.apply()
        } catch (_: Exception) {
        }
    }

    /// الملف الجاهز اختفى/فشل: نلغي «جاهز» ونرجّع الحالة متاحة للتنزيل تاني.
    fun dropReady(ctx: Context) {
        try {
            val e = prefs(ctx).edit()
            e.putString(
                KEY_STATUS,
                if (str(ctx, KEY_LATEST_NAME, "").isNotEmpty()) STATUS_AVAILABLE else STATUS_NONE,
            )
            e.remove(KEY_APK_PATH)
            e.remove(KEY_APK_NAME)
            e.remove(KEY_DOWNLOAD_ID)
            e.remove(KEY_ANNOUNCED_RELEASE)
            e.remove(KEY_ERROR)
            e.putBoolean(KEY_NEEDS_METERED, false)
            e.apply()
        } catch (_: Exception) {
        }
    }

    /// فشل تحقق نسخة معينة: نسجّل مفتاحها عشان ما نعيدش تنزيلها في حلقة.
    fun failRelease(ctx: Context, releaseKey: String, message: String) {
        try {
            val e = prefs(ctx).edit()
            e.putString(KEY_STATUS, STATUS_FAILED)
            e.putString(KEY_FAILED_RELEASE, releaseKey)
            e.putString(KEY_ERROR, message.take(300))
            e.remove(KEY_APK_PATH)
            e.remove(KEY_APK_NAME)
            e.remove(KEY_DOWNLOAD_ID)
            e.remove(KEY_ANNOUNCED_RELEASE)
            e.putBoolean(KEY_NEEDS_METERED, false)
            e.apply()
        } catch (_: Exception) {
        }
    }

    fun setDownloadId(ctx: Context, id: Long) = put(ctx, KEY_DOWNLOAD_ID, id)

    fun downloadId(ctx: Context): Long = prefs(ctx).getLong(KEY_DOWNLOAD_ID, -1L)

    fun apkPath(ctx: Context): String? =
        str(ctx, KEY_APK_PATH, "").takeIf { it.isNotEmpty() }

    fun apkName(ctx: Context): String? =
        str(ctx, KEY_APK_NAME, "").takeIf { it.isNotEmpty() }

    /// آخر نسخة منزّلة فعلًا (مش مجرد أحدث نسخة اتلقاها على GitHub).
    fun lastDownloaded(ctx: Context): String? =
        UpdatePolicy.lastDownloaded(status(ctx), apkName(ctx))

    /// نرجّع بيانات النسخة الأحدث المحفوظة (لإعادة التنزيل/الإعلان).
    fun release(ctx: Context): UpdateChecker.Release? = try {
        val name = str(ctx, KEY_LATEST_NAME, "").takeIf { it.isNotEmpty() } ?: return null
        val code = prefs(ctx).getInt(KEY_LATEST_CODE, 0).takeIf { it > 0 }
        UpdateChecker.Release(
            versionName = name,
            versionCode = code,
            apkUrl = str(ctx, KEY_LATEST_URL, ""),
            notes = null,
            sha256 = latestSha256(ctx),
            sizeBytes = latestSize(ctx),
        )
    } catch (_: Exception) {
        null
    }

    /// حالة مجمّعة تُرسل لـDart كخريطة بسيطة (JSON-friendly).
    fun snapshot(ctx: Context): Map<String, Any?> {
        val p = prefs(ctx)
        val installed = try {
            InstalledVersion.versionCode(ctx)
        } catch (_: Exception) {
            0
        }
        val currentStatus = status(ctx)
        return mapOf(
            "status" to currentStatus,
            "installedVersionName" to InstalledVersion.versionName(ctx),
            "installedVersionCode" to installed,
            // أسماء مختصرة (نفس القيم) يستعملها غلاف Dart/أي شاشة لاحقًا.
            "versionName" to InstalledVersion.versionName(ctx),
            "versionCode" to installed,
            // «آخر تنزيل» لا يكون إلا ملف APK متحقَّق منه فعلًا وحالته ready.
            "lastDownloaded" to UpdatePolicy.lastDownloaded(currentStatus, apkName(ctx)),
            "latestVersionName" to p.getString(KEY_LATEST_NAME, null),
            "latestVersionCode" to p.getInt(KEY_LATEST_CODE, 0),
            "apkName" to p.getString(KEY_APK_NAME, null),
            "sizeBytes" to p.getLong(KEY_SIZE, 0L),
            "needsMeteredConsent" to
                (currentStatus == STATUS_AVAILABLE && p.getBoolean(KEY_NEEDS_METERED, false)),
            "lastCheckMs" to p.getLong(KEY_LAST_CHECK, 0L),
            "lastResult" to p.getString(KEY_LAST_RESULT, null),
            "trigger" to p.getString(KEY_TRIGGER, null),
            "scheduled" to p.getBoolean(KEY_SCHEDULED, false),
            "checking" to checkInFlight.get(),
            "sha256" to p.getString(KEY_SHA256, null),
            "error" to p.getString(KEY_ERROR, null)?.takeIf { it.isNotBlank() },
        )
    }

    private fun put(ctx: Context, key: String, value: Any?) {
        try {
            val e = prefs(ctx).edit()
            when (value) {
                is Long -> e.putLong(key, value)
                is Int -> e.putInt(key, value)
                is Boolean -> e.putBoolean(key, value)
                is String -> e.putString(key, value)
                else -> e.remove(key)
            }
            e.apply()
        } catch (_: Exception) {
        }
    }

    private fun str(ctx: Context, key: String, def: String): String = try {
        prefs(ctx).getString(key, def) ?: def
    } catch (_: Exception) {
        def
    }
}
