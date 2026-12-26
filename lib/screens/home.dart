import 'dart:async';

import 'package:flutter/material.dart';

import '../data.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import 'adhkar.dart';
import 'hadeeth.dart';
import 'prayer.dart';
import 'salawat.dart';
import 'surahs.dart';

class HomeScreen extends StatelessWidget {
  final ValueChanged<int> onNavigate;
  const HomeScreen({super.key, required this.onNavigate});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final now = appNow();

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 132),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          _Header(now: now),
          const SizedBox(height: 18),
          _PrayerHero(
            area: state.prayerArea,
            azanEnabled: state.azanEnabled,
            preAlertEnabled: state.preAlertEnabled,
            preAlertMinutes: state.preAlertMinutes,
          ),
          const SizedBox(height: 16),
          _LightCard(
            state: state,
            onOpenLight: () => onNavigate(1),
            onOpenMosque: () => onNavigate(3),
          ),
          const SizedBox(height: 16),
          _QuickRow(
            state: state,
            onMosque: () => onNavigate(3),
            onKhatma: () => onNavigate(2),
            onSalawat: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const SalawatScreen())),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              Expanded(
                child: GlassButton(
                  label: 'الأذكار والمسبحة',
                  icon: Icons.spa_outlined,
                  primary: false,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const AdhkarScreen(),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GlassButton(
                  label: 'المصحف والسور',
                  icon: Icons.library_books_outlined,
                  primary: false,
                  onTap: () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => const SurahsScreen(),
                    ),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 10),
          GlassButton(
            label: 'الأحاديث النبوية',
            icon: Icons.auto_stories_outlined,
            primary: false,
            expand: true,
            onTap: () => Navigator.of(context).push(
              MaterialPageRoute<void>(builder: (_) => const HadeethScreen()),
            ),
          ),
          const SizedBox(height: 24),
          SectionTitle(
            title: 'مواقيت اليوم',
            action: 'التفاصيل',
            onAction: () => Navigator.of(context)
                .push(MaterialPageRoute(builder: (_) => const PrayerScreen())),
          ),
          _PrayerList(state: state),
          const SizedBox(height: 22),
          const _PrivacyNote(),
        ],
      ),
    );
  }
}

class _Header extends StatelessWidget {
  final DateTime now;
  const _Header({required this.now});

  @override
  Widget build(BuildContext context) {
    return Row(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Expanded(
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                greeting(now),
                style: AppText.label.copyWith(
                  color: AppColors.goldLight,
                  letterSpacing: 0.6,
                ),
              ),
              const SizedBox(height: 2),
              Text('مِشكاة', style: AppText.display),
              const SizedBox(height: 4),
              Text(
                todayLabel(now),
                style: AppText.bodySoft.copyWith(fontSize: 13),
              ),
            ],
          ),
        ),
        GlassIconButton(
          icon: Icons.notifications_none_rounded,
          tooltip: 'الأذان والتنبيهات',
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(builder: (_) => const PrayerScreen()),
          ),
        ),
      ],
    );
  }
}

class _PrayerHero extends StatefulWidget {
  final EgyptArea area;
  final bool azanEnabled;
  final bool preAlertEnabled;
  final int preAlertMinutes;
  const _PrayerHero({
    required this.area,
    required this.azanEnabled,
    required this.preAlertEnabled,
    required this.preAlertMinutes,
  });

  @override
  State<_PrayerHero> createState() => _PrayerHeroState();
}

class _PrayerHeroState extends State<_PrayerHero> {
  late Timer _timer;
  DateTime _now = appNow();
  late List<PrayerTime> _prayers;

  @override
  void initState() {
    super.initState();
    _prayers = buildTodayPrayers(_now, widget.area);
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final n = appNow();
      setState(() {
        _now = n;
        if (n.day != _prayers.first.at.day) {
          _prayers = buildTodayPrayers(n, widget.area);
        }
      });
    });
  }

  @override
  void didUpdateWidget(covariant _PrayerHero oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.area.name != widget.area.name) {
      setState(() => _prayers = buildTodayPrayers(_now, widget.area));
    }
  }

  @override
  void dispose() {
    _timer.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final next = nextPrayer(_prayers, _now);
    final last = lastPrayer(_prayers, _now);
    final diff = next.at.difference(_now);
    final reduce = MediaQuery.disableAnimationsOf(context);

    double progress = 0;
    if (last != null) {
      final total = next.at.difference(last.at).inSeconds;
      final passed = _now.difference(last.at).inSeconds;
      progress = total <= 0 ? 0 : (passed / total).clamp(0.0, 1.0);
    }

    return GlassPanel(
      radius: 30,
      blur: 28,
      opacity: 0.10,
      padding: const EdgeInsets.all(20),
      sheen: true,
      child: Row(
        children: [
          ProgressRing(
            size: 112,
            stroke: 7,
            value: progress,
            center: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(next.name, style: AppText.title.copyWith(fontSize: 16)),
                const SizedBox(height: 2),
                Text(
                  timeLabel(next.at),
                  style: AppText.label.copyWith(
                    color: AppColors.goldLight,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 18),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('الصلاة القادمة', style: AppText.label),
                const SizedBox(height: 6),
                Text(
                  countdownLabel(diff),
                  style: AppText.display.copyWith(
                    fontSize: 32,
                    fontFeatures: const [FontFeature.tabularFigures()],
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  'متبقّي على ${next.name}',
                  style: AppText.bodySoft.copyWith(fontSize: 13),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    _MiniTag(
                      icon: widget.azanEnabled
                          ? (reduce
                                ? Icons.volume_up_rounded
                                : Icons.graphic_eq_rounded)
                          : Icons.volume_off_rounded,
                      label: widget.azanEnabled ? 'أذان مفعّل' : 'الأذان مقفول',
                      active: widget.azanEnabled,
                    ),
                    _MiniTag(
                      icon: widget.preAlertEnabled
                          ? Icons.notifications_active_outlined
                          : Icons.notifications_off_outlined,
                      label: !widget.preAlertEnabled
                          ? 'التنبيه المبكر مقفول'
                          : widget.preAlertMinutes <= 0
                              ? 'التنبيه المبكر ٠ دقيقة'
                              : 'تنبيه قبل الصلاة ${arabicMinutes(widget.preAlertMinutes)}',
                      active: widget.preAlertEnabled && widget.preAlertMinutes > 0,
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _MiniTag extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool active;
  const _MiniTag({required this.icon, required this.label, this.active = true});

  @override
  Widget build(BuildContext context) {
    final accent = active ? AppColors.emerald : AppColors.textMuted;
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: accent.withValues(alpha: active ? 0.16 : 0.08),
        border: Border.all(color: accent.withValues(alpha: active ? 0.30 : 0.18)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 13, color: accent),
          const SizedBox(width: 5),
          Text(
            label,
            style: AppText.label.copyWith(
              fontSize: 10.5,
              color: AppColors.textSecondary,
            ),
          ),
        ],
      ),
    );
  }
}

class _LightCard extends StatelessWidget {
  final AppState state;
  final VoidCallback onOpenLight;
  final VoidCallback onOpenMosque;
  const _LightCard({
    required this.state,
    required this.onOpenLight,
    required this.onOpenMosque,
  });

  @override
  Widget build(BuildContext context) {
    final ayah = state.currentAyah;
    return GlassPanel(
      radius: 30,
      blur: 26,
      opacity: 0.09,
      accent: AppColors.emerald,
      padding: const EdgeInsets.fromLTRB(20, 18, 20, 18),
      sheen: true,
      child: Column(
        children: [
          Row(
            children: [
              Container(
                width: 8,
                height: 8,
                decoration: const BoxDecoration(
                  shape: BoxShape.circle,
                  color: AppColors.gold,
                  boxShadow: [
                    BoxShadow(color: Color(0x88E8B45A), blurRadius: 10),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              Text('نور اليوم', style: AppText.title.copyWith(fontSize: 16)),
              const Spacer(),
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 5,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(9),
                  color: Colors.white.withValues(alpha: 0.06),
                ),
                child: Text(
                  ayah.surah,
                  style: AppText.label.copyWith(fontSize: 11),
                ),
              ),
            ],
          ),
          const SizedBox(height: 18),
          AnimatedSwitcher(
            duration: const Duration(milliseconds: 460),
            switchInCurve: Curves.easeOutCubic,
            switchOutCurve: Curves.easeInCubic,
            transitionBuilder: (child, animation) => FadeTransition(
              opacity: animation,
              child: SlideTransition(
                position: Tween<Offset>(
                  begin: const Offset(0, 0.06),
                  end: Offset.zero,
                ).animate(animation),
                child: child,
              ),
            ),
            child: Text(
              ayah.text,
              key: ValueKey(state.ayahIndex),
              textAlign: TextAlign.center,
              style: AppText.quran.copyWith(fontSize: 27),
            ),
          ),
          const SizedBox(height: 12),
          Text(
            '۞',
            style: TextStyle(
              fontSize: 15,
              color: AppColors.gold.withValues(alpha: 0.55),
            ),
          ),
          const SizedBox(height: 4),
          Text(ayah.reference, style: AppText.label.copyWith(fontSize: 11)),
          const SizedBox(height: 14),
          _NearestMosqueTile(state: state, onTap: onOpenMosque),
          const SizedBox(height: 16),
          Row(
            children: [
              Expanded(
                child: GlassButton(
                  label: 'تم',
                  icon: Icons.check_rounded,
                  onTap: () {
                    state.completeAyah();
                    showGlassToast(context, 'تم! زاد نورك — كمّل ختمتك.');
                  },
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: GlassButton(
                  label: 'اقرأ في النور',
                  icon: Icons.auto_awesome_rounded,
                  primary: false,
                  onTap: onOpenLight,
                ),
              ),
            ],
          ),
          const SizedBox(height: 14),
          ClipRRect(
            borderRadius: BorderRadius.circular(8),
            child: LinearProgressIndicator(
              value: state.khatmaProgress,
              minHeight: 5,
              backgroundColor: Colors.white.withValues(alpha: 0.07),
              valueColor: const AlwaysStoppedAnimation(AppColors.gold),
            ),
          ),
          const SizedBox(height: 8),
          Row(
            children: [
              Text(
                'ختمتك · ${arabicDigits('${(state.khatmaProgress * 100).round()}')}٪',
                style: AppText.label.copyWith(
                  fontSize: 10.5,
                  color: AppColors.textMuted,
                ),
              ),
              const Spacer(),
              Text(
                'ورد اليوم ${arabicDigits('${state.dailyTarget}')} آية',
                style: AppText.label.copyWith(
                  fontSize: 10.5,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _NearestMosqueTile extends StatelessWidget {
  final AppState state;
  final VoidCallback onTap;
  const _NearestMosqueTile({required this.state, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final mosque = state.nearestMosque;
    final meters = state.nearestMosqueMeters.round();
    final place = mosque == null
        ? ''
        : [
            mosque.area,
            mosque.city,
            mosque.gov,
          ].where((part) => part.isNotEmpty).toSet().join(' · ');
    return GestureDetector(
      onTap: onTap,
      behavior: HitTestBehavior.opaque,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 11),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: Colors.white.withValues(alpha: 0.045),
          border: Border.all(color: AppColors.gold.withValues(alpha: 0.18)),
        ),
        child: Row(
          children: [
            Container(
              width: 38,
              height: 38,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: AppColors.gold.withValues(alpha: 0.14),
              ),
              child: const Icon(
                Icons.mosque_rounded,
                size: 19,
                color: AppColors.goldLight,
              ),
            ),
            const SizedBox(width: 11),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    state.hasLocation
                        ? 'أقرب جامع ليك'
                        : 'أقرب جامع (حول القاهرة)',
                    style: AppText.label.copyWith(
                      fontSize: 10,
                      color: AppColors.goldLight,
                    ),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    mosque?.name ??
                        (state.mosques == null
                            ? 'بنحدد أقرب جامع…'
                            : 'مفيش جامع مسجّل في نطاق ٨٠ كم'),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.body.copyWith(fontSize: 14.5),
                  ),
                  const SizedBox(height: 1),
                  Text(
                    mosque == null
                        ? (state.mosques == null
                              ? 'استنى لحظة — بنحمّل المساجد.'
                              : 'بيانات المساجد لمصر — اختار منطقتك من شاشة المساجد.') 
                        : [
                            distanceLabel(meters),
                            if (place.isNotEmpty) place,
                            walkLabel(meters),
                          ].join(' · '),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: AppText.label.copyWith(
                      fontSize: 10,
                      color: AppColors.textMuted,
                    ),
                  ),
                  if (!state.hasLocation && mosque != null) ...[
                    const SizedBox(height: 2),
                    Text(
                      'فعّل الموقع عشان نعرض الأقرب ليك فعلًا.',
                      style: AppText.label.copyWith(
                        fontSize: 9.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(width: 6),
            const Icon(
              Icons.chevron_left_rounded,
              size: 20,
              color: AppColors.goldLight,
            ),
          ],
        ),
      ),
    );
  }
}

class _QuickRow extends StatelessWidget {
  final AppState state;
  final VoidCallback onMosque;
  final VoidCallback onKhatma;
  final VoidCallback onSalawat;

  const _QuickRow({
    required this.state,
    required this.onMosque,
    required this.onKhatma,
    required this.onSalawat,
  });

  @override
  Widget build(BuildContext context) {
    return IntrinsicHeight(
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
        Expanded(
          child: _QuickTile(
            icon: Icons.favorite_rounded,
            accent: AppColors.gold,
            value: arabicDigits('${state.salawatCount}'),
            label: 'صلاة على النبي',
            onTap: onSalawat,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _QuickTile(
            icon: Icons.mosque_rounded,
            accent: AppColors.emerald,
            value: state.nearestMosque != null
                ? distanceLabel(state.nearestMosqueMeters.round())
                : '—',
            label:
                state.nearestMosque?.name ??
                (state.mosques == null
                    ? 'جارٍ التحميل…'
                    : 'مفيش جامع قريب'),
            onTap: onMosque,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: _QuickTile(
            icon: Icons.menu_book_rounded,
            accent: AppColors.goldLight,
            value:
                '${arabicDigits('${(state.khatmaProgress * 100).round()}')}٪',
            label: 'الختمة',
            onTap: onKhatma,
          ),
        ),
        ],
      ),
    );
  }
}

class _QuickTile extends StatelessWidget {
  final IconData icon;
  final Color accent;
  final String value;
  final String label;
  final VoidCallback onTap;

  const _QuickTile({
    required this.icon,
    required this.accent,
    required this.value,
    required this.label,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 22,
      blur: 20,
      opacity: 0.075,
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 14),
      onTap: onTap,
      child: ConstrainedBox(
        constraints: const BoxConstraints(minHeight: 92),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Container(
              width: 34,
              height: 34,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: accent.withValues(alpha: 0.16),
              ),
              child: Icon(icon, size: 17, color: accent),
            ),
            const SizedBox(height: 8),
            Text(
              value,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.title.copyWith(fontSize: 15),
            ),
            const SizedBox(height: 1),
            Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: AppText.label.copyWith(
                fontSize: 10,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PrayerList extends StatefulWidget {
  final AppState state;
  const _PrayerList({required this.state});

  @override
  State<_PrayerList> createState() => _PrayerListState();
}

class _PrayerListState extends State<_PrayerList> {
  Timer? _timer;
  DateTime _now = appNow();

  @override
  void initState() {
    super.initState();
    // القائمة تتحدث عند عبور وقت صلاة (شارة «القادمة» وإمكانية التعليم)
    // مش الهيرو بس — فحص كل ثانية وإعادة رسم عند تغيّر الحالة فقط.
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      final n = appNow();
      if (_signature(n) != _signature(_now)) {
        setState(() => _now = n);
      }
    });
  }

  String _signature(DateTime now) {
    final prayers = buildTodayPrayers(now, widget.state.prayerArea);
    final next = nextPrayer(prayers, now);
    final passed = prayers.where((p) => !p.at.isAfter(now)).length;
    return '${now.year}-${now.month}-${now.day}|${next.name}|$passed';
  }

  @override
  void dispose() {
    _timer?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final now = _now;
    final prayers = buildTodayPrayers(now, state.prayerArea);
    final next = nextPrayer(prayers, now);

    return GlassPanel(
      radius: 26,
      blur: 24,
      opacity: 0.07,
      padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
      child: Column(
        children: [
          for (var i = 0; i < prayers.length; i++) ...[
            if (i > 0)
              Divider(height: 1, color: Colors.white.withValues(alpha: 0.055)),
            _PrayerRow(
              prayer: prayers[i],
              done: state.completedPrayers.contains(prayers[i].name),
              isNext: isNextPrayerRow(prayers[i], next, now),
              canMark: canMarkPrayerDone(
                prayers[i],
                now,
                done: state.completedPrayers.contains(prayers[i].name),
              ),
              onTap: prayers[i].isPrayer
                  ? () {
                      final done = state.completedPrayers.contains(
                        prayers[i].name,
                      );
                      if (!canMarkPrayerDone(
                        prayers[i],
                        appNow(),
                        done: done,
                      )) {
                        showGlassToast(
                          context,
                          'لسه ما دخلش وقت ${prayers[i].name} — التعليم بعد الأذان.',
                          icon: Icons.schedule_rounded,
                        );
                        return;
                      }
                      state.togglePrayer(prayers[i].name);
                    }
                  : null,
            ),
          ],
        ],
      ),
    );
  }
}

class _PrayerRow extends StatelessWidget {
  final PrayerTime prayer;
  final bool done;
  final bool isNext;
  final bool canMark;
  final VoidCallback? onTap;

  const _PrayerRow({
    required this.prayer,
    required this.done,
    required this.isNext,
    this.canMark = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final dim = done && !isNext;
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 11),
        child: Row(
          children: [
            AnimatedContainer(
              duration: const Duration(milliseconds: 240),
              width: 30,
              height: 30,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                color: done
                    ? AppColors.gold.withValues(alpha: 0.16)
                    : Colors.white.withValues(alpha: 0.05),
                border: Border.all(
                  color: done
                      ? AppColors.gold.withValues(alpha: 0.5)
                      : Colors.white.withValues(alpha: 0.10),
                ),
              ),
              child: Icon(
                done
                    ? Icons.check_rounded
                    : canMark
                    ? Icons.circle_outlined
                    : Icons.schedule_rounded,
                size: 14,
                color: done ? AppColors.goldLight : AppColors.textMuted,
              ),
            ),
            const SizedBox(width: 12),
            Text(
              prayer.name,
              style: AppText.body.copyWith(
                fontSize: 14.5,
                color: dim ? AppColors.textMuted : AppColors.textPrimary,
              ),
            ),
            if (isNext) ...[
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 3),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(7),
                  color: AppColors.emerald.withValues(alpha: 0.18),
                ),
                child: Text(
                  'القادمة',
                  style: AppText.label.copyWith(
                    fontSize: 9,
                    color: AppColors.emerald,
                  ),
                ),
              ),
            ],
            const Spacer(),
            Text(
              timeLabel(prayer.at),
              style: AppText.body.copyWith(
                fontSize: 13.5,
                color: dim ? AppColors.textMuted : AppColors.textSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _PrivacyNote extends StatelessWidget {
  const _PrivacyNote();

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.center,
      children: [
        Icon(Icons.lock_outline_rounded, size: 13, color: AppColors.textMuted),
        const SizedBox(width: 6),
        Flexible(
          child: Text(
            'صدقة جارية · بدون إعلانات · بدون تتبّع · بياناتك على جهازك',
            textAlign: TextAlign.center,
            style: AppText.label.copyWith(
              fontSize: 10,
              color: AppColors.textMuted,
            ),
          ),
        ),
      ],
    );
  }
}
