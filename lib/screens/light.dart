import 'dart:async';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data.dart';
import '../notifications.dart';
import '../state.dart';
import '../tafsir.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import 'surahs.dart';

class LightScreen extends StatefulWidget {
  const LightScreen({super.key});

  @override
  State<LightScreen> createState() => _LightScreenState();
}

class _LightScreenState extends State<LightScreen> {
  bool _continuous = false;
  bool _playingAudio = false;
  Timer? _audioPoll;

  /// جيل عملية التلاوة: أي إيقاف (أو تنقّل/إغلاق) بيزوّده، فالنتيجة
  /// المتأخرة لطلب تشغيل لسه بيحمّل بتتلغي بدل ما الصوت يشتغل والزر
  /// مكتوب عليه «استماع».
  int _audioGeneration = 0;

  /// التلاوة بتنتهي في الطبقة الأصلية؛ بنسألها دوريًا عشان الزر يرجع
  /// «استماع» فورًا بدل ما يفضل «إيقاف» بعد ما الصوت يخلص.
  void _startAudioPoll(int generation) {
    _audioPoll?.cancel();
    _audioPoll = Timer.periodic(const Duration(milliseconds: 400), (_) async {
      if (!mounted || !_playingAudio || generation != _audioGeneration) {
        return;
      }
      final playing = await NotificationService.isAyahAudioPlaying();
      if (!mounted || !_playingAudio || generation != _audioGeneration) {
        return;
      }
      if (!playing) {
        _audioPoll?.cancel();
        _audioPoll = null;
        setState(() => _playingAudio = false);
      }
    });
  }

  void _stopAudioIfPlaying() {
    // بنلغي أي طلب تشغيل لسه بيحمّل حتى لو الصوت ما بدأش فعليًا.
    _audioGeneration++;
    _audioPoll?.cancel();
    _audioPoll = null;
    if (!_playingAudio) return;
    NotificationService.stopAyahAudio();
    if (mounted) setState(() => _playingAudio = false);
  }

  @override
  void dispose() {
    _audioGeneration++;
    _audioPoll?.cancel();
    if (_playingAudio) NotificationService.stopAyahAudio();
    super.dispose();
  }

  /// «تم» بتحترم حد الختمة: بعد الاكتمال مفيش عدّ إضافي ولا إحصائيات
  /// بتزيد من الشاشة — البدء من جديد من شاشة الختمة.
  void _completeOne(AppState state) {
    HapticFeedback.mediumImpact();
    _stopAudioIfPlaying();
    if (state.khatmaComplete) {
      showGlassToast(
        context,
        'ختمتك كاملة — ابدأ ختمة جديدة من شاشة الختمة.',
        icon: Icons.check_circle_outline_rounded,
      );
      return;
    }
    state.completeAyah();
    showGlassToast(context, 'تم — كتب الله أجرك. كمّل وردك.');
  }

  void _completeBatch(AppState state) {
    HapticFeedback.mediumImpact();
    _stopAudioIfPlaying();
    if (state.khatmaComplete) {
      showGlassToast(
        context,
        'ختمتك كاملة — ابدأ ختمة جديدة من شاشة الختمة.',
        icon: Icons.check_circle_outline_rounded,
      );
      return;
    }
    final before = state.ayahsDone;
    for (var i = 0; i < 5 && !state.khatmaComplete; i++) {
      state.completeAyah();
    }
    final recorded = state.ayahsDone - before;
    showGlassToast(
      context,
      recorded > 0
          ? 'تم تسجيل ${arabicAyat(recorded)} — كتب الله أجرك.'
          : 'تم — كتب الله أجرك. كمّل وردك.',
    );
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final ayah = state.currentAyah;
    final total = state.quran?.length ?? AppState.totalAyahs;
    final position = state.ayahIndex % total;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 132),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 34,
                height: 34,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: const LinearGradient(
                    colors: [AppColors.goldLight, AppColors.gold],
                  ),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.gold.withValues(alpha: 0.35),
                      blurRadius: 18,
                      offset: const Offset(0, 6),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.auto_awesome_rounded,
                  size: 17,
                  color: AppColors.ink,
                ),
              ),
              const SizedBox(width: 10),
              Text('النور', style: AppText.title.copyWith(fontSize: 20)),
              const Spacer(),
              GlassIconButton(
                icon: state.isBookmarked(state.ayahIndex)
                    ? Icons.bookmark_rounded
                    : Icons.bookmark_border_rounded,
                tooltip: 'حفظ الآية',
                onTap: () {
                  final was = state.isBookmarked(state.ayahIndex);
                  state.toggleBookmark(state.ayahIndex);
                  showGlassToast(
                    context,
                    was ? 'تمت إزالة العلامة.' : 'تم حفظ الآية في المحفوظات.',
                  );
                },
              ),
              const SizedBox(width: 8),
              GlassIconButton(
                icon: Icons.library_books_outlined,
                tooltip: 'فهرس السور والمحفوظات',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const SurahsScreen()),
                ),
              ),
              const SizedBox(width: 8),
              GlassIconButton(
                icon: _continuous
                    ? Icons.crop_portrait_rounded
                    : Icons.menu_book_rounded,
                tooltip: _continuous ? 'آية واحدة' : 'قراءة متصلة',
                onTap: () => setState(() => _continuous = !_continuous),
              ),
              const SizedBox(width: 8),
              GlassIconButton(
                icon: Icons.search_rounded,
                tooltip: 'بحث في القرآن',
                onTap: () => _showQuranSearch(context, state),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Align(
            alignment: AlignmentDirectional.centerStart,
            child: Text(
              'اليوم ${arabicDigits('${state.dayNumber}')} من ${arabicDigits('${state.khatmaDays}')}',
              style: AppText.label.copyWith(
                fontSize: 11,
                color: AppColors.textMuted,
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (_continuous && state.quran != null)
            _ContinuousCard(
              state: state,
              startIndex: position,
              onCompleteBatch: () => _completeBatch(state),
            )
          else
            _AyahStage(
              ayah: ayah,
              index: state.ayahIndex,
              onComplete: () => _completeOne(state),
            ),
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: (position + 1) / total,
              minHeight: 6,
              backgroundColor: Colors.white.withValues(alpha: 0.10),
              valueColor: const AlwaysStoppedAnimation(AppColors.gold),
            ),
          ),
          const SizedBox(height: 8),
          Text(
            'الآية ${arabicDigits('${position + 1}')} من ${arabicDigits('$total')}',
            textAlign: TextAlign.center,
            style: AppText.label.copyWith(
              fontSize: 10.5,
              color: AppColors.textMuted,
            ),
          ),
          const SizedBox(height: 14),
          Row(
            children: [
              Expanded(
                child: GlassButton(
                  label: 'السابقة',
                  icon: Icons.arrow_forward_rounded,
                  primary: false,
                  // عند أول آية ومفيش تقدّم مسجّل، الرجوع مالوش معنى
                  // (كان بيلف لآخر المصحف) — الزر بيظهر معطّل.
                  onTap: position == 0 && state.ayahsDone == 0
                      ? null
                      : () {
                          HapticFeedback.selectionClick();
                          _stopAudioIfPlaying();
                          state.previousAyah();
                        },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GlassButton(
                  label: 'التالية',
                  icon: Icons.arrow_back_rounded,
                  primary: false,
                  onTap: () {
                    HapticFeedback.selectionClick();
                    _stopAudioIfPlaying();
                    state.nextAyah();
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          GlassButton(
            label: 'تم — قرأتها',
            icon: Icons.check_rounded,
            expand: true,
            onTap: () => _completeOne(state),
          ),
          const SizedBox(height: 10),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: GlassButton(
                  label: _playingAudio ? 'إيقاف التلاوة' : 'استماع',
                  icon: _playingAudio
                      ? Icons.stop_circle_outlined
                      : Icons.play_circle_outline_rounded,
                  primary: false,
                  onTap: () async {
                    final q = state.quran;
                    if (q == null) return;
                    if (_playingAudio) {
                      // إيقاف أثناء التحميل: بنلغي الجيل الحالي عشان
                      // نتيجة التشغيل المتأخرة ما تشغّلش الصوت بعدين.
                      _audioGeneration++;
                      _audioPoll?.cancel();
                      _audioPoll = null;
                      setState(() => _playingAudio = false);
                      await NotificationService.stopAyahAudio();
                      return;
                    }
                    final qa = q.at(state.ayahIndex);
                    final generation = ++_audioGeneration;
                    setState(() => _playingAudio = true);
                    final ok = await NotificationService.playAyahAudio(
                      qa.surah,
                      qa.ayah,
                      reciter: state.reciter,
                    );
                    if (generation != _audioGeneration) {
                      // المستخدم وقّف (أو تنقّل) أثناء التحميل — الصوت
                      // ممكن يكون بدأ في الطبقة الأصلية بعد الإيقاف،
                      // فنوقفه تاني وما نلمسش حالة الزر. لو بدأ تشغيل
                      // أحدث بالفعل ما نوقفوش هو.
                      if (!_playingAudio) {
                        await NotificationService.stopAyahAudio();
                      }
                      return;
                    }
                    if (!mounted) return;
                    if (!ok) {
                      setState(() => _playingAudio = false);
                      if (context.mounted) {
                        showGlassToast(
                          context,
                          'الآية غير محمّلة أوفلاين — اتصل بالإنترنت أو حمّل السورة من فهرس السور.',
                        );
                      }
                    } else {
                      _startAudioPoll(generation);
                    }
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GlassButton(
                  label: 'نسخ الآية',
                  icon: Icons.copy_rounded,
                  primary: false,
                  onTap: () async {
                    await Clipboard.setData(
                      ClipboardData(text: '${ayah.text}\n— ${ayah.reference}'),
                    );
                    if (context.mounted) {
                      showGlassToast(context, 'تم نسخ الآية مع المرجع.');
                    }
                  },
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: GlassButton(
                  label: 'التفسير',
                  icon: Icons.menu_book_outlined,
                  primary: false,
                  onTap: () => _showTafsir(context, state),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GlassButton(
                  label: 'مشاركة صورة',
                  icon: Icons.image_outlined,
                  primary: false,
                  onTap: () => _shareCard(context, ayah),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          GlassButton(
            label: 'صلّ على النبي',
            icon: Icons.favorite_rounded,
            primary: false,
            expand: true,
            onTap: () {
              state.addSalawat();
              HapticFeedback.selectionClick();
              showGlassToast(context, 'اللهم صلّ وسلّم على نبينا محمد ﷺ');
            },
          ),
          const SizedBox(height: 22),
          GlassPanel(
            radius: 24,
            blur: 22,
            opacity: 0.06,
            padding: const EdgeInsets.all(16),
            child: Row(
              children: [
                Icon(
                  Icons.touch_app_rounded,
                  size: 18,
                  color: AppColors.goldLight,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    'اضغط «تم — قرأتها» لتسجيل الآية في ختمتك، أو تنقّل بين الآيات بـ «السابقة» و«التالية».',
                    style: AppText.bodySoft.copyWith(fontSize: 12.5),
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),
          Center(
            child: Text(
              'المصدر: القرآن الكريم · النص العثماني',
              style: AppText.label.copyWith(
                fontSize: 10,
                color: AppColors.textMuted,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _AyahStage extends StatefulWidget {
  final Ayah ayah;
  final int index;
  final VoidCallback onComplete;

  const _AyahStage({
    required this.ayah,
    required this.index,
    required this.onComplete,
  });

  @override
  State<_AyahStage> createState() => _AyahStageState();
}

class _AyahStageState extends State<_AyahStage>
    with SingleTickerProviderStateMixin {
  late final AnimationController _glow;

  @override
  void initState() {
    super.initState();
    _glow = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 6),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _glow.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return AnimatedBuilder(
      animation: _glow,
      builder: (context, _) {
        final t = reduce ? 0.5 : Curves.easeInOut.transform(_glow.value);
        return Container(
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(34),
            gradient: RadialGradient(
              center: const Alignment(0, -0.15),
              radius: 1.15,
              colors: [
                AppColors.gold.withValues(alpha: 0.10 + 0.05 * t),
                Colors.transparent,
              ],
            ),
          ),
          child: GlassPanel(
            radius: 34,
            blur: 30,
            opacity: 0.075,
            padding: const EdgeInsets.fromLTRB(26, 18, 26, 18),
            sheen: true,
            child: ConstrainedBox(
              constraints: const BoxConstraints(minHeight: 320),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(10),
                      color: Colors.white.withValues(alpha: 0.06),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.10),
                      ),
                    ),
                    child: Text(
                      'سورة ${widget.ayah.surah}',
                      style: AppText.label.copyWith(
                        fontSize: 11,
                        color: AppColors.goldLight,
                      ),
                    ),
                  ),
                  const SizedBox(height: 34),
                  AnimatedSwitcher(
                    duration: const Duration(milliseconds: 480),
                    switchInCurve: Curves.easeOutCubic,
                    transitionBuilder: (child, animation) => FadeTransition(
                      opacity: animation,
                      child: ScaleTransition(
                        scale: Tween<double>(
                          begin: 0.97,
                          end: 1,
                        ).animate(animation),
                        child: child,
                      ),
                    ),
                    child: Text(
                      widget.ayah.text,
                      key: ValueKey(widget.index),
                      textAlign: TextAlign.center,
                      textDirection: TextDirection.rtl,
                      style: AppText.quran.copyWith(fontSize: 34, height: 2.1),
                    ),
                  ),
                  const SizedBox(height: 34),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      _ornamentLine(),
                      Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Text(
                          widget.ayah.reference,
                          style: AppText.label.copyWith(
                            fontSize: 12,
                            color: AppColors.textSecondary,
                          ),
                        ),
                      ),
                      _ornamentLine(),
                    ],
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _ornamentLine() {
    return Container(
      width: 34,
      height: 1,
      color: AppColors.gold.withValues(alpha: 0.35),
    );
  }
}

class _ContinuousCard extends StatelessWidget {
  final AppState state;
  final int startIndex;
  final VoidCallback onCompleteBatch;
  const _ContinuousCard({
    required this.state,
    required this.startIndex,
    required this.onCompleteBatch,
  });

  @override
  Widget build(BuildContext context) {
    final quran = state.quran!;
    final items = [for (var i = 0; i < 5; i++) quran.at(startIndex + i)];
    return GlassPanel(
      radius: 30,
      blur: 24,
      opacity: 0.08,
      padding: const EdgeInsets.fromLTRB(20, 22, 20, 20),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text(
                'قراءة متصلة · ${items.first.surahName}',
                style: AppText.label.copyWith(color: AppColors.goldLight),
              ),
              const Spacer(),
              Text(
                '٥ آيات',
                style: AppText.label.copyWith(
                  fontSize: 11,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (final item in items) ...[
            Text(
              '${item.text} ﴿${arabicDigits('${item.ayah}')}﴾',
              textAlign: TextAlign.justify,
              style: AppText.quran.copyWith(fontSize: 22, height: 2.0),
            ),
            const SizedBox(height: 10),
          ],
          const SizedBox(height: 8),
          GlassButton(
            label: 'تمت قراءة الـ ٥ آيات',
            icon: Icons.done_all_rounded,
            primary: false,
            expand: true,
            onTap: onCompleteBatch,
          ),
        ],
      ),
    );
  }
}

void _showQuranSearch(BuildContext context, AppState state) {
  final quran = state.quran;
  if (quran == null) {
    showGlassToast(context, 'المصحف بيتحمّل — جرّب بعد لحظة.');
    return;
  }
  var query = '';
  Timer? debounce;
  showGlassSheet<void>(
    context,
    child: StatefulBuilder(
      builder: (ctx, setSheet) {
        final results = quran.search(query, limit: 20);
        return SizedBox(
          height: 440,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('بحث في القرآن الكريم', style: AppText.title),
              const SizedBox(height: 10),
              TextField(
                autofocus: true,
                style: AppText.body.copyWith(fontSize: 14),
                decoration: InputDecoration(
                  hintText: 'اكتب كلمة من آية أو اسم سورة...',
                  hintStyle: AppText.bodySoft.copyWith(fontSize: 13),
                  prefixIcon: Icon(
                    Icons.search_rounded,
                    color: AppColors.goldLight,
                  ),
                  filled: true,
                  fillColor: Colors.white.withValues(alpha: 0.06),
                  border: OutlineInputBorder(
                    borderRadius: BorderRadius.circular(14),
                    borderSide: BorderSide(
                      color: Colors.white.withValues(alpha: 0.14),
                    ),
                  ),
                ),
                // تأجيل قصير: البحث بيشتغل بعد ما الكتابة تقف لحظة،
                // مش مع كل حرف — ونفس النتائج.
                onChanged: (v) {
                  debounce?.cancel();
                  debounce = Timer(const Duration(milliseconds: 250), () {
                    if (ctx.mounted) setSheet(() => query = v);
                  });
                },
              ),
              const SizedBox(height: 12),
              Expanded(
                child: query.trim().isEmpty
                    ? Center(
                        child: Text(
                          'ابحث في جميع آيات المصحف (٦٢٣٦ آية) أوفلاين.',
                          style: AppText.bodySoft.copyWith(fontSize: 12.5),
                        ),
                      )
                    : results.isEmpty
                    ? Center(
                        child: Text(
                          'لا توجد نتائج مطابقة.',
                          style: AppText.bodySoft.copyWith(fontSize: 13),
                        ),
                      )
                    : ListView.separated(
                        itemCount: results.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (_, i) {
                          final r = results[i];
                          return GlassPanel(
                            radius: 16,
                            blur: 0,
                            opacity: 0.06,
                            elevated: false,
                            padding: const EdgeInsets.all(12),
                            onTap: () {
                              state.jumpToAyah(r.index);
                              Navigator.pop(ctx);
                              showGlassToast(
                                context,
                                'تم الانتقال إلى ${r.ayah.reference}.',
                              );
                            },
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.stretch,
                              children: [
                                Text(
                                  r.ayah.text,
                                  maxLines: 2,
                                  overflow: TextOverflow.ellipsis,
                                  style: AppText.quran.copyWith(fontSize: 17),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  r.ayah.reference,
                                  style: AppText.label.copyWith(
                                    fontSize: 11,
                                    color: AppColors.gold,
                                  ),
                                ),
                              ],
                            ),
                          );
                        },
                      ),
              ),
            ],
          ),
        );
      },
    ),
  );
}

Future<void> _showTafsir(BuildContext context, AppState state) async {
  final q = state.quran;
  if (q == null) return;
  final qa = q.at(state.ayahIndex);
  String? tafsir;
  var loading = true;
  var failed = false;

  Future<void> loadTafsir(
    BuildContext ctx,
    StateSetter setSheet,
  ) async {
    try {
      // التفسير الميسّر مرفق داخل التطبيق — لا يحتاج إلى الإنترنت.
      final local =
          await TafsirStore.at(qa.surah, qa.ayah) ??
          await NotificationService.fetchTafsir(qa.surah, qa.ayah);
      if (!ctx.mounted) return;
      setSheet(() {
        tafsir = local;
        failed = local == null || local.trim().isEmpty;
      });
    } catch (_) {
      if (!ctx.mounted) return;
      setSheet(() {
        tafsir = null;
        failed = true;
      });
    }
  }

  unawaited(showGlassSheet<void>(
    context,
    child: StatefulBuilder(
      builder: (ctx, setSheet) {
        if (loading) {
          loading = false;
          loadTafsir(ctx, setSheet);
        }
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('التفسير الميسّر · ${qa.reference}', style: AppText.title),
              const SizedBox(height: 10),
              Text(
                qa.text,
                style: AppText.quran.copyWith(
                  fontSize: 20,
                  color: AppColors.goldLight,
                ),
              ),
              const SizedBox(height: 12),
              if (failed) ...[
                Text(
                  'تعذّر تحميل التفسير الميسّر دلوقتي.',
                  style: AppText.bodySoft.copyWith(fontSize: 14),
                ),
                const SizedBox(height: 10),
                GlassButton(
                  label: 'إعادة المحاولة',
                  icon: Icons.refresh_rounded,
                  primary: false,
                  expand: true,
                  onTap: () {
                    TafsirStore.resetFailure();
                    setSheet(() {
                      loading = true;
                      failed = false;
                      tafsir = null;
                    });
                  },
                ),
              ] else
                Text(
                  tafsir ?? 'جاري تحميل التفسير الميسّر...',
                  style: AppText.body.copyWith(fontSize: 14.5, height: 1.8),
                ),
              const SizedBox(height: 10),
              Text(
                'المصدر: التفسير الميسّر (مجمع الملك فهد)',
                style: AppText.label.copyWith(
                  fontSize: 10.5,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        );
      },
    ),
  ));
}

Future<void> _shareCard(BuildContext context, Ayah ayah) async {
  const w = 1080.0;
  const maxTextWidth = w - 280;
  const blockTop = 180.0;
  const refGap = 28.0;
  // المساحة المتاحة للنص في الصورة المربعة الافتراضية.
  const squareAvailable = 700.0;

  TextPainter buildAyah(double size) => TextPainter(
    text: TextSpan(
      text: ayah.text,
      style: AppText.quran.copyWith(
        fontSize: size,
        // سطور أضيق شوية مع الخطوط الصغيرة عشان الآيات الطويلة تدخل.
        height: size >= 26 ? 1.9 : 1.7,
        color: AppColors.cream,
      ),
    ),
    textDirection: TextDirection.rtl,
    textAlign: TextAlign.center,
  )..layout(maxWidth: maxTextWidth);

  final refPainter = TextPainter(
    text: TextSpan(
      text: '— ${ayah.reference} —',
      style: AppText.label.copyWith(fontSize: 30, color: AppColors.goldLight),
    ),
    textDirection: TextDirection.rtl,
    textAlign: TextAlign.center,
  )..layout(maxWidth: maxTextWidth);

  // نص الآية — الخط بيصغّر تدريجيًا لحد ١٥. لو أطول آية (البقرة ٢٨٢)
  // لسه مش داخلة في المربع، الصورة بتطول بدل ما النص يفيض أو يتقصّ.
  const sizes = [52.0, 46.0, 40.0, 34.0, 30.0, 26.0, 22.0, 19.0, 16.0, 15.0];
  late TextPainter ayahPainter;
  for (final size in sizes) {
    ayahPainter = buildAyah(size);
    if (ayahPainter.height + refGap + refPainter.height <= squareAvailable) {
      break;
    }
  }

  final blockHeight = ayahPainter.height + refGap + refPainter.height;
  final available = blockHeight > squareAvailable
      ? blockHeight
      : squareAvailable;
  final h = blockTop + available + 200;

  final recorder = ui.PictureRecorder();
  final canvas = Canvas(recorder, Rect.fromLTWH(0, 0, w, h));

  // خلفية ليلية متدرجة
  final bgPaint = Paint()
    ..shader = ui.Gradient.linear(Offset.zero, Offset(w, h), [
      const Color(0xFF0E2420),
      AppColors.ink,
    ]);
  canvas.drawRect(Rect.fromLTWH(0, 0, w, h), bgPaint);

  // بطاقة زجاجية وسط الصورة
  final cardRect = RRect.fromRectAndRadius(
    Rect.fromLTWH(80, 120, w - 160, h - 240),
    const Radius.circular(48),
  );
  canvas.drawRRect(
    cardRect,
    Paint()..color = Colors.white.withValues(alpha: 0.08),
  );
  canvas.drawRRect(
    cardRect,
    Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2.5
      ..color = AppColors.gold.withValues(alpha: 0.45),
  );

  final ayahY = blockTop + ((available - blockHeight) / 2).clamp(0.0, 9999.0);
  ayahPainter.paint(canvas, Offset((w - ayahPainter.width) / 2, ayahY));
  refPainter.paint(
    canvas,
    Offset((w - refPainter.width) / 2, ayahY + ayahPainter.height + refGap),
  );

  // توقيع مِشكاة
  final brandPainter = TextPainter(
    text: TextSpan(
      text: 'مِشكاة · نورك اليومي',
      style: AppText.label.copyWith(fontSize: 24, color: AppColors.textMuted),
    ),
    textDirection: TextDirection.rtl,
  )..layout();
  brandPainter.paint(canvas, Offset((w - brandPainter.width) / 2, h - 180));

  final image = await recorder.endRecording().toImage(w.toInt(), h.toInt());
  final byteData = await image.toByteData(format: ui.ImageByteFormat.png);
  if (byteData == null) return;
  final ok = await NotificationService.shareImage(
    byteData.buffer.asUint8List(),
    text: '${ayah.text}\n— ${ayah.reference}',
  );
  if (!ok && context.mounted) {
    showGlassToast(context, 'تعذّر مشاركة الصورة.');
  }
}
