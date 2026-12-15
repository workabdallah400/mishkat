package com.mishkat.mishkat

import android.content.Context

/// أصوات الأذان المرفقة داخل التطبيق (كلها بترخيص يسمح بالتوزيع).
///
/// الاختيار محفوظ في SharedPreferences أصلية (مش في حالة Flutter)
/// عشان `AdhanService` يقراه وهو شغّال في الخلفية بدون محرّك Flutter.
object AdhanVoices {
    private const val PREFS = "mishkat_adhan"
    private const val KEY = "voice"
    private const val TAG = "MishkatAdhan"

    const val DEFAULT = "harak"

    data class Voice(
        val id: String,
        val title: String,
        val reciter: String,
        val note: String,
        val resId: Int,
    )

    fun all(): List<Voice> = listOf(
        Voice(
            id = "harak",
            title = "أذان مصري",
            reciter = "عبد الناصر حرك",
            note = "تسجيل كامل — ٣:٣٦",
            resId = R.raw.adhan_egypt_harak,
        ),
        Voice(
            id = "fouad",
            title = "أذان عربي",
            reciter = "فؤاد عدن",
            note = "تسجيل كامل — ٢:٠٦",
            resId = R.raw.adhan_fouad,
        ),
        Voice(
            id = "calm",
            title = "أذان هادئ",
            reciter = "التسجيل الأصلي",
            note = "تسجيل كامل — ٢:٣٤",
            resId = R.raw.adhan_voice,
        ),
    )

    /// الأصوات المتاحة فعلًا بعد التحقق إن ملفاتها موجودة في الموارد.
    /// لو ولا صوت متاح بترمي IllegalStateException برسالة واضحة بدل
    /// قائمة فاضية صامتة — قناة `adhanVoices` في NotificationBridge
    /// لازم تلفّها بـtry/catch وترجع result.error(
    /// "ADHAN_VOICES_UNAVAILABLE", الرسالة, null) عشان Dart يعرض
    /// خطأ/إعادة محاولة بدل شاشة فاضية.
    fun allChecked(context: Context): List<Voice> {
        val available = all().filter { voice ->
            try {
                val afd = context.resources.openRawResourceFd(voice.resId)
                val ok = afd != null && afd.length > 0L
                afd?.close()
                ok
            } catch (_: Exception) {
                false
            }
        }
        if (available.isEmpty()) {
            throw IllegalStateException("أصوات الأذان غير متاحة في هذا الإصدار")
        }
        return available
    }

    fun currentId(context: Context): String {
        val saved = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY, DEFAULT)
        return if (all().any { it.id == saved }) saved!! else DEFAULT
    }

    fun set(context: Context, id: String) {
        if (all().none { it.id == id }) return
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putString(KEY, id).apply()
        android.util.Log.d(TAG, "voice selected: $id")
    }

    fun resIdOf(id: String): Int =
        all().firstOrNull { it.id == id }?.resId ?: R.raw.adhan_egypt_harak

    fun resId(context: Context): Int = resIdOf(currentId(context))
}
