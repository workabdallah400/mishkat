package com.mishkat.mishkat

import android.content.Context
import org.json.JSONObject

/// تخزين إعدادات الواجهة والتقدّم محليًا (SharedPreferences) — بدون أي حزمة.
///
/// فيه نسخة احتياطية (state_backup) من آخر بيانات سليمة، ونسخة من أي بيانات
/// تالفة (state_corrupt) قبل ما تُلمس — عشان تلف البيانات ما يمسحش تقدّم
/// المستخدم نهائيًا.
object SettingsStore {
    private const val PREFS = "mishkat_store"
    private const val KEY_STATE = "state"
    private const val KEY_BACKUP = "state_backup"
    private const val KEY_CORRUPT = "state_corrupt"

    /// بيانات الجلسة أثناء وضع الحماية — منفصلة تمامًا عن الأصل والنسخة.
    private const val KEY_RECOVERY = "state_recovery"

    /// قفل حماية سببه تلف بدون نسخة صالحة. ما بيتلغيش إلا بقرار صريح
    /// من المستخدم (clearProtection) — مش بأول حفظ افتراضي.
    private const val KEY_PROTECTED = "state_protected"

    private fun prefs(context: Context) =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)

    /// يرجع غلاف {status, json}:
    /// ok (بيانات سليمة) · empty (أول تشغيل) · recovered (اترجعت من النسخة
    /// الاحتياطية) · corrupt (تلف بدون نسخة — الأصل محفوظ في state_corrupt).
    fun loadEnvelope(context: Context): Map<String, Any?> {
        val p = prefs(context)
        val raw = p.getString(KEY_STATE, null)
        val corrupt = p.getString(KEY_CORRUPT, null)
        val recovery = p.getString(KEY_RECOVERY, null)
            ?.takeIf { it.isNotEmpty() && isValidJson(it) }
        val protectedLock = p.getBoolean(KEY_PROTECTED, false)

        if (raw != null && raw.isNotEmpty() && isValidJson(raw)) {
            if (!protectedLock) {
                // بيانات جلسة الاسترجاع اتكتبت أثناء حماية (فشل تحميل
                // عابر) وهي أحدث من الأصل — نرجّعها بدل ما نمسح تعديلات
                // المستخدم بصمت. أول حفظ رئيسي هيدوّر الأصل الحالي
                // للنسخة الاحتياطية ويمسح مفتاح الاسترجاع.
                if (recovery != null && recovery != raw) {
                    return mapOf("status" to "recovered", "json" to recovery)
                }
                if (recovery != null) p.edit().remove(KEY_RECOVERY).apply()
                return mapOf("status" to "ok", "json" to raw)
            }
            // قفل حماية لسه شغّال: ما نعلنش «سليم» ولا نمسح التالف بصمت.
            // نعرض بيانات جلسة الاسترجاع لو موجودة، وإلا الأصل نفسه.
            return corruptEnvelope(recovery ?: raw, corrupt)
        }

        if (raw == null || raw.isEmpty()) {
            // تشغيل لاحق بعد تلف: الأصل اتشال لكن التالف/القفل موجودين،
            // فدي مش «أول تشغيل» — الحماية تكمل لحد قرار صريح.
            if (protectedLock || !corrupt.isNullOrEmpty()) {
                return corruptEnvelope(recovery, corrupt)
            }
            return mapOf("status" to "empty")
        }

        val backup = p.getString(KEY_BACKUP, null)
        if (backup != null && backup.isNotEmpty() && isValidJson(backup)) {
            p.edit()
                .putString(KEY_CORRUPT, raw)
                .putString(KEY_STATE, backup)
                .putBoolean(KEY_PROTECTED, false)
                .remove(KEY_RECOVERY)
                .apply()
            return mapOf("status" to "recovered", "json" to backup)
        }

        // نحفظ الأصل التالف بدل ما نمسحه، ونفعّل قفل الحماية: أي حفظ
        // جاي يروح لمفتاح الاسترجاع بس، والأصل/النسخة ما يتلمسوش.
        p.edit()
            .putString(KEY_CORRUPT, raw)
            .remove(KEY_STATE)
            .putBoolean(KEY_PROTECTED, true)
            .apply()
        return corruptEnvelope(recovery, raw)
    }

    private fun corruptEnvelope(
        json: String?,
        corrupt: String?,
    ): Map<String, Any?> = buildMap {
        put("status", "corrupt")
        if (json != null) put("json", json)
        if (!corrupt.isNullOrEmpty()) put("corrupt", corrupt)
    }

    /// حفظ رئيسي. بيرجع false لو اترفض: قفل الحماية شغّال (الحفظ اتحوّل
    /// لمفتاح الاسترجاع) أو النص نفسه مش JSON صالح — في الحالتين الأصل
    /// والنسخة الاحتياطية ما بيتكتبش فوقهم.
    fun save(context: Context, json: String): Boolean {
        if (json.isEmpty() || !isValidJson(json)) return false
        val p = prefs(context)
        if (p.getBoolean(KEY_PROTECTED, false)) {
            p.edit().putString(KEY_RECOVERY, json).apply()
            return false
        }
        val previous = p.getString(KEY_STATE, null)
        val editor = p.edit()
        if (previous != null && previous.isNotEmpty() && isValidJson(previous)) {
            editor.putString(KEY_BACKUP, previous)
        }
        editor.putString(KEY_STATE, json).remove(KEY_RECOVERY).apply()
        return true
    }

    /// حفظ جلسة وضع الحماية في مفتاح منفصل — ما بيلمسش الأصل ولا النسخة
    /// الاحتياطية ولا التالف، وما بيفعّلش قفل التلف (فشل تحميل عابر في
    /// Dart مش لازم يتحول لقفل دائم هنا).
    fun saveProtected(context: Context, json: String): Boolean {
        if (json.isEmpty() || !isValidJson(json)) return false
        prefs(context).edit().putString(KEY_RECOVERY, json).apply()
        return true
    }

    /// إنهاء الحماية بقرار صريح من المستخدم: نشيل القفل والتالف وبيانات
    /// الجلسة المؤقتة، ونسيب الأصل والنسخة الاحتياطية زي ما هما — الحفظ
    /// الرئيسي اللي بعده هو اللي هيكتب (وهيدوّر الأصل الحالي للنسخة).
    fun clearProtection(context: Context): Boolean {
        prefs(context).edit()
            .putBoolean(KEY_PROTECTED, false)
            .remove(KEY_CORRUPT)
            .remove(KEY_RECOVERY)
            .apply()
        return true
    }

    private fun isValidJson(raw: String): Boolean = try {
        JSONObject(raw)
        true
    } catch (_: Exception) {
        false
    }
}