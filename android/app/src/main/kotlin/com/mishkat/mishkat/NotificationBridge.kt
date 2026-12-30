package com.mishkat.mishkat

import android.Manifest
import android.app.NotificationManager
import android.content.Context
import android.content.Intent
import android.content.pm.PackageManager
import android.net.Uri
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.provider.Settings
import androidx.core.app.ActivityCompat
import androidx.core.app.NotificationManagerCompat
import io.flutter.plugin.common.BinaryMessenger
import io.flutter.plugin.common.MethodChannel

/// قناة «mishkat/notifications» كاملة — منقولة من MainActivity مع التقسيم.
/// نفس الأوامر والسلوك حرفيًا، والفرق الوحيد إن الـActivity بتتمرر صراحةً.
object NotificationBridge {
    // قائمة انتظار طلبات الإذن (ص١٢): طلب متزامن تاني ما يكتبش فوق
    // الأول فيعلّقه للأبد — كلهم بيكملوا بنفس نتيجة الطلب الجاري.
    private val pendingResults = ArrayList<MethodChannel.Result>()

    /// فتح صفحة إعدادات نظام بأمان (ص١٣): لو الصفحة مش موجودة على
    /// الروم ده، نرجع لصفحة التطبيق العامة بدل crash.
    private fun openSettingsSafely(
        activity: MainActivity,
        primary: Intent,
        where: String,
    ): Boolean {
        return try {
            activity.startActivity(primary)
            true
        } catch (e: Exception) {
            NotificationScheduler.recordScheduleError(activity, where, e)
            try {
                activity.startActivity(
                    Intent(
                        Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                        Uri.parse("package:${activity.packageName}"),
                    ),
                )
                true
            } catch (fallbackError: Exception) {
                NotificationScheduler.recordScheduleError(
                    activity,
                    "$where/fallback",
                    fallbackError,
                )
                false
            }
        }
    }

    fun attach(activity: MainActivity, messenger: BinaryMessenger) {
        MethodChannel(messenger, "mishkat/notifications")
            .setMethodCallHandler { call, result ->
                with(activity) {
                    when (call.method) {
                        "requestPermission" -> {
                            if (Build.VERSION.SDK_INT >= 33 &&
                                checkSelfPermission(Manifest.permission.POST_NOTIFICATIONS) !=
                                PackageManager.PERMISSION_GRANTED
                            ) {
                                val alreadyAsking = pendingResults.isNotEmpty()
                                pendingResults.add(result)
                                if (!alreadyAsking) {
                                    try {
                                        ActivityCompat.requestPermissions(
                                            activity,
                                            arrayOf(Manifest.permission.POST_NOTIFICATIONS),
                                            1001,
                                        )
                                    } catch (e: Exception) {
                                        NotificationScheduler.recordScheduleError(
                                            this,
                                            "requestPermission",
                                            e,
                                        )
                                        val waiting = ArrayList(pendingResults)
                                        pendingResults.clear()
                                        waiting.forEach { it.success(false) }
                                    }
                                }
                            } else {
                                result.success(
                                    NotificationManagerCompat.from(this)
                                        .areNotificationsEnabled(),
                                )
                            }
                        }

                        "enabled" -> result.success(
                            NotificationManagerCompat.from(this).areNotificationsEnabled(),
                        )

                        // حالة الإشعارات + كل قناة (لبوابة الإشعارات في الواجهة).
                        "notificationStatus" -> {
                            val out = hashMapOf<String, Any?>()
                            out["enabled"] =
                                NotificationManagerCompat.from(this).areNotificationsEnabled()
                            out["exact"] = NotificationScheduler.canExact(this)
                            if (Build.VERSION.SDK_INT >= 26) {
                                val nm = getSystemService(NotificationManager::class.java)
                                val channels = listOf(
                                    Triple(
                                        NotificationScheduler.CHANNEL_AZAN_VOICE,
                                        "azan",
                                        "الأذان",
                                    ),
                                    Triple(
                                        NotificationScheduler.CHANNEL_SALAWAT,
                                        "salawat_voice",
                                        "الصلاة على النبي",
                                    ),
                                    Triple(
                                        NotificationScheduler.CHANNEL_AYAH,
                                        "ayah",
                                        "آية الفتح",
                                    ),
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
                                result.success(
                                    openSettingsSafely(
                                        activity,
                                        Intent(
                                            Settings.ACTION_REQUEST_SCHEDULE_EXACT_ALARM,
                                            Uri.parse("package:$packageName"),
                                        ),
                                        "openExactSettings",
                                    ),
                                )
                            } else {
                                result.success(true)
                            }
                        }

                        "schedulePrayers" -> {
                            val list = call.argument<List<Map<String, Any?>>>("prayers")
                                ?: emptyList()
                            // إعدادات الحساب (إحداثيات/محافظة/تنبيه قبل الصلاة)
                            // بتتخزّن أصليةً عشان إعادة الحساب من غير التطبيق (ع٢).
                            val config = call.argument<Map<String, Any?>>("config")
                            NotificationScheduler.schedulePrayers(this, list, config)
                            // الودجت يعيد حساب موعد تحديثه على الجدولة الجديدة (ص١٥).
                            MishkatWidgetProvider.scheduleNextRefresh(this)
                            result.success(true)
                        }

                        // تسجيل خطأ جدولة جاي من Dart لشاشة التشخيص (م١٠).
                        "recordScheduleError" -> {
                            val where = call.argument<String>("where") ?: "dart"
                            val message = call.argument<String>("message") ?: ""
                            NotificationScheduler.recordScheduleError(
                                this,
                                where,
                                RuntimeException(message),
                            )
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
                            val enabled = call.argument<Boolean>("enabled") ?: false
                            NotificationScheduler.scheduleKahfReminder(this, enabled)
                            result.success(true)
                        }

                        "setAdhkarReminder" -> {
                            val enabled = call.argument<Boolean>("enabled") ?: false
                            NotificationScheduler.scheduleAdhkarReminders(this, enabled)
                            result.success(true)
                        }

                        "playAyahAudio" -> {
                            val surah = call.argument<Int>("surah") ?: 1
                            val ayah = call.argument<Int>("ayah") ?: 1
                            val reciter = call.argument<String>("reciter")
                            AyahAudioPlayer.play(this, surah, ayah, reciter, result)
                        }

                        "stopAyahAudio" -> {
                            AyahAudioPlayer.stop()
                            result.success(true)
                        }

                        "ayahAudioPlaying" -> result.success(
                            AyahAudioPlayer.isPlaying,
                        )

                        // إيقاف الأذان الجاري (زر «إيقاف الأذان» في شاشة الأذان).
                        "stopAdhan" -> {
                            AdhanService.stop(this)
                            result.success(true)
                        }

                        "setReciter" -> {
                            val id = call.argument<String>("id")
                                ?: AyahRepository.DEFAULT_RECITER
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
                            val reciter = call.argument<String>("reciter")
                                ?: AyahRepository.reciter(this)
                            result.success(
                                AyahRepository.isSurahDownloaded(this, reciter, surah, count),
                            )
                        }

                        "downloadSurahAudio" -> {
                            val surah = call.argument<Int>("surah") ?: 1
                            val count = call.argument<Int>("count") ?: 0
                            val reciter = call.argument<String>("reciter")
                                ?: AyahRepository.reciter(this)
                            Thread {
                                var ok = count > 0
                                for (a in 1..count) {
                                    if (AyahRepository.downloadAyahAudio(
                                            this,
                                            reciter,
                                            surah,
                                            a,
                                        ) == null
                                    ) {
                                        ok = false
                                        break
                                    }
                                }
                                Handler(Looper.getMainLooper()).post {
                                    result.success(ok)
                                }
                            }.start()
                        }

                        "setAdhanVibration" -> {
                            val enabled = call.argument<Boolean>("enabled") ?: false
                            val minutes =
                                (call.argument<Number>("durationMinutes") ?: 30).toInt()
                            NotificationScheduler.setAdhanVibration(this, enabled, minutes)
                            result.success(true)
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
                            out["healJob"] = MishkatHealJobService.isScheduled(this)
                            // سطر التشخيص: آخر إصلاح/استرجاع طاقة وآخر فحص تحديث ونتيجته.
                            out["lastHealAt"] = RecoveryLog.lastHeal(this)
                            out["lastPowerRecoveryAt"] = RecoveryLog.lastPowerRecovery(this)
                            out["lastUpdateCheckAt"] = UpdateState.lastCheckMs(this)
                            out["lastUpdateResult"] = UpdateState.lastResult(this)
                            out["updateStatus"] = UpdateState.status(this)
                            val am = getSystemService(Context.AUDIO_SERVICE) as? android.media.AudioManager
                            out["ringerMode"] = when (am?.ringerMode) {
                                android.media.AudioManager.RINGER_MODE_SILENT -> "silent"
                                android.media.AudioManager.RINGER_MODE_VIBRATE -> "vibrate"
                                else -> "normal"
                            }
                            val nm = getSystemService(NotificationManager::class.java)
                            out["dnd"] = nm?.currentInterruptionFilter ?: 0
                            val pm = getSystemService(Context.POWER_SERVICE) as? android.os.PowerManager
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
                            // آخر خطأ جدولة (م١٠): lastScheduleErrorTime/Message.
                            out.putAll(NotificationScheduler.lastScheduleError(this))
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
                            getSharedPreferences("mishkat_ayah", Context.MODE_PRIVATE)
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

                        // إعادة تسجيل كل المنبّهات (تتنادى بعد منح إذن المنبّهات الدقيقة
                        // أو بعد رجوع التطبيق من الإعدادات).
                        "rearm" -> {
                            BootReschedule.rescheduleAll(this, forceRegeneratePrayers = true)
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

                        // أصوات الأذان المرفقة والاختيار بينها. allChecked
                        // بترمي لو ولا ملف صوت متاح — نحوّلها لخطأ قناة
                        // واضح بدل قائمة فاضية صامتة (ملحق ٦).
                        "adhanVoices" -> {
                            try {
                                result.success(
                                    AdhanVoices.allChecked(this).map {
                                        hashMapOf(
                                            "id" to it.id,
                                            "title" to it.title,
                                            "reciter" to it.reciter,
                                            "note" to it.note,
                                        )
                                    },
                                )
                            } catch (e: IllegalStateException) {
                                result.error(
                                    "ADHAN_VOICES_UNAVAILABLE",
                                    e.message ?: "أصوات الأذان غير متاحة",
                                    null,
                                )
                            }
                        }

                        "adhanVoice" -> result.success(AdhanVoices.currentId(this))

                        // حالة الأذان الحيّة: الصوت والموضع والعبارة الجارية
                        // والعبارات كلها بتوقيتاتها — عشان شاشة Flutter تعرض
                        // نفس الكلام اللي بيتنطق في نفس اللحظة.
                        "adhanState" -> {
                            val out = hashMapOf<String, Any?>()
                            val voice = AdhanService.currentVoiceId
                            val effective = voice ?: AdhanVoices.currentId(this)
                            out["playing"] = AdhanService.isPlaying
                            out["voice"] = voice
                            out["positionMs"] = AdhanService.currentPositionMs
                            out["phrase"] = AdhanService.currentPhrase
                            out["cues"] = AdhanCues.asMap(effective)
                            out["durationMs"] = AdhanCues.durationMs(effective)
                            out["screen"] = AdhanScreens.currentId(this)
                            result.success(out)
                        }

                        "setAdhanVoice" -> {
                            AdhanVoices.set(
                                this,
                                call.argument<String>("id") ?: AdhanVoices.DEFAULT,
                            )
                            result.success(true)
                        }

                        // شكل شاشة الأذان المختار + قائمة الأشكال.
                        "adhanScreens" -> result.success(AdhanScreens.asMap(this))

                        "setAdhanScreen" -> {
                            AdhanScreens.set(
                                this,
                                call.argument<String>("id") ?: AdhanScreens.DEFAULT,
                            )
                            result.success(true)
                        }

                        // حالة أذونات ظهور شاشة الأذان + إذن تحويل وضع الرنين.
                        "adhanSetup" -> {
                            val out = hashMapOf<String, Any?>()
                            out["fullScreen"] = if (Build.VERSION.SDK_INT >= 34) {
                                try {
                                    getSystemService(NotificationManager::class.java)
                                        ?.canUseFullScreenIntent() ?: false
                                } catch (_: Exception) {
                                    false
                                }
                            } else {
                                true
                            }
                            out["overlay"] = Settings.canDrawOverlays(this)
                            out["notifications"] =
                                NotificationManagerCompat.from(this).areNotificationsEnabled()
                            out["ringerAllowed"] = AdhanRinger.canChangeRinger(this)
                            out["ringerActive"] = AdhanRinger.isActive(this)
                            out["ringerEnabled"] = AdhanRinger.isEnabled(this)
                            out["ringerMinutes"] = AdhanRinger.minutes(this)
                            out["screen"] = AdhanScreens.currentId(this)
                            out["styles"] = AdhanScreens.asMap(this)
                            result.success(out)
                        }

                        // فتح إعدادات النظام المطلوبة (بترجع للمستخدم بعدها).
                        "openFullScreenIntentSettings" -> {
                            val intent = if (Build.VERSION.SDK_INT >= 34) {
                                Intent(
                                    Settings.ACTION_MANAGE_APP_USE_FULL_SCREEN_INTENT,
                                    Uri.parse("package:$packageName"),
                                )
                            } else {
                                Intent(
                                    Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                    Uri.parse("package:$packageName"),
                                )
                            }
                            result.success(
                                openSettingsSafely(this, intent, "fullScreenSettings"),
                            )
                        }

                        "openOverlaySettings" -> {
                            val intent = Intent(
                                Settings.ACTION_MANAGE_OVERLAY_PERMISSION,
                                Uri.parse("package:$packageName"),
                            )
                            result.success(
                                openSettingsSafely(this, intent, "overlaySettings"),
                            )
                        }

                        "openNotificationPolicySettings" -> {
                            val intent = Intent(
                                Settings.ACTION_NOTIFICATION_POLICY_ACCESS_SETTINGS,
                            )
                            result.success(
                                openSettingsSafely(
                                    this,
                                    intent,
                                    "notificationPolicySettings",
                                ),
                            )
                        }

                        // كتم الأذان الجاري (زر «كتم الصوت» في شاشة الأذان).
                        "muteAdhan" -> {
                            AdhanService.mute(this)
                            result.success(true)
                        }

                        // تجربة الأذان بعد ثوانٍ بنفس مسار وقت الصلاة بالظبط
                        // (AlarmManager → AlarmReceiver → AdhanService) — عشان
                        // المستخدم يتأكد إن الشاشة بتظهر لوحدها من الخلفية/القفل.
                        "testAdhanScheduled" -> {
                            val seconds = (call.argument<Int>("seconds") ?: 5)
                                .coerceIn(1, 120)
                            NotificationScheduler.scheduleAlarm(
                                this,
                                999004,
                                System.currentTimeMillis() + seconds * 1000L,
                                "حان وقت الصلاة",
                                "اختبار الأذان — زي وقت الصلاة بالظبط",
                                "prayer",
                                0,
                            )
                            result.success(true)
                        }

                        "setVibrateAfterAdhan" -> {
                            AdhanRinger.set(
                                this,
                                call.argument<Boolean>("enabled") ?: false,
                                call.argument<Int>("minutes") ?: AdhanRinger.DEFAULT_MINUTES,
                            )
                            result.success(true)
                        }

                        "ringerState" -> result.success(AdhanRinger.state(this))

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

                        "ayahUnlockEnabled" -> result.success(
                            AyahUnlockService.isEnabled(this),
                        )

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
                            try {
                                openFullScreenSettings()
                                result.success(true)
                            } catch (e: Exception) {
                                NotificationScheduler.recordScheduleError(
                                    this,
                                    "openFullScreenSettings",
                                    e,
                                )
                                result.success(
                                    openSettingsSafely(
                                        activity,
                                        Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                            .putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
                                        "openFullScreenSettings/fallback",
                                    ),
                                )
                            }
                        }

                        "openNotificationSettings" -> {
                            result.success(
                                openSettingsSafely(
                                    activity,
                                    Intent(Settings.ACTION_APP_NOTIFICATION_SETTINGS)
                                        .putExtra(Settings.EXTRA_APP_PACKAGE, packageName),
                                    "openNotificationSettings",
                                ),
                            )
                        }

                        // «جرّب آية الفتح» من الإعدادات: التطبيق في المقدمة، فبنفتح
                        // شاشة الآية الحقيقية (AyahActivity) مباشرة فوق الـActivity
                        // بدل إشعار ملء الشاشة اللي بيتحول لإشعار عادي/توست أو
                        // ما يظهرش خالص لو إذن الإشعارات مقفول.
                        "showAyahNow" -> {
                            val index = AyahRepository.currentIndex(this)
                            val previewIntent = Intent(activity, AyahActivity::class.java).apply {
                                putExtra(AyahActivity.EXTRA_INDEX, index)
                                putExtra(AyahActivity.EXTRA_PREVIEW, true)
                            }
                            // إشعار/overlay آية قديم معلّق ما يفضلش معلّق مع المعاينة.
                            try {
                                NotificationManagerCompat.from(this)
                                    .cancel(AyahNotifier.NOTIFICATION_ID)
                            } catch (_: Exception) {
                            }
                            AyahOverlay.dismiss(this)
                            val opened = try {
                                activity.startActivity(previewIntent)
                                true
                            } catch (e: Exception) {
                                NotificationScheduler.recordScheduleError(this, "showAyahNow", e)
                                // آخر ملاذ لو فتح الشاشة نفسه فشل: المسار القديم.
                                AyahNotifier.show(this, index)
                                false
                            }
                            result.success(opened)
                        }

                        "canDrawOverlays" -> result.success(
                            Settings.canDrawOverlays(this),
                        )

                        // إذن «تثبيت تطبيقات غير معروفة» (أندرويد ٨+) — مطلوب
                        // عشان مثبّت النظام يقدر يثبّت تحديث التطبيق المنزّل.
                        "canInstallPackages" -> result.success(
                            if (Build.VERSION.SDK_INT >= 26) {
                                packageManager.canRequestPackageInstalls()
                            } else {
                                true
                            },
                        )

                        "openInstallSettings" -> {
                            try {
                                if (Build.VERSION.SDK_INT >= 26) {
                                    startActivity(
                                        Intent(
                                            Settings.ACTION_MANAGE_UNKNOWN_APP_SOURCES,
                                            Uri.parse("package:$packageName"),
                                        ),
                                    )
                                } else {
                                    startActivity(
                                        Intent(Settings.ACTION_SECURITY_SETTINGS),
                                    )
                                }
                                result.success(true)
                            } catch (e: Exception) {
                                NotificationScheduler.recordScheduleError(
                                    this,
                                    "openInstallSettings",
                                    e,
                                )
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
                            } catch (e: Exception) {
                                NotificationScheduler.recordScheduleError(
                                    this,
                                    "openBatterySettings",
                                    e,
                                )
                                result.success(false)
                            }
                        }

                        "isIgnoringBattery" -> result.success(isIgnoringBattery())

                        "shouldAskBattery" -> {
                            val prefs = getSharedPreferences(
                                "mishkat_flags",
                                Context.MODE_PRIVATE,
                            )
                            val asked = prefs.getBoolean("battery_asked", false)
                            result.success(!asked && !isIgnoringBattery())
                        }

                        "markBatteryAsked" -> {
                            getSharedPreferences("mishkat_flags", Context.MODE_PRIVATE)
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
                            } catch (e: Exception) {
                                NotificationScheduler.recordScheduleError(
                                    this,
                                    "requestIgnoreBattery",
                                    e,
                                )
                                try {
                                    startActivity(
                                        Intent(
                                            Settings.ACTION_IGNORE_BATTERY_OPTIMIZATION_SETTINGS,
                                        ),
                                    )
                                } catch (fallbackError: Exception) {
                                    NotificationScheduler.recordScheduleError(
                                        this,
                                        "requestIgnoreBattery/fallback",
                                        fallbackError,
                                    )
                                }
                                result.success(false)
                            }
                        }

                        "openAutostart" -> {
                            // شاومي/أوبو/فيفو: صفحة التشغيل التلقائي الخاصة بالشركة.
                            val mi = Intent().setComponent(
                                android.content.ComponentName(
                                    "com.miui.securitycenter",
                                    "com.miui.permcenter.autostart.AutoStartManagementActivity",
                                ),
                            )
                            try {
                                startActivity(mi)
                                result.success(true)
                            } catch (e: Exception) {
                                NotificationScheduler.recordScheduleError(
                                    this,
                                    "openAutostart",
                                    e,
                                )
                                result.success(
                                    openSettingsSafely(
                                        activity,
                                        Intent(
                                            Settings.ACTION_APPLICATION_DETAILS_SETTINGS,
                                            Uri.parse("package:$packageName"),
                                        ),
                                        "openAutostart/fallback",
                                    ),
                                )
                            }
                        }

                        else -> result.notImplemented()
                    }
                }
            }
    }

    fun onPermissionResult(
        activity: MainActivity,
        requestCode: Int,
        grantResults: IntArray,
    ) {
        if (requestCode != 1001) return
        val granted = grantResults.isNotEmpty() &&
            grantResults[0] == PackageManager.PERMISSION_GRANTED
        val enabled = granted && NotificationManagerCompat.from(activity)
            .areNotificationsEnabled()
        // كل الطلبات المنتظرة بتكمل بنفس النتيجة (ص١٢).
        val waiting = ArrayList(pendingResults)
        pendingResults.clear()
        waiting.forEach { it.success(enabled) }
    }
}