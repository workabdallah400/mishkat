package com.mishkat.mishkat

import android.app.Activity
import android.content.Intent
import android.graphics.Color
import android.graphics.Typeface
import android.graphics.drawable.GradientDrawable
import android.os.Build
import android.os.Bundle
import android.view.Gravity
import android.view.View
import android.view.WindowManager
import android.widget.Button
import android.widget.FrameLayout
import android.widget.LinearLayout
import android.widget.ScrollView
import android.widget.Space
import android.widget.TextView
import androidx.core.app.NotificationManagerCompat

/// هل شاشة الآية ظاهرة دلوقتي؟ الخدمة بتستخدمها كتأكيد بعد محاولة الفتح.
object AyahPresence {
    @Volatile
    var visible = false
}

/// شاشة الآية التي تظهر فوق شاشة القفل مع كل فتح للجهاز.
class AyahActivity : Activity() {    companion object {
        const val EXTRA_INDEX = "index"

        /// وضع المعاينة («جرّب آية الفتح» من الإعدادات): نفس الشكل والأزرار،
        /// لكن «تم» و«الآية التالية» ما تقدّمش تقدّم آية الفتح الحقيقي.
        const val EXTRA_PREVIEW = "preview"
        private const val INK = 0xFF05080F.toInt()
        private const val DEEP = 0xFF0E2420.toInt()
        private const val GOLD = 0xFFE8B45A.toInt()
        private const val GOLD_LIGHT = 0xFFF6D79B.toInt()
        private const val CREAM = 0xFFF6EFE2.toInt()
        private const val MUTED = 0xFF7E8A9B.toInt()
    }

    private var shownIndex: Int? = null
    private var preview = false

    override fun onCreate(savedInstanceState: Bundle?) {
        super.onCreate(savedInstanceState)
        showOverLock()
        preview = intent.getBooleanExtra(EXTRA_PREVIEW, false)
        render(intent.getIntExtra(EXTRA_INDEX, AyahRepository.currentIndex(this)))
    }

    /// لو الشاشة كانت لسه معروضة وفتح المستخدم الجهاز تاني، نعرض الآية الجديدة
    /// بدل ما نعيد نفس النص.
    override fun onNewIntent(intent: Intent?) {
        super.onNewIntent(intent)
        if (intent == null) return
        setIntent(intent)
        preview = intent.getBooleanExtra(EXTRA_PREVIEW, false)
        render(intent.getIntExtra(EXTRA_INDEX, AyahRepository.currentIndex(this)))
    }

    private fun render(index: Int) {
        val total = AyahRepository.count().coerceAtLeast(1)
        val safeIndex = ((index % total) + total) % total
        val entry = AyahRepository.at(this, safeIndex)
        shownIndex = safeIndex
        val percent = ((safeIndex + 1) * 100) / total
        android.util.Log.d(
            "MishkatAyah",
            "render index=$safeIndex ayah=${entry?.surah}:${entry?.ayah}",
        )

        val root = FrameLayout(this)
        root.background = GradientDrawable(
            GradientDrawable.Orientation.TL_BR,
            intArrayOf(DEEP, INK, INK),
        )

        val column = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(22), dp(40), dp(22), dp(26))
        }
        root.addView(
            column,
            FrameLayout.LayoutParams(
                FrameLayout.LayoutParams.MATCH_PARENT,
                FrameLayout.LayoutParams.MATCH_PARENT,
            ),
        )

        val ornament = TextView(this).apply {
            text = "﴿"
            setTextColor(GOLD)
            textSize = 32f
            gravity = Gravity.CENTER
        }
        column.addView(ornament)

        val label = TextView(this).apply {
            text = "مِشكاة · آية الفتح"
            setTextColor(GOLD_LIGHT)
            textSize = 12f
            letterSpacing = 0.12f
            gravity = Gravity.CENTER
        }
        column.addView(label)

        column.addView(Space(this), LinearLayout.LayoutParams(1, dp(16)))

        val card = LinearLayout(this).apply {
            orientation = LinearLayout.VERTICAL
            gravity = Gravity.CENTER_HORIZONTAL
            setPadding(dp(20), dp(24), dp(20), dp(20))
            background = GradientDrawable(
                GradientDrawable.Orientation.TL_BR,
                intArrayOf(0x18FFFFFF, 0x08FFFFFF),
            ).apply {
                cornerRadius = dp(26).toFloat()
                setStroke(dp(1), 0x33F6D79B)
            }
        }
        // بطاقة الآية في منطقة قابلة للتمرير بتاخد المساحة المتبقية،
        // والأزرار تحتها ثابتة — آية طويلة (الكرسي/الدين) ما تزقّش
        // الأزرار بره الشاشة (م١٣).
        val scroll = ScrollView(this).apply {
            isVerticalScrollBarEnabled = false
            isFillViewport = false
            addView(
                card,
                FrameLayout.LayoutParams(
                    FrameLayout.LayoutParams.MATCH_PARENT,
                    FrameLayout.LayoutParams.WRAP_CONTENT,
                ),
            )
        }
        column.addView(
            scroll,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                0,
                1f,
            ),
        )

        val ayah = TextView(this).apply {
            text = entry?.text ?: "﴿ وَمَا تَوْفِيقِي إِلَّا بِاللَّهِ ﴾"
            setTextColor(CREAM)
            textSize = 24f
            gravity = Gravity.CENTER
            setLineSpacing(dp(9).toFloat(), 1f)
            if (Build.VERSION.SDK_INT >= 26) {
                tooltipText = null
            }
            try {
                typeface = Typeface.createFromAsset(
                    assets,
                    "flutter_assets/assets/fonts/Amiri-Regular.ttf",
                )
            } catch (_: Exception) {
                typeface = Typeface.SERIF
            }
        }
        card.addView(
            ayah,
            LinearLayout.LayoutParams(
                LinearLayout.LayoutParams.MATCH_PARENT,
                LinearLayout.LayoutParams.WRAP_CONTENT,
            ),
        )

        card.addView(Space(this), LinearLayout.LayoutParams(1, dp(16)))

        val reference = TextView(this).apply {
            text = entry?.reference ?: "مِشكاة"
            setTextColor(GOLD)
            textSize = 13f
            gravity = Gravity.CENTER
        }
        card.addView(reference)

        card.addView(Space(this), LinearLayout.LayoutParams(1, dp(6)))

        val progressText = TextView(this).apply {
            text = "الآية ${arabicDigits(safeIndex + 1)} من ${arabicDigits(total)} · ${arabicDigits(percent)}٪"
            setTextColor(MUTED)
            textSize = 11f
            gravity = Gravity.CENTER
        }
        card.addView(progressText)

        column.addView(Space(this), LinearLayout.LayoutParams(1, dp(16)))

        val done = Button(this).apply {
            text = "تم — قرأتها"
            setTextColor(INK)
            textSize = 15f
            isAllCaps = false
            background = GradientDrawable().apply {
                cornerRadius = dp(18).toFloat()
                setColor(GOLD)
            }
            setOnClickListener {
                // في المعاينة «تم» تقفل بس من غير ما تقدّم الختمة الحقيقية.
                if (!preview) {
                    AyahRepository.advanceFromNative(this@AyahActivity, safeIndex)
                }
                finish()
            }
        }
        column.addView(done, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(54)))

        column.addView(Space(this), LinearLayout.LayoutParams(1, dp(10)))

        val row = LinearLayout(this).apply {
            orientation = LinearLayout.HORIZONTAL
            gravity = Gravity.CENTER
        }
        val nextBtn = Button(this).apply {
            text = "الآية التالية"
            setTextColor(GOLD_LIGHT)
            textSize = 13f
            isAllCaps = false
            background = GradientDrawable().apply {
                cornerRadius = dp(16).toFloat()
                setColor(0x14FFFFFF)
                setStroke(dp(1), 0x40F6D79B)
            }
            setOnClickListener {
                // في المعاينة «الآية التالية» تتنقل محليًا بس من غير تقدّم حقيقي.
                if (!preview) {
                    AyahRepository.advanceFromNative(this@AyahActivity, safeIndex)
                }
                render(safeIndex + 1)
            }
        }
        val laterBtn = Button(this).apply {
            text = "لاحقًا"
            setTextColor(MUTED)
            textSize = 13f
            isAllCaps = false
            background = GradientDrawable().apply {
                cornerRadius = dp(16).toFloat()
                setColor(0x0DFFFFFF)
                setStroke(dp(1), 0x26FFFFFF)
            }
            setOnClickListener { finish() }
        }
        row.addView(nextBtn, LinearLayout.LayoutParams(0, dp(48), 1f).apply { marginEnd = dp(8) })
        row.addView(laterBtn, LinearLayout.LayoutParams(0, dp(48), 1f))
        column.addView(row, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, LinearLayout.LayoutParams.WRAP_CONTENT))

        column.addView(Space(this), LinearLayout.LayoutParams(1, dp(10)))

        val open = Button(this).apply {
            text = "افتح في التطبيق"
            setTextColor(GOLD_LIGHT)
            textSize = 13f
            isAllCaps = false
            background = GradientDrawable().apply {
                cornerRadius = dp(16).toFloat()
                setColor(Color.TRANSPARENT)
                setStroke(dp(1), 0x30F6D79B)
            }
            setOnClickListener {
                try {
                    startActivity(
                        Intent(this@AyahActivity, MainActivity::class.java)
                            .addFlags(Intent.FLAG_ACTIVITY_NEW_TASK or Intent.FLAG_ACTIVITY_CLEAR_TOP),
                    )
                } catch (_: Exception) {
                }
                finish()
            }
        }
        column.addView(open, LinearLayout.LayoutParams(LinearLayout.LayoutParams.MATCH_PARENT, dp(48)))

        column.addView(Space(this), LinearLayout.LayoutParams(1, dp(6)))

        val hint = TextView(this).apply {
            text = if (preview) {
                "معاينة فقط — لن تُحتسب في الختمة ولن يتغيّر تقدّم آية الفتح."
            } else {
                "لن تُحسب في الختمة إلا بالضغط على «تم» أو «الآية التالية»."
            }
            setTextColor(MUTED)
            textSize = 10.5f
            gravity = Gravity.CENTER
        }
        column.addView(hint)

        setContentView(root)

        window.statusBarColor = Color.TRANSPARENT
        window.navigationBarColor = INK
        if (Build.VERSION.SDK_INT >= 30) {
            window.setDecorFitsSystemWindows(false)
        }
        window.decorView.systemUiVisibility =
            View.SYSTEM_UI_FLAG_LAYOUT_STABLE or View.SYSTEM_UI_FLAG_LAYOUT_FULLSCREEN
    }

    override fun onResume() {
        super.onResume()
        AyahPresence.visible = true
    }

    override fun onStop() {
        super.onStop()
        AyahPresence.visible = false
        // نسحب إشعار الآية بعد ما تغادر الشاشة، عشان ما يفضلش معلّق في الدرج.
        try {
            NotificationManagerCompat.from(this).cancel(AyahNotifier.NOTIFICATION_ID)
        } catch (_: Exception) {
        }
    }

    @Suppress("DEPRECATION")
    private fun showOverLock() {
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
    }

    private fun dp(value: Int): Int =
        (value * resources.displayMetrics.density).toInt()
}
