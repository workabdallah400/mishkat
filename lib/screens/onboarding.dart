import 'package:flutter/material.dart';

import '../theme.dart';
import '../widgets/aurora.dart';
import '../widgets/glass.dart';

class OnboardingScreen extends StatefulWidget {
  final VoidCallback onDone;
  const OnboardingScreen({super.key, required this.onDone});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final PageController _controller = PageController();
  int _index = 0;

  static const _pages = <({IconData icon, String title, String body})>[
    (
      icon: Icons.auto_awesome_rounded,
      title: 'نور عند كل فتحة',
      body: 'كل مرة تفتح الموبايل، تلاقي الآيات اللي عليك في ختمتك — تقرأها وتضغط «تم»، والتقدّم بيتحفظ من غير ما تفتح التطبيق.',
    ),
    (
      icon: Icons.access_time_filled_rounded,
      title: 'صلاة في وقتها',
      body: 'مواقيت دقيقة محسوبة على جهازك، أذان في وقته، وتنبيه قبل الصلاة — بيحترم الصامت وأوقات نومك.',
    ),
    (
      icon: Icons.mosque_rounded,
      title: 'أقرب جامع، وذكر دائم',
      body: 'لاقي أقرب جامع بمسافته واتجاهه، وخلي الصلاة على النبي ﷺ ترافقك كل فترة — بهدوء وبدون إزعاج.',
    ),
  ];

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  void _next() {
    if (_index == _pages.length - 1) {
      widget.onDone();
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 420),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AuroraBackground(
        child: SafeArea(
          child: Padding(
            padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
            child: Column(
              children: [
                Row(
                  children: [
                    const _Brand(),
                    const Spacer(),
                    TextButton(
                      onPressed: widget.onDone,
                      style: TextButton.styleFrom(
                        foregroundColor: AppColors.textMuted,
                        minimumSize: const Size(48, 44),
                      ),
                      child: Text('تخطّي', style: AppText.label),
                    ),
                  ],
                ),
                Expanded(
                  child: PageView.builder(
                    controller: _controller,
                    itemCount: _pages.length,
                    onPageChanged: (i) => setState(() => _index = i),
                    itemBuilder: (context, i) {
                      final page = _pages[i];
                      return LayoutBuilder(
                        builder: (context, constraints) =>
                            SingleChildScrollView(
                              child: ConstrainedBox(
                                constraints: BoxConstraints(
                                  minHeight: constraints.maxHeight,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                          _PulseIcon(icon: page.icon, index: i),
                          const SizedBox(height: 40),
                          Text(
                            page.title,
                            textAlign: TextAlign.center,
                            style: AppText.display.copyWith(fontSize: 30),
                          ),
                          const SizedBox(height: 14),
                          Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            child: Text(
                              page.body,
                              textAlign: TextAlign.center,
                              style: AppText.bodySoft.copyWith(
                                fontSize: 16,
                                height: 1.85,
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
                Row(
                  mainAxisAlignment: MainAxisAlignment.center,
                  children: List.generate(_pages.length, (i) {
                    final active = i == _index;
                    return AnimatedContainer(
                      duration: const Duration(milliseconds: 280),
                      margin: const EdgeInsets.symmetric(horizontal: 4),
                      width: active ? 26 : 7,
                      height: 7,
                      decoration: BoxDecoration(
                        color: active
                            ? AppColors.gold
                            : Colors.white.withValues(alpha: 0.18),
                        borderRadius: BorderRadius.circular(8),
                      ),
                    );
                  }),
                ),
                const SizedBox(height: 22),
                GlassButton(
                  label: _index == _pages.length - 1 ? 'ابدأ رحلتك' : 'التالي',
                  icon: _index == _pages.length - 1
                      ? Icons.nightlight_round
                      : Icons.arrow_back_rounded,
                  expand: true,
                  onTap: _next,
                ),
                const SizedBox(height: 10),
                Text(
                  'مجاني · بدون إعلانات · بدون تتبّع · كل بياناتك على جهازك',
                  textAlign: TextAlign.center,
                  style: AppText.label.copyWith(
                    fontSize: 10.5,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _Brand extends StatelessWidget {
  const _Brand();

  @override
  Widget build(BuildContext context) {
    return Row(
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
                color: AppColors.gold.withValues(alpha: 0.45),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: const Icon(
            Icons.nightlight_round,
            size: 18,
            color: AppColors.ink,
          ),
        ),
        const SizedBox(width: 10),
        Text('مِشكاة', style: AppText.title.copyWith(fontSize: 18)),
      ],
    );
  }
}

class _PulseIcon extends StatefulWidget {
  final IconData icon;
  final int index;
  const _PulseIcon({required this.icon, required this.index});

  @override
  State<_PulseIcon> createState() => _PulseIconState();
}

class _PulseIconState extends State<_PulseIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c;

  @override
  void initState() {
    super.initState();
    _c = AnimationController(vsync: this, duration: const Duration(seconds: 5))
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final reduce = MediaQuery.disableAnimationsOf(context);
    return SizedBox(
      width: 220,
      height: 220,
      child: AnimatedBuilder(
        animation: _c,
        builder: (context, _) {
          final t = reduce ? 0.5 : _c.value;
          return Stack(
            alignment: Alignment.center,
            children: [
              Container(
                width: 210 + 10 * t,
                height: 210 + 10 * t,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  gradient: RadialGradient(
                    colors: [
                      AppColors.gold.withValues(alpha: 0.16 + 0.06 * t),
                      Colors.transparent,
                    ],
                    stops: const [0.35, 1.0],
                  ),
                ),
              ),
              Container(
                width: 150,
                height: 150,
                decoration: BoxDecoration(
                  shape: BoxShape.circle,
                  border: Border.all(
                    color: Colors.white.withValues(alpha: 0.10),
                  ),
                ),
              ),
              GlassPanel(
                radius: 46,
                blur: 28,
                opacity: 0.10,
                padding: const EdgeInsets.all(26),
                sheen: true,
                child: Icon(widget.icon, size: 58, color: AppColors.goldLight),
              ),
            ],
          );
        },
      ),
    );
  }
}
