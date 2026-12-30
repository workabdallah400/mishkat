package com.mishkat.mishkat

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent

/// بيرجّع وضع رنين الجهاز (عام/صامت) بعد المدة اللي اختارها المستخدم
/// عقب انتهاء الأذان.
class RingerRestoreReceiver : BroadcastReceiver() {
    override fun onReceive(context: Context, intent: Intent?) {
        if (intent?.action == ACTION_RESTORE) {
            AdhanRinger.restore(context)
        }
    }

    companion object {
        const val ACTION_RESTORE = "com.mishkat.mishkat.RESTORE_RINGER"
    }
}
