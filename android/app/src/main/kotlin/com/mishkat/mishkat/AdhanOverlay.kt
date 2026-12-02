package com.mishkat.mishkat

import android.animation.ValueAnimator
import android.content.Context
import android.graphics.Canvas
import android.graphics.Paint
import android.graphics.Path
import android.graphics.PixelFormat
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Handler
import android.os.Looper
import android.util.Log
import android.view.Gravity
import android.view.KeyEvent
import android.view.View
import android.view.WindowManager
import android.view.animation.LinearInterpolator
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.Space
import android.widget.TextView

/// شاشة الأذان المتحركة عبر WindowManager: خلفية متحركة، رسمة مسجد متوهجة،
/// كتابة كلمات الأذان تدريجيًا، وأزرار «كتم الصوت» و«إيقاف الأذان».
object AdhanOverlay {
    private const val TAG = "MishkatAdhan"
    private const val INK = 0xFF05080F.toInt()
    private const val DEEP = 0xFF0E2420.toInt()
    private const val GOLD = 0xFFE8B45A.toInt()
    private const val GOLD_LIGHT = 0xFFF6D79B.toInt()
    private const val CREAM = 0xFFF6EFE2.toInt()
    private const val MUTED = 0xFFA9B4C4.toInt()

    private val mainHandler = Handler(Looper.getMainLooper())
    private var overlayView: View? = null
    private var bgAnimator: ValueAnimator? = null
    private var phraseView: TextView? = null
    private var currentPhrase: String? = null

    fun show(context: Context, title: String) {
        val app = context.applicationContext
        mainHandler.post { showOnMain(app, title) }
    }

    fun dismiss(context: Context) {
        val app = context.applicationContext
        mainHandler.post { removeExisting(app) }
    }

    /// يعرض العبارة الجارية على الشاشة.
    ///
    /// المتابع مش من التوقيت بوقت، وبيدفع النص من `AdhanCues.cueAt()` حسب
    /// موضع التشغيل الفعلي في الصوت.
    fun setPhrase(text: String) {
        mainHandler.post {
            val view = phraseView ?: return@post
            if (currentPhrase == text) return@post
            currentPhrase = text
            view.text = text
        }
    }

    /// يمسح العبارة الجارية (لإعادة التحضير).
    fun clearPhrase() {
        setPhrase("")
    }

    private fun removeExisting(context: Context) {
        bgAnimator?.cancel()
        bgAnimator = null
        val current = overlayView ?: return
        overlayView = null
        phraseView = null
        currentPhrase = null
        try {
            val wm = context.getSystemService(Context.WINDOW_SERVICE) as? WindowManager
            wm?.removeViewImmediate(current)
        } catch (e: Exception) {
            Log.w(TAG, "remove adhan overlay failed: ${e.message}")
        }
    }

    private fun showOnMain(context: Context, title: String) {
        removeExisting(context)
        val wm = context.getSystemService(Context.WINDOW_SERVICE) as? WindowManager ?: return

        fun dp(value: Int): Int =
            (value * context.resources.displayMetrics.density).toInt()

        val root = object : FrameLayout(context) {
            override fun dispatchKeyEvent(event: KeyEvent): Boolean {
                if (event.keyCode == KeyEvent.KEYCODE_VOLUME_DOWN ||
                    event.keyCode == KeyEvent.KEYCODE_VOLUME_UP
                ) {
                    AdhanService.mute(context)
                    return true
                }
                if (event.keyCode == KeyEvent.KEYCODE_BACK && event.action == KeyEvent.ACTION_UP) {
                    AdhanService.stop(context)
                    return true
                }
                return super.dispatchKeyEvent(event)
            }
        }
        root.isFocusableInTouchMode = true
        root.background = GradientDrawable(
            GradientDrawable.Orientation.TOP_BOTTOM,
            intArrayOf(DEEP, INK, INK),
        )

        var animPhase = 0f
        val mosqueView = object : View(context) {
            private val domePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = 0x38E8B45A
                style = Paint.Style.FILL
            }
            private val strokePaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = GOLD
                style = Paint.Style.STROKE
                strokeWidth = dp(2).toFloat()
            }
            private val glowPaint = Paint(Paint.ANTI_ALIAS_FLAG)
            private val starPaint = Paint(Paint.ANTI_ALIAS_FLAG).apply {
                color = GOLD_LIGHT
            }

            override fun onDraw(canvas: Canvas) {
                super.onDraw(canvas)
                val w = width.toFloat()
                val h = height.toFloat()
                val pulse = 0.5f + 0.5f * kotlin.math.sin(animPhase * Math.PI * 2).toFloat()

                // هالة ضوئية متحركة خلف المسجد
                glowPaint.color = ((0x1A + (0x18 * pulse).toInt()) shl 24) or 0xE8B45A
                canvas.drawCircle(w * 0.5f, h * 0.44f, w * (0.28f + 0.04f * pulse), glowPaint)

                // نجوم هادئة متلألئة
                val stars = listOf(0.18f to 0.2f, 0.82f to 0.24f, 0.28f to 0.35f, 0.72f to 0.16f)
                for ((i, s) in stars.withIndex()) {
                    val a = ((0x55 + (0x88 * kotlin.math.abs(kotlin.math.sin(animPhase * Math.PI * 2 + i)))).toInt())
                    starPaint.alpha = a
                    canvas.drawCircle(w * s.first, h * s.second, dp(2).toFloat(), starPaint)
                }

                // رسمة قبة المسجد ومئذنتين
                val baseY = h * 0.82f
                val domeR = w * 0.22f
                val cx = w * 0.5f
                val path = Path().apply {
                    moveTo(cx - domeR * 1.45f, baseY)
                    lineTo(cx - domeR * 1.45f, baseY - dp(36))
                    lineTo(cx - domeR * 1.25f, baseY - dp(56))
                    lineTo(cx - domeR * 1.05f, baseY - dp(36))
                    lineTo(cx - domeR, baseY - dp(36))
                    quadTo(cx, baseY - domeR * 1.9f, cx + domeR, baseY - dp(36))
                    lineTo(cx + domeR * 1.05f, baseY - dp(36))
                    lineTo(cx + domeR * 1.25f, baseY - dp(56))
                    lineTo(cx + domeR * 1.45f, baseY - dp(36))
                    lineTo(cx + domeR * 1.45f, baseY)
                    close()
                }
                canvas.drawPath(path, domePaint)
                canvas.drawPath(path, strokePaint)

                // هلال فوق القبة
                val cresY = baseY - domeR * 1.25f - dp(10)
                canvas.drawCircle(cx, cresY, dp(7).toFloat(), strokePaint)
            }
        }

        val column = LinearLayout(context).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(24), dp(52), dp(24), dp(48))
        }
        root.addView(
            column,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT,
            ),
        )

        val titleView = TextView(context).apply {
            text = title
            setTextColor(GOLD_LIGHT)
            textSize = 18f
            gravity = Gravity.CENTER
            setTypeface(null, Typeface.BOLD)
        }
        column.addView(titleView)

        val subView = TextView(context).apply {
            text = "حيّ على الصلاة · حيّ على الفلاح"
            setTextColor(MUTED)
            textSize = 12f
            gravity = Gravity.CENTER
        }
        column.addView(subView)

        column.addView(mosqueView, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(190)))

        val phraseTextView = TextView(context).apply {
            text = ""
            setTextColor(CREAM)
            textSize = 26f
            gravity = Gravity.CENTER
            setLineSpacing(dp(8).toFloat(), 1f)
            try {
                typeface = Typeface.createFromAsset(
                    context.assets,
                    "flutter_assets/assets/fonts/Amiri-Bold.ttf",
                )
            } catch (_: Exception) {
                typeface = Typeface.SERIF
            }
        }
        column.addView(phraseTextView, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(110)))

        column.addView(Space(context), LinearLayout.LayoutParams(1, dp(18), 1f))

        val row = LinearLayout(context).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }
        val muteBtn = Button(context).apply {
            text = "كتم الصوت"
            setTextColor(GOLD_LIGHT)
            textSize = 14f
            isAllCaps = false
            background = GradientDrawable().apply {
                cornerRadius = dp(18).toFloat()
                setColor(0x1AFFFFFF)
                setStroke(dp(1), 0x4DF6D79B)
            }
            setOnClickListener {
                AdhanService.mute(context)
                text = "تم الكتم"
                isEnabled = false
            }
        }
        val stopBtn = Button(context).apply {
            text = "إيقاف الأذان"
            setTextColor(INK)
            textSize = 14f
            isAllCaps = false
            background = GradientDrawable().apply {
                cornerRadius = dp(18).toFloat()
                setColor(GOLD)
            }
            setOnClickListener { AdhanService.stop(context) }
        }
        row.addView(muteBtn, LinearLayout.LayoutParams(0, dp(54), 1f).apply { marginEnd = dp(10) })
        row.addView(stopBtn, LinearLayout.LayoutParams(0, dp(54), 1f))
        column.addView(row, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))

        bgAnimator = ValueAnimator.ofFloat(0f, 1f).apply {
            duration = 6000L
            repeatCount = ValueAnimator.INFINITE
            interpolator = LinearInterpolator()
            addUpdateListener {
                animPhase = it.animatedValue as Float
                mosqueView.invalidate()
            }
            start()
        }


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
            wm.addView(root, params)
            overlayView = root
            phraseView = phraseTextView
            root.requestFocus()
        } catch (e: Throwable) {
            Log.e(TAG, "adhan overlay failed", e)
            removeExisting(context)
        }
    }
}
