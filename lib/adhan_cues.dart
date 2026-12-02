/// جدول عبارات الأذان المنطوقة في كل تسجيل، مع توقيت كل عبارة.
///
/// نفس المنطق الموجود في `AdhanCues.kt` (الطبقة الأصلية) — النسخة هنا
/// عشان تظليل القائمة في شاشة Flutter يختار **نفس** العبارة التي يختارها
/// الأصل، فتبقى الكلمات مظبوطة مع الصوت المنطوق.
class AdhanCue {
  const AdhanCue({required this.start, required this.end, required this.text});

  /// بداية العبارة بالمللي ثانية.
  final int start;

  /// نهاية العبارة بالمللي ثانية.
  final int end;

  /// نص العبارة.
  final String text;

  @override
  String toString() => 'AdhanCue($start-$end, $text)';
}

/// أدوات اختيار العبارة الجارية من جدول التوقيتات.
class AdhanCueTable {
  const AdhanCueTable(this.cues);

  final List<AdhanCue> cues;

  /// مهلة قصيرة بعد نهاية العبارة: تبقى معروضة أثناء نقلة قصيرة.
  static const int tailMs = 900;

  /// ترتيب العبارات (مع التكرار) لعرض النص الكامل في شاشة Flutter.
  List<Map<String, dynamic>> toMaps() => cues
      .map(
        (AdhanCue c) => <String, dynamic>{
          'start': c.start,
          'end': c.end,
          'text': c.text,
        },
      )
      .toList(growable: false);

  /// فهرس العبارة الجارية عند اللحظة [positionMs]، أو `-1` إن لم يبدأ النطق.
  ///
  /// نختار **آخر** عبارة *بدأت* قبل اللحظة (مش أول واحدة في القائمة)،
  /// لأن مهلة الإظهار ممكن تخلّي نافذة العبارة السابقة تتداخل مع بداية
  /// العبارة التالية — ولقت أول واحدة هيظهر الكلام القديم متأخّر عن الصوت.
  int activeIndex(int positionMs) {
    int latest = -1;
    for (int i = 0; i < cues.length; i++) {
      if (positionMs < cues[i].start) break;
      latest = i;
    }
    if (latest < 0) return -1;
    return positionMs <= cues[latest].end + tailMs ? latest : -1;
  }

  /// العبارة الجارية عند اللحظة [positionMs]، أو `null`.
  AdhanCue? active(int positionMs) {
    final int i = activeIndex(positionMs);
    return i < 0 ? null : cues[i];
  }
}
