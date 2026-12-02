package com.mishkat.mishkat

import android.Manifest
import android.app.NotificationManager
import android.content.ComponentName
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.location.Location
import android.location.LocationManager
import android.hardware.Sensor
import android.hardware.SensorEvent
import android.hardware.SensorEventListener
import android.hardware.SensorManager
import android.media.AudioManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.PowerManager
import android.provider.Settings
import android.view.WindowManager
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import io.flutter.embedding.android.FlutterActivity
import io.flutter.embedding.engine.FlutterEngine
import io.flutter.plugin.common.EventChannel
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean

class MainActivity : FlutterActivity() {
    private val channelName = "mishkat/notifications"
    private val locationChannelName = "mishkat/location"
    private val navChannelName = "mishkat/navigation"
    private var navChannel: MethodChannel? = null
    private var pendingRoute: String? = null
    private var pendingLocationResult: MethodChannel.Result? = null
    private var pendingNotificationResult: MethodChannel.Result? = null
    private var ayahPlayer: android.media.MediaPlayer? = null

    override fun onCreate(savedInstanceState: android.os.Bundle?) {
        // لما الأذان يفتح الشاشة من إشعار الملء الشاشة، الجهاز ممكن يكون
        // مقفول — فبنخلي الشاشة تظهر فوق القفل وبتولّع الشاشة.
        if (intent?.getStringExtra("mishkat_open") == "adhan") {
            showOverLockScreen()
        }
        super.onCreate(savedInstanceState)
        // الإشعار ممكن يفتح التطبيق على شاشة معيّنة (مثال: الصلاة على النبي).
        pendingRoute = intent?.getStringExtra("mishkat_open")
        intent?.removeExtra("mishkat_open")
        // آية الفتح: الخدمة تستقبل «فتح الجهاز» وتعرض الآية فوق شاشة القفل.
        AyahUnlockService.startIfEnabled(this)
    }

    override fun onNewIntent(intent: Intent) {
        super.onNewIntent(intent)
        setIntent(intent)
        if (intent.getStringExtra("mishkat_open") == "adhan") {
            showOverLockScreen()
        }
        val route = intent.getStringExtra("mishkat_open") ?: return
        intent.removeExtra("mishkat_open")
        pendingRoute = route
        navChannel?.invokeMethod("openRoute", route)
    }

    override fun configureFlutterEngine(flutterEngine: FlutterEngine) {
        super.configureFlutterEngine(flutterEngine)
        NotificationScheduler.createChannels(this)
        flutterEngine.platformViewsController.registry
            .registerViewFactory("mishkat/map", MapViewFactory(flutterEngine.dartExecutor.binaryMessenger))

        // بث اتجاه البوصلة للقبلة بدون حزم خارجية.
        EventChannel(flutterEngine.dartExecutor.binaryMessenger, "mishkat/compass")
            .setStreamHandler(object : EventChannel.StreamHandler {
                private var listener: SensorEventListener? = null
                override fun onListen(arguments: Any?, events: EventChannel.EventSink?) {
                    val sm = getSystemService(SENSOR_SERVICE) as? SensorManager ?: return
                    val sensor = sm.getDefaultSensor(Sensor.TYPE_ROTATION_VECTOR)
                    if (sensor == null) {
                        events?.error("NO_SENSOR", "مستشعر البوصلة غير متاح", null)
                        return
                    }
                    val l = object : SensorEventListener {
                        private val rot = FloatArray(9)
                        private val ori = FloatArray(3)
                        override fun onSensorChanged(event: SensorEvent) {
                            SensorManager.getRotationMatrixFromVector(rot, event.values)
                            SensorManager.getOrientation(rot, ori)
                            val deg = (Math.toDegrees(ori[0].toDouble()) + 360.0) % 360.0
                            events?.success(deg)
                        }
                        override fun onAccuracyChanged(sensor: Sensor?, accuracy: Int) {}
                    }
                    listener = l
                    sm.registerListener(l, sensor, SensorManager.SENSOR_DELAY_UI)
                }
                override fun onCancel(arguments: Any?) {
                    val sm = getSystemService(SENSOR_SERVICE) as? SensorManager
                    listener?.let { sm?.unregisterListener(it) }
                    listener = null
                }
            })

        navChannel = MethodChannel(flutterEngine.dartExecutor.binaryMessenger, navChannelName)
        navChannel?.setMethodCallHandler { call, result ->
            when (call.method) {
                "takePendingRoute" -> {
                    val route = pendingRoute
                    pendingRoute = null
                    result.success(route)
                }
                else -> result.notImplemented()
            }
        }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, channelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "requestPermission" -> {
                        if (Build.VERSION.SDK_INT >= 33 &&
                            checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) != PackageManager.PERMISSION_GRANTED
                        ) {
                            pendingNotificationResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                1001,
                            )
                        } else {
                            result.success(NotificationManagerCompat.from(this).areNotificationsEnabled())
                        }
                    }

                    "enabled" ->
                        result.success(NotificationManagerCompat.from(this).areNotificationsEnabled())

                    // حالة الإشعارات + كل قناة (لبوابة الإشعارات في الواجهة).
                    "notificationStatus" -> {
                        val out = hashMapOf<String, Any?>()
                        out["enabled"] =
                            NotificationManagerCompat.from(this).areNotificationsEnabled()
                        out["exact"] = NotificationScheduler.canExact(this)
                        if (Build.VERSION.SDK_INT >= 26) {
                            val nm = getSystemService(NotificationManager::class.java)
                            val channels = listOf(
                                Triple(NotificationScheduler.CHANNEL_AZAN_VOICE, "azan", "الأذان"),
                                Triple(
                                    NotificationScheduler.CHANNEL_SALAWAT,
                                    "salawat_voice",
                                    "الصلاة على النبي",
                                ),
                                Triple(NotificationScheduler.CHANNEL_AYAH, "ayah", "آية الفتح"),
                                Triple(
                                    NotificationScheduler.CHANNEL_ADHAN_FULLSCREEN,
                                    "adhan_fullscreen",
                                    "الأذان — شاشة كاملة",
                                ),
                            )
                            for ((channelId, key, label) in channels) {
                                val ch = nm.getNotificationChannel(channelId)
                                out[key] = hashMapOf(
                                    "label" to label,
                                    "importance" to (ch?.importance ?: -1),
                                    "sound" to (ch?.sound != null),
                                )
                            }
                        }
                        result.success(out)
                    }

                    "canExact" -> result.success(NotificationScheduler.canExact(this))

                    "openExactSettings" -> {
                        if (Build.VERSION.SDK_INT >= 31) {
                            startActivity(
                                Intent(
                                    Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                                    Uri.parse("package:$packageName"),
                                ),
                            )
                        }
                        result.success(true)
                    }

                    "schedulePrayers" -> {
                        val list = call.argument<List<Map<String, Any?>>>("prayers") ?: emptyList()
                        NotificationScheduler.schedulePrayers(this, list)
                        result.success(true)
                    }

                    "scheduleSalawat" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: false
                        val interval = call.argument<Int>("intervalMinutes") ?: 15
                        NotificationScheduler.setSalawat(this, enabled, interval)
                        result.success(true)
                    }

                    "setQuietHours" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        NotificationScheduler.setQuietHours(this, enabled)
                        result.success(true)
                    }

                    "setQuietWindow" -> {
                        val start = call.argument<Int>("start") ?: 23
                        val end = call.argument<Int>("end") ?: 6
                        NotificationScheduler.setQuietWindow(this, start, end)
                        result.success(true)
                    }

                    "salawatVoiceMode" -> result.success(SalawatVoice.voiceMode(this))

                    "setSalawatVoiceMode" -> {
                        val mode = call.argument<String>("mode") ?: "rotate"
                        SalawatVoice.setVoiceMode(this, mode)
                        result.success(true)
                    }

                    "setKahfReminder" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        NotificationScheduler.scheduleKahfReminder(this, enabled)
                        result.success(true)
                    }

                    "setAdhkarReminder" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        NotificationScheduler.scheduleAdhkarReminders(this, enabled)
                        result.success(true)
                    }

                    "playAyahAudio" -> {
                        val surah = call.argument<Int>("surah") ?: 1
                        val ayah = call.argument<Int>("ayah") ?: 1
                        val reciter = call.argument<String>("reciter")
                        playAyahAudio(surah, ayah, reciter, result)
                    }

                    "stopAyahAudio" -> {
                        stopAyahAudio()
                        result.success(true)
                    }

                    // إيقاف الأذان الجاري (زر «إيقاف الأذان» في شاشة الأذان).
                    "stopAdhan" -> {
                        AdhanService.stop(this)
                        result.success(true)
                    }

                    "setReciter" -> {
                        val id = call.argument<String>("id") ?: AyahRepository.DEFAULT_RECITER
                        AyahRepository.setReciter(this, id)
                        result.success(true)
                    }

                    "snoozeAyah" -> {
                        val minutes = call.argument<Int>("minutes") ?: 60
                        if (minutes <= 0) {
                            AyahRepository.clearSnooze(this)
                        } else {
                            AyahRepository.snoozeMinutes(this, minutes)
                        }
                        result.success(true)
                    }

                    "fetchTafsir" -> {
                        val surah = call.argument<Int>("surah") ?: 1
                        val ayah = call.argument<Int>("ayah") ?: 1
                        Thread {
                            val text = AyahRepository.fetchTafsir(this, surah, ayah)
                            Handler(Looper.getMainLooper()).post {
                                result.success(text)
                            }
                        }.start()
                    }

                    "isSurahDownloaded" -> {
                        val surah = call.argument<Int>("surah") ?: 1
                        val count = call.argument<Int>("count") ?: 0
                        val reciter = call.argument<String>("reciter") ?: AyahRepository.reciter(this)
                        result.success(AyahRepository.isSurahDownloaded(this, reciter, surah, count))
                    }

                    "downloadSurahAudio" -> {
                        val surah = call.argument<Int>("surah") ?: 1
                        val count = call.argument<Int>("count") ?: 0
                        val reciter = call.argument<String>("reciter") ?: AyahRepository.reciter(this)
                        Thread {
                            var ok = count > 0
                            for (a in 1..count) {
                                if (AyahRepository.downloadAyahAudio(this, reciter, surah, a) == null) {
                                    ok = false
                                    break
                                }
                            }
                            Handler(Looper.getMainLooper()).post {
                                result.success(ok)
                            }
                        }.start()
                    }

                    "setSalawatLoud" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        NotificationScheduler.setSalawatLoud(this, enabled)
                        result.success(true)
                    }

                    // «اختبار الآن»: يتخطى أوقات الهدوء، وينطق ويهزّ دايمًا.
                    "testSalawatNow" -> {
                        NotificationScheduler.postNotification(
                            this,
                            NotificationScheduler.SALAWAT_ID,
                            "صلي على النبي ﷺ",
                            "اللهم صلِّ على محمد وعلى آل محمد",
                        )
                        SalawatVoice.play(this, forceLoud = true, alsoVibrate = true)
                        result.success(true)
                    }

                    "diagnostics" -> {
                        val out = hashMapOf<String, Any?>()
                        out["notifications"] =
                            NotificationManagerCompat.from(this).areNotificationsEnabled()
                        out["exact"] = NotificationScheduler.canExact(this)
                        val am = getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                        out["ringerMode"] = when (am?.ringerMode) {
                            AudioManager.RINGER_MODE_SILENT -> "silent"
                            AudioManager.RINGER_MODE_VIBRATE -> "vibrate"
                            else -> "normal"
                        }
                        val nm = getSystemService(NotificationManager::class.java)
                        out["dnd"] = nm?.currentInterruptionFilter ?: 0
                        val pm = getSystemService(POWER_SERVICE) as? PowerManager
                        out["powerSave"] = pm?.isPowerSaveMode ?: false
                        out["ignoringBattery"] = isIgnoringBattery()
                        out["salawatLoud"] = NotificationScheduler.isSalawatLoud(this)
                        out["quietEnabled"] = NotificationScheduler.quietEnabled(this)
                        out["quietNow"] = NotificationScheduler.isQuietHours(this)
                        out["nextSalawat"] = NotificationScheduler.nextSalawatTime(this)
                        out["nextPrayer"] = NotificationScheduler.nextPrayerTime(this)
                        out["adhanVoice"] = AdhanVoices.currentId(this)
                        out["ayahService"] = isAyahServiceRunning()
                        out["overlay"] = Settings.canDrawOverlays(this)
                        out.putAll(NotificationScheduler.lastSalawat(this))
                        val channels = ArrayList<Map<String, Any?>>()
                        if (Build.VERSION.SDK_INT >= 26) {
                            val list = listOf(
                                NotificationScheduler.CHANNEL_AZAN_VOICE to "الأذان",
                                NotificationScheduler.CHANNEL_SALAWAT to "الصلاة على النبي",
                                NotificationScheduler.CHANNEL_AYAH to "آية الفتح",
                                NotificationScheduler.CHANNEL_ADHAN_FULLSCREEN to
                                    "الأذان — شاشة كاملة",
                            )
                            for ((channelId, label) in list) {
                                val ch = nm?.getNotificationChannel(channelId)
                                channels.add(
                                    hashMapOf(
                                        "id" to channelId,
                                        "label" to label,
                                        "importance" to (ch?.importance ?: -1),
                                        "sound" to (ch?.sound != null),
                                    ),
                                )
                            }
                        }
                        out["channels"] = channels
                        result.success(out)
                    }

                    "clearAyah" -> {
                        AyahUnlockService.setEnabled(this, false)
                        getSharedPreferences("mishkat_ayah", MODE_PRIVATE)
                            .edit()
                            .clear()
                            .putBoolean("enabled", false)
                            .apply()
                        result.success(true)
                    }

                    "cancelAll" -> {
                        NotificationScheduler.cancelAll(this)
                        result.success(true)
                    }

                    // «اختبار الأذان»: نفس قناة وقت الصلاة وصوتها بالظبط.
                    "testPrayerNow" -> {
                        NotificationScheduler.postNotification(
                            this,
                            999003,
                            "حان وقت الصلاة",
                            "اختبار الأذان — ده اللي هيشتغل وقت كل صلاة.",
                        )
                        AdhanService.play(this)
                        result.success(true)
                    }

                    // أصوات الأذان المرفقة والاختيار بينها.
                    "adhanVoices" -> result.success(
                        AdhanVoices.all().map {
                            hashMapOf(
                                "id" to it.id,
                                "title" to it.title,
                                "reciter" to it.reciter,
                                "note" to it.note,
                            )
                        },
                    )

                    "adhanVoice" -> result.success(AdhanVoices.currentId(this))

                    // حالة الأذان الحيّة: الصوت والموضع والعبارة الجارية
                    // والعبارات كلها بتوقيتاتها — عشان شاشة Flutter تعرض
                    // نفس الكلام اللي بيتنطق في نفس اللحظة.
                    "adhanState" -> {
                        val out = hashMapOf<String, Any?>()
                        val voice = AdhanService.currentVoiceId
                        out["playing"] = AdhanService.isPlaying
                        out["voice"] = voice
                        out["positionMs"] = AdhanService.currentPositionMs
                        out["phrase"] = AdhanService.currentPhrase
                        out["cues"] = AdhanCues.asMap(
                            voice ?: AdhanVoices.currentId(this),
                        )
                        result.success(out)
                    }

                    "setAdhanVoice" -> {
                        AdhanVoices.set(this, call.argument<String>("id") ?: AdhanVoices.DEFAULT)
                        result.success(true)
                    }

                    // تجربة صوت معيّن بدون تغيير الاختيار المحفوظ.
                    "testAdhanVoice" -> {
                        NotificationScheduler.postNotification(
                            this,
                            999003,
                            "حان وقت الصلاة",
                            "اختبار الأذان — ده اللي هيشتغل وقت كل صلاة.",
                        )
                        AdhanService.play(this, call.argument<String>("id"))
                        result.success(true)
                    }

                    "test" -> {
                        NotificationScheduler.postNotification(
                            this,
                            999001,
                            "مِشكاة",
                            "تجربة الإشعارات — شغّالة ✅",
                        )
                        result.success(true)
                    }

                    "testAlarm" -> {
                        val seconds = call.argument<Int>("seconds") ?: 5
                        NotificationScheduler.scheduleAlarm(
                            this,
                            999002,
                            System.currentTimeMillis() + seconds * 1000L,
                            "مِشكاة",
                            "إشعار مجدول — اشتغل ✅",
                            "prayer",
                            0,
                        )
                        result.success(true)
                    }

                    "setAyahUnlock" -> {
                        val enabled = call.argument<Boolean>("enabled") ?: true
                        AyahUnlockService.setEnabled(this, enabled)
                        result.success(true)
                    }

                    // إعادة تشغيل خدمة آية الفتح فورًا (من شاشة التشخيص).
                    "restartAyah" -> {
                        if (AyahUnlockService.isEnabled(this)) {
                            AyahUnlockService.start(this)
                            AyahWatchdog.schedule(this, 5_000L)
                        }
                        result.success(isAyahServiceRunning())
                    }

                    "ayahUnlockEnabled" -> result.success(AyahUnlockService.isEnabled(this))

                    "takeAyahAdvances" -> {
                        val (index, advances) = AyahRepository.takeNativeAdvances(this)
                        result.success(
                            hashMapOf(
                                "index" to index,
                                "advances" to advances,
                            ),
                        )
                    }

                    "setAyahIndex" -> {
                        val index = call.argument<Int>("index") ?: 0
                        AyahRepository.setIndexFromFlutter(this, index)
                        result.success(true)
                    }

                    "canFullScreen" -> result.success(canUseFullScreen())

                    "openFullScreenSettings" -> {
                        openFullScreenSettings()
                        result.success(true)
                    }

                    "openNotificationSettings" -> {
                        startActivity(
                            Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                .putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
                        )
                        result.success(true)
                    }

                    "showAyahNow" -> {
                        AyahNotifier.show(this)
                        result.success(true)
                    }

                    "canDrawOverlays" -> result.success(Settings.canDrawOverlays(this))

                    "openOverlaySettings" -> {
                        try {
                            startActivity(
                                Intent(
                                    Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                    Uri.parse("package:$packageName"),
                                ),
                            )
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }

                    "openBatterySettings" -> {
                        try {
                            startActivity(
                                Intent(
                                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                    Uri.parse("package:$packageName"),
                                ),
                            )
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }

                    "isIgnoringBattery" -> result.success(isIgnoringBattery())

                    "shouldAskBattery" -> {
                        val prefs = getSharedPreferences("mishkat_flags", MODE_PRIVATE)
                        val asked = prefs.getBoolean("battery_asked", false)
                        result.success(!asked && !isIgnoringBattery())
                    }

                    "markBatteryAsked" -> {
                        getSharedPreferences("mishkat_flags", MODE_PRIVATE)
                            .edit().putBoolean("battery_asked", true).apply()
                        result.success(true)
                    }

                    "requestIgnoreBattery" -> {
                        if (isIgnoringBattery()) {
                            result.success(true)
                            return@setMethodCallHandler
                        }
                        try {
                            startActivity(
                                Intent(
                                    Settings.ACTION_REQUEST_IGNORE_BATTERY_OPTIMIZATIONS,
                                    Uri.parse("package:$packageName"),
                                ),
                            )
                            result.success(true)
                        } catch (_: Exception) {
                            try {
                                startActivity(Intent(Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS))
                            } catch (_: Exception) {
                            }
                            result.success(false)
                        }
                    }

                    "openAutostart" -> {
                        // شاومي/أوبو/فيفو: صفحة التشغيل التلقائي الخاصة بالشركة.
                        val mi = Intent().setComponent(
                            ComponentName(
                                "com.miui.securitycenter",
                                "com.miui.permcenter.autostart.AutoStartManagementActivity",
                            ),
                        )
                        try {
                            startActivity(mi)
                            result.success(true)
                        } catch (_: Exception) {
                            try {
                                startActivity(
                                    Intent(
                                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                        Uri.parse("package:$packageName"),
                                    ),
                                )
                                result.success(true)
                            } catch (_: Exception) {
                                result.success(false)
                            }
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, locationChannelName)
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "granted" -> result.success(hasLocationPermission())

                    "requestPermission" -> {
                        if (hasLocationPermission()) {
                            result.success(true)
                        } else {
                            pendingLocationResult = result
                            ActivityCompat.requestPermissions(
                                this,
                                arrayOf(
                                    Manifest.permission.ACCESS_FINE_LOCATION,
                                    Manifest.permission.ACCESS_COARSE_LOCATION,
                                ),
                                1002,
                            )
                        }
                    }

                    "current" -> currentLocation(result)

                    "servicesEnabled" -> {
                        val lm = getSystemService(LOCATION_SERVICE) as? LocationManager
                        val enabled = if (Build.VERSION.SDK_INT >= 28) {
                            lm?.isLocationEnabled ?: false
                        } else {
                            @Suppress("DEPRECATION")
                            (lm?.isProviderEnabled(LocationManager.GPS_PROVIDER) ?: false) ||
                                (lm?.isProviderEnabled(LocationManager.NETWORK_PROVIDER) ?: false)
                        }
                        result.success(enabled)
                    }

                    "openLocationSettings" -> {
                        try {
                            startActivity(Intent(Settings.ACTION_LOCATION_SOURCE_SETTINGS))
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }

                    "openMaps" -> {
                        val lat = call.argument<Double>("lat")
                        val lon = call.argument<Double>("lon")
                        val label = call.argument<String>("label") ?: "مسجد"
                        if (lat == null || lon == null) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        val uri = Uri.parse("geo:$lat,$lon?q=$lat,$lon(${Uri.encode(label)})")
                        try {
                            startActivity(Intent(Intent.ACTION_VIEW, uri))
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }

                    else -> result.notImplemented()
                }
            }

        MethodChannel(flutterEngine.dartExecutor.binaryMessenger, "mishkat/store")
            .setMethodCallHandler { call, result ->
                when (call.method) {
                    "load" -> result.success(SettingsStore.load(this))
                    "save" -> {
                        val json = call.argument<String>("json") ?: ""
                        if (json.isNotEmpty()) {
                            SettingsStore.save(this, json)
                            MishkatWidgetProvider.updateAll(this)
                        }
                        result.success(true)
                    }
                    "shareBackup" -> {
                        val json = call.argument<String>("json") ?: SettingsStore.load(this) ?: "{}"
                        val sendIntent = Intent(Intent.ACTION_SEND).apply {
                            type = "text/plain"
                            putExtra(Intent.EXTRA_SUBJECT, "نسخة احتياطية — مِشكاة")
                            putExtra(Intent.EXTRA_TEXT, json)
                        }
                        startActivity(Intent.createChooser(sendIntent, "حفظ النسخة الاحتياطية"))
                        result.success(true)
                    }
                    "shareImage" -> {
                        val bytes = call.argument<ByteArray>("bytes")
                        val text = call.argument<String>("text") ?: ""
                        if (bytes == null || bytes.isEmpty()) {
                            result.success(false)
                            return@setMethodCallHandler
                        }
                        try {
                            val dir = java.io.File(cacheDir, "shared").apply { mkdirs() }
                            val file = java.io.File(dir, "mishkat_ayah.png")
                            file.writeBytes(bytes)
                            val uri = androidx.core.content.FileProvider.getUriForFile(
                                this,
                                "$packageName.fileprovider",
                                file,
                            )
                            val shareIntent = Intent(Intent.ACTION_SEND).apply {
                                type = "image/png"
                                putExtra(Intent.EXTRA_STREAM, uri)
                                if (text.isNotEmpty()) putExtra(Intent.EXTRA_TEXT, text)
                                addFlags(Intent.FLAG_GRANT_READ_URI_PERMISSION)
                            }
                            startActivity(Intent.createChooser(shareIntent, "مشاركة الآية"))
                            result.success(true)
                        } catch (_: Exception) {
                            result.success(false)
                        }
                    }
                    else -> result.notImplemented()
                }
            }
    }

    private fun hasLocationPermission(): Boolean =
        checkSelfPermission(Manifest.permission.ACCESS_FINE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED ||
            checkSelfPermission(Manifest.permission.ACCESS_COARSE_LOCATION) ==
            PackageManager.PERMISSION_GRANTED

    /// اختيار أفضل قراءة معروفة: الأحدث والأدق، مش الأحدث بس.
    private fun bestLastKnown(lm: LocationManager): Location? {
        val now = System.currentTimeMillis()
        var best: Location? = null
        var bestScore = Double.MAX_VALUE
        for (provider in listOf(
            LocationManager.GPS_PROVIDER,
            LocationManager.NETWORK_PROVIDER,
            LocationManager.PASSIVE_PROVIDER,
        )) {
            val loc = try {
                lm.getLastKnownLocation(provider)
            } catch (_: SecurityException) {
                null
            } catch (_: Exception) {
                null
            } ?: continue
            val ageSec = ((now - loc.time).coerceAtLeast(0L)) / 1000.0
            // كل ثانية قدم بتزود الجزاء، والدقة بالمتر بتزود الجزاء.
            val score = ageSec * 4.0 + loc.accuracy
            if (score < bestScore) {
                bestScore = score
                best = loc
            }
        }
        return best
    }

    private fun locationMap(loc: Location): Map<String, Double> = mapOf(
        "lat" to loc.latitude,
        "lon" to loc.longitude,
        "accuracy" to loc.accuracy.toDouble(),
    )

    /// يرجّع آخر موقع فورًا لو حديث، وإلا يطلب قراءة جديدة (GPS/شبكة) بمهلة ٩ ثوانٍ.
    private fun currentLocation(result: MethodChannel.Result) {
        if (!hasLocationPermission()) {
            result.success(null)
            return
        }
        val lm = getSystemService(LOCATION_SERVICE) as? LocationManager
        if (lm == null) {
            result.success(null)
            return
        }
        val last = bestLastKnown(lm)
        // قراءة حديثة ودقيقة كفاية → نرجّعها فورًا.
        if (last != null &&
            System.currentTimeMillis() - last.time < 20_000L &&
            last.accuracy <= 120f
        ) {
            result.success(locationMap(last))
            return
        }
        if (Build.VERSION.SDK_INT < 30) {
            val fresh = last?.takeIf { System.currentTimeMillis() - it.time < 10 * 60_000L }
            result.success(fresh?.let { locationMap(it) })
            return
        }

        val done = AtomicBoolean(false)
        val handler = Handler(Looper.getMainLooper())
        // نستخدم آخر قراءة كبداية فقط لو حديثة (أقل من ١٠ دقائق)، وإلا ننتظر قراءة جديدة.
        val now = System.currentTimeMillis()
        var best: Location? = last?.takeIf { now - it.time < 10 * 60_000L }
        fun finish(loc: Location?) {
            if (done.compareAndSet(false, true)) {
                handler.removeCallbacksAndMessages(null)
                result.success(loc?.let { locationMap(it) })
            }
        }
        // مهلة ١٠ ثوانٍ: نختار أدق قراءة وصلت، مش أول قراءة.
        handler.postDelayed({ finish(best) }, 10_000L)

        val onFix: (Location?) -> Unit = { loc ->
            if (loc != null && !done.get()) {
                val current = best
                if (current == null ||
                    loc.accuracy < current.accuracy ||
                    (loc.accuracy <= current.accuracy && loc.time > current.time)
                ) {
                    best = loc
                }
                // دقة جيدة (GPS) → ما نستناش باقي المهلة.
                if (loc.accuracy <= 40f) finish(loc)
            }
        }
        val consumer = java.util.function.Consumer<Location> { onFix(it) }

        val providers = buildList {
            if (lm.isProviderEnabled(LocationManager.GPS_PROVIDER)) {
                add(LocationManager.GPS_PROVIDER)
            }
            if (lm.isProviderEnabled(LocationManager.NETWORK_PROVIDER)) {
                add(LocationManager.NETWORK_PROVIDER)
            }
            if (lm.isProviderEnabled(LocationManager.PASSIVE_PROVIDER)) {
                add(LocationManager.PASSIVE_PROVIDER)
            }
        }
        if (providers.isEmpty()) {
            finish(best)
            return
        }
        for (provider in providers) {
            try {
                lm.getCurrentLocation(provider, null, mainExecutor, consumer)
            } catch (_: SecurityException) {
            } catch (_: Exception) {
            }
        }
    }

    /// عرض النشاط فوق شاشة القفل وتشغيل الشاشة (للأذان).
    @Suppress("DEPRECATION")
    private fun showOverLockScreen() {
        try {
            if (Build.VERSION.SDK_INT >= 27) {
                setShowWhenLocked(true)
                setTurnScreenOn(true)
            } else {
                window.addFlags(
                    WindowManager.LayoutParams.FLAG_SHOW_WHEN_LOCKED or
                        WindowManager.LayoutParams.FLAG_TURN_SCREEN_ON,
                )
            }
            window.addFlags(WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON)
        } catch (_: Exception) {
        }
    }

    private fun isIgnoringBattery(): Boolean {
        val pm = getSystemService(POWER_SERVICE) as? PowerManager ?: return true
        return pm.isIgnoringBatteryOptimizations(packageName)
    }

    /// هل خدمة آية الفتح شغّالة دلوقتي؟ (تظهر في شاشة التشخيص)
    private fun isAyahServiceRunning(): Boolean = AyahUnlockService.isRunning

    private fun canUseFullScreen(): Boolean {
        if (Build.VERSION.SDK_INT < 34) return true
        val nm = getSystemService(NOTIFICATION_SERVICE) as? android.app.NotificationManager
        return nm?.canUseFullScreenIntent() ?: true
    }

    private fun openFullScreenSettings() {
        try {
            if (Build.VERSION.SDK_INT >= 34) {
                startActivity(
                    Intent(
                        Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                        Uri.parse("package:$packageName"),
                    ),
                )
            } else {
                startActivity(
                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                        .putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
                )
            }
        } catch (_: Exception) {
        }
    }

    override fun onRequestPermissionsResult(
        requestCode: Int,
        permissions: Array<out String>,
        grantResults: IntArray,
    ) {
        super.onRequestPermissionsResult(requestCode, permissions, grantResults)
        val granted = grantResults.isNotEmpty() && grantResults[0] == PackageManager.PERMISSION_GRANTED
        when (requestCode) {
            1001 -> {
                pendingNotificationResult?.success(
                    granted && NotificationManagerCompat.from(this).areNotificationsEnabled(),
                )
                pendingNotificationResult = null
            }

            1002 -> {
                pendingLocationResult?.success(hasLocationPermission())
                pendingLocationResult = null
            }
        }
    }

    private fun playAyahAudio(surah: Int, ayah: Int, reciterId: String?, result: MethodChannel.Result) {
        stopAyahAudio()
        val reciter = reciterId ?: AyahRepository.reciter(this)
        Thread {
            val localFile = AyahRepository.downloadAyahAudio(this, reciter, surah, ayah)
            Handler(Looper.getMainLooper()).post {
                if (localFile == null) {
                    result.success(false)
                    return@post
                }
                try {
                    val mp = android.media.MediaPlayer().apply {
                        setAudioAttributes(
                            android.media.AudioAttributes.Builder()
                                .setUsage(android.media.AudioAttributes.USAGE_MEDIA)
                                .setContentType(android.media.AudioAttributes.CONTENT_TYPE_SPEECH)
                                .build(),
                        )
                        setDataSource(localFile.absolutePath)
                        setOnPreparedListener {
                            it.start()
                            result.success(true)
                        }
                        setOnCompletionListener {
                            stopAyahAudio()
                        }
                        setOnErrorListener { _, _, _ ->
                            stopAyahAudio()
                            result.success(false)
                            true
                        }
                        prepareAsync()
                    }
                    ayahPlayer = mp
                } catch (_: Exception) {
                    stopAyahAudio()
                    result.success(false)
                }
            }
        }.start()
    }

    private fun stopAyahAudio() {
        try {
            ayahPlayer?.stop()
        } catch (_: Exception) {
        }
        try {
            ayahPlayer?.release()
        } catch (_: Exception) {
        }
        ayahPlayer = null
    }

    override fun onDestroy() {
        stopAyahAudio()
        super.onDestroy()
    }
}
