package com.mishkat.mishkat

/// كلمات الأذان مربوطة *بدقّة* بلحظة نطقها في كل تسجيل.
///
/// التوقيت مستخرَج آليًا من التسجيلات المرفقة:
///   - حدود الصمت: `ffmpeg silencedetect` (عتبة diferentes لكل تسجيل).
///   - طوابع الكلمات: Whisper (medium) على كل مقطع على حدة.
///   - الربط بالترتيبCanonical للأذان عبر dynamic programming.
///
/// كل صوت له جدولّه لأن الإيقاع والمدة مختلفان من تسجيل لآخر.
/// الخدمة تقرأ `MediaPlayer.currentPosition` وتسأل `cueAt(position)`،
/// فالنص الظاهر على الشاشة يتزامن مع الكلام المنطوق فعليًا.
object AdhanCues {

    /// عبارة واحدة من الأذان مع نافذتها الزمنية داخل التسجيل (بالملي ثانية).
    data class Cue(val startMs: Int, val endMs: Int, val text: String)

    /// مهلة قصيرة بعد نهاية العبارة: تبقى العبارة معروضة أثناء نقلة قصيرة.
    private const val TAIL_MS = 900

    private const val AKBAR = "اللَّهُ أَكْبَرُ"
    private const val SHALLAH = "أَشْهَدُ أَنْ لَا إِلَٰهَ إِلَّا اللَّهُ"
    private const val SHMUHAMMAD = "أَشْهَدُ أَنَّ مُحَمَّدًا رَسُولُ اللَّهِ"
    private const val HAYY_SALAH = "حَيَّ عَلَى الصَّلَاةِ"
    private const val HAYY_FALAH = "حَيَّ عَلَى الْفَلَاحِ"
    private const val LA_ILAHA = "لَا إِلَٰهَ إِلَّا اللَّهُ"

    /// جدول التوقيت لكل صوت: معرّف الصوت -> قائمة العبارات بنوافذها.
    private val tables: Map<String, List<Cue>> = mapOf(
        // عبد الناصر حرك — ٢١٦٫١٤ ثانية
        "harak" to listOf(
            Cue(1590, 6800, AKBAR),
            Cue(6800, 14650, AKBAR),
            Cue(18530, 23860, AKBAR),
            Cue(23860, 31990, AKBAR),
            Cue(37210, 50120, SHALLAH),
            Cue(54210, 68260, SHALLAH),
            Cue(72720, 84460, SHMUHAMMAD),
            Cue(88550, 102150, SHMUHAMMAD),
            Cue(107190, 117790, HAYY_SALAH),
            Cue(122490, 145880, HAYY_SALAH),
            Cue(150430, 160180, HAYY_FALAH),
            Cue(164900, 186510, HAYY_FALAH),
            Cue(189520, 194490, AKBAR),
            Cue(194490, 202320, AKBAR),
            Cue(203730, 215130, LA_ILAHA),
        ),
        // فؤاد عدن — ١٢٦٫٢٠ ثانية
        "fouad" to listOf(
            Cue(1930, 6300, AKBAR),
            Cue(6300, 12100, AKBAR),
            Cue(13540, 23450, SHALLAH),
            Cue(24860, 34430, SHALLAH),
            Cue(35620, 45080, SHMUHAMMAD),
            Cue(46320, 56520, SHMUHAMMAD),
            Cue(58750, 67090, HAYY_SALAH),
            Cue(67570, 80240, HAYY_SALAH),
            Cue(82750, 90250, HAYY_FALAH),
            Cue(92210, 102160, HAYY_FALAH),
            Cue(104180, 108160, AKBAR),
            Cue(108160, 113670, AKBAR),
            Cue(114830, 124670, LA_ILAHA),
        ),
        // التسجيل الأصلي الهادئ — ١٥٤٫٠٢ ثانية
        "calm" to listOf(
            Cue(890, 9200, AKBAR),
            Cue(9200, 16160, AKBAR),
            Cue(18010, 22860, AKBAR),
            Cue(22860, 30710, AKBAR),
            Cue(31750, 42680, SHALLAH),
            Cue(43740, 57360, SHALLAH),
            Cue(58600, 68920, SHMUHAMMAD),
            Cue(69980, 81510, SHMUHAMMAD),
            Cue(82780, 90870, HAYY_SALAH),
            Cue(91940, 101470, HAYY_SALAH),
            Cue(102400, 111580, HAYY_FALAH),
            Cue(112590, 122530, HAYY_FALAH),
            Cue(123390, 130640, AKBAR),
            Cue(130640, 137760, AKBAR),
            Cue(138380, 152650, LA_ILAHA),
        ),
    )

    /// جدول الصوت المطلوب، وإلا الجدول الافتراضي.
    fun of(voiceId: String): List<Cue> =
        tables[voiceId] ?: tables.getValue(AdhanVoices.DEFAULT)

    /// آخر قيمة زمنية في الجدول (نهاية الصوت تقريبًا).
    fun durationMs(voiceId: String): Int = of(voiceId).maxOfOrNull { it.endMs } ?: 0

    /// العبارة الجارية عند اللحظة [positionMs]، أو `null` إن لم يبدأ النطق بعد.
    ///
    /// النافذة ممتدّة قليلًا بعد نهاية العبارة حتى لا تختفي العبارة في
    /// فجوة الصمت القصيرة بين عبارتين.
    ///
    /// **نختار آخر عبارة *بدأت* قبل اللحظة دي** (مش أول عبارة طالقة)،
    /// لأن مهلة الإظهار ممكن تخلّي نافذة العبارة السابقة تتداخل مع بداية
    /// العبارة التالية — ولو رجعنا للأولى هيظهر الكلام القديم
    /// متأخّر عن الصوت.
    fun cueAt(voiceId: String, positionMs: Int): Cue? {
        val cues = of(voiceId)
        var latest: Cue? = null
        for (c in cues) {
            if (positionMs < c.startMs) break
            latest = c
        }
        val cue = latest ?: return null
        return if (positionMs <= cue.endMs + TAIL_MS) cue else null
    }

    /// ترتيب العبارات (مع التكرار) لعرض النص الكامل في شاشة Flutter.
    fun asMap(voiceId: String): List<Map<String, Any>> =
        of(voiceId).map {
            mapOf(
                "start" to it.startMs,
                "end" to it.endMs,
                "text" to it.text,
            )
        }

    /// النص الكامل للأذان لهذا الصوت (كل عبارة مرة واحدة بالترتيب).
    fun transcript(voiceId: String): List<String> =
        of(voiceId).map { it.text }.distinct()
}
