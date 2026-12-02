package com.mishkat.mishkat

import android.content.Context

/// تخزين إعدادات الواجهة والتقدّم محليًا (SharedPreferences) — بدون أي حزمة.
object SettingsStore {
    private const val PREFS = "mishkat_store"
    private const val KEY_STATE = "state"

    fun load(context: Context): String? =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY_STATE, null)

    fun save(context: Context, json: String) {
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit()
            .putString(KEY_STATE, json)
            .apply()
    }
}
