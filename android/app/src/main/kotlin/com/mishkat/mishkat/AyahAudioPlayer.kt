package com.mishkat.mishkat

import android.content.Context
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Handler
import android.os.Looper
import io.flutter.plugin.common.MethodChannel
import java.util.concurrent.atomic.AtomicBoolean
import java.util.concurrent.atomic.AtomicInteger

/// تشغيل تلاوة الآية من الملفات المخزّنة محليًا (بعد تنزيلها).
/// منقولة من MainActivity مع التقسيم — بدون أي حزمة خارجية.
object AyahAudioPlayer {
    @Volatile
    private var player: MediaPlayer? = null

    /// رقم جيل التشغيل: كل play/stop يزوّده، فأي callback قديم
    /// (تنزيل/تحضير) يعرف إنه اتلغى وما يبدأش الصوت بعد الإيقاف (م٣).
    private val generation = AtomicInteger(0)

    /// طلب التشغيل الحالي وردّه على القناة — الرد مرة واحدة بس،
    /// لأن الرد المزدوج على MethodChannel بيوقع التطبيق.
    private class PlayRequest(private val result: MethodChannel.Result) {
        private val replied = AtomicBoolean(false)

        fun reply(value: Boolean) {
            if (replied.compareAndSet(false, true)) {
                try {
                    result.success(value)
                } catch (_: Exception) {
                }
            }
        }
    }

    @Volatile
    private var currentRequest: PlayRequest? = null

    /// هل الصوت شغّال دلوقتي؟ (للمزامنة مع زر التشغيل في الواجهة)
    @Volatile
    var isPlaying: Boolean = false
        private set

    fun play(
        context: Context,
        surah: Int,
        ayah: Int,
        reciterId: String?,
        result: MethodChannel.Result,
    ) {
        stop()
        val request = PlayRequest(result)
        currentRequest = request
        val gen = generation.get()
        val reciter = reciterId ?: AyahRepository.reciter(context)
        Thread {
            val localFile = AyahRepository.downloadAyahAudio(context, reciter, surah, ayah)
            Handler(Looper.getMainLooper()).post {
                // اتوقف أو اتبدّل أثناء التنزيل: ما نبدأش صوت، ونرد مرة واحدة.
                if (gen != generation.get()) {
                    request.reply(false)
                    return@post
                }
                if (localFile == null) {
                    request.reply(false)
                    return@post
                }
                var mp: MediaPlayer? = null
                try {
                    mp = MediaPlayer()
                    // نسجّل المشغّل قبل التحضير عشان stop() يقدر يحرّره
                    // وهو لسه بيجهّز.
                    player = mp
                    mp.setAudioAttributes(
                        AudioAttributes.Builder()
                            .setUsage(AudioAttributes.USAGE_MEDIA)
                            .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                            .build(),
                    )
                    mp.setDataSource(localFile.absolutePath)
                    mp.setOnPreparedListener {
                        if (gen != generation.get() || player !== it) {
                            // إيقاف أثناء التحضير: ما يبدأش الصوت بعده.
                            releaseQuietly(it)
                            request.reply(false)
                            return@setOnPreparedListener
                        }
                        try {
                            it.start()
                            isPlaying = true
                            request.reply(true)
                        } catch (_: Exception) {
                            cleanup(it)
                            request.reply(false)
                        }
                    }
                    mp.setOnCompletionListener {
                        // بس لو هو المشغّل الحالي — مش نوقف تشغيل أحدث.
                        if (player === it) stop()
                    }
                    mp.setOnErrorListener { m, _, _ ->
                        if (player === m) cleanup(m)
                        request.reply(false)
                        true
                    }
                    mp.prepareAsync()
                } catch (_: Exception) {
                    mp?.let { if (player === it) cleanup(it) else releaseQuietly(it) }
                    request.reply(false)
                }
            }
        }.start()
    }

    private fun releaseQuietly(mp: MediaPlayer) {
        try {
            mp.setOnPreparedListener(null)
            mp.setOnCompletionListener(null)
            mp.setOnErrorListener(null)
        } catch (_: Exception) {
        }
        try {
            mp.release()
        } catch (_: Exception) {
        }
    }

    /// تنظيف المشغّل الحالي فقط (من غير لمس طلب أحدث).
    private fun cleanup(mp: MediaPlayer) {
        if (player === mp) player = null
        isPlaying = false
        releaseQuietly(mp)
    }

    fun stop() {
        // إلغاء أي تنزيل/تحضير جارٍ، وإكمال ردّه مرة واحدة بـfalse
        // عشان Future في Dart ما يفضلش معلّق.
        generation.incrementAndGet()
        val request = currentRequest
        currentRequest = null
        val mp = player
        player = null
        isPlaying = false
        if (mp != null) {
            try {
                if (mp.isPlaying) mp.stop()
            } catch (_: Exception) {
            }
            releaseQuietly(mp)
        }
        request?.reply(false)
    }
}