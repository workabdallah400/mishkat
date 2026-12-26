package com.mishkat.mishkat

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/// يُبلَّغ عندما يمسح النظام/المستخدم إشعار الخدمة الأمامية للأذان من الدرج
/// (setDeleteIntent). الأذان صوتٌ موقوت في وقته: لو الشاشة زالت من الدرج
/// فمعناه إن المستخدم ما عايزهوش — فنوقف التشغيل والاهتزاز فورًا بدل ما
/// يكمّل في الخلفية بلا وسيلة إيقاف ظاهرة.
class NotificationDismissReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent) {
        try {
            AdhanService.stop(context)
        } catch (_: Exception) {
        }
    }
}
