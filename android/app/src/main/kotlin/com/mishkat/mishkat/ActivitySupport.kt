package com.mishkat.mishkat

import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.net.Uri
import android.os.Build
import android.os.PowerManager
import android.provider.Settings

/// دوال نظام مساعدة كانت جوه MainActivity — اتفصلت هنا مع التقسيم.
/// كل الدوال دي بتتقري من الـBridge بوضع with(activity).

internal fun MainActivity.isIgnoringBattery(): Boolean {
    val pm = getSystemService(Context.POWER_SERVICE) as? PowerManager ?: return true
    return pm.isIgnoringBatteryOptimizations(packageName)
}

internal fun MainActivity.isAyahServiceRunning(): Boolean = AyahUnlockService.isRunning

internal fun MainActivity.canUseFullScreen(): Boolean {
    if (Build.VERSION.SDK_INT < 34) return true
    val nm = getSystemService(Context.NOTIFICATION_SERVICE) as? NotificationManager
    return nm?.canUseFullScreenIntent() ?: true
}

internal fun MainActivity.openFullScreenSettings() {
    // سلسلة بدائل: صفحة الملء الشاشة ← إعدادات إشعارات التطبيق ←
    // صفحة التطبيق العامة. رومات غريبة ممكن ما تعرفش الصفحة الأولى
    // (ص١٣) — من غير البديل الزر يبقى ميت أو يوقع التطبيق.
    val candidates = buildList {
        if (Build.VERSION.SDK_INT >= 34) {
            add(
                Intent(
                    Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                    Uri.parse("package:$packageName"),
                ),
            )
        }
        add(
            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
        )
        add(
            Intent(
                Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                Uri.parse("package:$packageName"),
            ),
        )
    }
    for (intent in candidates) {
        try {
            startActivity(intent)
            return
        } catch (_: Exception) {
            // نجرب البديل اللي بعده.
        }
    }
}