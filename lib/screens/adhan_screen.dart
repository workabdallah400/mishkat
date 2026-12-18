import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../adhan_cues.dart';
import '../notifications.dart';
import '../theme.dart';
import '../widgets/aurora.dart';
import '../widgets/glass.dart';

/// شاشة الأذان — تُفتح تلقائياً عند بدء الأذان (FullScreenIntent من AdhanService).
///
/// الشاشة تقرأ الحالة الحيّة من الواجهة الأصلية عبر `NotificationService.adhanState()`
/// كل ٢٠٠ مللي ثانية، فتقلبها مع الصوت المنطوق فعليًا: العبارة الجارية بتتغيّر
/// في نفس اللحظة اللي بتبطّل فيها الكلمة، والقائمة تحت بتعرض كل العبارات
/// بالترتيب مع تظليل الجارية.
class AdhanScreen extends StatefulWidget {
  const AdhanScreen({super.key});

  @override
  State<AdhanScreen> createState() => _AdhanScreenState();
}

class _AdhanScreenState extends State<AdhanScreen> {
  Timer? _timer;

  bool _playing = false;
  int _positionMs = 0;
  String? _phrase;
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
    _pull();
    _timer = Timer.periodic(const Duration(milliseconds: 200), (_) => _pull());
  }

  @override
  void dispose() {
    _timer?.cancel();
    _timer = null;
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
    final String? phrase = state['phrase'] as String?;
    final AdhanCueTable cues = _parseCues(state['cues']);

    if (_playing == playing &&
        _positionMs == position &&
        _phrase == phrase &&
        _sameCues(_cues, cues)) {
      return;
    }
    setState(() {
      _playing = playing;
      _positionMs = position;
      _phrase = phrase;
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

  @override
  Widget build(BuildContext context) {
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
                if (_stale) ...[
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'تعذّر قراءة حالة الأذان من النظام.',
                          style: AppText.label.copyWith(
                            fontSize: 11,
                            color: AppColors.textMuted,
                          ),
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
                          style: AppText.label.copyWith(
                            fontSize: 11,
                            color: AppColors.goldLight,
                          ),
                        ),
                      ),
                    ],
                  ),
                ],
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
    final String? phrase = _phrase;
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
              child: AnimatedSwitcher(
                duration: const Duration(milliseconds: 220),
                transitionBuilder: (child, animation) => FadeTransition(
                  opacity: animation,
                  child: ScaleTransition(
                    scale: Tween<double>(
                      begin: 0.96,
                      end: 1.0,
                    ).animate(animation),
                    child: child,
                  ),
                ),
                child: Text(
                  phrase ?? '',
                  key: ValueKey<String?>(phrase),
                  textAlign: TextAlign.center,
                  style: AppText.quran.copyWith(
                    fontSize: 28,
                    height: 1.7,
                    color: phrase == null
                        ? AppColors.textMuted
                        : AppColors.cream,
                  ),
                ),
              ),
            ),
          ),
          if (_playing) _progress(),
          if (_cues.cues.isNotEmpty) ...[
            const SizedBox(height: 14),
            Container(height: 1, color: AppColors.gold.withValues(alpha: 0.15)),
            const SizedBox(height: 10),
            Expanded(flex: 4, child: _cueList()),
          ],
        ],
      ),
    );
  }

  /// شريط التقدّم: موضع التشغيل نسبةً لمدة الصوت.
  Widget _progress() {
    final int total = _cues.cues.isEmpty ? 0 : _cues.cues.last.end;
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
          borderRadius: BorderRadius.circular(3),
          child: LinearProgressIndicator(
            value: value,
            minHeight: 4,
            backgroundColor: AppColors.gold.withValues(alpha: 0.15),
            valueColor: const AlwaysStoppedAnimation<Color>(AppColors.gold),
          ),
        ),
        const SizedBox(height: 6),
        Text(
          '$minutes:$seconds',
          style: AppText.label.copyWith(
            color: AppColors.textMuted,
            fontSize: 11,
          ),
        ),
      ],
    );
  }

  /// قائمة كل العبارات بالترتيب، والجارية مظللة.
  Widget _cueList() {
    final int activeIndex = _cues.activeIndex(_positionMs);
    return ListView.builder(
      padding: EdgeInsets.zero,
      itemCount: _cues.cues.length,
      itemBuilder: (context, i) {
        final AdhanCue cue = _cues.cues[i];
        final bool active = i == activeIndex;
        return Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Row(
            children: [
              Container(
                width: 6,
                height: 6,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  color: active
                      ? AppColors.gold
                      : AppColors.gold.withValues(alpha: 0.22),
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Text(
                  cue.text,
                  textAlign: TextAlign.right,
                  style: AppText.quran.copyWith(
                    fontSize: 14,
                    height: 1.6,
                    color: active ? AppColors.goldLight : AppColors.textMuted,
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

  Widget _buttons() {
    return Column(
      children: [
        GlassButton(
          label: 'إيقاف الأذان',
          icon: Icons.stop_circle_outlined,
          primary: false,
          expand: true,
          onTap: () async {
            await NotificationService.stopAdhan();
            if (!mounted) return;
            Navigator.of(context).maybePop();
          },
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
}
