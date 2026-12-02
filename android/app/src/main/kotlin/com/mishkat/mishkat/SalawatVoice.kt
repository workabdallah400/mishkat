package com.mishkat.mishkat

import android.content.Context
import android.media.AudioAttributes
import android.media.AudioFocusRequest
import android.media.AudioManager
import android.media.MediaPlayer
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.os.VibrationEffect
import android.os.Vibrator
import android.speech.tts.TextToSpeech
import android.speech.tts.UtteranceProgressListener
import android.util.Log
import java.util.Locale
import java.util.concurrent.atomic.AtomicBoolean

/// صوت تذكير الصلاة على النبي.
///
/// لو المستخدم أضاف تسجيلًا في `res/raw/salawat` (mp3/ogg) يتشغّل هو؛
/// وإلا نستخدم محرّك النطق العربي الموجود على الجهاز كبديل.
///
/// الوضع الافتراضي: `USAGE_ALARM` عشان الصوت يسمّع حتى لو الجهاز صامت.
/// لو المستخدم قفل «صوّت حتى في الوضع الصامت» نرجع لمسار الإشعارات + اهتزاز.
object SalawatVoice {
    private const val TAG = "MishkatSalawat"
    private const val PREFS = "mishkat_salawat"
    private const val KEY_NEXT = "voice_next"
    private const val KEY_VOICE_MODE = "voice_mode"
    private var player: MediaPlayer? = null
    private var tts: TextToSpeech? = null
    private var speaking = false

    // Any? بدل AudioFocusRequest عشان تحميل الكلاس ما يفشلش على أندرويد أقدم من ٢٦.
    private var focusRequest: Any? = null

    /// التسجيلات الثلاثة المضمّنة في `res/raw` — مراجع ثابتة عشان R8
    /// وضغط الموارد ما يشيلهمش (الوصول بالاسم فقط بيخليهم يتشالوا).
    private fun voiceIds(): List<Int> = listOf(
        R.raw.salawat1,
        R.raw.salawat2,
        R.raw.salawat3,
    )

    fun voiceMode(context: Context): String =
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .getString(KEY_VOICE_MODE, "rotate") ?: "rotate"

    fun setVoiceMode(context: Context, mode: String) {
        val safe = if (mode in listOf("rotate", "1", "2", "3")) mode else "rotate"
        context.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            .edit().putString(KEY_VOICE_MODE, safe).apply()
    }

    private fun attributes(loud: Boolean): AudioAttributes =
        AudioAttributes.Builder()
            .setUsage(
                if (loud) {
                    AudioAttributes.USAGE_ALARM
                } else {
                    AudioAttributes.USAGE_NOTIFICATION_EVENT
                },
            )
            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
            .build()

    fun play(
        context: Context,
        forceLoud: Boolean = false,
        alsoVibrate: Boolean = false,
        onDone: (() -> Unit)? = null,
    ) {
        val app = context.applicationContext
        val finished = AtomicBoolean(false)
        val handler = Handler(Looper.getMainLooper())
        val loud = forceLoud || NotificationScheduler.isSalawatLoud(app)

        fun complete() {
            if (finished.compareAndSet(false, true)) {
                handler.removeCallbacksAndMessages(null)
                abandonFocus(app)
                onDone?.invoke()
            }
        }

        if (!loud || alsoVibrate) {
            vibrate(app)
        }

        // لا نشغّل صوت التذكير أثناء مكالمة هاتفية أو رنين.
        val am = app.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
        val mode = am?.mode ?: AudioManager.MODE_NORMAL
        if (!forceLoud &&
            (mode == AudioManager.MODE_IN_CALL ||
                mode == AudioManager.MODE_IN_COMMUNICATION ||
                mode == AudioManager.MODE_RINGTONE)
        ) {
            NotificationScheduler.recordSalawatResult(
                app,
                "in_call",
                "مكالمة جارية — وصل الإشعار بدون صوت",
            )
            complete()
            return
        }

        val ids = voiceIds()
        if (ids.isNotEmpty()) {
            val prefs = app.getSharedPreferences(PREFS, Context.MODE_PRIVATE)
            val vMode = prefs.getString(KEY_VOICE_MODE, "rotate") ?: "rotate"
            val index = when (vMode) {
                "1" -> 0
                "2" -> 1
                "3" -> 2
                else -> {
                    val next = prefs.getInt(KEY_NEXT, 0)
                    val idx = ((next % ids.size) + ids.size) % ids.size
                    prefs.edit().putInt(KEY_NEXT, (idx + 1) % ids.size).apply()
                    idx
                }
            }
            Log.d(TAG, "voice ${index + 1}/${ids.size} mode=$vMode loud=$loud")
            val started = playRecording(app, ids[index], loud, handler, ::complete)
            if (!started) {
                NotificationScheduler.recordSalawatResult(
                    app,
                    "fallback_tts",
                    "تشغيل التسجيل فشل — بنجرب النطق",
                )
                speak(app, loud, ::complete)
            }
        } else {
            speak(app, loud, ::complete)
        }
    }

    private fun playRecording(
        context: Context,
        rawId: Int,
        loud: Boolean,
        handler: Handler,
        complete: () -> Unit,
    ): Boolean {
        return try {
            player?.release()
            player = null
            val mp = MediaPlayer.create(context, rawId) ?: return false
            player = mp
            mp.setAudioAttributes(attributes(loud))
            if (loud) requestFocus(context)

            mp.setOnCompletionListener {
                it.release()
                if (player === it) player = null
                NotificationScheduler.recordSalawatResult(
                    context,
                    "recording_done",
                    "اتشغّل التسجيل",
                )
                Log.d(TAG, "recording done")
                complete()
            }
            mp.setOnErrorListener { m, _, _ ->
                m.release()
                if (player === m) player = null
                NotificationScheduler.recordSalawatResult(
                    context,
                    "recording_error",
                    "خطأ في تشغيل التسجيل",
                )
                vibrate(context)
                complete()
                true
            }
            mp.start()
            NotificationScheduler.recordSalawatResult(
                context,
                "recording",
                "بيتشغّل التسجيل",
            )

            // السقف = مدة التسجيل + ٣ ثوانٍ، وبحد أدنى ٨ ثوانٍ.
            val cap = try {
                maxOf(8_000L, mp.duration.toLong() + 3_000L)
            } catch (_: Exception) {
                8_000L
            }
            handler.postDelayed({
                if (player === mp) {
                    try {
                        mp.stop()
                    } catch (_: Exception) {
                    }
                    try {
                        mp.release()
                    } catch (_: Exception) {
                    }
                    player = null
                    NotificationScheduler.recordSalawatResult(
                        context,
                        "recording_timeout",
                        "انتهت مدة الأمان",
                    )
                    complete()
                }
            }, cap)
            true
        } catch (e: Exception) {
            Log.e(TAG, "recording failed", e)
            try {
                player?.release()
            } catch (_: Exception) {
            }
            player = null
            false
        }
    }

    private fun speak(
        context: Context,
        loud: Boolean,
        complete: () -> Unit,
    ) {
        if (speaking) {
            complete()
            return
        }
        speaking = true
        try {
            tts?.shutdown()
            tts = TextToSpeech(context) { status ->
                if (status != TextToSpeech.SUCCESS) {
                    Log.w(TAG, "tts init failed: $status")
                    fail(context, "tts_init", "محرك النطق مش متاح")
                    complete()
                    return@TextToSpeech
                }
                val engine = tts
                if (engine == null) {
                    fail(context, "tts_null", "محرك النطق اختفى")
                    complete()
                    return@TextToSpeech
                }
                val arabic = Locale("ar")
                val availability = engine.isLanguageAvailable(arabic)
                Log.d(TAG, "tts arabic availability=$availability")
                if (availability == TextToSpeech.LANG_MISSING_DATA ||
                    availability == TextToSpeech.LANG_NOT_SUPPORTED
                ) {
                    fail(context, "tts_language", "اللغة العربية مش متاحة في النطق")
                    complete()
                    return@TextToSpeech
                }
                engine.language = arabic
                engine.setAudioAttributes(attributes(loud))
                engine.setSpeechRate(0.92f)
                engine.setPitch(1.0f)
                engine.setOnUtteranceProgressListener(object : UtteranceProgressListener() {
                    override fun onStart(utteranceId: String?) {}

                    override fun onDone(utteranceId: String?) {
                        NotificationScheduler.recordSalawatResult(
                            context,
                            "tts_done",
                            "اتنطق التذكير",
                        )
                        stopTts()
                        complete()
                    }

                    @Deprecated("Deprecated in Java")
                    override fun onError(utteranceId: String?) {
                        NotificationScheduler.recordSalawatResult(
                            context,
                            "tts_error",
                            "خطأ في النطق",
                        )
                        vibrate(context)
                        stopTts()
                        complete()
                    }
                })
                val queued = engine.speak(
                    "اللهم صلِّ على محمد وعلى آل محمد",
                    TextToSpeech.QUEUE_FLUSH,
                    null,
                    "mishkat-salawat",
                )
                if (queued != TextToSpeech.SUCCESS) {
                    fail(context, "tts_queue", "محرك النطق رفض التشغيل")
                    complete()
                } else {
                    NotificationScheduler.recordSalawatResult(
                        context,
                        "tts",
                        "بيتنطق التذكير",
                    )
                }
            }
        } catch (e: Exception) {
            Log.e(TAG, "tts failed", e)
            fail(context, "tts_exception", "استثناء في النطق")
            complete()
        }
    }

    private fun fail(context: Context, status: String, reason: String) {
        NotificationScheduler.recordSalawatResult(context, status, reason)
        vibrate(context)
        stopTts()
    }

    private fun requestFocus(context: Context) {
        try {
            val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                ?: return
            if (Build.VERSION.SDK_INT >= 26) {
                val req = AudioFocusRequest.Builder(AudioManager.AUDIOFOCUS_GAIN_TRANSIENT)
                    .setAudioAttributes(attributes(true))
                    .setWillPauseWhenDucked(false)
                    .build()
                focusRequest = req
                am.requestAudioFocus(req)
            } else {
                @Suppress("DEPRECATION")
                am.requestAudioFocus(
                    null,
                    AudioManager.STREAM_ALARM,
                    AudioManager.AUDIOFOCUS_GAIN_TRANSIENT,
                )
            }
        } catch (_: Exception) {
        }
    }

    private fun abandonFocus(context: Context) {
        try {
            val am = context.getSystemService(Context.AUDIO_SERVICE) as? AudioManager
                ?: return
            if (Build.VERSION.SDK_INT >= 26) {
                (focusRequest as? AudioFocusRequest)?.let {
                    am.abandonAudioFocusRequest(it)
                }
                focusRequest = null
            } else {
                @Suppress("DEPRECATION")
                am.abandonAudioFocus(null)
            }
        } catch (_: Exception) {
        }
    }

    private fun vibrate(context: Context) {
        try {
            val v = context.getSystemService(Context.VIBRATOR_SERVICE) as? Vibrator
                ?: return
            val pattern = longArrayOf(0, 220, 120, 220)
            if (Build.VERSION.SDK_INT >= 26) {
                v.vibrate(VibrationEffect.createWaveform(pattern, -1))
            } else {
                @Suppress("DEPRECATION")
                v.vibrate(pattern, -1)
            }
        } catch (_: Exception) {
        }
    }

    private fun stopTts() {
        try {
            tts?.stop()
            tts?.shutdown()
        } catch (_: Exception) {
        } finally {
            tts = null
            speaking = false
        }
    }

    fun stop() {
        try {
            player?.stop()
            player?.release()
        } catch (_: Exception) {
        } finally {
            player = null
            stopTts()
        }
    }
}
