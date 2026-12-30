import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../adhan_cues.dart';
import '../notifications.dart';
import '../theme.dart';
import '../widgets/aurora.dart';
import '../widgets/glass.dart';

/// شاشة الأذان — تُفتح تلقائياً عند بدء الأذان (FullScreenIntent أو فتح مباشر
/// من AdhanService لو إذن «العرض فوق التطبيقات الأخرى» ممنوح).
///
/// فيها ٣ أشكال يختار منها المستخدم من «شاشة الأذان» في إعدادات الصلاة:
///   • `mosque` — مسجد ونجوم (خلفية ليلية بقبة المسجد)
///   • `sakinah` — سكينة (زجاجي شفاف مع كل كلمات الأذان)
///   • `noor` — نور ذهبي (حلقة ذهبية متوهجة حول الكلمة)
///
/// الشاشة تقرأ الحالة الحيّة من الواجهة الأصلية عبر `NotificationService.adhanState()`
/// ١٠ مرات في الثانية، فتقلب الكلمة مع الصوت المنطوق فعليًا: العبارة الجارية
/// بتتغيّر في نفس اللحظة اللي بتنطق فيها، والقائمة تحت بتظلل الجارية.
class AdhanScreen extends StatefulWidget {
  const AdhanScreen({super.key});

  @override
  State<AdhanScreen> createState() => _AdhanScreenState();
}

class _AdhanScreenState extends State<AdhanScreen>
    with SingleTickerProviderStateMixin {
  static const Color _ink = Color(0xFF05080F);
  static const Color _deep = Color(0xFF0E2420);
  static const Color _gold = Color(0xFFE8B45A);
  static const Color _goldLight = Color(0xFFF6D79B);
  static const Color _cream = Color(0xFFF6EFE2);
  static const Color _muted = Color(0xFFA9B4C4);

  Timer? _timer;
  Timer? _closeTimer;
  late final AnimationController _glow;

  bool _playing = false;
  bool _wasPlaying = false;
  bool _audioMuted = false;
  int _positionMs = 0;
  int _durationMs = 0;
  String? _phrase;
  String _screen = 'mosque';
  AdhanCueTable _cues = const AdhanCueTable(<AdhanCue>[]);
  int _fails = 0;

  bool get _stale => _fails >= 5;

  void _markFail() {
    _fails++;
    if (_fails == 5 && mounted) setState(() {});
  }

  @override
  void initState() {
    super.initState();
    _glow = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat();
    _pull();
    _timer = Timer.periodic(const Duration(milliseconds: 100), (_) => _pull());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
    _closeTimer?.cancel();
    _closeTimer = null;
    _glow.dispose();
    // إلغاء وضع فوق القفل/إبقاء الشاشة صاحية عند إغلاق شاشة الأذان
    // (م٢) — القناة والطريقة موجودتان في MainActivity بنفس الاسم.
    unawaited(
      const MethodChannel('mishkat/navigation')
          .invokeMethod<bool>('clearLockScreen')
          .catchError((_) => false),
    );
    super.dispose();
  }

  Future<void> _pull() async {
    if (!mounted) return;
    final Map<String, dynamic> state;
    try {
      state = await NotificationService.adhanState();
    } catch (_) {
      _markFail();
      return;
    }
    if (!mounted) return;
    if (state.isEmpty) {
      _markFail();
      return;
    }
    if (_fails > 0) {
      _fails = 0;
      if (mounted) setState(() {});
    }

    final bool playing = state['playing'] == true;
    final int position = (state['positionMs'] as num?)?.toInt() ?? 0;
    final int duration = (state['durationMs'] as num?)?.toInt() ?? 0;
    final String? phrase = state['phrase'] as String?;
    final String screen = (state['screen'] as String?) ?? _screen;
    final AdhanCueTable cues = _parseCues(state['cues']);

    // أول ما الأذان يخلص (طبيعيًا): نسيب الشاشة شوية وبعدها نقفلها لوحدها.
    if (_wasPlaying && !playing) {
      _closeTimer ??= Timer(const Duration(milliseconds: 1800), () {
        if (!mounted || _playing) return;
        Navigator.of(context).maybePop();
      });
    } else if (playing) {
      _wasPlaying = true;
      _closeTimer?.cancel();
      _closeTimer = null;
    }
    if (!playing && !_wasPlaying) {
      _wasPlaying = false;
    }

    if (_playing == playing &&
        _positionMs == position &&
        _durationMs == duration &&
        _phrase == phrase &&
        _screen == screen &&
        _sameCues(_cues, cues)) {
      return;
    }
    setState(() {
      _playing = playing;
      _positionMs = position;
      _durationMs = duration;
      _phrase = phrase;
      _screen = screen;
      _cues = cues;
    });
  }

  static AdhanCueTable _parseCues(Object? raw) {
    if (raw is! List) return const AdhanCueTable(<AdhanCue>[]);
    final List<AdhanCue> out = [];
    for (final item in raw) {
      if (item is! Map) continue;
      out.add(
        AdhanCue(
          start: (item['start'] as num?)?.toInt() ?? 0,
          end: (item['end'] as num?)?.toInt() ?? 0,
          text: (item['text'] as String?) ?? '',
        ),
      );
    }
    return AdhanCueTable(out);
  }

  static bool _sameCues(AdhanCueTable a, AdhanCueTable b) {
    if (a.cues.length != b.cues.length) return false;
    for (var i = 0; i < a.cues.length; i++) {
      if (a.cues[i].start != b.cues[i].start ||
          a.cues[i].end != b.cues[i].end ||
          a.cues[i].text != b.cues[i].text) {
        return false;
      }
    }
    return true;
  }

  Future<void> _mute() async {
    if (_audioMuted) return;
    await NotificationService.muteAdhan();
    if (!mounted) return;
    setState(() => _audioMuted = true);
  }

  Future<void> _stop() async {
    await NotificationService.stopAdhan();
    if (!mounted) return;
    Navigator.of(context).maybePop();
  }

  @override
  Widget build(BuildContext context) {
    switch (_screen) {
      case 'sakinah':
        return _buildSakinah(context);
      case 'noor':
        return _buildNoor(context);
      case 'mosque':
      default:
        return _buildMosque(context);
    }
  }

  // ─────────────────────────── عناصر مشتركة ───────────────────────────

  /// نص العبارة الجارية مع حركة تلاشي/تكبير ناعمة عند التغيير.
  Widget _phraseAnimated(TextStyle style) {
    final String phrase = _phrase ?? '';
    return AnimatedSwitcher(
      duration: const Duration(milliseconds: 180),
      transitionBuilder: (child, animation) => FadeTransition(
        opacity: animation,
        child: ScaleTransition(
          scale: Tween<double>(begin: 0.96, end: 1.0).animate(animation),
          child: child,
        ),
      ),
      child: Text(
        phrase,
        key: ValueKey<String>(phrase),
        textAlign: TextAlign.center,
        style: style,
      ),
    );
  }

  int get _totalMs {
    if (_durationMs > 0) return _durationMs;
    if (_cues.cues.isEmpty) return 0;
    return _cues.cues.last.end;
  }

  Widget _progressBar(Color color, {Color? track, double height = 4}) {
    final int total = _totalMs;
    final double value = total <= 0
        ? 0.0
        : (_positionMs / total).clamp(0.0, 1.0).toDouble();
    final String minutes = (_positionMs ~/ 60000).toString();
    final String seconds = ((_positionMs % 60000) ~/ 1000).toString().padLeft(
      2,
      '0',
    );
    return Column(
      children: [
        ClipRRect(
          borderRadius: BorderRadius.circular(height),
          child: LinearProgressIndicator(
            value: value,
            minHeight: height,
            backgroundColor: track ?? color.withValues(alpha: 0.15),
            valueColor: AlwaysStoppedAnimation<Color>(color),
          ),
        ),
        const SizedBox(height: 5),
        Text(
          '$minutes:$seconds',
          style: AppText.label.copyWith(color: _muted, fontSize: 11),
        ),
      ],
    );
  }

  /// قائمة كل العبارات بالترتيب، والجارية مظللة، وبتتمرّر لوحدها للجارية.
  Widget _cueList({required Color activeColor, required Color inactiveColor}) {
    final int activeIndex = _cues.activeIndex(_positionMs);
    return _CueList(
      cues: _cues.cues,
      activeIndex: activeIndex,
      activeColor: activeColor,
      inactiveColor: inactiveColor,
    );
  }

  Widget _plainHeader({
    required Color titleColor,
    required String subtitle,
  }) {
    return Column(
      children: [
        Text(
          _playing ? 'حان وقت الصلاة' : 'انتهى الأذان',
          style: AppText.headline.copyWith(fontSize: 19, color: titleColor),
        ),
        const SizedBox(height: 2),
        Text(
          _playing ? subtitle : 'تقبّل الله',
          style: AppText.bodySoft.copyWith(fontSize: 12, color: _muted),
        ),
      ],
    );
  }

  Widget _staleBar() {
    return Padding(
      padding: const EdgeInsets.only(top: 6),
      child: Row(
        children: [
          Expanded(
            child: Text(
              'تعذّر قراءة حالة الأذان من النظام.',
              style: AppText.label.copyWith(fontSize: 11, color: _muted),
            ),
          ),
          TextButton(
            onPressed: () {
              _fails = 0;
              setState(() {});
              _pull();
            },
            child: Text(
              'إعادة المحاولة',
              style: AppText.label.copyWith(fontSize: 11, color: _goldLight),
            ),
          ),
        ],
      ),
    );
  }

  /// صف الأزرار: كتم + إيقاف (للأشكال الداكنة).
  Widget _darkButtons() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: _pillButton(
                label: _audioMuted ? 'تم الكتم' : 'كتم الصوت',
                icon: _audioMuted
                    ? Icons.volume_off_rounded
                    : Icons.volume_down_rounded,
                primary: false,
                onTap: _audioMuted ? null : _mute,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: _pillButton(
                label: 'إيقاف الأذان',
                icon: Icons.stop_circle_outlined,
                primary: true,
                onTap: _stop,
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: () => Navigator.of(context).maybePop(),
          child: Text(
            'العودة للتطبيق',
            style: AppText.label.copyWith(color: _goldLight, fontSize: 12),
          ),
        ),
      ],
    );
  }

  Widget _pillButton({
    required String label,
    required IconData icon,
    required bool primary,
    required VoidCallback? onTap,
  }) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Container(
          height: 50,
          alignment: Alignment.center,
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(18),
            color: primary
                ? _gold
                : Colors.white.withValues(alpha: 0.08),
            border: primary
                ? null
                : Border.all(color: _goldLight.withValues(alpha: 0.35)),
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Icon(icon, size: 18, color: primary ? _ink : _goldLight),
              const SizedBox(width: 6),
              Text(
                label,
                style: AppText.label.copyWith(
                  fontSize: 13,
                  color: primary ? _ink : _goldLight,
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  // ─────────────────────────── شكل ١: مسجد ونجوم ───────────────────────────

  Widget _buildMosque(BuildContext context) {
    return Scaffold(
      backgroundColor: _ink,
      body: Container(
        decoration: const BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [_deep, _ink, _ink],
            stops: [0.0, 0.5, 1.0],
          ),
        ),
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
            child: Column(
              children: [
                _plainHeader(
                  titleColor: _goldLight,
                  subtitle: 'حيّ على الصلاة · حيّ على الفلاح',
                ),
                const SizedBox(height: 4),
                Expanded(
                  child: Stack(
                    alignment: Alignment.center,
                    children: [
                      Positioned.fill(
                        child: RepaintBoundary(
                          child: CustomPaint(painter: _MosquePainter(_glow)),
                        ),
                      ),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 8),
                        child: _phraseAnimated(
                          TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 34,
                            height: 1.6,
                            fontWeight: FontWeight.w700,
                            color: _cream,
                            shadows: const [
                              Shadow(
                                color: Color(0xCC05080F),
                                blurRadius: 12,
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 4),
                _progressBar(_gold),
                if (_cues.cues.isNotEmpty) ...[
                  const SizedBox(height: 8),
                  SizedBox(
                    height: 86,
                    child: _cueList(
                      activeColor: _goldLight,
                      inactiveColor: _muted,
                    ),
                  ),
                ],
                if (_stale) _staleBar(),
                const SizedBox(height: 10),
                _darkButtons(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  // ─────────────────────────── شكل ٢: سكينة (زجاجي) ───────────────────────────

  Widget _buildSakinah(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AuroraBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(24, 20, 24, 20),
            child: Column(
              children: [
                _header(),
                const SizedBox(height: 14),
                Expanded(child: _phraseCard()),
                if (_stale) ...[const SizedBox(height: 8), _staleBar()],
                const SizedBox(height: 14),
                _buttons(),
              ],
            ),
          ),
        ),
      ),
    );
  }

  Widget _header() {
    return Column(
      children: [
        Container(
          width: 60,
          height: 60,
          decoration: BoxDecoration(
            shape: BoxShape.circle,
            color: AppColors.gold.withValues(alpha: 0.14),
            border: Border.all(
              color: AppColors.gold.withValues(alpha: 0.4),
              width: 1.5,
            ),
          ),
          child: const Icon(
            Icons.mosque_rounded,
            color: AppColors.goldLight,
            size: 28,
          ),
        ),
        const SizedBox(height: 10),
        Text(
          _playing ? 'حان وقت الصلاة' : 'انتهى الأذان',
          style: AppText.headline.copyWith(fontSize: 22),
        ),
        const SizedBox(height: 2),
        Text(
          _playing ? 'تقبّل الله' : 'صلى الله عليه وسلم',
          style: AppText.bodySoft.copyWith(
            fontSize: 14,
            color: AppColors.goldLight,
          ),
        ),
      ],
    );
  }

  /// بطاقة العبارة الجارية — نفس النص اللي بيعرضه الـ overlay الأصلي.
  Widget _phraseCard() {
    return GlassPanel(
      radius: 28,
      blur: 32,
      opacity: 0.09,
      accent: AppColors.gold,
      padding: const EdgeInsets.fromLTRB(24, 24, 24, 16),
      child: Column(
        children: [
          Expanded(
            flex: 5,
            child: Center(
              child: _phraseAnimated(
                AppText.quran.copyWith(
                  fontSize: 28,
                  height: 1.7,
                  color: _phrase == null ? AppColors.textMuted : AppColors.cream,
                ),
              ),
            ),
          ),
          if (_playing) _progressBar(AppColors.gold),
          if (_cues.cues.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(height: 1, color: AppColors.gold.withValues(alpha: 0.15)),
            const SizedBox(height: 10),
            Expanded(
              flex: 4,
              child: _cueList(
                activeColor: AppColors.goldLight,
                inactiveColor: AppColors.textMuted,
              ),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buttons() {
    return Column(
      children: [
        Row(
          children: [
            Expanded(
              child: GlassButton(
                label: _audioMuted ? 'تم الكتم' : 'كتم الصوت',
                icon: _audioMuted
                    ? Icons.volume_off_rounded
                    : Icons.volume_down_rounded,
                primary: false,
                expand: true,
                onTap: _audioMuted ? null : _mute,
              ),
            ),
            const SizedBox(width: 10),
            Expanded(
              child: GlassButton(
                label: 'إيقاف الأذان',
                icon: Icons.stop_circle_outlined,
                primary: true,
                expand: true,
                onTap: _stop,
              ),
            ),
          ],
        ),
        const SizedBox(height: 10),
        GlassButton(
          label: 'العودة للتطبيق',
          icon: Icons.arrow_back_rounded,
          expand: true,
          onTap: () => Navigator.of(context).maybePop(),
        ),
      ],
    );
  }

  // ─────────────────────────── شكل ٣: نور ذهبي ───────────────────────────

  Widget _buildNoor(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFF070604),
      body: Stack(
        children: [
          Positioned.fill(
            child: RepaintBoundary(
              child: CustomPaint(painter: _NoorPainter(_glow)),
            ),
          ),
          SafeArea(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(22, 16, 22, 16),
              child: Column(
                children: [
                  _plainHeader(
                    titleColor: _goldLight,
                    subtitle: 'نور على نور',
                  ),
                  const SizedBox(height: 4),
                  Expanded(
                    child: Center(
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 12),
                        child: _phraseAnimated(
                          TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 36,
                            height: 1.6,
                            fontWeight: FontWeight.w700,
                            color: _goldLight,
                            shadows: const [
                              Shadow(color: Color(0x66E8B45A), blurRadius: 24),
                            ],
                          ),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  _progressBar(_gold),
                  if (_cues.cues.isNotEmpty) ...[
                    const SizedBox(height: 8),
                    SizedBox(
                      height: 86,
                      child: _cueList(
                        activeColor: _goldLight,
                        inactiveColor: const Color(0xFF8C8272),
                      ),
                    ),
                  ],
                  if (_stale) _staleBar(),
                  const SizedBox(height: 10),
                  _darkButtons(),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

/// قائمة العبارات مع تمرير تلقائي للعبارة الجارية عشان تفضل ظاهرة دايمًا
/// حتى لو القائمة أطول من المساحة.
class _CueList extends StatefulWidget {
  const _CueList({
    required this.cues,
    required this.activeIndex,
    required this.activeColor,
    required this.inactiveColor,
  });

  final List<AdhanCue> cues;
  final int activeIndex;
  final Color activeColor;
  final Color inactiveColor;

  @override
  State<_CueList> createState() => _CueListState();
}

class _CueListState extends State<_CueList> {
  final ScrollController _scroll = ScrollController();

  @override
  void didUpdateWidget(covariant _CueList oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.activeIndex != widget.activeIndex) {
      WidgetsBinding.instance.addPostFrameCallback((_) => _reveal());
    }
  }

  void _reveal() {
    if (!mounted || !_scroll.hasClients) return;
    final int count = widget.cues.length;
    if (count <= 1) return;
    final double max = _scroll.position.maxScrollExtent;
    if (max <= 0) return;
    // تقدير موقع العبارة الجارية بنسبة ترتيبها في القائمة (بما إن أطوال
    // السطور مش ثابتة) — يخليها دايمًا داخل الجزء الظاهر من غير قراءة
    // ارتفاع كل سطر على حدة.
    final double fraction = widget.activeIndex / (count - 1);
    final double target = (fraction * max).clamp(0.0, max).toDouble();
    _scroll.animateTo(
      target,
      duration: const Duration(milliseconds: 260),
      curve: Curves.easeOut,
    );
  }

  @override
  void dispose() {
    _scroll.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return ListView.builder(
      controller: _scroll,
      padding: EdgeInsets.zero,
      itemCount: widget.cues.length,
      itemBuilder: (context, i) {
        final AdhanCue cue = widget.cues[i];
        final bool active = i == widget.activeIndex;
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: widget.activeColor.withValues(alpha: active ? 1 : 0.25),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  cue.text,
                  textAlign: TextAlign.right,
                  style: AppText.quran.copyWith(
                    fontSize: 13.5,
                    height: 1.55,
                    color: active ? widget.activeColor : widget.inactiveColor,
                    fontWeight: active ? FontWeight.w600 : FontWeight.w400,
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

/// خلفية «مسجد ونجوم»: هالة ذهبية نابضة، نجوم، قبة المسجد ومئذنتين وهلال.
class _MosquePainter extends CustomPainter {
  _MosquePainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final double w = size.width;
    final double h = size.height;
    final double t = animation.value; // 0..1 كل ٦ ثوانٍ
    final double pulse = 0.5 + 0.5 * math.sin(t * math.pi * 2);

    const Color gold = Color(0xFFE8B45A);
    const Color goldLight = Color(0xFFF6D79B);

    // هالة ضوئية خلف المسجد
    final Paint glow = Paint()
      ..color = Color.fromARGB((26 + (24 * pulse)).round(), 0xE8, 0xB4, 0x5A)
      ..style = PaintingStyle.fill;
    canvas.drawCircle(
      Offset(w * 0.5, h * 0.78),
      w * (0.30 + 0.04 * pulse),
      glow,
    );

    // نجوم هادئة متلألئة
    final List<Offset> stars = const [
      Offset(0.14, 0.14),
      Offset(0.84, 0.18),
      Offset(0.24, 0.34),
      Offset(0.74, 0.32),
      Offset(0.50, 0.10),
      Offset(0.10, 0.52),
      Offset(0.90, 0.48),
    ];
    final Paint star = Paint();
    for (int i = 0; i < stars.length; i++) {
      final double a =
          0.35 + 0.55 * math.sin(t * math.pi * 2 + i * 1.3).abs();
      star.color = goldLight.withValues(alpha: a);
      canvas.drawCircle(
        Offset(stars[i].dx * w, stars[i].dy * h),
        1.8 + (i % 2) * 0.8,
        star,
      );
    }

    // قبة المسجد ومئذنتين في الثلث السفلي
    final double baseY = h * 0.92;
    final double domeR = math.min(w * 0.19, 78);
    final double cx = w * 0.5;
    final Path path = Path()
      ..moveTo(cx - domeR * 1.45, baseY)
      ..lineTo(cx - domeR * 1.45, baseY - 30)
      ..lineTo(cx - domeR * 1.25, baseY - 48)
      ..lineTo(cx - domeR * 1.05, baseY - 30)
      ..lineTo(cx - domeR, baseY - 30)
      ..quadraticBezierTo(cx, baseY - domeR * 1.9, cx + domeR, baseY - 30)
      ..lineTo(cx + domeR * 1.05, baseY - 30)
      ..lineTo(cx + domeR * 1.25, baseY - 48)
      ..lineTo(cx + domeR * 1.45, baseY - 30)
      ..lineTo(cx + domeR * 1.45, baseY)
      ..close();

    final Paint fill = Paint()
      ..color = Color.fromARGB(
        (40 + (22 * pulse).round()),
        0xE8,
        0xB4,
        0x5A,
      )
      ..style = PaintingStyle.fill;
    final Paint stroke = Paint()
      ..color = gold
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.8;
    canvas.drawPath(path, fill);
    canvas.drawPath(path, stroke);

    // هلال فوق القبة
    final double cresY = baseY - domeR * 1.25 - 8;
    canvas.drawCircle(Offset(cx, cresY), 6, stroke);
  }

  @override
  bool shouldRepaint(covariant _MosquePainter oldDelegate) => false;
}

/// خلفية «نور ذهبي»: توهج ذهبي نابض في النص + حلقات نور + نجوم خفيفة.
class _NoorPainter extends CustomPainter {
  _NoorPainter(this.animation) : super(repaint: animation);

  final Animation<double> animation;

  @override
  void paint(Canvas canvas, Size size) {
    final Offset c = Offset(size.width * 0.5, size.height * 0.46);
    final double t = animation.value;
    final double pulse = 0.5 + 0.5 * math.sin(t * math.pi * 2);
    final double maxR = math.max(size.width, size.height) * 0.55;

    // توهج مركزي
    final Paint glow = Paint()
      ..shader = RadialGradient(
        colors: [
          Color.fromARGB((70 + (40 * pulse)).round(), 0xE8, 0xB4, 0x5A),
          const Color(0x00E8B45A),
        ],
      ).createShader(Rect.fromCircle(center: c, radius: maxR));
    canvas.drawCircle(c, maxR, glow);

    // حلقات نور متوسّعة
    final Paint ring = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    for (int i = 0; i < 3; i++) {
      final double phase = (t + i / 3.0) % 1.0;
      final double r = 70 + phase * size.width * 0.42;
      ring.color = _NoorPainter.goldLight.withValues(
        alpha: (1 - phase) * 0.35,
      );
      canvas.drawCircle(c, r, ring);
    }

    // حلقة أساسية ثابتة نسبيًا بتنبض
    ring
      ..strokeWidth = 1.8
      ..color = _NoorPainter.gold.withValues(alpha: 0.35 + 0.25 * pulse);
    canvas.drawCircle(c, 92 + 6 * pulse, ring);

    // نجوم خفيفة
    final Paint star = Paint();
    const List<Offset> stars = [
      Offset(0.15, 0.18),
      Offset(0.85, 0.15),
      Offset(0.18, 0.72),
      Offset(0.82, 0.68),
      Offset(0.50, 0.09),
    ];
    for (int i = 0; i < stars.length; i++) {
      final double a = 0.2 + 0.4 * math.sin(t * math.pi * 2 + i).abs();
      star.color = _NoorPainter.goldLight.withValues(alpha: a);
      canvas.drawCircle(
        Offset(stars[i].dx * size.width, stars[i].dy * size.height),
        1.6,
        star,
      );
    }
  }

  static const Color gold = Color(0xFFE8B45A);
  static const Color goldLight = Color(0xFFF6D79B);

  @override
  bool shouldRepaint(covariant _NoorPainter oldDelegate) => false;
}
