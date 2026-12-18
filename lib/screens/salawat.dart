import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../data.dart';
import '../notifications.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import '../widgets/settings_row.dart';
import 'root.dart';

class SalawatScreen extends StatelessWidget {
  const SalawatScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);

    return GlassPage(
      title: 'الصلاة على النبي ﷺ',
      child: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(20, 8, 20, 28),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: _SalawatOrb(
                count: state.salawatCount,
                onTap: () {
                  HapticFeedback.selectionClick();
                  state.addSalawat();
                },
              ),
            ),
            const SizedBox(height: 22),
            Text(
              salawatText,
              textAlign: TextAlign.center,
              style: AppText.quran.copyWith(fontSize: 20, height: 2.1),
            ),
            const SizedBox(height: 10),
            Text(
              'الصيغة الإبراهيمية · متفق عليها',
              textAlign: TextAlign.center,
              style: AppText.label.copyWith(
                fontSize: 10.5,
                color: AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 24),
            SectionTitle(title: 'التنبيه الدوري'),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final m in [5, 15, 30, 60])
                  GlassChip(
                    label: 'كل ${arabicMinutes(m)}',
                    // التذكير مقفول (الفترة صفر) ⇒ مفيش شريحة مختارة،
                    // حتى لو آخر فترة محفوظة موجودة.
                    selected: state.salawatInterval == m,
                    onTap: () {
                      state.setInterval(m);
                      showGlassToast(
                        context,
                        'التنبيه بقى كل ${arabicMinutes(m)}.',
                      );
                    },
                  ),
              ],
            ),
            const SizedBox(height: 8),
            Text(
              'الافتراضي ٥ دقايق مع صوت · اختر ١٥ أو ٣٠ أو ٦٠ لو تحب أقل إلحاحًا.',
              style: AppText.label.copyWith(
                fontSize: 10.5,
                color: AppColors.textMuted,
              ),
            ),
            if (state.quietNow) ...[
              const SizedBox(height: 14),
              GlassPanel(
                radius: 18,
                blur: 16,
                opacity: 0.05,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                child: Row(
                  children: [
                    Icon(
                      Icons.volume_off_rounded,
                      size: 16,
                      color: AppColors.goldLight,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Text(
                        'الصوت متوقف مؤقتًا من ${_hourLabel(state.quietStartHour)} '
                        'لـ ${_hourLabel(state.quietEndHour)} — الإشعار لسه بيوصل.',
                        style: AppText.bodySoft.copyWith(fontSize: 12),
                      ),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 12),
            GlassButton(
              label: 'اختبار الآن',
              icon: Icons.play_arrow_rounded,
              primary: false,
              expand: true,
              onTap: () {
                NotificationService.testSalawatNow();
                showGlassToast(
                  context,
                  'شغّلنا الاختبار — لازم تسمع الصوت وتهزّ حتى في الصامت.',
                  icon: Icons.volume_up_rounded,
                );
              },
            ),
            const SizedBox(height: 20),
            GlassPanel(
              radius: 24,
              blur: 20,
              opacity: 0.055,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  GlassSwitchRow(
                    title: 'أوقات الهدوء',
                    subtitle:
                        'من ${_hourLabel(state.quietStartHour)} لـ ${_hourLabel(state.quietEndHour)} — توقف الصوت فقط',
                    icon: Icons.bedtime_outlined,
                    value: state.quietHours,
                    onChanged: state.toggleQuietHours,
                  ),
                  if (state.quietHours) ...[
                    Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Align(
                        alignment: AlignmentDirectional.centerEnd,
                        child: GlassChip(
                          label: 'تعديل وقت الهدوء',
                          selected: true,
                          onTap: () => _pickQuietWindow(context, state),
                        ),
                      ),
                    ),
                  ],
                  Divider(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.05),
                  ),
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 10),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          'صوت التذكير',
                          style: AppText.label.copyWith(fontSize: 12),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 8,
                          children: [
                            for (final item in const [
                              ('rotate', 'تبديل (٣ أصوات)'),
                              ('1', 'صوت ١'),
                              ('2', 'صوت ٢'),
                              ('3', 'صوت ٣'),
                            ])
                              GlassChip(
                                label: item.$2,
                                selected: state.salawatVoiceMode == item.$1,
                                onTap: () => state.setSalawatVoiceMode(item.$1),
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  Divider(
                    height: 1,
                    color: Colors.white.withValues(alpha: 0.05),
                  ),
                  // salawatCount هو عدّاد اليوم (بيتصفّر في الحالة مع تغيّر
                  // اليوم) — العرض هنا بيقرأه زي ما هو.
                  GlassSettingRow(
                    title: 'عدّاد اليوم',
                    subtitle: 'بيتصفّر كل يوم الساعة ١٢ بالليل',
                    icon: Icons.today_rounded,
                    trailing: Text(
                      arabicDigits('${state.salawatCount}'),
                      style: AppText.title.copyWith(
                        fontSize: 16,
                        color: AppColors.goldLight,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            GlassPanel(
              radius: 22,
              blur: 18,
              opacity: 0.05,
              padding: const EdgeInsets.all(15),
              child: Row(
                children: [
                  Icon(
                    Icons.lock_outline_rounded,
                    size: 16,
                    color: AppColors.textMuted,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'العدّاد خاص بيك — مفيش مشاركة ولا مقارنة ولا أرقام تتنشر.',
                      style: AppText.bodySoft.copyWith(fontSize: 12),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _SalawatOrb extends StatefulWidget {
  final int count;
  final VoidCallback onTap;
  const _SalawatOrb({required this.count, required this.onTap});

  @override
  State<_SalawatOrb> createState() => _SalawatOrbState();
}

class _SalawatOrbState extends State<_SalawatOrb>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ripple;
  bool _pressed = false;

  @override
  void initState() {
    super.initState();
    _ripple = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 900),
    );
  }

  @override
  void dispose() {
    _ripple.dispose();
    super.dispose();
  }

  void _handleTap() {
    _ripple.forward(from: 0);
    widget.onTap();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return GestureDetector(
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: _handleTap,
      child: AnimatedScale(
        scale: _pressed ? 0.97 : 1,
        duration: const Duration(milliseconds: 140),
        child: SizedBox(
          width: 250,
          height: 250,
          child: AnimatedBuilder(
            animation: _ripple,
            builder: (context, _) {
              return CustomPaint(
                painter: _RipplePainter(progress: reduce ? 1 : _ripple.value),
                child: Center(
                  child: Container(
                    width: 196,
                    height: 196,
                    decoration: BoxDecoration(
                      shape: BoxShape.circle,
                      gradient: RadialGradient(
                        colors: [
                          AppColors.gold.withValues(alpha: 0.22),
                          AppColors.emeraldSoft.withValues(alpha: 0.20),
                          Colors.white.withValues(alpha: 0.04),
                        ],
                        stops: const [0.0, 0.62, 1.0],
                      ),
                      border: Border.all(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: AppColors.gold.withValues(alpha: 0.20),
                          blurRadius: 40,
                          offset: const Offset(0, 16),
                        ),
                      ],
                    ),
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Text(
                          arabicDigits('${widget.count}'),
                          style: AppText.display.copyWith(fontSize: 46),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          'مرة',
                          style: AppText.label.copyWith(fontSize: 12),
                        ),
                        const SizedBox(height: 10),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            borderRadius: BorderRadius.circular(10),
                            color: Colors.white.withValues(alpha: 0.06),
                          ),
                          child: Text(
                            'اضغط للتسبيح',
                            style: AppText.label.copyWith(
                              fontSize: 10,
                              color: AppColors.goldLight,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
        ),
      ),
    );
  }
}

class _RipplePainter extends CustomPainter {
  final double progress;
  _RipplePainter({required this.progress});

  @override
  void paint(Canvas canvas, Size size) {
    if (progress <= 0 || progress >= 1) return;
    final center = size.center(Offset.zero);
    for (var i = 0; i < 2; i++) {
      final p = (progress + i * 0.35).clamp(0.0, 1.0);
      if (p >= 1) continue;
      final radius = 98 + p * 30;
      canvas.drawCircle(
        center,
        radius,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.2
          ..color = AppColors.goldLight.withValues(alpha: (1 - p) * 0.35),
      );
    }
  }

  @override
  bool shouldRepaint(covariant _RipplePainter oldDelegate) =>
      oldDelegate.progress != progress;
}

String _hourLabel(int h) {
  final hour = h % 24;
  if (hour == 0) return '١٢ ص';
  if (hour < 12) return '${arabicDigits('$hour')} ص';
  if (hour == 12) return '١٢ م';
  return '${arabicDigits('${hour - 12}')} م';
}

void _pickQuietWindow(BuildContext context, AppState state) {
  var start = state.quietStartHour;
  var end = state.quietEndHour;
  showGlassSheet<void>(
    context,
    child: StatefulBuilder(
      builder: (ctx, setSheet) {
        return Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text('تخصيص أوقات الهدوء', style: AppText.title),
            const SizedBox(height: 6),
            Text(
              'الصوت يتوقف خلال هذه الفترة، والإشعار الصامت يفضل يوصل.',
              style: AppText.bodySoft.copyWith(fontSize: 12.5),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Text('من:', style: AppText.label),
                const SizedBox(width: 8),
                Expanded(
                  child: Slider(
                    value: start.toDouble(),
                    min: 0,
                    max: 23,
                    divisions: 23,
                    activeColor: AppColors.gold,
                    onChanged: (v) => setSheet(() => start = v.round()),
                  ),
                ),
                Text(
                  _hourLabel(start),
                  style: AppText.title.copyWith(
                    fontSize: 14,
                    color: AppColors.goldLight,
                  ),
                ),
              ],
            ),
            Row(
              children: [
                Text('إلى:', style: AppText.label),
                const SizedBox(width: 8),
                Expanded(
                  child: Slider(
                    value: end.toDouble(),
                    min: 0,
                    max: 23,
                    divisions: 23,
                    activeColor: AppColors.emerald,
                    onChanged: (v) => setSheet(() => end = v.round()),
                  ),
                ),
                Text(
                  _hourLabel(end),
                  style: AppText.title.copyWith(
                    fontSize: 14,
                    color: AppColors.emerald,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 14),
            GlassButton(
              label: 'حفظ وقت الهدوء',
              icon: Icons.check_rounded,
              expand: true,
              onTap: () {
                state.setQuietWindow(start, end);
                Navigator.pop(ctx);
                showGlassToast(
                  context,
                  'أوقات الهدوء: من ${_hourLabel(start)} إلى ${_hourLabel(end)}.',
                );
              },
            ),
          ],
        );
      },
    ),
  );
}
