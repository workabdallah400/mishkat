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

    /// إكمال التشغيل الحالي (بيكمّل goAsync في AlarmReceiver).
    /// لازم يتنادى مرة واحدة دايمًا: عند الانتهاء أو الإيقاف أو
    /// استبدال التشغيل بتشغيل جديد، وإلا البث يفضل معلّق (م٧).
    @Volatile
    private var pendingComplete: (() -> Unit)? = null

    /// جيل التشغيل: callbacks قديمة (TTS خصوصًا) ما تلمسش تشغيل أحدث.
    @Volatile
    private var generation = 0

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

        lateinit var completeOnce: () -> Unit
        fun complete() {
            if (finished.compareAndSet(false, true)) {
                if (pendingComplete === completeOnce) pendingComplete = null
                handler.removeCallbacksAndMessages(null)
                abandonFocus(app)
                onDone?.invoke()
            }
        }
        completeOnce = { complete() }

        // تشغيل جديد يستبدل القديم: نوقف صوته ونكمّل إكماله مرة واحدة
        // قبل ما نسجّل إكمالنا، عشان goAsync القديم ما يعلّقش (م٧).
        generation++
        val previous = pendingComplete
        pendingComplete = completeOnce
        if (previous != null) {
            stopPlayback()
            previous.invoke()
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
                speak(app, loud, handler, ::complete)
            }
        } else {
            speak(app, loud, handler, ::complete)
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
            // ما نستخدمش MediaPlayer.create: هو بيجهّز المشغّل فورًا،
            // وتغيير AudioAttributes بعد التجهيز أندرويد بيتجاهله غالبًا،
            // فالصوت ما يطلعش على مسار المنبّه في الصامت (م٦).
            // الترتيب الصح: سمات ← مصدر ← prepare ← start.
            val afd = context.resources.openRawResourceFd(rawId) ?: return false
            val mp = MediaPlayer()
            player = mp
            try {
                mp.setAudioAttributes(attributes(loud))
                mp.setDataSource(afd.fileDescriptor, afd.startOffset, afd.length)
            } finally {
                try {
                    afd.close()
                } catch (_: Exception) {
                }
            }
            if (loud) requestFocus(context)

            mp.setOnCompletionListener {
                if (player !== it) return@setOnCompletionListener
                it.release()
                player = null
                NotificationScheduler.recordSalawatResult(
                    context,
                    "recording_done",
                    "اتشغّل التسجيل",
                )
                Log.d(TAG, "recording done")
                complete()
            }
            mp.setOnErrorListener { m, _, _ ->
                if (player !== m) return@setOnErrorListener true
                m.release()
                player = null
                NotificationScheduler.recordSalawatResult(
                    context,
                    "recording_error",
                    "خطأ في تشغيل التسجيل",
                )
                vibrate(context)
                complete()
                true
            }
            mp.prepare()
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
        handler: Handler,
        complete: () -> Unit,
    ) {
        if (speaking) {
            complete()
            return
        }
        speaking = true
        val gen = generation
        // مهلة أمان: لو المحرك علّق من غير onDone/onError، الإكمال
        // يحصل برضه وما يعلّقش goAsync (م٧).
        handler.postDelayed({
            if (gen == generation && speaking) {
                stopTts()
                complete()
            }
        }, 15_000L)
        try {
            tts?.shutdown()
            tts = TextToSpeech(context) { status ->
                // اتوقف أو اتبدّل أثناء تهيئة المحرك: الإكمال حصل خلاص
                // من stop()/التشغيل الجديد، وما نلمسش حالة أحدث.
                if (gen != generation) return@TextToSpeech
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
                        if (gen != generation) return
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
                        if (gen != generation) return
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

    /// إيقاف الصوت نفسه بس، من غير إكمال — الإكمال مسؤولية اللي نادى.
    private fun stopPlayback() {
        val mp = player
        player = null
        try {
            mp?.stop()
        } catch (_: Exception) {
        }
        try {
            mp?.release()
        } catch (_: Exception) {
        }
        stopTts()
    }

    fun stop() {
        generation++
        val pending = pendingComplete
        pendingComplete = null
        stopPlayback()
        // دايمًا نكمّل goAsync مرة واحدة حتى لو الإيقاف جه من بره
        // (مثال: بدء الأذان) — وإلا البث يفضل معلّق لمهلة النظام (م٧).
        pending?.invoke()
    }
}
