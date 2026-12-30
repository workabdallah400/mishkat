package com.mishkat.mishkat

import android.content.Context

/// أشكال شاشة الأذان اللي المستخدم يختار منها.
///
/// الاختيار محفوظ في SharedPreferences أصلية (نفس ملف `mishkat_adhan` بتاع
/// صوت الأذان) عشان تقراه شاشة Flutter وشاشة الأذان الأصلية وقت الأذان
/// بدون ما تحتاج محرّك Flutter يكون شغّال.
object AdhanScreens {
    private const val PREFS = "mishkat_adhan"
    private const val KEY = "screen"
    private const val TAG = "MishkatAdhan"

    const val MOSQUE = "mosque"
    const val SAKINAH = "sakinah"
    const val NOOR = "noor"
    const val DEFAULT = MOSQUE

    data class Style(
        val id: String,
        val title: String,
        val subtitle: String,
    )

    fun all(): List<Style> = listOf(
        Style(
            id = MOSQUE,
            title = "مسجد ونجوم",
            subtitle = "قبة المسجد والنجوم — هادئ وروحاني",
        ),
        Style(
            id = SAKINAH,
            title = "سكينة",
            subtitle = "زجاجي شفاف مع كل كلمات الأذان",
        ),
        Style(
            id = NOOR,
            title = "نور ذهبي",
            subtitle = "حلقة ذهبية متوهجة حول الكلمة",
        ),
    )

    /// يرجع المعرّف لو معروف، وإلا الافتراضي.
    fun normalize(id: String?): String =
        if (all().any { it.id == id }) id!! else DEFAULT

    fun currentId(context: Context): String {
        val saved = context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY, DEFAULT)
        return normalize(saved)
    }

    fun set(context: Context, id: String) {
        if (all().none { it.id == id }) return
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putString(KEY, id).apply()
        android.util.Log.d(TAG, "screen style selected: $id")
    }

    fun asMap(context: Context): List<Map<String, String>> =
        all().map {
            hashMapOf(
                "id" to it.id,
                "title" to it.title,
                "subtitle" to it.subtitle,
            )
        }
}
