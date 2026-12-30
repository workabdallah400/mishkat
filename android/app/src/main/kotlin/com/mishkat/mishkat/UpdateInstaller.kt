package com.mishkat.mishkat

import android.app.ActivityManager
import android.app.DownloadManager
import android.app.NotificationChannel
import android.app.NotificationManager
import android.app.PendingIntent
import android.content.ActivityNotFoundException
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.pm.PackageInfo
import android.content.pm.PackageManager
import android.content.pm.Signature
import android.content.pm.SigningInfo
import android.net.ConnectivityManager
import android.net.NetworkCapabilities
import android.net.Uri
import android.os.Build
import android.provider.Settings
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.content.FileProvider
import java.io.File
import java.security.MessageDigest

/// حالة الشبكة الحالية للتحديث.
object UpdateNetwork {
    private fun capabilities(ctx: Context): NetworkCapabilities? = try {
        val cm = ctx.getSystemService(Context.CONNECTIVITY_SERVICE) as? ConnectivityManager
        cm?.getNetworkCapabilities(cm.activeNetwork)
    } catch (_: Exception) {
        null
    }

    fun isOnline(ctx: Context): Boolean {
        val caps = capabilities(ctx) ?: return false
        return caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_INTERNET) &&
            caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_VALIDATED)
    }

    /// شبكة محدودة/مدفوعة (بيانات الهاتف مثلًا) مقابل Wi‑Fi/إيثرنت.
    fun isMetered(ctx: Context): Boolean {
        val caps = capabilities(ctx) ?: return true
        return !caps.hasCapability(NetworkCapabilities.NET_CAPABILITY_NOT_METERED)
    }
}

/// تنزيل الـAPK عبر DownloadManager ثم فتح مثبّت النظام عبر FileProvider.
///
/// قبل اعتباره «جاهز للتثبيت» (وقبل فتح المثبّت) بنتحقق من سلامته:
///  - SHA-256 يطابق حقل `digest` اللي GitHub بيعرضه للـasset (لو موجود)،
///  - توقيع الـAPK يطابق توقيع النسخة المثبّتة (نفس مفتاح المطوّر)،
///  - اسم الحزمة هو `com.mishkat.mishkat` ورقم النسخة أحدث من المثبّت.
/// أي فشل → الملف يتمسح، النسخة تتسجّل كفاشلة (ما تتكرّرش في حلقة)،
/// ويتسجّل خطأ ولا يتفتح المثبّت أبدًا.
///
/// التنزيل Wi‑Fi افتراضيًا؛ على بيانات الهاتف لازم المستخدم يوافق صراحةً
/// (بعد ما يشوف حجم الملف) عن طريق `allowMetered = true`.
///
/// حدود أندرويد: التثبيت نفسه لازم المستخدم يؤكده بضغطة في حوار النظام
/// (لا يمكن تجاوزه لتطبيق موقّع بتطبيق عادي). دورنا ينتهي عند فتح هذا الحوار
/// أو إشعار فيه زر «تثبيت».
object UpdateInstaller {
    const val CHANNEL_UPDATE = "update"
    private const val NOTIF_ID = 7002
    private const val DIR = "updates"
    private const val MIME = "application/vnd.android.package-archive"

    enum class StartResult { STARTED, READY, ALREADY, NEEDS_METERED, NOT_NEWER, FAILED }

    /// بدء التنزيل — يمنع تكرار نفس النسخة (download جاري أو ملف جاهز أو معلن
    /// أو نسخة فشل التحقق منها قبل كده).
    fun startDownload(
        ctx: Context,
        release: UpdateChecker.Release,
        allowMetered: Boolean = false,
    ): StartResult {
        val app = ctx.applicationContext
        return try {
            val installedName = InstalledVersion.versionName(app)
            val installedCode = InstalledVersion.versionCode(app)
            if (!UpdateChecker.isNewer(release, installedName, installedCode)) {
                return StartResult.NOT_NEWER
            }
            if (!UpdateContract.isTrustedApkUrl(release.apkUrl)) {
                UpdateState.setError(app, "check: رابط التحديث غير موثوق")
                return StartResult.FAILED
            }
            val key = release.key
            if (UpdateState.failedRelease(app) == key) {
                UpdateState.setError(app, "verify: النسخة دي فشلت قبل كده — هنستنى إصدار جديد")
                return StartResult.ALREADY
            }
            if (announcedOrDownloaded(app, key)) return StartResult.ALREADY

            val name = apkName(release)
            val existing = apkFile(app, name)
            if (existing != null && existing.isFile && existing.length() > 0L) {
                // الملف موجود من مرة سابقة — لازم يعدّي التحقق الأول.
                if (verifyApk(app, existing, release.sha256)) {
                    UpdateState.setReady(app, existing.absolutePath, name)
                    UpdateState.setAnnounced(app, key)
                    notifyReady(app, release, installIntentFor(app, existing))
                    return StartResult.READY
                }
                // ملف تالف أو بتوقيع مختلف — يتمسح، والنسخة تتسجّل فاشلة عشان
                // ما نفضلش ننزّلها ونمسحها في حلقة.
                try {
                    existing.delete()
                } catch (_: Exception) {
                }
                UpdateState.failRelease(app, key, "verify: بصمة الملف أو توقيعه غير مطابق")
                return StartResult.FAILED
            }

            if (!UpdateNetwork.isOnline(app)) {
                UpdateState.setError(app, "download: لا يوجد اتصال إنترنت")
                return StartResult.FAILED
            }
            if (UpdatePolicy.requiresMeteredConsent(UpdateNetwork.isMetered(app), allowMetered)) {
                UpdateState.setNeedsMetered(app, release)
                return StartResult.NEEDS_METERED
            }

            pruneStaleApks(app, name)
            val dm = app.getSystemService(Context.DOWNLOAD_SERVICE) as? DownloadManager
                ?: return StartResult.FAILED
            val request = DownloadManager.Request(Uri.parse(release.apkUrl)).apply {
                // مسموح على بيانات الهاتف بس بموافقة صريحة؛ Wi‑Fi دايمًا مسموح.
                setAllowedOverMetered(allowMetered)
                setAllowedOverRoaming(false)
                setDestinationInExternalFilesDir(app, DIR, name)
                setMimeType(MIME)
                setTitle("مِشكاة ${release.versionName}")
                setDescription("جارٍ تنزيل تحديث التطبيق")
                setNotificationVisibility(
                    DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED,
                )
            }
            val id = try {
                dm.enqueue(request)
            } catch (_: Exception) {
                // مجلد خارجي غير متاح غالبًا — نرجع لمسار داخلي.
                enqueueFallback(app, release, name, allowMetered)
            }
            if (id <= 0L) {
                UpdateState.setError(app, "download: تعذّر بدء التنزيل")
                return StartResult.FAILED
            }
            val target = apkFile(app, name)?.absolutePath ?: File(app.filesDir, "$DIR/$name").absolutePath
            UpdateState.setDownloading(app, release, target, name)
            UpdateState.setDownloadId(app, id)
            StartResult.STARTED
        } catch (e: Exception) {
            UpdateState.setError(app, "download: ${e.javaClass.simpleName}")
            StartResult.FAILED
        }
    }

    private fun enqueueFallback(
        ctx: Context,
        release: UpdateChecker.Release,
        name: String,
        allowMetered: Boolean,
    ): Long {
        return try {
            val file = File(ctx.filesDir, "$DIR/$name")
            file.parentFile?.mkdirs()
            val dm = ctx.getSystemService(Context.DOWNLOAD_SERVICE) as? DownloadManager
                ?: return -1L
            dm.enqueue(
                DownloadManager.Request(Uri.parse(release.apkUrl)).apply {
                    setAllowedOverMetered(allowMetered)
                    setAllowedOverRoaming(false)
                    setDestinationUri(Uri.fromFile(file))
                    setMimeType(MIME)
                    setTitle("مِشكاة ${release.versionName}")
                    setNotificationVisibility(
                        DownloadManager.Request.VISIBILITY_VISIBLE_NOTIFY_COMPLETED,
                    )
                },
            )
        } catch (_: Exception) {
            -1L
        }
    }

    private fun announcedOrDownloaded(ctx: Context, key: String): Boolean {
        if (UpdateState.announcedRelease(ctx) == key) return true
        val status = UpdateState.status(ctx)
        if (status != UpdateState.STATUS_DOWNLOADING && status != UpdateState.STATUS_READY) {
            return false
        }
        return UpdateState.release(ctx)?.key == key
    }

    private fun downloadStatus(ctx: Context, id: Long): Int? = try {
        if (id <= 0L) {
            null
        } else {
            val dm = ctx.getSystemService(Context.DOWNLOAD_SERVICE) as? DownloadManager
            if (dm == null) {
                null
            } else {
                val q = DownloadManager.Query().setFilterById(id)
                dm.query(q)?.use { c ->
                    if (!c.moveToFirst()) {
                        null
                    } else {
                        c.getInt(c.getColumnIndexOrThrow(DownloadManager.COLUMN_STATUS))
                    }
                }
            }
        }
    } catch (_: Exception) {
        null
    }

    /// مواءمة حالة التنزيل مع DownloadManager: لو التنزيل خلّص/فشّل والحالة
    /// لسه «downloading» نحدّثها (يُنفع لو البث ما وصلش أو التطبيق كان مقفولًا)،
    /// ولو الملف الجاهز اختفى نلغي «جاهز».
    fun reconcile(ctx: Context) {
        val app = ctx.applicationContext
        try {
            val status = UpdateState.status(app)
            if (status == UpdateState.STATUS_READY) {
                val file = UpdateState.apkName(app)?.let { apkFile(app, it) }
                val release = UpdateState.release(app)
                // النسخة الجاهزة لو اتركّبت فعلًا (أو بقت أقدم من المثبّت):
                // ننضّف الملف والحالة بدل ما نفضل نعرض «جاهز للتثبيت» لنسخة
                // هي أصلًا متثبتة، ونمنع ضغطة تثبيت تفشل وتحرق النسخة.
                if (release != null &&
                    !UpdateChecker.isNewer(
                        release,
                        InstalledVersion.versionName(app),
                        InstalledVersion.versionCode(app),
                    )
                ) {
                    try {
                        if (file != null && file.isFile) file.delete()
                    } catch (_: Exception) {
                    }
                    UpdateState.setUpToDate(
                        app,
                        release.versionName,
                        InstalledVersion.versionCode(app),
                    )
                    UpdateState.setResult(app, "لا يوجد تحديث")
                    return
                }
                if (file == null || !file.isFile || file.length() <= 0L) {
                    UpdateState.dropReady(app)
                }
                return
            }
            if (status != UpdateState.STATUS_DOWNLOADING) return
            val id = UpdateState.downloadId(app)
            val name = UpdateState.apkName(app)
            val file = name?.let { apkFile(app, it) }
            if (id > 0L) {
                when (downloadStatus(app, id)) {
                    DownloadManager.STATUS_RUNNING,
                    DownloadManager.STATUS_PENDING -> return
                    DownloadManager.STATUS_SUCCESSFUL -> {
                        onDownloadComplete(app, id)
                        return
                    }
                    DownloadManager.STATUS_FAILED,
                    DownloadManager.STATUS_PAUSED -> {
                        deletePartial(app, name)
                        UpdateState.setError(app, "download: فشل التنزيل")
                        return
                    }
                    else -> {
                        // الاستعلام مش متاح — نكمل بالفحص الاحتياطي تحت.
                    }
                }
            }
            if (hasActiveDownload(app)) return
            if (file != null && file.isFile && file.length() > 0L) {
                onDownloadComplete(app, id)
                return
            }
            UpdateState.setError(app, "download: فشل أو اكتمل بدون ملف")
        } catch (_: Exception) {
        }
    }

    private fun deletePartial(ctx: Context, name: String?) {
        try {
            if (name != null) apkFile(ctx, name)?.takeIf { it.isFile }?.delete()
        } catch (_: Exception) {
        }
    }

    /// هل فيه تنزيل جارٍ الآن؟ (يمنع بدء فحص/تنزيل مزدوج)
    fun hasActiveDownload(ctx: Context): Boolean = try {
        val id = UpdateState.downloadId(ctx)
        if (id <= 0L) return false
        if (UpdateState.status(ctx) == UpdateState.STATUS_READY) return false
        when (downloadStatus(ctx, id)) {
            DownloadManager.STATUS_PENDING,
            DownloadManager.STATUS_RUNNING -> true
            else -> false
        }
    } catch (_: Exception) {
        false
    }

    /// استدعاها UpdateDownloadReceiver عند اكتمال التنزيل.
    fun onDownloadComplete(ctx: Context, downloadId: Long) {
        try {
            val app = ctx.applicationContext
            val stored = UpdateState.downloadId(app)
            if (downloadId > 0L && stored > 0L && downloadId != stored) return
            val name = UpdateState.apkName(app) ?: return
            val release = UpdateState.release(app) ?: return
            val status = if (downloadId > 0L) downloadStatus(app, downloadId) else null
            if (status != null && status != DownloadManager.STATUS_SUCCESSFUL) {
                deletePartial(app, name)
                if (status == DownloadManager.STATUS_FAILED || status == DownloadManager.STATUS_PAUSED) {
                    UpdateState.setError(app, "download: فشل التنزيل")
                }
                return
            }
            val file = apkFile(app, name) ?: return
            if (!file.isFile || file.length() <= 0L) {
                UpdateState.setError(app, "download: الملف غير مكتمل")
                return
            }
            // التحقق من السلامة (SHA-256 + التوقيع + الحزمة + الإصدار) قبل أي إعلان أو تثبيت.
            if (!verifyApk(app, file, UpdateState.latestSha256(app) ?: release.sha256)) {
                try {
                    file.delete()
                } catch (_: Exception) {
                }
                UpdateState.failRelease(app, release.key, "verify: بصمة الملف أو توقيعه غير مطابق")
                return
            }
            UpdateState.setReady(app, file.absolutePath, name)
            UpdateState.setAnnounced(app, release.key)
            notifyReady(app, release, installIntentFor(app, file))
            // التطبيق في المقدمة: نفتح المثبّت مباشرة (ضغطة التأكيد النظامية لازمة).
            if (isInForeground(app)) install(app, name)
        } catch (_: Exception) {
        }
    }

    /// فتح مثبّت النظام للنسخة النازلة. لو إذن «تطبيقات غير معروفة» مقفول
    /// نفتح شاشة الإعداد المخصصة للتطبيق، ولو التطبيق مش في المقدمة
    /// نكتفي بإشعار فيه زر تثبيت.
    fun install(ctx: Context, name: String): Boolean {
        val app = ctx.applicationContext
        return try {
            val file = name.takeIf { it.isNotEmpty() }
                ?.let { apkFile(app, it) }
                ?: apkFile(app, UpdateState.apkName(app) ?: "")
                ?: bestApk(app)
            if (file == null) {
                UpdateState.dropReady(app)
                UpdateState.setError(app, "install: ملف التحديث غير موجود")
                return false
            }
            // آخر بوابة قبل المثبّت: نفس فحص السلامة حتى لو الملف كان محفوظًا من قبل.
            val release = UpdateState.release(app)
            val expectedSha = UpdateState.latestSha256(app) ?: release?.sha256
            if (!verifyApk(app, file, expectedSha)) {
                try {
                    file.delete()
                } catch (_: Exception) {
                }
                val key = release?.key
                if (key != null) {
                    UpdateState.failRelease(app, key, "verify: بصمة الملف أو توقيعه غير مطابق")
                } else {
                    UpdateState.setError(app, "verify: بصمة الملف أو توقيعه غير مطابق")
                }
                return false
            }
            if (!canInstall(app)) {
                openUnknownSourcesSettings(app)
                return false
            }
            val intent = installIntentFor(app, file) ?: return false
            if (!isInForeground(app)) {
                notifyReady(app, release, intent)
                return false
            }
            app.startActivity(intent)
            true
        } catch (e: Exception) {
            UpdateState.setError(app, "install: ${e.javaClass.simpleName}")
            false
        }
    }

    /// فحص سلامة ملف الـAPK المنزّل:
    ///  1) لو فيه SHA-256 معلن من GitHub لازم البصمة تطابق الملف بالبايت.
    ///  2) الـAPK ملف حزمة صالح لنفس التطبيق ورقم نسخته أحدث من المثبّت.
    ///  3) شهادة التوقيع (أو الشهادات) مطابقة لتوقيع التطبيق المثبّت.
    /// أي استثناء → false (رفض آمن).
    fun verifyApk(ctx: Context, file: File, expectedSha256: String?): Boolean = try {
        if (!file.isFile || file.length() <= 0L) {
            false
        } else if (!expectedSha256.isNullOrBlank() &&
            !sha256Hex(file).equals(expectedSha256.trim(), ignoreCase = true)
        ) {
            false
        } else {
            val pm = ctx.packageManager
            @Suppress("DEPRECATION")
            val flags = if (Build.VERSION.SDK_INT >= 28) {
                PackageManager.GET_SIGNING_CERTIFICATES
            } else {
                PackageManager.GET_SIGNATURES
            }
            val archive = pm.getPackageArchiveInfo(file.absolutePath, flags)
            if (archive == null || archive.packageName != ctx.packageName) {
                false
            } else {
                val archiveCode = if (Build.VERSION.SDK_INT >= 28) {
                    archive.longVersionCode
                } else {
                    @Suppress("DEPRECATION")
                    archive.versionCode.toLong()
                }
                val installedCode = InstalledVersion.versionCode(ctx).toLong()
                val installed = try {
                    pm.getPackageInfo(ctx.packageName, flags)
                } catch (_: Exception) {
                    null
                }
                if (archiveCode <= installedCode || installed == null) {
                    false
                } else {
                    val a = signerDigests(archive)
                    val b = signerDigests(installed)
                    a.isNotEmpty() && a == b
                }
            }
        }
    } catch (_: Exception) {
        false
    }

    private fun signerDigests(info: PackageInfo): Set<String> {
        val sigs: List<Signature> = if (Build.VERSION.SDK_INT >= 28) {
            val si: SigningInfo? = info.signingInfo
            val current = si?.apkContentsSigners?.filterNotNull().orEmpty()
            if (current.isNotEmpty()) {
                current
            } else {
                si?.signingCertificateHistory?.filterNotNull().orEmpty()
            }
        } else {
            @Suppress("DEPRECATION")
            info.signatures?.filterNotNull().orEmpty()
        }
        if (sigs.isEmpty()) return emptySet()
        val md = MessageDigest.getInstance("SHA-256")
        return sigs.map { sig ->
            md.reset()
            md.digest(sig.toByteArray()).joinToString("") { "%02x".format(it) }
        }.toSet()
    }

    private fun sha256Hex(file: File): String {
        val md = MessageDigest.getInstance("SHA-256")
        file.inputStream().use { input ->
            val buf = ByteArray(64 * 1024)
            while (true) {
                val n = input.read(buf)
                if (n <= 0) break
                md.update(buf, 0, n)
            }
        }
        return md.digest().joinToString("") { "%02x".format(it) }
    }

    /// إذن «تثبيت تطبيقات غير معروفة» لهذا التطبيق.
    fun canInstall(ctx: Context): Boolean = try {
        if (Build.VERSION.SDK_INT >= 26) {
            ctx.packageManager.canRequestPackageInstalls()
        } else {
            // قبل أندرويد ٨: الإذن العام في المانيفست يكفي.
            true
        }
    } catch (_: Exception) {
        false
    }

    private fun installIntentFor(ctx: Context, file: File): Intent? = try {
        val uri = FileProvider.getUriForFile(ctx, "${ctx.packageName}.fileprovider", file)
        Intent(Intent.ACTION_VIEW).apply {
            setDataAndType(uri, MIME)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
            addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
        }
    } catch (_: Exception) {
        null
    }

    /// شاشة «تثبيت تطبيقات غير معروفة» الخاصة بالتطبيق (أندرويد ٨+).
    fun openUnknownSourcesSettings(ctx: Context) {
        try {
            if (Build.VERSION.SDK_INT >= 26) {
                val intent = Intent(Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES).apply {
                    data = Uri.parse("package:${ctx.packageName}")
                    addFlags(Intent.FLAG_ACTIVITY_NEW_TASK)
                }
                ctx.startActivity(intent)
            }
        } catch (_: ActivityNotFoundException) {
            try {
                ctx.startActivity(
                    Intent(Settings.ACTION_SECURITY_SETTINGS)
                        .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK),
                )
            } catch (_: Exception) {
            }
        } catch (_: Exception) {
        }
    }

    private fun notifyReady(
        ctx: Context,
        release: UpdateChecker.Release?,
        installIntent: Intent?,
    ) {
        try {
            NotificationScheduler.createChannels(ctx)
            ensureChannel(ctx)
            val nm = NotificationManagerCompat.from(ctx)
            if (!nm.areNotificationsEnabled()) return

            val version = release?.versionName
                ?: UpdateState.apkName(ctx)?.removeSuffix(".apk")
                ?: ""
            val builder = NotificationCompat.Builder(ctx, CHANNEL_UPDATE)
                .setSmallIcon(R.drawable.ic_stat_mishkat)
                .setContentTitle("تحديث مِشكاة جاهز")
                .setContentText(
                    if (version.isNotEmpty()) "اضغط لتثبيت النسخة $version"
                    else "اضغط لتثبيت النسخة الجديدة",
                )
                .setAutoCancel(true)
                .setPriority(NotificationCompat.PRIORITY_DEFAULT)
                .setCategory(NotificationCompat.CATEGORY_SERVICE)

            val content = installIntent ?: ctx.packageManager
                .getLaunchIntentForPackage(ctx.packageName)
            if (content != null) {
                val flags = if (Build.VERSION.SDK_INT >= 31) {
                    PendingIntent.FLAG_IMMUTABLE or PendingIntent.FLAG_UPDATE_CURRENT
                } else {
                    PendingIntent.FLAG_UPDATE_CURRENT
                }
                builder.setContentIntent(
                    PendingIntent.getActivity(ctx, NOTIF_ID, content, flags),
                )
                if (installIntent != null) {
                    val installPi = PendingIntent.getActivity(ctx, NOTIF_ID + 1, installIntent, flags)
                    builder.addAction(0, "تثبيت", installPi)
                }
            }

            try {
                nm.notify(NOTIF_ID, builder.build())
            } catch (_: SecurityException) {
            }
        } catch (_: Exception) {
        }
    }

    private fun ensureChannel(ctx: Context) {
        if (Build.VERSION.SDK_INT < 26) return
        try {
            val nm = ctx.getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
                ?: return
            if (nm.getNotificationChannel(CHANNEL_UPDATE) != null) return
            nm.createNotificationChannel(
                NotificationChannel(
                    CHANNEL_UPDATE,
                    "تحديث التطبيق",
                    NotificationManager.IMPORTANCE_DEFAULT,
                ).apply {
                    description = "تنبيه عند جهوزية نسخة جديدة للتثبيت"
                    setSound(null, null)
                    enableVibration(false)
                    setShowBadge(false)
                },
            )
        } catch (_: Exception) {
        }
    }

    /// التطبيق في المقدمة؟ (للتفريق بين فتح المثبّت مباشرة أو إشعار)
    fun isInForeground(ctx: Context): Boolean = try {
        val am = ctx.getSystemService(Context.ACTIVITY_SERVICE) as? ActivityManager
            ?: return false
        val pkg = ctx.packageName
        val infos = am.runningAppProcesses ?: return false
        infos.any {
            it.processName == pkg &&
                (
                    it.importance == ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND ||
                        it.importance == ActivityManager.RunningAppProcessInfo.IMPORTANCE_VISIBLE ||
                        it.importance == ActivityManager.RunningAppProcessInfo.IMPORTANCE_FOREGROUND_SERVICE
                    )
        }
    } catch (_: Exception) {
        false
    }

    private fun dir(ctx: Context): File? = try {
        ctx.getExternalFilesDir(DIR) ?: File(ctx.filesDir, DIR).apply { mkdirs() }
    } catch (_: Exception) {
        null
    }

    private fun apkFile(ctx: Context, name: String): File? {
        if (name.isEmpty()) return null
        val external = dir(ctx)?.let { File(it, name) }
        if (external != null && external.isFile) return external
        val internal = File(ctx.filesDir, "$DIR/$name")
        if (internal.isFile) return internal
        return external ?: internal
    }

    /// آخر ملف APK في مجلد التحديثات (احتياط لو ضاع الاسم من الحالة).
    private fun bestApk(ctx: Context): File? = try {
        dir(ctx)?.listFiles { f -> f.isFile && f.name.endsWith(".apk", true) }
            ?.maxByOrNull { it.lastModified() }
    } catch (_: Exception) {
        null
    }

    private fun apkName(release: UpdateChecker.Release): String =
        UpdateContract.apkFileName(release.apkUrl, release.versionName, release.versionCode)

    /// مسح أي ملفات APK قديمة/مكررة في مجلد التحديثات (مثل `name-1.apk` اللي
    /// DownloadManager بيعملها لو الوجهة كانت موجودة) قبل بدء تنزيل جديد.
    private fun pruneStaleApks(ctx: Context, keepName: String) {
        try {
            dir(ctx)?.listFiles { f ->
                f.isFile && f.name.endsWith(".apk", ignoreCase = true) && f.name != keepName
            }?.forEach {
                try {
                    it.delete()
                } catch (_: Exception) {
                }
            }
        } catch (_: Exception) {
        }
    }
}

/// يستقبل اكتمال تنزيل DownloadManager (مُعلن في manifest، exported=false).
class UpdateDownloadReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        val app = context.applicationContext
        val id = try {
            intent.getLongExtra(DownloadManager.EXTRA_DOWNLOAD_ID, -1L)
        } catch (_: Exception) {
            -1L
        }
        UpdateInstaller.onDownloadComplete(app, id)
    }
}
