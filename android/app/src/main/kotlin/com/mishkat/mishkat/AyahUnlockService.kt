package com.mishkat.mishkat

import android.app.Notification
import android.app.PendingIntent
import android.app.Service
import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.content.pm.ServiceInfo
import android.os.Build
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.SystemClock
import android.provider.Settings
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

/// خدمة خفيفة (إشعار دائم صغير) تستقبل «فتح الجهاز» وتعرض آية بملء الشاشة.
/// أندرويد لا يسمح بتسجيل ACTION_USER_PRESENT في المانيفست منذ ٨.٠،
/// فالحل خدمة أمامية خفيفة بدون أي وصول للإنترنت.
class AyahUnlockService : Service() {
    companion object {
        private const val PREFS = "mishkat_ayah"
        private const val KEY_ENABLED = "enabled"
        private const val FOREGROUND_ID = 700001
        private const val TAG = "MishkatAyah"

        @Volatile
        var isRunning: Boolean = false
            private set

        fun isEnabled(context: Context): Boolean =
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .getBoolean(KEY_ENABLED, false)

        fun setEnabled(context: Context, enabled: Boolean) {
            context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
                .edit().putBoolean(KEY_ENABLED, enabled).apply()
            if (enabled) {
                start(context)
                AyahWatchdog.schedule(context, 60_000L)
            } else {
                AyahWatchdog.cancel(context)
                stop(context)
            }
        }

        fun startIfEnabled(context: Context) {
            if (isEnabled(context)) {
                start(context)
                AyahWatchdog.schedule(context)
            }
        }

        fun start(context: Context) {
            try {
                ContextCompat.startForegroundService(
                    context,
                    Intent(context, AyahUnlockService::class.java),
                )
            } catch (e: Exception) {
                Log.e(TAG, "startForegroundService failed", e)
            }
        }

        fun stop(context: Context) {
            try {
                context.stopService(Intent(context, AyahUnlockService::class.java))
            } catch (_: Exception) {
            }
        }
    }

    private var unlockReceiver: BroadcastReceiver? = null
    private var lastShownAt = 0L
    private var shownThisCycle = false
    private val handler = Handler(Looper.getMainLooper())
    private var fallbackCheck: Runnable? = null

    override fun onCreate() {
        super.onCreate()
        isRunning = true
        NotificationScheduler.createChannels(this)
        startInForeground()
        registerUnlockReceiver()
        // تحميل المصحف مسبقًا في الخلفية عشان أول فتحة تبقى فورية.
        Thread {
            try {
                AyahRepository.load(this)
                Log.d(TAG, "quran ready: ${AyahRepository.count()} ayat")
            } catch (e: Throwable) {
                Log.e(TAG, "quran load failed", e)
            }
        }.apply { name = "mishkat-quran"; start() }
    }

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (!isEnabled(this)) {
            AyahWatchdog.cancel(this)
            stopSelf()
            return START_NOT_STICKY
        }
        // أي إعادة تشغيل (من النظام أو الحارس) بتعيد ضبط المنبّه الدوري.
        AyahWatchdog.schedule(this)
        return START_STICKY
    }

    /// MIUI بتحاول تقفل الخدمة عند سحب التطبيق من «الأخيرة».
    /// بنشغّلها تاني فورًا، وبنحط منبّه احتياطي لو النظام رفض.
    override fun onTaskRemoved(rootIntent: Intent?) {
        if (isEnabled(this)) {
            Log.d(TAG, "task removed — keeping ayah service alive")
            AyahWatchdog.schedule(this, 3_000L)
            try {
                ContextCompat.startForegroundService(
                    this,
                    Intent(this, AyahUnlockService::class.java),
                )
            } catch (e: Exception) {
                Log.e(TAG, "onTaskRemoved restart failed", e)
            }
        }
        super.onTaskRemoved(rootIntent)
    }

    private fun startInForeground() {
        val pi = PendingIntent.getActivity(
            this,
            FOREGROUND_ID,
            Intent(this, MainActivity::class.java)
                .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification: Notification = NotificationCompat.Builder(this, NotificationScheduler.CHANNEL_SERVICE)
            .setSmallIcon(R.drawable.ic_stat_mishkat)
            .setContentTitle("آية الفتح شغّالة")
            .setContentText("كل مرة تفتح فيها الجهاز، آية جديدة في انتظارك")
            .setPriority(NotificationCompat.PRIORITY_LOW)
            .setOngoing(true)
            .setSilent(true)
            .setShowWhen(false)
            .setContentIntent(pi)
            .build()

        if (Build.VERSION.SDK_INT >= 34) {
            ServiceCompat.startForeground(
                this,
                FOREGROUND_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_SPECIAL_USE,
            )
        } else {
            startForeground(FOREGROUND_ID, notification)
        }
    }

    private fun registerUnlockReceiver() {
        if (unlockReceiver != null) return
        unlockReceiver = object : BroadcastReceiver() {
            override fun onReceive(context: Context?, intent: Intent?) {
                val action = intent?.action ?: return
                if (action == Intent.ACTION_SCREEN_OFF) {
                    // تصفير دورة العرض عند قفل الشاشة حتى يظهر الفتح التالي فورًا
                    // مهما كانت المدة بين القفل والفتح قصيرة.
                    shownThisCycle = false
                    lastShownAt = 0L
                    fallbackCheck?.let { handler.removeCallbacks(it) }
                    fallbackCheck = null
                    AyahOverlay.dismiss(this@AyahUnlockService)
                    return
                }
                val isScreenOn = action == Intent.ACTION_SCREEN_ON
                val isUserPresent = action == Intent.ACTION_USER_PRESENT
                if (!isScreenOn && !isUserPresent) return

                // شاشة الآية تظهر فور فك القفل (USER_PRESENT) عبر WindowManager
                // عشان تشتغل من الخلفية وخارج التطبيق بدون حظر النظام.
                if (isScreenOn) return

                // وقت الأذان شاشة الأذان هي اللي تظهر — مش آية الفتح.
                if (AdhanService.isPlaying) return
                if (AyahRepository.isSnoozed(this@AyahUnlockService)) return
                val now = SystemClock.elapsedRealtime()
                if (AyahOverlay.isShowing || AyahPresence.visible) return
                if (shownThisCycle && now - lastShownAt < 2_500L) return

                shownThisCycle = true
                lastShownAt = now
                Log.d(TAG, "$action — showing ayah")
                triggerAyah()
            }
        }
        val filter = IntentFilter().apply {
            addAction(Intent.ACTION_SCREEN_OFF)
            addAction(Intent.ACTION_USER_PRESENT)
            addAction(Intent.ACTION_SCREEN_ON)
        }
        if (Build.VERSION.SDK_INT >= 33) {
            // USER_PRESENT بث محمي من النظام، والتصدير آمن ومطلوب على بعض الأجهزة
            // (شاومي/سامسونج) اللي تبعت البث من SystemUI مش من uid النظام.
            registerReceiver(unlockReceiver, filter, Context.RECEIVER_EXPORTED)
        } else {
            @Suppress("UnspecifiedRegisterReceiverFlag")
            registerReceiver(unlockReceiver, filter)
        }
    }

    private fun triggerAyah() {
        fallbackCheck?.let { handler.removeCallbacks(it) }
        fallbackCheck = null
        if (AdhanService.isPlaying) return
        if (Settings.canDrawOverlays(this)) {
            AyahOverlay.show(this)
        } else {
            AyahNotifier.show(this)
        }
    }

    override fun onDestroy() {
        isRunning = false
        AyahOverlay.dismiss(this)
        fallbackCheck?.let { handler.removeCallbacks(it) }
        fallbackCheck = null
        unlockReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: Exception) {
            }
        }
        unlockReceiver = null
        // لو النظام قتل الخدمة (توفير بطاقة أو سحب التطبيق) نرجع نشغّلها
        // تاني بعد لحظات — إلا لو المستخدم قفلها بنفسه.
        if (isEnabled(this)) AyahWatchdog.schedule(this, 10_000L)
        super.onDestroy()
    }

    override fun onBind(intent: Intent?): IBinder? = null
}
