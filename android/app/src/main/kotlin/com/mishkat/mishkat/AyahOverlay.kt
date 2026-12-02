package com.mishkat.mishkat

import android.content.Context
import android.content.Intent
import android.graphics.Color
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.media.AudioAttributes
import android.media.MediaPlayer
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Space
import android.widget.TextView

/// نافذة آية الفتح العائمة (نصف شاشة في المنتصف مثل «نختم») عبر WindowManager.
/// تتضمن: استماع بصوت القارئ المختار، التفسير الميسّر، إيقاف مؤقت ساعة،
/// السابقة/التالية/لاحقًا/تم، وحماية 600ms من اللمس غير المقصود.
object AyahOverlay {
    private const val TAG = "MishkatAyah"
    private const val BACKDROP = 0xA605080F.toInt()
    private const val CARD_TOP = 0xF50E2420.toInt()
    private const val CARD_BOTTOM = 0xF5080D18.toInt()
    private const val INK = 0xFF05080F.toInt()
    private const val GOLD = 0xFFE8B45A.toInt()
    private const val GOLD_LIGHT = 0xFFF6D79B.toInt()
    private const val CREAM = 0xFFF6EFE2.toInt()
    private const val MUTED = 0xFF9AA5B4.toInt()

    private val mainHandler = Handler(Looper.getMainLooper())
    private var overlayView: View? = null
    private var audioPlayer: MediaPlayer? = null
    private var buttonsReady = false

    val isShowing: Boolean
        get() = overlayView != null

    fun show(context: Context, index: Int = AyahRepository.currentIndex(context)) {
        val app = context.applicationContext
        mainHandler.post {
            showOnMain(app, index)
        }
    }

    fun dismiss(context: Context) {
        val app = context.applicationContext
        mainHandler.post {
            removeExisting(app)
        }
    }

    private fun stopAudio() {
        try {
            audioPlayer?.stop()
        } catch (_: Exception) {
        }
        try {
            audioPlayer?.release()
        } catch (_: Exception) {
        }
        audioPlayer = null
    }

    private fun removeExisting(context: Context) {
        stopAudio()
        buttonsReady = false
        val current = overlayView ?: return
        overlayView = null
        try {
            val wm = context.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
            wm?.removeViewImmediate(current)
        } catch (e: Exception) {
            Log.w(TAG, "removeView failed: ${e.message}")
        }
    }

    private fun showOnMain(context: Context, index: Int) {
        removeExisting(context)
        val wm = context.getSystemService(Context.WINDOW_SERVICE) as? WindowManager ?: return
        val total = AyahRepository.count().coerceAtLeast(1)
        val safeIndex = ((index % total) + total) % total
        val entry = AyahRepository.at(context, safeIndex)
        val percent = ((safeIndex + 1) * 100) / total
        val surahNum = entry?.surah ?: 1
        val ayahNum = entry?.ayah ?: 1

        fun dp(value: Int): Int =
            (value * context.resources.displayMetrics.density).toInt()

        val root = object : FrameLayout(context) {
            override fun dispatchKeyEvent(event: KeyEvent): Boolean {
                if (event.keyCode == KeyEvent.KEYCODE_BACK && event.action == KeyEvent.ACTION_UP) {
                    removeExisting(context)
                    return true
                }
                return super.dispatchKeyEvent(event)
            }
        }
        root.isFocusableInTouchMode = true
        root.setBackgroundColor(BACKDROP)
        root.setOnClickListener {
            if (buttonsReady) removeExisting(context)
        }

        val card = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(18), dp(18), dp(18), dp(18))
            isClickable = true
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(CARD_TOP, CARD_BOTTOM),
            ).apply {
                cornerRadius = dp(26).toFloat()
                setStroke(dp(1), 0x4DF6D79B)
            }
        }

        val cardParams = FrameLayout.LayoutParams(
            FrameLayout.LayoutParams.MATCH_PARENT,
            FrameLayout.LayoutParams.WRAP_CONTENT,
            Gravity.CENTER,
        ).apply {
            leftMargin = dp(18)
            rightMargin = dp(18)
            topMargin = dp(24)
            bottomMargin = dp(24)
        }
        root.addView(card, cardParams)

        // شريط علوي: اسم التطبيق + التقدم + زر الإغلاق / إيقاف ساعة
        val topBar = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER_VERTICAL
        }
        val titleView = TextView(context).apply {
            text = "مِشكاة · ${entry?.reference ?: ""}"
            setTextColor(GOLD_LIGHT)
            textSize = 12f
        }
        val snoozeBtn = TextView(context).apply {
            text = "إيقاف ساعة"
            setTextColor(MUTED)
            textSize = 11f
            setPadding(dp(10), dp(5), dp(10), dp(5))
            background = GradientDrawable().apply {
                cornerRadius = dp(12).toFloat()
                setColor(0x14FFFFFF)
            }
            setOnClickListener {
                AyahRepository.snoozeMinutes(context, 60)
                removeExisting(context)
            }
        }
        topBar.addView(titleView, LinearLayout.LayoutParams(0, LinearLayout.LayoutParams.WRAP_CONTENT, 1f))
        topBar.addView(snoozeBtn)
        card.addView(topBar, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))

        card.addView(Space(context), LinearLayout.LayoutParams(1, dp(12)))

        // نص الآية + التفسير القابل للتمرير للآيات الطويلة
        val scrollMaxH = (context.resources.displayMetrics.heightPixels * 0.34f).toInt()
        val scroll = ScrollView(context)
        val textCol = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
        }
        val ayahView = TextView(context).apply {
            text = entry?.text ?: "﴿ وَمَا تَوْفِيقِي إِلَّا بِاللَّهِ ﴾"
            setTextColor(CREAM)
            textSize = 22f
            gravity = Gravity.CENTER
            setLineSpacing(dp(8).toFloat(), 1f)
            try {
                typeface = Typeface.createFromAsset(
                    context.assets,
                    "flutter_assets/assets/fonts/Amiri-Regular.ttf",
                )
            } catch (_: Exception) {
                typeface = Typeface.SERIF
            }
        }
        textCol.addView(ayahView)

        val tafsirView = TextView(context).apply {
            visibility = View.GONE
            setTextColor(MUTED)
            textSize = 13f
            gravity = Gravity.CENTER
            setLineSpacing(dp(4).toFloat(), 1f)
            setPadding(dp(8), dp(10), dp(8), dp(4))
        }
        textCol.addView(tafsirView)
        scroll.addView(textCol)
        card.addView(scroll, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT).apply {
            height = LinearLayout.LayoutParams.WRAP_CONTENT
        })
        scroll.post {
            if (scroll.height > scrollMaxH) {
                scroll.layoutParams = (scroll.layoutParams).apply { height = scrollMaxH }
            }
        }

        card.addView(Space(context), LinearLayout.LayoutParams(1, dp(8)))

        val progView = TextView(context).apply {
            text = "الآية ${arabicDigits(safeIndex + 1)} من ${arabicDigits(total)} · ${arabicDigits(percent)}٪"
            setTextColor(MUTED)
            textSize = 10.5f
            gravity = Gravity.CENTER
        }
        card.addView(progView)

        card.addView(Space(context), LinearLayout.LayoutParams(1, dp(12)))

        // صف أدوات سريعة: استماع + التفسير + افتح في التطبيق
        val toolsRow = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }
        var isPlaying = false
        val listenBtn = Button(context).apply {
            text = "استماع"
            setTextColor(GOLD_LIGHT)
            textSize = 12f
            isAllCaps = false
            background = GradientDrawable().apply {
                cornerRadius = dp(14).toFloat()
                setColor(0x14FFFFFF)
                setStroke(dp(1), 0x33F6D79B)
            }
            setOnClickListener {
                if (isPlaying) {
                    stopAudio()
                    isPlaying = false
                    text = "استماع"
                    return@setOnClickListener
                }
                isPlaying = true
                text = "جارٍ التشغيل..."
                val reciter = AyahRepository.reciter(context)
                stopAudio()
                Thread {
                    val file = AyahRepository.downloadAyahAudio(context, reciter, surahNum, ayahNum)
                    mainHandler.post {
                        if (overlayView !== root) return@post
                        if (file == null) {
                            isPlaying = false
                            text = "غير محمّلة أوفلاين"
                            return@post
                        }
                        try {
                            val mp = MediaPlayer().apply {
                                setAudioAttributes(
                                    AudioAttributes.Builder()
                                        .setUsage(AudioAttributes.USAGE_MEDIA)
                                        .setContentType(AudioAttributes.CONTENT_TYPE_SPEECH)
                                        .build(),
                                )
                                setDataSource(file.absolutePath)
                                setOnPreparedListener {
                                    if (overlayView === root) {
                                        it.start()
                                        mainHandler.post { text = "إيقاف" }
                                    } else {
                                        stopAudio()
                                    }
                                }
                                setOnCompletionListener {
                                    stopAudio()
                                    isPlaying = false
                                    mainHandler.post { if (overlayView === root) text = "استماع" }
                                }
                                setOnErrorListener { _, _, _ ->
                                    stopAudio()
                                    isPlaying = false
                                    mainHandler.post { if (overlayView === root) text = "استماع" }
                                    true
                                }
                                prepareAsync()
                            }
                            audioPlayer = mp
                        } catch (_: Exception) {
                            stopAudio()
                            isPlaying = false
                            text = "استماع"
                        }
                    }
                }.start()
            }
        }
        val tafsirBtn = Button(context).apply {
            text = "التفسير"
            setTextColor(GOLD_LIGHT)
            textSize = 12f
            isAllCaps = false
            background = GradientDrawable().apply {
                cornerRadius = dp(14).toFloat()
                setColor(0x14FFFFFF)
                setStroke(dp(1), 0x33F6D79B)
            }
            setOnClickListener {
                if (tafsirView.visibility == View.VISIBLE) {
                    tafsirView.visibility = View.GONE
                    return@setOnClickListener
                }
                tafsirView.visibility = View.VISIBLE
                tafsirView.text = "جاري تحميل التفسير..."
                Thread {
                    val t = AyahRepository.fetchTafsir(context, surahNum, ayahNum)
                    mainHandler.post {
                        if (overlayView === root) {
                            tafsirView.text = t ?: "التفسير غير متاح لهذه الآية."
                        }
                    }
                }.start()
            }
        }
        val openBtn = Button(context).apply {
            text = "التطبيق"
            setTextColor(GOLD_LIGHT)
            textSize = 12f
            isAllCaps = false
            background = GradientDrawable().apply {
                cornerRadius = dp(14).toFloat()
                setColor(0x14FFFFFF)
                setStroke(dp(1), 0x33F6D79B)
            }
            setOnClickListener {
                removeExisting(context)
                try {
                    context.startActivity(
                        Intent(context, MainActivity::class.java)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
                    )
                } catch (_: Exception) {
                }
            }
        }
        toolsRow.addView(listenBtn, LinearLayout.LayoutParams(0, dp(42), 1f).apply { marginEnd = dp(6) })
        toolsRow.addView(tafsirBtn, LinearLayout.LayoutParams(0, dp(42), 1f).apply { marginEnd = dp(6) })
        toolsRow.addView(openBtn, LinearLayout.LayoutParams(0, dp(42), 1f))
        card.addView(toolsRow, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))

        card.addView(Space(context), LinearLayout.LayoutParams(1, dp(10)))

        // الزر الرئيسي: تم — قرأتها
        val done = Button(context).apply {
            text = "تم — قرأتها"
            setTextColor(INK)
            textSize = 15f
            isAllCaps = false
            background = GradientDrawable().apply {
                cornerRadius = dp(16).toFloat()
                setColor(GOLD)
            }
            setOnClickListener {
                AyahRepository.advanceFromNative(context, safeIndex)
                removeExisting(context)
            }
        }
        card.addView(done, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(50)))

        card.addView(Space(context), LinearLayout.LayoutParams(1, dp(8)))

        // صف التنقل: السابقة | التالية | لاحقًا
        val row = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }
        val prevBtn = Button(context).apply {
            text = "السابقة"
            setTextColor(GOLD_LIGHT)
            textSize = 13f
            isAllCaps = false
            background = GradientDrawable().apply {
                cornerRadius = dp(14).toFloat()
                setColor(0x14FFFFFF)
                setStroke(dp(1), 0x40F6D79B)
            }
            setOnClickListener {
                AyahRepository.retreatFromNative(context, safeIndex)
                showOnMain(context, safeIndex - 1)
            }
        }
        val nextBtn = Button(context).apply {
            text = "التالية"
            setTextColor(GOLD_LIGHT)
            textSize = 13f
            isAllCaps = false
            background = GradientDrawable().apply {
                cornerRadius = dp(14).toFloat()
                setColor(0x14FFFFFF)
                setStroke(dp(1), 0x40F6D79B)
            }
            setOnClickListener {
                AyahRepository.advanceFromNative(context, safeIndex)
                showOnMain(context, safeIndex + 1)
            }
        }
        val laterBtn = Button(context).apply {
            text = "لاحقًا"
            setTextColor(MUTED)
            textSize = 13f
            isAllCaps = false
            background = GradientDrawable().apply {
                cornerRadius = dp(14).toFloat()
                setColor(0x0DFFFFFF)
                setStroke(dp(1), 0x26FFFFFF)
            }
            setOnClickListener { removeExisting(context) }
        }
        row.addView(prevBtn, LinearLayout.LayoutParams(0, dp(46), 1f).apply { marginEnd = dp(6) })
        row.addView(nextBtn, LinearLayout.LayoutParams(0, dp(46), 1f).apply { marginEnd = dp(6) })
        row.addView(laterBtn, LinearLayout.LayoutParams(0, dp(46), 1f))
        card.addView(row, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))

        val type = if (Build.VERSION.SDK_INT >= 26) {
            WindowManager.LayoutParams.TYPE_APPLICATION_OVERLAY
        } else {
            @Suppress("DEPRECATION")
            WindowManager.LayoutParams.TYPE_PHONE
        }
        @Suppress("DEPRECATION")
        val flags = WindowManager.LayoutParams.FLAG_LAYOUT_IN_SCREEN or
            WindowManager.LayoutParams.FLAG_LAYOUT_NO_LIMITS or
            WindowManager.LayoutParams.FLAG_KEEP_SCREEN_ON

        val params = WindowManager.LayoutParams(
            WindowManager.LayoutParams.MATCH_PARENT,
            WindowManager.LayoutParams.MATCH_PARENT,
            type,
            flags,
            PixelFormat.TRANSLUCENT,
        ).apply {
            gravity = Gravity.CENTER
        }

        try {
            val buttons = listOf(done, prevBtn, nextBtn, laterBtn, listenBtn, tafsirBtn, openBtn, snoozeBtn)
            for (b in buttons) b.isEnabled = false
            buttonsReady = false
            root.alpha = 0f
            wm.addView(root, params)
            overlayView = root
            root.requestFocus()
            root.animate().alpha(1f).setDuration(200L).start()
            mainHandler.postDelayed({
                if (overlayView === root) {
                    buttonsReady = true
                    for (b in buttons) b.isEnabled = true
                }
            }, 600L)
            Log.d(TAG, "half-screen overlay shown index=$safeIndex")
        } catch (e: Throwable) {
            Log.e(TAG, "overlay addView failed, falling back", e)
            overlayView = null
            AyahNotifier.show(context, safeIndex)
        }
    }
}
