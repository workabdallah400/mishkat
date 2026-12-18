import 'dart:io' show Platform;

import 'package:flutter/material.dart';

import '../state.dart';
import '../theme.dart';
import '../widgets/aurora.dart';
import '../widgets/glass.dart';
import 'home.dart';
import 'khatma.dart';
import 'light.dart';
import 'mosque.dart';
import 'settings.dart';
import 'startup_permissions.dart';

class RootShell extends StatefulWidget {
  const RootShell({super.key});

  @override
  State<RootShell> createState() => _RootShellState();
}

class _RootShellState extends State<RootShell>
    with SingleTickerProviderStateMixin {
  int _index = 0;
  final Set<int> _visited = {0};
  late final AnimationController _tabAnim;
  late final Animation<double> _fade;
  late final Animation<Offset> _slide;

  @override
  void initState() {
    super.initState();
    _tabAnim = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 360),
      value: 1,
    );
    final curve = CurvedAnimation(parent: _tabAnim, curve: Curves.easeOutCubic);
    _fade = curve;
    _slide = Tween<Offset>(
      begin: const Offset(0.035, 0),
      end: Offset.zero,
    ).animate(curve);
    WidgetsBinding.instance.addPostFrameCallback((_) => _setupOnce());
  }

  /// أول فتح: نطلب الموقع وكل الأذونات مرة واحدة (الإشعارات ليها بوابة إلزامية).
  Future<void> _setupOnce() async {
    final state = AppScope.of(context);
    if (!Platform.isAndroid) return;
    await state.locateForNearest(requestPermission: !state.permissionsAsked);
    if (!mounted || state.permissionsAsked) return;
    await showGlassSheet<void>(
      context,
      child: StartupPermissionsSheet(state: state),
    );
    // لو اتقفلت بالسحب أو زر الرجوع برضه نسجّلها كعرضت — عشان ما تظهرش
    // مع كل تشغيل.
    if (!mounted) return;
    state.markPermissionsAsked();
  }

  @override
  void dispose() {
    _tabAnim.dispose();
    super.dispose();
  }

  void _go(int i) {
    if (i == _index) return;
    setState(() {
      _index = i;
      _visited.add(i);
    });
    if (MediaQuery.disableAnimationsOf(context)) {
      _tabAnim.value = 1;
    } else {
      _tabAnim.forward(from: 0);
    }
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    // رجوع أندرويد من أي تبويب غير الرئيسية يرجع للرئيسية بدل قفل
    // التطبيق؛ ومن الرئيسية الرجوع بيقفل عادي. الشاشات المدفوعة فوق
    // الجذر (مواقيت/قبلة…) رجوعها بيقفلها هي الأول كالمعتاد.
    return PopScope(
      canPop: _index == 0,
      onPopInvokedWithResult: (didPop, _) {
        if (!didPop && _index != 0) _go(0);
      },
      child: Scaffold(
      backgroundColor: Colors.transparent,
      body: AuroraBackground(
        animate: state.glassMotion,
        child: Stack(
          children: [
            Positioned.fill(
              child: SafeArea(
                bottom: false,
                child: FadeTransition(
                  opacity: _fade,
                  child: SlideTransition(
                    position: _slide,
                    child: IndexedStack(
                      index: _index,
                      children: [
                        _visited.contains(0)
                            ? HomeScreen(onNavigate: _go)
                            : const SizedBox.shrink(),
                        _visited.contains(1)
                            ? const LightScreen()
                            : const SizedBox.shrink(),
                        _visited.contains(2)
                            ? const KhatmaScreen()
                            : const SizedBox.shrink(),
                        _visited.contains(3)
                            ? const MosqueScreen()
                            : const SizedBox.shrink(),
                        _visited.contains(4)
                            ? const SettingsScreen()
                            : const SizedBox.shrink(),
                      ],
                    ),
                  ),
                ),
              ),
            ),
            Positioned(
              left: 16,
              right: 16,
              bottom: 12 + MediaQuery.paddingOf(context).bottom,
              child: GlassNavBar(index: _index, onChanged: _go),
            ),
          ],
        ),
      ),
      ),
    );
  }
}

/// صفحة زجاجية كاملة للشاشات اللي بتتفتح فوق التطبيق.
class GlassPage extends StatelessWidget {
  final String title;
  final Widget child;
  final List<Widget>? actions;
  const GlassPage({
    super.key,
    required this.title,
    required this.child,
    this.actions,
  });

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: Colors.transparent,
      body: AuroraBackground(
        child: SafeArea(
          child: Column(
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 6),
                child: Row(
                  children: [
                    GlassIconButton(
                      icon: Icons.arrow_forward_rounded,
                      tooltip: 'رجوع',
                      onTap: () => Navigator.of(context).maybePop(),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(
                        title,
                        style: AppText.title.copyWith(fontSize: 20),
                      ),
                    ),
                    ...?actions,
                  ],
                ),
              ),
              Expanded(child: child),
            ],
          ),
        ),
      ),
    );
  }
}
