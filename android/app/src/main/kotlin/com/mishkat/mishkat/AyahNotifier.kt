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

    @Volatile
    private var tafsirJson: JSONObject? = null

    fun reciter(context: Context): String =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY_RECITER, DEFAULT_RECITER) ?: DEFAULT_RECITER

    fun setReciter(context: Context, id: String) {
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
        val dir = java.io.File(context.filesDir, "quran_audio/$reciter").apply { mkdirs() }
        val s = surah.toString().padStart(3, '0')
        val a = ayah.toString().padStart(3, '0')
        return java.io.File(dir, "${s}_${a}.mp3")
    }

    fun hasAudio(context: Context, reciter: String, surah: Int, ayah: Int): Boolean {
        val f = audioFile(context, reciter, surah, ayah)
        return f.exists() && f.length() > 512L
    }

    fun isSurahDownloaded(context: Context, reciter: String, surah: Int, ayahCount: Int): Boolean {
        for (a in 1..ayahCount) {
            if (!hasAudio(context, reciter, surah, a)) return false
        }
        return ayahCount > 0
    }

    fun downloadAyahAudio(context: Context, reciter: String, surah: Int, ayah: Int): java.io.File? {
        val target = audioFile(context, reciter, surah, ayah)
        if (target.exists() && target.length() > 512L) return target
        val s = surah.toString().padStart(3, '0')
        val a = ayah.toString().padStart(3, '0')
        val url = java.net.URL("https://everyayah.com/data/$reciter/$s$a.mp3")
        val tmp = java.io.File(target.parentFile, "${target.name}.tmp")
        return try {
            val conn = (url.openConnection() as java.net.HttpURLConnection).apply {
                connectTimeout = 8000
                readTimeout = 12000
                requestMethod = "GET"
            }
            if (conn.responseCode != 200) return null
            conn.inputStream.use { input ->
                tmp.outputStream().use { output ->
                    input.copyTo(output)
                }
            }
            if (tmp.length() > 512L && tmp.renameTo(target)) {
                target
            } else {
                tmp.delete()
                null
            }
        } catch (_: Exception) {
            tmp.delete()
            null
        }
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
