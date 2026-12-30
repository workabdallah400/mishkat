import 'dart:async';

import 'package:flutter/material.dart';

import '../data.dart';
import '../notifications.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/adhan_screen_sheet.dart';
import '../widgets/adhan_voice_sheet.dart';
import '../widgets/glass.dart';
import '../widgets/prayer_area_sheet.dart';
import '../widgets/settings_row.dart';
import 'root.dart';

/// هل صف [prayer] هو الصلاة القادمة فعلًا النهارده؟ بعد العشاء الصلاة
/// القادمة فجر بكرة، فصف فجر النهارده ما ياخدش شارة «القادمة».
bool isNextPrayerRow(PrayerTime prayer, PrayerTime next, DateTime now) {
  return prayer.name == next.name &&
      next.at.year == now.year &&
      next.at.month == now.month &&
      next.at.day == now.day;
}

/// التعليم كمنجزة مسموح بس بعد دخول الوقت (أو لإلغاء تعليم موجود).
bool canMarkPrayerDone(PrayerTime prayer, DateTime now, {bool done = false}) {
  return done || !prayer.at.isAfter(now);
}

class PrayerScreen extends StatefulWidget {
  const PrayerScreen({super.key});

  @override
  State<PrayerScreen> createState() => _PrayerScreenState();
}

class _PrayerScreenState extends State<PrayerScreen>
    with WidgetsBindingObserver {
  late Timer _timer;
  DateTime _now = appNow();

  /// هل التطبيق مسموح له يغيّر وضع الرنين (إذن الوصول إلى عدم الإزعاج)؟
  bool _ringerAllowed = true;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _refreshRingerAllowed();
    _timer = Timer.periodic(const Duration(seconds: 1), (_) {
      if (!mounted) return;
      setState(() => _now = appNow());
    });
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _timer.cancel();
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _refreshRingerAllowed();
  }

  Future<void> _refreshRingerAllowed() async {
    final s = await NotificationService.ringerState();
    if (!mounted) return;
    final allowed = s['allowed'];
    if (allowed is bool && allowed != _ringerAllowed) {
      setState(() => _ringerAllowed = allowed);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final prayers = buildTodayPrayers(_now, state.prayerArea);
    final next = nextPrayer(prayers, _now);
    final last = lastPrayer(prayers, _now);
    final diff = next.at.difference(_now);

    double progress = 0;
    if (last != null) {
      final total = next.at.difference(last.at).inSeconds;
      final passed = _now.difference(last.at).inSeconds;
      progress = total <= 0 ? 0 : (passed / total).clamp(0.0, 1.0);
    }

    return GlassPage(
      title: 'مواقيت الصلاة',
      actions: [
        GlassIconButton(
          icon: Icons.location_on_outlined,
          tooltip: 'تغيير المحافظة',
          onTap: () => showPrayerAreaSheet(context, state),
        ),
      ],
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            GlassPanel(
              radius: 30,
              blur: 28,
              opacity: 0.10,
              sheen: true,
              padding: const EdgeInsets.all(20),
              child: Row(
                children: [
                  ProgressRing(
                    size: 104,
                    stroke: 7,
                    value: progress,
                    center: Icon(
                      Icons.mosque_rounded,
                      size: 26,
                      color: AppColors.goldLight,
                    ),
                  ),
                  const SizedBox(width: 18),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text('القادمة · ${next.name}', style: AppText.label),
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
                          '${timeLabel(next.at)} · ${state.prayerArea.name}',
                          style: AppText.bodySoft.copyWith(fontSize: 13),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 20),
            SectionTitle(title: 'اليوم'),
            GlassPanel(
              radius: 26,
              blur: 22,
              opacity: 0.06,
              padding: const EdgeInsets.symmetric(vertical: 4, horizontal: 4),
              child: Column(
                children: [
                  for (var i = 0; i < prayers.length; i++) ...[
                    if (i > 0)
                      Divider(
                        height: 1,
                        color: Colors.white.withValues(alpha: 0.05),
                      ),
                    _TimeRow(
                      prayer: prayers[i],
                      isNext: isNextPrayerRow(prayers[i], next, _now),
                      done: state.completedPrayers.contains(prayers[i].name),
                      canMark: canMarkPrayerDone(
                        prayers[i],
                        _now,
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
            ),
            const SizedBox(height: 10),
            GlassPanel(
              radius: 18,
              blur: 16,
              opacity: 0.045,
              padding: const EdgeInsets.fromLTRB(14, 8, 14, 8),
              child: Row(
                children: [
                  Icon(
                    Icons.location_on_outlined,
                    size: 16,
                    color: AppColors.goldLight,
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'المواقيت حسب ${state.prayerArea.name}'
                      '${state.prayerAreaIsManual ? '' : ' (الأقرب لموقعك)'}',
                      style: AppText.label.copyWith(fontSize: 11),
                    ),
                  ),
                  TextButton(
                    onPressed: () => state.setPrayerArea('القاهرة'),
                    style: TextButton.styleFrom(
                      foregroundColor: AppColors.goldLight,
                      padding: const EdgeInsets.symmetric(horizontal: 6),
                      minimumSize: const Size(0, 34),
                    ),
                    child: Text(
                      'إعادة ضبط على القاهرة',
                      style: AppText.label.copyWith(
                        fontSize: 10,
                        color: AppColors.goldLight,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 22),
            SectionTitle(title: 'الأذان والتنبيه'),
            GlassPanel(
              radius: 24,
              blur: 20,
              opacity: 0.055,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
              child: Column(
                children: [
                  GlassSwitchRow(
                    title: 'الأذان',
                    subtitle: 'صوت الأذان في وقت كل صلاة',
                    icon: Icons.volume_up_rounded,
                    value: state.azanEnabled,
                    onChanged: (v) {
                      state.toggleAzan(v);
                      showGlassToast(
                        context,
                        v ? 'الأذان اتفعّل.' : 'الأذان اتقفل.',
                      );
                    },
                  ),
                  Divider(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.05),
                  ),
                  GlassSwitchRow(
                    title: 'تنبيه قبل الصلاة',
                    subtitle: state.preAlertEnabled
                        ? (state.preAlertMinutes == 0
                            ? 'مدة التنبيه ٠ — من الإعدادات'
                            : 'إشعار هادي قبل الأذان بـ ${arabicMinutes(state.preAlertMinutes)}')
                        : 'إشعار هادي قبل وقت كل صلاة',
                    icon: Icons.notifications_active_outlined,
                    value: state.preAlertEnabled,
                    onChanged: state.togglePreAlertEnabled,
                  ),
                  if (state.preAlertEnabled) ...[
                    Divider(
                      height: 1,
                      color: Colors.white.withValues(alpha: 0.05),
                    ),
                    GlassSliderRow(
                      title: 'مدة التنبيه',
                      icon: Icons.timer_outlined,
                      value: state.preAlertMinutes,
                      min: AppState.preAlertMinutesMin,
                      max: AppState.preAlertMinutesMax,
                      label: (m) => m <= 0 ? 'متوقف' : arabicMinutes(m),
                      onChanged: state.setPreAlertMinutes,
                    ),
                  ],
                  Divider(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.05),
                  ),
                  GlassSwitchRow(
                    title: 'اهتزاز مع الأذان',
                    subtitle: state.adhanVibration
                        ? 'يهتزّ حتى ${arabicMinutes(state.adhanVibrationDuration)} كحد أقصى'
                        : 'اهتزاز الجهاز مع صوت الأذان',
                    icon: Icons.vibration_rounded,
                    value: state.adhanVibration,
                    onChanged: state.toggleAdhanVibration,
                  ),
                  if (state.adhanVibration) ...[
                    Divider(
                      height: 1,
                      color: Colors.white.withValues(alpha: 0.05),
                    ),
                    GlassSliderRow(
                      title: 'مدة الاهتزاز',
                      icon: Icons.timer_outlined,
                      value: state.adhanVibrationDuration,
                      min: AppState.adhanVibrationDurationMin,
                      max: AppState.adhanVibrationDurationMax,
                      label: arabicMinutes,
                      onChanged: state.setAdhanVibrationDuration,
                    ),
                  ],
                  Divider(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.05),
                  ),
                  GlassSwitchRow(
                    title: 'اهتزاز بعد الأذان',
                    subtitle: state.vibrateAfterAdhan
                        ? 'يحوّل الموبايل لاهتزاز ${arabicMinutes(state.vibrateAfterAdhanMinutes)} بعد الأذان ويرجع عادي'
                        : 'يحوّل وضع الموبايل لاهتزاز بعد ما الأذان يخلص',
                    icon: Icons.phone_iphone_rounded,
                    value: state.vibrateAfterAdhan,
                    onChanged: (v) {
                      state.toggleVibrateAfterAdhan(v);
                      if (v && !_ringerAllowed) {
                        showGlassToast(
                          context,
                          'فعّل إذن «الوصول إلى عدم الإزعاج» من تحت عشان الميزة تشتغل.',
                          icon: Icons.info_outline_rounded,
                        );
                      }
                    },
                  ),
                  if (state.vibrateAfterAdhan) ...[
                    Divider(
                      height: 1,
                      color: Colors.white.withValues(alpha: 0.05),
                    ),
                    GlassSliderRow(
                      title: 'مدة الاهتزاز بعد الأذان',
                      icon: Icons.timer_outlined,
                      value: state.vibrateAfterAdhanMinutes,
                      min: AppState.vibrateAfterAdhanMinutesMin,
                      max: AppState.vibrateAfterAdhanMinutesMax,
                      label: arabicMinutes,
                      onChanged: state.setVibrateAfterAdhanMinutes,
                    ),
                    if (!_ringerAllowed)
                      Padding(
                        padding: const EdgeInsets.fromLTRB(6, 0, 6, 8),
                        child: Row(
                          children: [
                            const Icon(
                              Icons.info_outline_rounded,
                              size: 14,
                              color: AppColors.goldLight,
                            ),
                            const SizedBox(width: 7),
                            Expanded(
                              child: Text(
                                'محتاج إذن «الوصول إلى عدم الإزعاج» عشان التطبيق يقدر يغيّر وضع الرنين.',
                                style: AppText.label.copyWith(
                                  fontSize: 10.5,
                                  color: AppColors.textMuted,
                                ),
                              ),
                            ),
                            TextButton(
                              onPressed: () async {
                                await NotificationService
                                    .openNotificationPolicySettings();
                              },
                              child: Text(
                                'السماح',
                                style: AppText.label.copyWith(
                                  fontSize: 11,
                                  color: AppColors.goldLight,
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                  Divider(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.05),
                  ),
                  GlassSettingRow(
                    title: 'صوت الأذان',
                    subtitle: 'أصوات مصرية وعربية — اسمع واختار',
                    icon: Icons.graphic_eq_rounded,
                    onTap: () => showAdhanVoiceSheet(context),
                  ),
                  Divider(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.05),
                  ),
                  GlassSettingRow(
                    title: 'شاشة الأذان',
                    subtitle: '٣ أشكال تختار منها + تفعيل ظهورها وقت الأذان',
                    icon: Icons.fullscreen_rounded,
                    onTap: () => showAdhanScreenSheet(context),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 14,
                  color: AppColors.textMuted,
                ),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    'المواقيت محسوبة محليًا على جهازك — بدون إنترنت. راجعها مع مسجدك لو حسّيت بفرق.',
                    style: AppText.label.copyWith(
                      fontSize: 10.5,
                      color: AppColors.textMuted,
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

class _TimeRow extends StatelessWidget {
  final PrayerTime prayer;
  final bool isNext;
  final bool done;
  final bool canMark;
  final VoidCallback? onTap;

  const _TimeRow({
    required this.prayer,
    required this.isNext,
    required this.done,
    this.canMark = true,
    this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 13),
        decoration: BoxDecoration(
          borderRadius: BorderRadius.circular(16),
          color: isNext
              ? AppColors.gold.withValues(alpha: 0.07)
              : Colors.transparent,
        ),
        child: Row(
          children: [
            if (isNext)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Container(
                  width: 6,
                  height: 6,
                  decoration: const BoxDecoration(
                    shape: BoxShape.circle,
                    color: AppColors.gold,
                  ),
                ),
              ),
            Text(
              prayer.name,
              style: AppText.body.copyWith(
                fontSize: 15,
                fontWeight: isNext ? FontWeight.w600 : FontWeight.w400,
                color: done ? AppColors.textMuted : AppColors.textPrimary,
              ),
            ),
            if (!prayer.isPrayer) ...[
              const SizedBox(width: 6),
              Text('·', style: AppText.label),
            ],
            const Spacer(),
            if (!canMark && prayer.isPrayer)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(
                  Icons.schedule_rounded,
                  size: 15,
                  color: AppColors.textMuted,
                ),
              ),
            if (done)
              Padding(
                padding: const EdgeInsets.only(left: 8),
                child: Icon(
                  Icons.check_circle_rounded,
                  size: 17,
                  color: AppColors.gold,
                ),
              ),
            Text(
              timeLabel(prayer.at),
              style: AppText.body.copyWith(
                fontSize: 14,
                color: isNext ? AppColors.goldLight : AppColors.textSecondary,
                fontFeatures: const [FontFeature.tabularFigures()],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
