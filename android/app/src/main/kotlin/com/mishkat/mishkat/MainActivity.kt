package com.mishkat.mishkat

import android.content.BroadcastReceiver
import android.content.Context
import android.content.Intent
import android.content.IntentFilter
import android.os.Bundle
import android.os.Handler
import android.os.Looper
import android.os.SystemClock
import android.view.WindowManager
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.MethodChannel

/// نقطة الدخول: بتجهّز محرّك Flutter وبتوصّل الـBridges المتقسمة،
/// وبتدير فتح التطبيق من الإشعارات (route) وعرض الأذان فوق شاشة القفل.
///
/// التقسيم: كل قناة في ملفها —
///   NotificationBridge · LocationBridge · StoreBridge · CompassBridge
///   ActivitySupport (دوال النظام) · AyahAudioPlayer (التلاوة)
class MainActivity : FlutterActivity() {
    companion object {
        /// آخر مرة وصل فيها مسار «adhan» للنشاط (elapsedRealtime) — الخدمة
        /// بتستخدمها تتأكد إن شاشة الأذان فتحت فعلًا بعد محاولة الفتح من الخلفية.
        @Volatile
        var lastAdhanRouteAt: Long = 0L

        /// هل التطبيق في المقدمة دلوقتي؟ (لو آه، مسموح له يفتح شاشته مباشرة).
        @Volatile
        var isVisible: Boolean = false
    }

    private val navChannelName = "mishkat/navigation"
    private var navChannel: MethodChannel? = null
    private var pendingRoute: String? = null

    /// هل وضع «فوق القفل + الشاشة صاحية» مفعّل دلوقتي عشان الأذان؟
    /// لازم يتلغي صراحةً بعد الأذان، وإلا التطبيق يفضل فوق القفل
    /// والشاشة ما تنامش وهو في المقدمة (م٢).
    private var lockScreenActive = false
    private var sawAdhanPlaying = false
    private var lockScreenSinceMs = 0L

    /// مستمع runtime لتغيّر وضع الطاقة (توفير الطاقة/الخمول) — عشان
    /// الاسترجاع يشتغل حتى لو بثّ الـmanifest ممنوع على إصدارات أندرويد الحديثة.
    private var powerReceiver: BroadcastReceiver? = null
    private val lockHandler = Handler(Looper.getMainLooper())

    private val lockWatcher = object : Runnable {
        override fun run() {
            if (!lockScreenActive) return
            if (AdhanService.isPlaying) {
                sawAdhanPlaying = true
            } else if (sawAdhanPlaying) {
                // الأذان خلص أو اتوقف — نرجّع سلوك الشاشة الطبيعي.
                clearLockScreen()
                return
            } else if (System.currentTimeMillis() - lockScreenSinceMs > 10 * 60_000L) {
                // شبكة أمان: الخدمة ما بدأتش أصلًا (أو علّقت) — ما نسيبش
                // الشاشة صاحية وفوق القفل للأبد.
                clearLockScreen()
                return
            }
            lockHandler.postDelayed(this, 2_000L)
        }
    }

    /// المسارات المسموح بها فقط — مش أي قيمة جاية في intent من بره التطبيق.
    private fun allowedRoute(raw: String?): String? =
        if (raw == "salawat" || raw == "adhan") raw else null

    override fun onCreate(savedInstanceState: Bundle?) {
        val route = allowedRoute(intent?.getStringExtra("mishkat_open"))
        // لما الأذان يفتح الشاشة من إشعار الملء الشاشة، الجهاز ممكن يكون
        // مقفول — فبنخلي الشاشة تظهر فوق القفل وبتولّع الشاشة.
        if (route == "adhan") {
            lastAdhanRouteAt = SystemClock.elapsedRealtime()
            // لو كان فيه overlay احتياطي أو «آية الفتح» ظاهرين، نشيلهم عشان
            // شاشة الأذان تبان لوحدها.
            AdhanOverlay.dismiss(this)
            AyahOverlay.dismiss(this)
            showOverLockScreen()
        }
        super.onCreate(savedInstanceState)
        if (route != "adhan") {
            // فتح عادي: ما نرثش وضع فوق القفل من جلسة أذان سابقة.
            clearLockScreen()
        }
        // الإشعار ممكن يفتح التطبيق على شاشة معيّنة (مثال: الصلاة على النبي).
        pendingRoute = route
        intent?.removeExtra("mishkat_open")
        // آية الفتح: الخدمة تستقبل «فتح الجهاز» وتعرض الآية فوق شاشة القفل.
        AyahUnlockService.startIfEnabled(this)
        // شبكة الأمان الدورية: تتسجّل من أول فتح وبتفضل شغّالة بعد كده.
        MishkatHealJobService.ensureScheduled(this)
        UpdateJobService.ensureScheduled(this)
        UpdateJobService.maybeCheckNow(this)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        val route = allowedRoute(intent.getStringExtra("mishkat_open"))
        intent.removeExtra("mishkat_open")
        if (route == "adhan") {
            lastAdhanRouteAt = SystemClock.elapsedRealtime()
            AdhanOverlay.dismiss(this)
            AyahOverlay.dismiss(this)
            showOverLockScreen()
        } else {
            // رجوع عادي (أيقونة التطبيق أو مسار تاني): نلغي وضع الأذان.
            clearLockScreen()
        }
        if (route == null) return
        pendingRoute = route
        navChannel?.invokeMethod("openRoute", route)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        NotificationScheduler.createChannels(this)
        flutterEngine.platformViewsController.registry
            .registerViewFactory("mishkat/map", MapViewFactory(flutterEngine.dartExecutor.binaryMessenger))

        CompassBridge.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        NotificationBridge.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        LocationBridge.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        StoreBridge.attach(this, flutterEngine.dartExecutor.binaryMessenger)
        UpdateBridge.attach(this, flutterEngine.dartExecutor.binaryMessenger)

        navChannel = MethodChannel(
            flutterEngine.dartExecutor.binaryMessenger,
            navChannelName,
        )
        navChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "takePendingRoute" -> {
                    val route = pendingRoute
                    pendingRoute = null
                    result.success(route)
                }
                // شاشة الأذان في Dart تناديها عند الإغلاق (dispose/pop)
                // عشان وضع فوق القفل ما يفضلش بعدها.
                "clearLockScreen" -> {
                    clearLockScreen()
                    result.success(true)
                }
                else -> result.notImplemented()
            }
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        NotificationBridge.onPermissionResult(this, requestCode, grantResults)
        LocationBridge.onPermissionResult(this, requestCode, grantResults)
    }

    /// عرض النشاط فوق شاشة القفل وتشغيل الشاشة (للأذان).
    @Suppress("DEPRECATION")
    private fun showOverLockScreen() {
        try {
            if (android.os.Build.VERSION.SDK_INT >= 27) {
                setShowWhenLocked(true)
                setTurnScreenOn(true)
            } else {
                window.addFlags(
                    WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                        WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
                )
            }
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
            lockScreenActive = true
            sawAdhanPlaying = AdhanService.isPlaying
            lockScreenSinceMs = System.currentTimeMillis()
            lockHandler.removeCallbacks(lockWatcher)
            lockHandler.postDelayed(lockWatcher, 2_000L)
        } catch (_: Exception) {
        }
    }

    /// إلغاء وضع فوق القفل/إبقاء الشاشة صاحية بعد انتهاء الأذان أو
    /// إغلاق شاشته أو الرجوع العادي للتطبيق.
    @Suppress("DEPRECATION")
    private fun clearLockScreen() {
        lockScreenActive = false
        sawAdhanPlaying = false
        lockHandler.removeCallbacks(lockWatcher)
        try {
            if (android.os.Build.VERSION.SDK_INT >= 27) {
                setShowWhenLocked(false)
                setTurnScreenOn(false)
            }
            window.clearFlags(
                WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                    WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON or
                    WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON,
            )
        } catch (_: Exception) {
        }
    }

    override fun onResume() {
        super.onResume()
        isVisible = true
    }

    override fun onPause() {
        isVisible = false
        super.onPause()
    }

    override fun onStart() {
        super.onStart()
        // تسجيل runtime لتغيّرات وضع الطاقة: لو الجهاز خرج من توفير الطاقة
        // الفائق/العادي والبث للـmanifest مش واصل، نرجّع شغّل كل حاجة فورًا.
        if (powerReceiver == null) {
            val receiver = object : BroadcastReceiver() {
                override fun onReceive(context: Context, intent: Intent) {
                    val app = applicationContext
                    if (!PowerRecovery.shouldRecover(app)) return
                    // الشبكات/المنبّهات مش شغالة على الـmain thread.
                    Thread {
                        try {
                            PowerRecovery.recoverNow(app)
                        } catch (_: Exception) {
                        }
                    }.start()
                }
            }
            val filter = IntentFilter().apply {
                addAction(PowerRecovery.ACTION_POWER_SAVE_MODE_CHANGED)
                addAction(PowerRecovery.ACTION_DEVICE_IDLE_MODE_CHANGED)
            }
            powerReceiver = receiver
            try {
                if (android.os.Build.VERSION.SDK_INT >= 33) {
                    registerReceiver(receiver, filter, Context.RECEIVER_NOT_EXPORTED)
                } else {
                    @Suppress("UnspecifiedRegisterReceiverFlag")
                    registerReceiver(receiver, filter)
                }
            } catch (_: Exception) {
            }
        }
    }

    override fun onStop() {
        super.onStop()
        powerReceiver?.let {
            try {
                unregisterReceiver(it)
            } catch (_: Exception) {
            }
        }
        powerReceiver = null
    }

    override fun onDestroy() {
        lockHandler.removeCallbacks(lockWatcher)
        AyahAudioPlayer.stop()
        super.onDestroy()
    }
}