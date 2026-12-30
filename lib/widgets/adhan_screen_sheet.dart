import 'dart:async';

import 'package:flutter/material.dart';

import '../notifications.dart';
import '../theme.dart';
import 'glass.dart';

/// ورقة «شاشة الأذان»: اختيار شكل الشاشة (٣ أشكال)، أذونات ظهورها لوحدها
/// وقت الصلاة، وتجربة الشاشة فورًا أو بعد ٥ ثوانٍ (زي وقت الصلاة بالظبط).
Future<void> showAdhanScreenSheet(BuildContext context) {
  return showGlassSheet<void>(context, child: const _AdhanScreenSheet());
}

class _AdhanScreenSheet extends StatefulWidget {
  const _AdhanScreenSheet();

  @override
  State<_AdhanScreenSheet> createState() => _AdhanScreenSheetState();
}

class _AdhanScreenSheetState extends State<_AdhanScreenSheet>
    with WidgetsBindingObserver {
  bool _loading = true;
  Map<String, dynamic> _setup = const {};
  List<Map<String, dynamic>> _styles = const [];
  String _screen = 'mosque';

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _load();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    super.dispose();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && !_loading) {
      _load();
    }
  }

  Future<void> _load() async {
    Map<String, dynamic> setup = const {};
    try {
      setup = await NotificationService.adhanSetup().timeout(
        const Duration(seconds: 5),
      );
    } catch (_) {
      setup = const {};
    }
    if (!mounted) return;
    final rawStyles = setup['styles'];
    final styles = <Map<String, dynamic>>[];
    if (rawStyles is List) {
      for (final item in rawStyles) {
        if (item is Map) {
          styles.add(item.map((k, v) => MapEntry(k.toString(), v)));
        }
      }
    }
    setState(() {
      _setup = setup;
      _styles = styles;
      _screen = (setup['screen'] as String?) ?? 'mosque';
      _loading = false;
    });
  }

  Future<void> _selectStyle(String id) async {
    setState(() => _screen = id);
    await NotificationService.setAdhanScreen(id);
    if (!mounted) return;
    showGlassToast(context, 'الشكل اتحفظ — هيظهر وقت الأذان.');
  }

  Future<void> _openPermission(Future<bool> Function() open, String what) async {
    final ok = await open();
    if (!mounted) return;
    if (!ok) {
      showGlassToast(
        context,
        'تعذّر فتح الإعدادات — افتح إعدادات التطبيق يدويًا.',
        icon: Icons.error_outline_rounded,
      );
    } else {
      showGlassToast(
        context,
        'فعّل «$what» من الإعدادات وارجع — الحالة هتتحدّث لوحدها.',
        icon: Icons.settings_outlined,
      );
    }
  }

  Future<void> _testNow() async {
    final voice = await NotificationService.adhanVoice();
    if (!mounted) return;
    Navigator.of(context).maybePop();
    await NotificationService.testAdhanVoice(voice);
  }

  Future<void> _testScheduled() async {
    if (!mounted) return;
    showGlassToast(
      context,
      'هيبدأ الأذان بعد ٥ ثوانٍ — اقفل التطبيق أو اقفل الشاشة وشوف.',
      icon: Icons.timer_outlined,
    );
    Navigator.of(context).maybePop();
    await NotificationService.testAdhanScheduled(seconds: 5);
  }

  @override
  Widget build(BuildContext context) {
    final bool fullScreen = _setup['fullScreen'] == true;
    final bool overlay = _setup['overlay'] == true;
    final List<Map<String, dynamic>> styles = _styles.isEmpty
        ? const [
            {'id': 'mosque', 'title': 'مسجد ونجوم', 'subtitle': 'قبة المسجد والنجوم'},
            {'id': 'sakinah', 'title': 'سكينة', 'subtitle': 'زجاجي شفاف مع الكلمات'},
            {'id': 'noor', 'title': 'نور ذهبي', 'subtitle': 'حلقة ذهبية متوهجة'},
          ]
        : _styles;
    return SingleChildScrollView(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text('شاشة الأذان', style: AppText.title.copyWith(fontSize: 18)),
          const SizedBox(height: 4),
          Text(
            'اختار شكل شاشة الأذان اللي تعجبك، وفعّل الأذونات عشان تظهر لوحدها وقت الصلاة.',
            style: AppText.bodySoft.copyWith(fontSize: 12),
          ),
          const SizedBox(height: 14),
          Text('شكل الشاشة', style: AppText.label.copyWith(fontSize: 12)),
          const SizedBox(height: 8),
          Row(
            children: [
              for (final style in styles) ...[
                Expanded(
                  child: _StyleCard(
                    id: (style['id'] ?? '').toString(),
                    title: (style['title'] ?? '').toString(),
                    selected: _screen == (style['id'] ?? '').toString(),
                    onTap: () => _selectStyle((style['id'] ?? '').toString()),
                  ),
                ),
                if (style != styles.last) const SizedBox(width: 8),
              ],
            ],
          ),
          const SizedBox(height: 16),
          Text('ظهور تلقائي وقت الصلاة', style: AppText.label.copyWith(fontSize: 12)),
          const SizedBox(height: 8),
          if (_loading)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 12),
              child: Center(
                child: SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2.2),
                ),
              ),
            )
          else ...[
            _PermRow(
              icon: Icons.fullscreen_rounded,
              title: 'إشعارات ملء الشاشة',
              subtitle: 'تفتح شاشة الأذان لوحدها والجهاز مقفول',
              ok: fullScreen,
              onTap: () => _openPermission(
                NotificationService.openFullScreenIntentSettings,
                'إشعارات ملء الشاشة',
              ),
            ),
            const SizedBox(height: 8),
            _PermRow(
              icon: Icons.layers_outlined,
              title: 'العرض فوق التطبيقات الأخرى',
              subtitle: 'تفتح شاشة الأذان لوحدها والجهاز مفتوح وفي أي تطبيق تاني',
              ok: overlay,
              onTap: () => _openPermission(
                NotificationService.openOverlaySettings,
                'العرض فوق التطبيقات الأخرى',
              ),
            ),
            if (!fullScreen && !overlay) ...[
              const SizedBox(height: 6),
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Icon(
                    Icons.info_outline_rounded,
                    size: 14,
                    color: AppColors.goldLight,
                  ),
                  const SizedBox(width: 7),
                  Expanded(
                    child: Text(
                      'فعّل واحد منهم على الأقل. الاتنين مع بعض = الشاشة تظهر دايمًا: مقفول ومفتوح.',
                      style: AppText.label.copyWith(
                        fontSize: 10.5,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ],
          const SizedBox(height: 14),
          GlassButton(
            label: 'تجربة شاشة الأذان دلوقتي',
            icon: Icons.play_circle_outline_rounded,
            primary: true,
            expand: true,
            onTap: _testNow,
          ),
          const SizedBox(height: 8),
          GlassButton(
            label: 'تجربة بعد ٥ ثوانٍ (زي وقت الصلاة)',
            icon: Icons.timer_outlined,
            primary: false,
            expand: true,
            onTap: _testScheduled,
          ),
        ],
      ),
    );
  }
}

/// بطاقة صغيرة تعرض شكل شاشة الأذان.
class _StyleCard extends StatelessWidget {
  const _StyleCard({
    required this.id,
    required this.title,
    required this.selected,
    required this.onTap,
  });

  final String id;
  final String title;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Semantics(
      button: true,
      selected: selected,
      label: 'شكل شاشة الأذان: $title',
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(16),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          padding: const EdgeInsets.all(5),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(16),
            color: selected
                ? AppColors.gold.withValues(alpha: 0.14)
                : Colors.white.withValues(alpha: 0.04),
            border: Border.all(
              color: selected
                  ? AppColors.goldLight.withValues(alpha: 0.7)
                  : Colors.white.withValues(alpha: 0.08),
              width: selected ? 1.6 : 1,
            ),
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              ClipRRect(
                borderRadius: BorderRadius.circular(11),
                child: SizedBox(
                  height: 76,
                  width: double.infinity,
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _previewBackground(),
                      Center(
                        child: Text(
                          'الله أكبر',
                          style: TextStyle(
                            fontFamily: 'Amiri',
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: id == 'noor'
                                ? AppColors.goldLight
                                : AppColors.cream,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              const SizedBox(height: 5),
              Text(
                title,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: AppText.label.copyWith(
                  fontSize: 10.5,
                  color: selected ? AppColors.goldLight : AppColors.textPrimary,
                ),
              ),
              if (selected)
                const Icon(
                  Icons.check_circle_rounded,
                  size: 14,
                  color: AppColors.goldLight,
                )
              else
                const SizedBox(height: 14),
            ],
          ),
        ),
      ),
    );
  }

  Widget _previewBackground() {
    switch (id) {
      case 'noor':
        return Container(
          decoration: const BoxDecoration(
            color: Color(0xFF070604),
            gradient: RadialGradient(
              colors: [Color(0x55E8B45A), Color(0xFF070604)],
              radius: 0.9,
            ),
          ),
          child: Center(
            child: Container(
              width: 52,
              height: 52,
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(
                  color: AppColors.gold.withValues(alpha: 0.55),
                  width: 1.2,
                ),
              ),
            ),
          ),
        );
      case 'sakinah':
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topLeft,
              end: Alignment.bottomRight,
              colors: [Color(0xFF10231E), Color(0xFF0B1220)],
            ),
          ),
          child: Center(
            child: Container(
              width: 62,
              height: 42,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(10),
                color: Colors.white.withValues(alpha: 0.07),
                border: Border.all(
                  color: AppColors.gold.withValues(alpha: 0.35),
                ),
              ),
            ),
          ),
        );
      case 'mosque':
      default:
        return Container(
          decoration: const BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment.topCenter,
              end: Alignment.bottomCenter,
              colors: [Color(0xFF0E2420), Color(0xFF05080F)],
            ),
          ),
          child: Align(
            alignment: Alignment.bottomCenter,
            child: Icon(
              Icons.mosque_rounded,
              size: 38,
              color: AppColors.gold.withValues(alpha: 0.55),
            ),
          ),
        );
    }
  }
}

class _PermRow extends StatelessWidget {
  const _PermRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.ok,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final bool ok;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        onTap: ok ? onTap : onTap,
        borderRadius: BorderRadius.circular(14),
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 9),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            color: Colors.white.withValues(alpha: 0.04),
            border: Border.all(
              color: (ok ? AppColors.gold : Colors.white).withValues(
                alpha: ok ? 0.35 : 0.07,
              ),
            ),
          ),
          child: Row(
            children: [
              Icon(
                ok ? Icons.check_circle_rounded : icon,
                size: 20,
                color: ok ? AppColors.goldLight : AppColors.textMuted,
              ),
              const SizedBox(width: 9),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(title, style: AppText.body.copyWith(fontSize: 13)),
                    Text(
                      subtitle,
                      style: AppText.label.copyWith(
                        fontSize: 10,
                        color: AppColors.textMuted,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(10),
                  color: ok
                      ? AppColors.gold.withValues(alpha: 0.16)
                      : Colors.white.withValues(alpha: 0.08),
                ),
                child: Text(
                  ok ? 'مفعّل' : 'تفعيل',
                  style: AppText.label.copyWith(
                    fontSize: 10.5,
                    color: ok ? AppColors.goldLight : AppColors.textPrimary,
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
