package com.mishkat.mishkat

import android.app.ActivityOptions
import android.app.Notification
import android.app.NotificationManager
import android.app.PendingIntent
import android.app.Service
import android.content.Context
import android.content.Intent
import android.content.pm.ServiceInfo
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.Bundle
import android.os.Handler
import android.os.IBinder
import android.os.Looper
import android.os.PowerManager
import android.os.VibrationEffect
import android.os.Vibrator
import android.os.VibratorManager
import android.provider.Settings
import android.util.Log
import androidx.core.app.NotificationCompat
import androidx.core.app.NotificationManagerCompat
import androidx.core.app.ServiceCompat
import androidx.core.content.ContextCompat

/// تشغيل الأذان الكامل (الصوت المختار من `AdhanVoices`) على مسار المنبّه
/// (`USAGE_ALARM`) داخل خدمة أمامية، عشان:
/// ١) يسمّع حتى لو الجهاز صامت أو على الاهتزاز — زي ساعة المنبّه.
/// ٢) يكمّل التسجيل كامل حتى لو التطبيق في الخلفية أو الشاشة مقفولة.
/// ٣) يفضل شغّال بعد ما البث (AlarmReceiver) يخلص.
class AdhanService : Service() {
    companion object {
        private const val TAG = "MishkatAdhan"
        private const val NOTIF_ID = 710001
        private const val FSI_ID = 710004
        private const val STOP_REQUEST = 710002
        private const val FALLBACK_ID = 710003
        private const val ACTION_STOP = "com.mishkat.mishkat.STOP_ADHAN"
        private const val ACTION_MUTE = "com.mishkat.mishkat.MUTE_ADHAN"
        private const val EXTRA_VOICE = "voice"
        private const val EXTRA_TITLE = "title"

        @Volatile
        var isPlaying: Boolean = false
            private set

        /// معرّف الصوت اللي شغّال دلوقتي (لشاشة Flutter).
        @Volatile
        var currentVoiceId: String? = null
            private set

        /// موضع التشغيل الحالي بالمللي ثانية (لشاشة Flutter).
        @Volatile
        var currentPositionMs: Int = 0
            private set

        /// العبارة الجارية (لشاشة Flutter).
        @Volatile
        var currentPhrase: String? = null
            private set

        /// كل العبارات بالترتيب مع توقيتاتها (لشاشة Flutter).
        fun cues(voiceId: String?): List<Map<String, Any>> =
            AdhanCues.asMap(voiceId ?: currentVoiceId ?: AdhanVoices.DEFAULT)

        /// يشغّل الأذان بالصوت المختار. [voiceId] للتجربة بدون تغيير الاختيار.
        fun play(context: Context, voiceId: String? = null, title: String = "حان وقت الصلاة") {
            try {
                val intent = Intent(context, AdhanService::class.java)
                if (voiceId != null) intent.putExtra(EXTRA_VOICE, voiceId)
                intent.putExtra(EXTRA_TITLE, title)
                ContextCompat.startForegroundService(context, intent)
            } catch (e: Exception) {
                Log.e(TAG, "foreground start denied — falling back to notification", e)
                postFallback(context)
            }
        }

        fun mute(context: Context) {
            try {
                context.startService(Intent(context, AdhanService::class.java).setAction(ACTION_MUTE))
            } catch (_: Exception) {
            }
        }

        private fun postFallback(context: Context) {
            try {
                NotificationScheduler.createChannels(context)
                val launch = context.packageManager
                    .getLaunchIntentForPackage(context.packageName)
                    ?.apply { addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP) }
                val pi = launch?.let {
                    PendingIntent.getActivity(
                        context,
                        FALLBACK_ID,
                        it,
                        PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                    )
                }
                val builder = NotificationCompat.Builder(context, NotificationScheduler.CHANNEL_AZAN)
                    .setSmallIcon(R.drawable.ic_stat_mishkat)
                    .setContentTitle("حان وقت الصلاة")
                    .setContentText("تقبّل الله — اضغط لفتح التطبيق.")
                    .setPriority(NotificationCompat.PRIORITY_HIGH)
                    .setCategory(NotificationCompat.CATEGORY_ALARM)
                    .setAutoCancel(true)
                    .setVibrate(longArrayOf(0, 700, 350, 700, 350, 900))
                if (pi != null) {
                    builder.setContentIntent(pi)
                    builder.setFullScreenIntent(pi, true)
                }
                NotificationManagerCompat.from(context).notify(FALLBACK_ID, builder.build())
            } catch (e: Exception) {
                Log.e(TAG, "fallback notification failed", e)
            }
        }

        /// يوقف الأذان نهائيًا (من شاشة Flutter أو من إشعار الخدمة).
        ///
        /// بيمرّ من مسار `ACTION_STOP` عشان `finish()` يشيل إشعار الخدمة
        /// الأمامية ويحرّر الكاميرا ورافع الصوت — مش بس `stopService`.
        fun stop(context: Context) {
            try {
                context.startService(
                    Intent(context, AdhanService::class.java).setAction(ACTION_STOP),
                )
            } catch (_: Exception) {
                try {
                    context.stopService(Intent(context, AdhanService::class.java))
                } catch (_: Exception) {
                }
            }
        }
    }

    private var player: MediaPlayer? = null
    private var focusRequest: Any? = null
    private val handler = Handler(Looper.getMainLooper())
    private var finishing = false

    /// الكتم من أزرار الصوت: خطوات تدرّج الصوت في أول ثوانٍ لازم
    /// تحترمه وما ترجّعش ترفع الصوت بعد ما المستخدم كتمه (م١٥).
    @Volatile
    private var muted = false
    private var voiceId: String = AdhanVoices.DEFAULT
    private var adhanTitle: String = "حان وقت الصلاة"

    /// هل الشاشة الأصلية (overlay) هي الليمسؤولة عن عرض الأذان؟
    /// لو استخدمنا full-screen intent، ما نعرضش الـoverlay عشان
    /// المستخدم ما يشوفش شاشة أذان اتنين فوق بعض.
    private var usingOverlay = false

    /// الاهتزاز المصاحب للأذان (لو المستخدم مفعّله). بيتوقف مع إيقاف الأذان
    /// أو بعد المدّة القصوى اللي اختارها، أيهما أسبق.
    private var vibrator: Vibrator? = null

    override fun onBind(intent: Intent?): IBinder? = null

    override fun onStartCommand(intent: Intent?, flags: Int, startId: Int): Int {
        if (intent?.action == ACTION_STOP) {
            finish()
            return START_NOT_STICKY
        }
        if (intent?.action == ACTION_MUTE) {
            muted = true
            try {
                player?.setVolume(0f, 0f)
            } catch (_: Exception) {
            }
            return START_NOT_STICKY
        }
        finishing = false
        muted = false
        // أي تشغيل جديد يلغي التنبيه الاحتياطي القديم (لو كان اتضاف قبل كده).
        try {
            NotificationManagerCompat.from(this).cancel(FALLBACK_ID)
        } catch (_: Exception) {
        }
        voiceId = intent?.getStringExtra(EXTRA_VOICE) ?: AdhanVoices.currentId(this)
        adhanTitle = intent?.getStringExtra(EXTRA_TITLE) ?: "حان وقت الصلاة"
        SalawatVoice.stop()
        NotificationScheduler.createChannels(this)
        // لازم startForeground في أول ٥ ثوانٍ من onStartCommand، وإلا النظام
        // بيقتل الخدمة. لو فشل (نوع الخدمة مش مسموح) بنتنبّه بإشعار بدله.
        try {
            startInForeground()
        } catch (e: Exception) {
            Log.e(TAG, "startForeground failed", e)
            postFallback(this)
            stopSelf()
            return START_NOT_STICKY
        }
        playAdhan()
        startVibration()
        return START_NOT_STICKY
    }

    private fun startInForeground() {
        val launch = packageManager.getLaunchIntentForPackage(packageName)?.apply {
            putExtra("mishkat_open", "adhan")
            addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP)
        }
        // خيارات بنطلب من النظام السماح بفتح التطبيق من الخلفية.
        // التطبيق بستهدف API 36 (>= 35)، فعشان كده لازم *منشئ* الـPendingIntent
        // يعمل opt-in صراحةً، من غير كده النظام بيعمل block للـlaunch silently.
        val pi = launch?.let {
            PendingIntent.getActivity(
                this,
                NOTIF_ID,
                it,
                PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
                backgroundActivityOptions(),
            )
        }
        val stopPi = PendingIntent.getService(
            this,
            STOP_REQUEST,
            Intent(this, AdhanService::class.java).setAction(ACTION_STOP),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        // إشعار الخدمة الأمامية: قناة LOW عشان مايعملش heads-up فوق صوت
        // الأذان، وفيه زر «إيقاف الأذان». ولو المستخدم مسحه من الدرج
        // (swipe) نوقف الأذان كمان — مفيش صوت بلا وسيلة إيقاف.
        val dismissPi = PendingIntent.getBroadcast(
            this,
            NOTIF_ID,
            Intent(this, NotificationDismissReceiver::class.java),
            PendingIntent.FLAG_UPDATE_CURRENT or PendingIntent.FLAG_IMMUTABLE,
        )
        val notification: Notification =
            NotificationCompat.Builder(this, NotificationScheduler.CHANNEL_ADHAN_PLAYING)
                .setSmallIcon(R.drawable.ic_stat_mishkat)
                .setContentTitle(adhanTitle)
                .setContentText("حان وقت الصلاة — تقبّل الله.")
                .setPriority(NotificationCompat.PRIORITY_LOW)
                .setCategory(NotificationCompat.CATEGORY_ALARM)
                .setOngoing(true)
                .setSilent(true)
                .setShowWhen(false)
                .setContentIntent(pi)
                .setDeleteIntent(dismissPi)
                .addAction(R.drawable.ic_stat_mishkat, "إيقاف الأذان", stopPi)
                .build()

        if (Build.VERSION.SDK_INT >= 29) {
            ServiceCompat.startForeground(
                this,
                NOTIF_ID,
                notification,
                ServiceInfo.FOREGROUND_SERVICE_TYPE_MEDIA_PLAYBACK,
            )
        } else {
            startForeground(NOTIF_ID, notification)
        }

        // الشاشة اللي بتفتح تلقائيًا:
        //
        //  ١) لو التطبيق نفسه في المقدمة، أو فيه إذن «العرض فوق التطبيقات
        //     التانية» (SYSTEM_ALERT_WINDOW): بنفتح شاشة الأذان (Flutter)
        //     مباشرة من الخلفية — النظام بيسمح بفتح Activity من الخلفية لو
        //     الإذن ده ممنوح، والشاشة بتظهر فوق شاشة القفل كمان (MainActivity
        //     بيفعّل showWhenLocked/turnScreenOn لما يكون المسار adhan).
        //  ٢) غير كده: بنبعت إشعار full-screen intent دايمًا. لو إذن «إشعارات
        //     ملء الشاشة» ممنوح بيفتح الشاشة والجهاز مقفول؛ لو مرفوض النظام
        //     بيعرض الإشعار كـ heads-up عالي الأهمية والمستخدم يضغط عليه.
        //
        // بنستخدم مسار واحد بس عشان المستخدم ما يشوفش شاشة أذان اتنين.
        val overlayAllowed = Settings.canDrawOverlays(this)
        if (overlayAllowed || MainActivity.isVisible) {
            Log.d(TAG, "adhan screen: launch activity (overlay=$overlayAllowed, visible=${MainActivity.isVisible})")
            launchAdhanActivity()
            if (overlayAllowed) {
                // بعض الرومات بتشدّد في منع فتح النشاط من الخلفية رغم الإذن.
                // لو النشاط ما وصلش خلال لحظتين، نعرض الـoverlay الأصلي كبديل
                // عشان الشاشة ما تضيعش.
                val before = MainActivity.lastAdhanRouteAt
                handler.postDelayed({
                    if (player != null && !finishing &&
                        MainActivity.lastAdhanRouteAt == before
                    ) {
                        Log.w(TAG, "adhan activity did not start — using native overlay")
                        usingOverlay = true
                        if (Settings.canDrawOverlays(this)) {
                            AdhanOverlay.show(this, adhanTitle)
                            currentPhrase?.let { AdhanOverlay.setPhrase(it) }
                        }
                    }
                }, 2000L)
            }
        } else {
            Log.d(TAG, "adhan screen: full-screen notification (allowed=${canUseFullScreenIntent()})")
            postFullScreen(pi)
        }
    }

    /// يفتح شاشة الأذان (MainActivity بمسار adhan) من الخدمة مباشرة.
    private fun launchAdhanActivity() {
        try {
            val launch = packageManager.getLaunchIntentForPackage(packageName)?.apply {
                putExtra("mishkat_open", "adhan")
                addFlags(
                    Intent.FLAG_ACTIVITY_NEW_TASK or
                        Intent.FLAG_ACTIVITY_CLEAR_TOP or
                        Intent.FLAG_ACTIVITY_SINGLE_TOP,
                )
            } ?: return
            startActivity(launch)
        } catch (e: Exception) {
            Log.e(TAG, "launch adhan activity failed", e)
        }
    }

    /// هل مسموح للتطبيق يفتح شاشة كاملة (full-screen intent)؟
    ///
    /// من أندرويد ١٤ صلاحية `USE_FULL_SCREEN_INTENT` بقت إعداد خاص
    /// والمستخدم ممكن يرفضها — فبنقرأ الحالة الحقيقية بدل ما نفترض.
    private fun canUseFullScreenIntent(): Boolean {
        return try {
            if (Build.VERSION.SDK_INT >= 34) {
                val nm = getSystemService(NotificationManager::class.java)
                nm?.canUseFullScreenIntent() ?: true
            } else {
                true
            }
        } catch (e: Exception) {
            Log.w(TAG, "canUseFullScreenIntent failed: ${e.message}")
            true
        }
    }

    /// إشعار الـfull-screen intent اللي بيفتح شاشة الأذان.
    ///
    /// لازم يكون على قناة `IMPORTANCE_HIGH` (أندرويد بيشترط ده) وأن يكون
    /// `CATEGORY_ALARM` (من الفئات اللي أندرويد بيسمح لها بال FSI).
    private fun postFullScreen(pi: PendingIntent?) {
        if (pi == null) return
        try {
            val builder = NotificationCompat.Builder(this, NotificationScheduler.CHANNEL_ADHAN_FULLSCREEN)
                .setSmallIcon(R.drawable.ic_stat_mishkat)
                .setContentTitle(adhanTitle)
                .setContentText("حان وقت الصلاة — تقبّل الله.")
                .setPriority(NotificationCompat.PRIORITY_MAX)
                .setCategory(NotificationCompat.CATEGORY_ALARM)
                .setAutoCancel(true)
                .setShowWhen(false)
                .setVisibility(NotificationCompat.VISIBILITY_PUBLIC)
                .setContentIntent(pi)
                .setFullScreenIntent(pi, true)
            NotificationManagerCompat.from(this).notify(FSI_ID, builder.build())
        } catch (e: Exception) {
            Log.e(TAG, "full-screen intent failed", e)
        }
    }

    /// خيارات السماح ب فتح الـActivity من الخلفية.
    ///
    /// من أندرويد ١٥ (API 35) الـPendingIntent مايمنحش صلاحية فتح الشاشة
    /// من الخلفية تلقائيًا — لازم الـcreator يعمل opt-in صريح.
    private fun backgroundActivityOptions(): Bundle? {
        if (Build.VERSION.SDK_INT < 35) return null
        return try {
            ActivityOptions.makeBasic()
                .setPendingIntentCreatorBackgroundActivityStartMode(
                    ActivityOptions.MODE_BACKGROUND_ACTIVITY_START_ALLOWED,
                )
                .toBundle()
        } catch (e: Exception) {
            Log.w(TAG, "BAL opt-in unavailable: ${e.message}")
            null
        }
    }

    private fun playAdhan() {
        releasePlayer()
        val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        val mode = am?.mode ?: AudioManager.MODE_NORMAL
        if (mode == AudioManager.MODE_IN_CALL || mode == AudioManager.MODE_IN_COMMUNICATION) {
            Log.d(TAG, "skipping adhan audio during active call")
            postFallback(this)
            finish()
            return
        }
        try {
            val resId = AdhanVoices.resIdOf(voiceId)
            val afd = resources.openRawResourceFd(resId)
            if (afd == null) {
                Log.e(TAG, "resource missing: $voiceId")
                finish()
                return
            }
            val mp = MediaPlayer()
            player = mp
            mp.setAudioAttributes(
                AudioAttributes.Builder()
                    .setUsage(AudioAttributes.USAGE_ALARM)
                    .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                    .build(),
            )
            mp.setWakeMode(applicationContext, PowerManager.PARTIAL_WAKE_LOCK)
            mp.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
            afd.close()
            requestFocus()
            mp.setOnCompletionListener {
                // الأذان خلص طبيعيًا: نحقّق اختيار «اهتزاز بعد الأذان» لو مفعّل.
                AdhanRinger.onAdhanCompleted(this)
                finish()
            }
            mp.setOnErrorListener { _, _, _ ->
                Log.e(TAG, "player error")
                finish()
                true
            }
            mp.prepare()
            // تدرّج ناعم للصوت خلال ٤ ثوانٍ حتى لا يفاجئ المستخدم بأعلى صوت.
            mp.setVolume(0.15f, 0.15f)
            mp.start()
            isPlaying = true
            currentVoiceId = voiceId
            currentPositionMs = 0
            currentPhrase = null
            if (usingOverlay && Settings.canDrawOverlays(this)) {
                AdhanOverlay.show(this, adhanTitle)
            }
            // متابع العبارة الجارية: نقرأ موضع التشغيل الحقيقي من المشغّل،
            // ونعرض الكلمة المنطوقة في اللحظة دي بالظبط.
            startPhraseTicker(mp)
            val steps = 16
            for (step in 1..steps) {
                val vol = 0.15f + (0.85f * step / steps)
                handler.postDelayed({
                    if (player === mp && !muted) {
                        try {
                            mp.setVolume(vol, vol)
                        } catch (_: Exception) {
                        }
                    }
                }, step * 250L)
            }
            val cap = (mp.duration + 10_000L).coerceAtLeast(30_000L)
            Log.d(TAG, "playing $voiceId, duration=${mp.duration}ms")
            handler.postDelayed({ if (player === mp) finish() }, cap)
        } catch (e: Exception) {
            Log.e(TAG, "play failed", e)
            finish()
        }
    }

    /// يتابع موضع التشغيل ويحدّث العبارة المعروضة.
    private fun startPhraseTicker(mp: MediaPlayer) {
        val ticker = object : Runnable {
            override fun run() {
                if (player !== mp || finishing) return
                val pos = try {
                    mp.currentPosition
                } catch (_: Exception) {
                    return
                }
                currentPositionMs = pos
                val cue = AdhanCues.cueAt(voiceId, pos)
                val phrase = cue?.text
                if (phrase != currentPhrase) {
                    currentPhrase = phrase
                    if (phrase != null) {
                        AdhanOverlay.setPhrase(phrase)
                    } else {
                        AdhanOverlay.clearPhrase()
                    }
                }
                handler.postDelayed(this, 60L)
            }
        }
        handler.postDelayed(ticker, 40L)
    }

    /// يبدأ اهتزاز الأذان لو المستخدم مفعّله: نمط منتظم خفيف يتكرّر،
    /// بيتوقف مع إيقاف الأذان أو بعد المدّة القصوى (١–٣٠ دقيقة).
    ///
    /// مستقل عن وضع الرنين — النظام بيهزّ حتى لو الجهاز صامت، وبنستخدم
    /// `USAGE_ALARM` عشان ما يتأثرش بإعداد «اللمس» في الجهاز.
    private fun startVibration() {
        stopVibration()
        if (!NotificationScheduler.isAdhanVibration(this)) return
        val minutes =
            NotificationScheduler.adhanVibrationMinutes(this).coerceIn(1, 30)
        // نمط: انتظار ٠، هزّة ٩٠٠، سكون ٦٠٠ — يتكرّر (index 0) لحد الميعاد.
        val pattern = longArrayOf(0, 900, 600)
        try {
            val v = if (Build.VERSION.SDK_INT >= 31) {
                (getSystemService(VIBRATOR_MANAGER_SERVICE) as? VibratorManager)
                    ?.defaultVibrator
            } else {
                @Suppress("DEPRECATION")
                getSystemService(VIBRATOR_SERVICE) as? Vibrator
            } ?: return
            vibrator = v
            if (Build.VERSION.SDK_INT >= 26) {
                v.vibrate(
                    VibrationEffect.createWaveform(pattern, 0),
                    AudioAttributes.Builder()
                        .setUsage(AudioAttributes.USAGE_ALARM)
                        .setContentType(AudioAttributes.CONTENT_TYPE_SONIFICATION)
                        .build(),
                )
            } else {
                @Suppress("DEPRECATION")
                v.vibrate(pattern, 0)
            }
            // سقف زمني: نوقف بعد المدّة المختارة حتى لو الأذان أطول.
            handler.postDelayed({ stopVibration() }, minutes * 60_000L)
        } catch (e: Exception) {
            Log.w(TAG, "vibration failed", e)
        }
    }

    private fun stopVibration() {
        val v = vibrator ?: return
        vibrator = null
        try {
            v.cancel()
        } catch (_: Exception) {
        }
    }

    private fun finish() {
        if (finishing) return
        finishing = true
        muted = false
        usingOverlay = false
        isPlaying = false
        currentVoiceId = null
        currentPositionMs = 0
        currentPhrase = null
        AdhanOverlay.dismiss(this)
        handler.removeCallbacksAndMessages(null)
        stopVibration()
        releasePlayer()
        abandonFocus()
        try {
            ServiceCompat.stopForeground(this, ServiceCompat.STOP_FOREGROUND_REMOVE)
        } catch (_: Exception) {
        }
        // نشيل إشعار الملء الشاشة كمان، وإلا بيفضل معلّق في الدرج.
        try {
            NotificationManagerCompat.from(this).cancel(FSI_ID)
        } catch (_: Exception) {
        }
        stopSelf()
    }

    private fun releasePlayer() {
        val mp = player ?: return
        player = null
        try {
            mp.setOnCompletionListener(null)
            mp.setOnErrorListener(null)
            if (mp.isPlaying) mp.stop()
        } catch (_: Exception) {
        }
        try {
            mp.release()
        } catch (_: Exception) {
        }
    }

    private fun requestFocus() {
        try {
            val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
            if (Build.VERSION.SDK_INT >= 26) {
                val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN)
                    .setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_ALARM)
                            .setContentType(AudioAttributes.CONTENT_TYPE_MUSIC)
                            .build(),
                    )
                    .setWillPauseWhenDucked(false)
                    .build()
                focusRequest = req
                am.requestAudioFocus(req)
            } else {
                @Suppress("DEPRECATION")
                am.requestAudioFocus(
                    null,
                    AudioManager.STREAM_ALARM,
                    AudioManager.AUDIOFOCUS_GAIN,
                )
            }
        } catch (_: Exception) {
        }
    }

    private fun abandonFocus() {
        try {
            val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager ?: return
            if (Build.VERSION.SDK_INT >= 26) {
                (focusRequest as? AudioFocusRequest)?.let { am.abandonAudioFocusRequest(it) }
                focusRequest = null
            } else {
                @Suppress("DEPRECATION")
                am.abandonAudioFocus(null)
            }
        } catch (_: Exception) {
        }
    }

    override fun onDestroy() {
        isPlaying = false
        currentVoiceId = null
        currentPositionMs = 0
        currentPhrase = null
        AdhanOverlay.dismiss(this)
        handler.removeCallbacksAndMessages(null)
        stopVibration()
        releasePlayer()
        abandonFocus()
        super.onDestroy()
    }
}
