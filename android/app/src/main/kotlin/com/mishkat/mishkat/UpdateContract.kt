package com.mishkat.mishkat

import java.net.URI

/// عقد نسخة التحديث: التاج لازم يوصف نفس النسخة اللي جوّه الـAPK.
///
/// الصيغة المفضّلة: `vX.Y.Z+N` حيث N هو `versionCode` الحقيقي للتطبيق.
/// لو التاج قديم من غير `+N` بنقارن `versionName` (X.Y.Z) رقميًا بدل ما
/// نخترع كود من الاسم (اللي كان بيحوّل v1.0.4 لـ10004 ويسبب حلقة تنزيل/حذف).
object UpdateContract {
    data class Tag(val versionName: String, val versionCode: Int?)

    fun parseTag(raw: String): Tag? {
        val tag = raw.trim()
        if (tag.length < 2) return null
        val first = tag[0]
        if (first != 'v' && first != 'V') return null
        val body = tag.substring(1)
        val plus = body.indexOf('+')
        val namePart = if (plus >= 0) body.substring(0, plus) else body
        val parts = namePart.split('.')
        if (parts.size != 3) return null
        val nums = ArrayList<Int>(3)
        for (part in parts) {
            val n = part.toIntOrNull() ?: return null
            if (n < 0) return null
            nums.add(n)
        }
        val code: Int? = if (plus >= 0) {
            val tail = body.substring(plus + 1)
            val n = tail.toIntOrNull() ?: return null
            if (n <= 0) return null
            n
        } else {
            null
        }
        return Tag(nums.joinToString("."), code)
    }

    fun parseVersionName(raw: String): List<Int>? {
        val name = raw.trim().removePrefix("v").removePrefix("V")
        val parts = name.split('.')
        if (parts.size != 3) return null
        val nums = ArrayList<Int>(3)
        for (part in parts) {
            val n = part.toIntOrNull() ?: return null
            if (n < 0) return null
            nums.add(n)
        }
        return nums
    }

    fun compareVersionNames(a: String, b: String): Int? {
        val x = parseVersionName(a) ?: return null
        val y = parseVersionName(b) ?: return null
        for (i in 0..2) {
            if (x[i] != y[i]) return x[i].compareTo(y[i])
        }
        return 0
    }

    /// هل التاج أحدث من النسخة المثبّتة؟
    /// - تاج فيه `+N`: N هو `versionCode` وهو الحكم.
    /// - تاج من غير `+N`: مقارنة `versionName` الرقمي فقط؛ فـ`v1.0.4` مش أحدث
    ///   من `1.0.4+5` (نفس الاسم) وبالتالي مفيش تنزيل متكرر.
    fun isNewer(tag: Tag, installedName: String, installedCode: Int): Boolean {
        val explicit = tag.versionCode
        if (explicit != null) return explicit > installedCode
        val cmp = compareVersionNames(tag.versionName, installedName) ?: return false
        return cmp > 0
    }

    /// مفتاح ثابت للنسخة (للإعلان/الفشل) عشان ما نكرّرش نفس النسخة.
    fun releaseKey(
        versionName: String,
        versionCode: Int?,
        sha256: String?,
        apkUrl: String,
    ): String = listOf(versionName, versionCode ?: 0, sha256.orEmpty(), apkUrl)
        .joinToString("|")

    private val trustedHosts = setOf(
        "github.com",
        "www.github.com",
        "objects.githubusercontent.com",
        "release-assets.githubusercontent.com",
    )

    /// رابط الـAPK لازم يكون HTTPS ومن نطاق GitHub نفسه (مش أي host شبهه).
    fun isTrustedApkUrl(raw: String): Boolean = try {
        val uri = URI(raw.trim())
        val scheme = uri.scheme?.lowercase()
        val host = uri.host?.lowercase()
        val path = uri.path.orEmpty()
        scheme == "https" &&
            host != null &&
            host in trustedHosts &&
            uri.userInfo == null &&
            uri.port == -1 &&
            path.endsWith(".apk", ignoreCase = true)
    } catch (_: Exception) {
        false
    }
}
