package com.mishkat.mishkat

import android.app.PendingIntent
import android.content.Context
import android.content.Intent
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import org.json.JSONObject

/// آية واحدة من المصحف، كما هي في `assets/quran.json` (رسم عثماني).
data class AyahEntry(
    val surah: Int,
    val ayah: Int,
    val text: String,
    val surahName: String,
) {
    val reference: String
        get() = "$surahName · ${arabicDigits(ayah)}"
}

/// يقرأ المصحف المضمّن داخل التطبيق (بدون إنترنت) ويحفظ موضع آية الفتح.
object AyahRepository {
    private const val PREFS = "mishkat_ayah"
    private const val KEY_INDEX = "index"
    private const val KEY_NATIVE_ADVANCES = "native_advances"
    private const val KEY_LAST_ADVANCED_INDEX = "last_advanced_index"
    private const val KEY_RECITER = "reciter"
    private const val KEY_SNOOZE_UNTIL = "snooze_until"
    const val DEFAULT_RECITER = "Alafasy_128kbps"

    /// قائمة القرّاء المسموحين — مطابقة لـ quranReciters في lib/notifications.dart.
    /// أي قيمة خارج القائمة تُستبدل بالافتراضي، لأن اسم القارئ يدخل في مسار
    /// الملف وفي رابط التنزيل (حماية من path traversal / URL injection).
    private val ALLOWED_RECITERS = setOf(
        DEFAULT_RECITER,
        "Husary_128kbps",
        "Abdul_Basit_Murattal_192kbps",
        "Minshawy_Murattal_128kbps",
        "MaherAlMuaiqly128kbps",
        "Abdurrahmaan_As-Sudais_192kbps",
    )

    fun sanitizeReciter(id: String?): String =
        if (id != null && id in ALLOWED_RECITERS) id else DEFAULT_RECITER

    @Volatile
    private var tafsirJson: JSONObject? = null

    fun reciter(context: Context): String =
        sanitizeReciter(
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .getString(KEY_RECITER, DEFAULT_RECITER),
        )

    fun setReciter(context: Context, id: String) {
        if (id !in ALLOWED_RECITERS) return
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putString(KEY_RECITER, id).apply()
    }

    fun snoozeMinutes(context: Context, minutes: Int) {
        val until = System.currentTimeMillis() + minutes * 60_000L
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putLong(KEY_SNOOZE_UNTIL, until).apply()
    }

    fun clearSnooze(context: Context) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().remove(KEY_SNOOZE_UNTIL).apply()
    }

    fun isSnoozed(context: Context): Boolean {
        val until = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getLong(KEY_SNOOZE_UNTIL, 0L)
        return until > System.currentTimeMillis()
    }

    fun fetchTafsir(context: Context, surah: Int, ayah: Int): String? {
        val obj = tafsirJson ?: synchronized(this) {
            tafsirJson ?: try {
                val raw = context.assets
                    .open("flutter_assets/assets/tafsir_muyassar.json")
                    .bufferedReader()
                    .use { it.readText() }
                JSONObject(raw).also { tafsirJson = it }
            } catch (_: Exception) {
                null
            }
        } ?: return null
        val text = obj.optString("$surah:$ayah").trim()
        return text.ifEmpty { null }
    }

    fun audioFile(context: Context, reciter: String, surah: Int, ayah: Int): java.io.File {
        val safe = sanitizeReciter(reciter)
        val dir = java.io.File(context.filesDir, "quran_audio/$safe").apply { mkdirs() }
        val s = surah.toString().padStart(3, '0')
        val a = ayah.toString().padStart(3, '0')
        return java.io.File(dir, "${s}_${a}.mp3")
    }

    fun hasAudio(context: Context, reciter: String, surah: Int, ayah: Int): Boolean {
        val f = audioFile(context, reciter, surah, ayah)
        // ملف HTML قديم (صفحة خطأ) مش تلاوة محمّلة حتى لو حجمه كبير.
        return f.exists() && f.length() > 512L && !looksLikeHtml(f)
    }

    fun isSurahDownloaded(context: Context, reciter: String, surah: Int, ayahCount: Int): Boolean {
        for (a in 1..ayahCount) {
            if (!hasAudio(context, reciter, surah, a)) return false
        }
        return ayahCount > 0
    }

    /// أقفال مقسّمة (striped) حسب مسار الملف: تنزيلات متزامنة لنفس
    /// الآية ما تتخانقش على نفس الملف المؤقت، من غير خريطة أقفال
    /// بتكبر مع كل آية (م١٤).
    private val downloadLocks = Array(16) { Any() }

    /// أكبر حجم معقول لتلاوة آية واحدة (أطول آية بأعلى جودة أقل من كده بكتير).
    private const val MAX_AUDIO_BYTES = 32L * 1024L * 1024L

    fun downloadAyahAudio(context: Context, reciter: String, surah: Int, ayah: Int): java.io.File? {
        val target = audioFile(context, reciter, surah, ayah)
        // ملف قديم تالف (صفحة خطأ HTML مثلًا) ما يتحسبش تلاوة صالحة.
        if (target.exists() && target.length() > 512L && !looksLikeHtml(target)) {
            return target
        }
        val lock = downloadLocks[
            (target.absolutePath.hashCode() and Int.MAX_VALUE) % downloadLocks.size
        ]
        return synchronized(lock) {
            // خيط تاني ممكن يكون نزّلها وإحنا مستنيين القفل.
            if (target.exists() && target.length() > 512L && !looksLikeHtml(target)) {
                target
            } else {
                downloadAyahAudioLocked(reciter, surah, ayah, target)
            }
        }
    }

    private fun downloadAyahAudioLocked(
        reciter: String,
        surah: Int,
        ayah: Int,
        target: java.io.File,
    ): java.io.File? {
        val safe = sanitizeReciter(reciter)
        val s = surah.toString().padStart(3, '0')
        val a = ayah.toString().padStart(3, '0')
        val url = java.net.URL("https://everyayah.com/data/$safe/$s$a.mp3")
        // اسم مؤقت فريد لكل محاولة، مش اسم ثابت تتخانق عليه الخيوط.
        val tmp = java.io.File(
            target.parentFile,
            "${target.name}.${java.util.UUID.randomUUID()}.tmp",
        )
        var conn: java.net.HttpURLConnection? = null
        return try {
            conn = (url.openConnection() as java.net.HttpURLConnection).apply {
                connectTimeout = 8000
                readTimeout = 12000
                requestMethod = "GET"
            }
            if (conn.responseCode != 200) return null
            // نوع المحتوى لازم يكون صوتًا (أو ثنائيًا عامًا) — صفحة خطأ
            // HTML بـ200 ما تتحفظش كأنها تلاوة.
            val contentType = conn.contentType?.lowercase()?.substringBefore(';')?.trim()
            if (contentType != null &&
                !contentType.startsWith("audio/") &&
                contentType != "application/octet-stream" &&
                contentType != "binary/octet-stream"
            ) {
                return null
            }
            if (conn.contentLengthLong > MAX_AUDIO_BYTES) return null
            var total = 0L
            conn.inputStream.use { input ->
                tmp.outputStream().use { output ->
                    val buffer = ByteArray(8192)
                    while (true) {
                        val read = input.read(buffer)
                        if (read < 0) break
                        total += read
                        if (total > MAX_AUDIO_BYTES) {
                            throw java.io.IOException("audio too large")
                        }
                        output.write(buffer, 0, read)
                    }
                }
            }
            if (tmp.length() <= 512L || looksLikeHtml(tmp)) {
                null
            } else if (replaceWithDownloaded(tmp, target)) {
                target
            } else {
                null
            }
        } catch (_: Exception) {
            null
        } finally {
            try {
                conn?.disconnect()
            } catch (_: Exception) {
            }
            if (tmp.exists()) tmp.delete()
        }
    }

    /// استبدال آمن: ملف هدف صغير/تالف ما يقفلش التنزيل للأبد —
    /// بنشيله قبل إعادة التسمية، ولو rename فشل بننسخ المحتوى.
    private fun replaceWithDownloaded(tmp: java.io.File, target: java.io.File): Boolean {
        if (target.exists() && target.length() > 512L && !looksLikeHtml(target)) {
            return true
        }
        if (target.exists()) target.delete()
        if (tmp.renameTo(target)) return target.length() > 512L
        return try {
            tmp.inputStream().use { input ->
                target.outputStream().use { output -> input.copyTo(output) }
            }
            target.length() > 512L
        } catch (_: Exception) {
            if (target.exists() && target.length() <= 512L) target.delete()
            false
        }
    }

    /// كشف صفحة HTML تسللت من غير نوع محتوى واضح.
    private fun looksLikeHtml(file: java.io.File): Boolean = try {
        val head = ByteArray(512)
        val read = file.inputStream().use { it.read(head) }
        if (read <= 0) {
            true
        } else {
            val text = String(head, 0, read, Charsets.UTF_8).trimStart().lowercase()
            text.startsWith("<!doctype") || text.startsWith("<html")
        }
    } catch (_: Exception) {
        true
    }

    @Volatile
    private var cache: List<AyahEntry>? = null

    fun count(): Int = cache?.size ?: 6236

    fun load(context: Context): List<AyahEntry> {
        cache?.let { return it }
        synchronized(this) {
            cache?.let { return it }
            val raw = context.assets
                .open("flutter_assets/assets/quran.json")
                .bufferedReader()
                .use { it.readText() }
            val root = JSONObject(raw)
            val surahs = root.getJSONArray("surahs")
            val names = ArrayList<String>(surahs.length())
            for (i in 0 until surahs.length()) {
                names.add(surahs.getJSONObject(i).getString("name"))
            }
            val arr = root.getJSONArray("ayat")
            val out = ArrayList<AyahEntry>(arr.length())
            for (i in 0 until arr.length()) {
                val o = arr.getJSONObject(i)
                val s = o.getInt("s")
                out.add(
                    AyahEntry(
                        surah = s,
                        ayah = o.getInt("a"),
                        text = o.getString("t"),
                        surahName = names.getOrElse(s - 1) { "سورة $s" },
                    ),
                )
            }
            cache = out
            return out
        }
    }

    fun at(context: Context, index: Int): AyahEntry? {
        val all = load(context)
        if (all.isEmpty()) return null
        return all[((index % all.size) + all.size) % all.size]
    }

    fun currentIndex(context: Context): Int =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE).getInt(KEY_INDEX, 0)

    fun advance(context: Context) {
        setIndex(context, currentIndex(context) + 1)
    }

    fun setIndex(context: Context, index: Int) {
        val size = count().coerceAtLeast(1)
        val safe = ((index % size) + size) % size
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putInt(KEY_INDEX, safe).apply()
    }

    /// تقدّم أو تراجع آمن من شاشة آية الفتح مع تسجيل صافي التغيّر لمزامنته مع التطبيق.
    fun advanceFromNative(context: Context, shownIndex: Int) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val size = count().coerceAtLeast(1)
        val safeNext = (((shownIndex + 1) % size) + size) % size
        val delta = prefs.getInt(KEY_NATIVE_ADVANCES, 0) + 1
        prefs.edit()
            .putInt(KEY_INDEX, safeNext)
            .putInt(KEY_LAST_ADVANCED_INDEX, shownIndex)
            .putInt(KEY_NATIVE_ADVANCES, delta)
            .apply()
    }

    fun retreatFromNative(context: Context, shownIndex: Int) {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val size = count().coerceAtLeast(1)
        val safePrev = (((shownIndex - 1) % size) + size) % size
        val delta = prefs.getInt(KEY_NATIVE_ADVANCES, 0) - 1
        prefs.edit()
            .putInt(KEY_INDEX, safePrev)
            .putInt(KEY_LAST_ADVANCED_INDEX, -1)
            .putInt(KEY_NATIVE_ADVANCES, delta)
            .apply()
    }

    fun setIndexFromFlutter(context: Context, index: Int) {
        val size = count().coerceAtLeast(1)
        val safe = ((index % size) + size) % size
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putInt(KEY_INDEX, safe)
            .putInt(KEY_LAST_ADVANCED_INDEX, -1)
            .putInt(KEY_NATIVE_ADVANCES, 0)
            .apply()
    }

    fun takeNativeAdvances(context: Context): Pair<Int, Int> {
        val prefs = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
        val index = prefs.getInt(KEY_INDEX, 0)
        val advances = prefs.getInt(KEY_NATIVE_ADVANCES, 0)
        if (advances != 0) {
            prefs.edit().putInt(KEY_NATIVE_ADVANCES, 0).apply()
        }
        return index to advances
    }
}

/// يعرض آية الفتح كإشعار بملء الشاشة فوق شاشة القفل.
object AyahNotifier {
    const val NOTIFICATION_ID = 700002
    private const val TAG = "MishkatAyah"

    /// [blocking] يحمّل المصحف على الخيط الحالي (يُستخدم من الخدمة في خيط خلفي).
    /// بدون [blocking] يبدأ العمل في خيط منفصل فورًا حتى لا يتجمّد خيط الواجهة.
    fun show(context: Context, index: Int = AyahRepository.currentIndex(context), blocking: Boolean = false) {
        if (blocking) {
            showNow(context, index)
            return
        }
        val app = context.applicationContext
        Thread {
            try {
                showNow(app, index)
            } catch (e: Throwable) {
                Log.e(TAG, "show failed", e)
            }
        }.apply { name = "mishkat-ayah"; start() }
    }

    private fun showNow(context: Context, index: Int) {
        val entry = AyahRepository.at(context, index)
        if (entry == null) {
            Log.w(TAG, "no ayah at index $index")
            return
        }
        NotificationScheduler.createChannels(context)

        val intent = Intent(context, AyahActivity::class.java).apply {
            putExtra(AyahActivity.EXTRA_INDEX, index)
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        val pi = PendingIntent.getActivity(
            context,
            NOTIFICATION_ID,
            intent,
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val builder = NotificationCompat.Builder(context, NotificationScheduler.CHANNEL_AYAH)
            .setSmallIcon(R.drawable.ic_stat_mishkat)
            .setContentTitle("آية الفتح")
            .setContentText(entry.text)
            .setStyle(NotificationCompat.BigTextStyle().bigText(entry.text))
            .setPriority(NotificationCompat.PRIORITY_HIGH)
            .setCategory(NotificationCompat.CATEGORY_ALARM)
            .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
            .setContentIntent(pi)
            .setAutoCancel(true)
            .setFullScreenIntent(pi, true)
        try {
            val nm = NotificationManagerCompat.from(context)
            // إعادة النشر بنفس المعرف كل فتحة: نلغي القديم حتى ينبّه/يظهر من جديد.
            nm.cancel(NOTIFICATION_ID)
            nm.notify(NOTIFICATION_ID, builder.build())
            Log.d(TAG, "posted ayah ${entry.surah}:${entry.ayah} at index $index")
        } catch (e: SecurityException) {
            Log.e(TAG, "notify denied", e)
        }
    }
}

/// أرقام عربية-هندية للنصوص الأصلية.
fun arabicDigits(value: Int): String {
    val digits = charArrayOf('٠', '١', '٢', '٣', '٤', '٥', '٦', '٧', '٨', '٩')
    val text = value.toString()
    val out = StringBuilder(text.length)
    for (c in text) {
        out.append(if (c in '0'..'9') digits[c - '0'] else c)
    }
    return out.toString()
}
