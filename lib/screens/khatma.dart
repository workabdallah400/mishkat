import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state.dart';
import '../theme.dart';
import '../widgets/glass.dart';

class KhatmaScreen extends StatelessWidget {
  const KhatmaScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final percent = (state.khatmaProgress * 100).round();
    final remaining = (AppState.totalAyahs - state.ayahsDone).clamp(
      0,
      AppState.totalAyahs,
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 132),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Text('ختمتك', style: AppText.display.copyWith(fontSize: 28)),
              const Spacer(),
              GlassIconButton(
                icon: Icons.tune_rounded,
                tooltip: 'تحديد بداية الختمة',
                onTap: () => _showStartPicker(context, state),
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            'خطة ${arabicDays(state.khatmaDays)} · وردك اليوم ${arabicAyat(state.dailyTarget)}',
            style: AppText.bodySoft.copyWith(fontSize: 13),
          ),
          const SizedBox(height: 22),
          Center(
            child: ProgressRing(
              size: 196,
              stroke: 11,
              value: state.khatmaProgress,
              center: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    '${arabicDigits('$percent')}٪',
                    style: AppText.display.copyWith(fontSize: 40),
                  ),
                  const SizedBox(height: 2),
                  Text(
                    'من الختمة',
                    style: AppText.label.copyWith(fontSize: 11),
                  ),
                ],
              ),
            ),
          ),
          const SizedBox(height: 24),
          Row(
            children: [
              Expanded(
                child: _StatTile(
                  label: 'آيات مقروءة',
                  value: arabicDigits('${state.ayahsDone}'),
                  accent: AppColors.gold,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatTile(
                  label: 'الباقي',
                  value: arabicDigits('$remaining'),
                  accent: AppColors.emerald,
                ),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: _StatTile(
                  label: 'ورد اليوم',
                  value: arabicDigits('${state.dailyTarget}'),
                  accent: AppColors.goldLight,
                ),
              ),
            ],
          ),
          const SizedBox(height: 22),
          SectionTitle(title: 'إحصائيات القراءة'),
          GlassPanel(
            radius: 24,
            blur: 20,
            opacity: 0.06,
            padding: const EdgeInsets.all(16),
            child: Column(
              children: [
                Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                        label: 'آيات اليوم',
                        value: arabicDigits('${state.todayAyahs}'),
                        accent: AppColors.goldLight,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _StatTile(
                        label: 'حروف اليوم',
                        value: arabicDigits('${state.todayLetters}'),
                        accent: AppColors.emerald,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                Row(
                  children: [
                    Expanded(
                      child: _StatTile(
                        label: 'آيات الأسبوع',
                        value: arabicDigits('${state.weekAyahs}'),
                        accent: AppColors.gold,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: _StatTile(
                        label: 'إجمالي الحروف',
                        value: arabicDigits('${state.totalLetters}'),
                        accent: AppColors.goldLight,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  'تقدير الأجر: ${arabicDigits('${state.totalLetters * 10}')} حسنة (الحرف بعشر حسنات بإذن الله)',
                  textAlign: TextAlign.center,
                  style: AppText.label.copyWith(
                    fontSize: 11,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 22),
          SectionTitle(title: 'مدة الختمة'),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final d in [7, 15, 30, 60, 90])
                GlassChip(
                  label: arabicDays(d),
                  selected: state.khatmaDays == d,
                  onTap: () {
                    state.setDays(d);
                    showGlassToast(
                      context,
                      'خطتك اتظبطت على ${arabicDays(d)}.',
                    );
                  },
                ),
            ],
          ),
          const SizedBox(height: 22),
          SectionTitle(title: 'تقويم الورد'),
          GlassPanel(
            radius: 26,
            blur: 22,
            opacity: 0.06,
            padding: const EdgeInsets.all(16),
            child: LayoutBuilder(
              builder: (context, constraints) {
                const gap = 8.0;
                final cell = (constraints.maxWidth - gap * 6) / 7;
                // التقويم بيعتمد على الأوراد المكتملة فعليًا (مش رقم يوم محسوب
                // من التقدّم)، فاليوم اللي خلص بياخد علامته، واللي بعده هو «اليوم».
                final doneDays = state.completedWards.clamp(
                  0,
                  state.khatmaDays,
                );
                final currentDay = (doneDays + 1).clamp(1, state.khatmaDays);
                final allDone = state.khatmaComplete || doneDays >= state.khatmaDays;
                return Wrap(
                  spacing: gap,
                  runSpacing: gap,
                  children: List.generate(state.khatmaDays, (i) {
                    final day = i + 1;
                    final done = state.khatmaComplete || day <= doneDays;
                    final today = !allDone && day == currentDay;
                    return Container(
                      width: cell,
                      height: cell,
                      decoration: BoxDecoration(
                        borderRadius: BorderRadius.circular(10),
                        color: done
                            ? AppColors.gold.withValues(alpha: 0.18)
                            : Colors.white.withValues(alpha: 0.04),
                        border: Border.all(
                          color: today
                              ? AppColors.gold
                              : done
                              ? AppColors.gold.withValues(alpha: 0.30)
                              : Colors.white.withValues(alpha: 0.06),
                          width: today ? 1.4 : 1,
                        ),
                      ),
                      child: Center(
                        child: done
                            ? Icon(
                                Icons.check_rounded,
                                size: 14,
                                color: AppColors.goldLight,
                              )
                            : Text(
                                arabicDigits('$day'),
                                style: AppText.label.copyWith(
                                  fontSize: 10,
                                  color: today
                                      ? AppColors.goldLight
                                      : AppColors.textMuted,
                                ),
                              ),
                      ),
                    );
                  }),
                );
              },
            ),
          ),
          const SizedBox(height: 20),
          if (state.khatmaComplete)
            GlassButton(
              label: 'ابدأ ختمة جديدة',
              icon: Icons.refresh_rounded,
              expand: true,
              onTap: () {
                HapticFeedback.mediumImpact();
                state.startNewKhatma();
                showGlassToast(
                  context,
                  'ختمة جديدة — ربنا يتقبّل منك ويبارك في وقتك.',
                );
              },
            )
          else
            GlassButton(
              label: 'تم ورد اليوم',
              icon: Icons.check_circle_outline_rounded,
              expand: true,
              onTap: () {
                HapticFeedback.mediumImpact();
                if (state.completeDaily()) {
                  showGlassToast(context, 'تم ورد اليوم — بارك الله فيك.');
                } else {
                  showGlassToast(
                    context,
                    'ورد النهارده اتسجّل بالفعل — كمّل بكرة بإذن الله.',
                    icon: Icons.wb_sunny_outlined,
                  );
                }
              },
            ),
          const SizedBox(height: 14),
          GlassPanel(
            radius: 22,
            blur: 20,
            opacity: 0.05,
            padding: const EdgeInsets.all(15),
            child: Row(
              children: [
                Icon(
                  Icons.info_outline_rounded,
                  size: 17,
                  color: AppColors.textMuted,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    // الهدف اليومي ثابت فعلًا (إجمالي الآيات ÷ أيام الخطة)
                    // ومش بيزيد لو فات يوم — النص بيقول الحقيقة دي.
                    'لو فاتك يوم، وردك اليومي ثابت ومش هيزيد عليك — كمّل من مكانك بدون ضغط ولا لوم.',
                    style: AppText.bodySoft.copyWith(fontSize: 12),
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _StatTile extends StatelessWidget {
  final String label;
  final String value;
  final Color accent;
  const _StatTile({
    required this.label,
    required this.value,
    required this.accent,
  });

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 20,
      blur: 18,
      opacity: 0.06,
      elevated: false,
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 14),
      child: Column(
        children: [
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.title.copyWith(fontSize: 17, color: accent),
          ),
          const SizedBox(height: 3),
          Text(
            label,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: AppText.label.copyWith(
              fontSize: 9.5,
              color: AppColors.textMuted,
            ),
          ),
        ],
      ),
    );
  }
}

void _showStartPicker(BuildContext context, AppState state) {
  final quran = state.quran;
  if (quran == null) {
    showGlassToast(context, 'المصحف بيتحمّل — جرّب بعد لحظة.');
    return;
  }
  final current = quran.at(state.ayahIndex);
  var selectedSurah = current.surah;
  var selectedAyah = current.ayah;
  var customDays = state.khatmaDays;

  showGlassSheet<void>(
    context,
    child: StatefulBuilder(
      builder: (ctx, setSheet) {
        final maxAyah = quran.surahLength(selectedSurah).clamp(1, 286);
        if (selectedAyah > maxAyah) selectedAyah = 1;
        return SingleChildScrollView(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Text('تخصيص الختمة', style: AppText.title),
              const SizedBox(height: 6),
              Text(
                'اختر السورة والآية اللي عايز تبدأ أو تكمل منها، وعدّل مدة الختمة.',
                style: AppText.bodySoft.copyWith(fontSize: 12.5),
              ),
              const SizedBox(height: 16),
              Text('السورة', style: AppText.label.copyWith(fontSize: 11.5)),
              const SizedBox(height: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 12),
                decoration: BoxDecoration(
                  color: Colors.white.withValues(alpha: 0.06),
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.14),
                  ),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<int>(
                    value: selectedSurah,
                    isExpanded: true,
                    dropdownColor: AppColors.night,
                    style: AppText.body.copyWith(fontSize: 14),
                    items: [
                      for (var i = 0; i < quran.surahNames.length; i++)
                        DropdownMenuItem(
                          value: i + 1,
                          child: Text(
                            '${arabicDigits('${i + 1}')}. ${quran.surahNames[i]}',
                          ),
                        ),
                    ],
                    onChanged: (v) {
                      if (v == null) return;
                      setSheet(() {
                        selectedSurah = v;
                        selectedAyah = 1;
                      });
                    },
                  ),
                ),
              ),
              const SizedBox(height: 12),
              Row(
                children: [
                  Text('الآية:', style: AppText.label.copyWith(fontSize: 12)),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Slider(
                      value: selectedAyah.toDouble(),
                      min: 1,
                      max: maxAyah.toDouble(),
                      activeColor: AppColors.gold,
                      inactiveColor: Colors.white.withValues(alpha: 0.14),
                      onChanged: (v) =>
                          setSheet(() => selectedAyah = v.round()),
                    ),
                  ),
                  Text(
                    arabicDigits('$selectedAyah'),
                    style: AppText.title.copyWith(
                      fontSize: 15,
                      color: AppColors.goldLight,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 8),
              Row(
                children: [
                  Text(
                    'المدة (يوم):',
                    style: AppText.label.copyWith(fontSize: 12),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Slider(
                      value: customDays.toDouble().clamp(7, 180),
                      min: 7,
                      max: 180,
                      activeColor: AppColors.emerald,
                      inactiveColor: Colors.white.withValues(alpha: 0.14),
                      onChanged: (v) => setSheet(() => customDays = v.round()),
                    ),
                  ),
                  Text(
                    arabicDigits('$customDays'),
                    style: AppText.title.copyWith(
                      fontSize: 15,
                      color: AppColors.emerald,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 16),
              GlassButton(
                label: 'حفظ وتطبيق',
                icon: Icons.check_rounded,
                expand: true,
                onTap: () {
                  final idx = quran.indexOf(selectedSurah, ayah: selectedAyah);
                  state.setDays(customDays);
                  if (idx != null) {
                    state.jumpToAyah(idx, updateDone: true);
                  }
                  Navigator.pop(ctx);
                  showGlassToast(
                    context,
                    'تم التحديث: ${quran.surahNames[selectedSurah - 1]} (${arabicDigits('$selectedAyah')}) · ${arabicDays(customDays)}.',
                  );
                },
              ),
            ],
          ),
        );
      },
    ),
  );
}
