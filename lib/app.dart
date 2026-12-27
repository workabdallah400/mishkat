import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'mosques.dart';
import 'navigation.dart';
import 'notifications.dart';
import 'quran.dart';
import 'screens/adhan_screen.dart';
import 'screens/notification_gate.dart';
import 'screens/onboarding.dart';
import 'screens/root.dart';
import 'screens/salawat.dart';
import 'state.dart';
import 'theme.dart';

class MishkatApp extends StatefulWidget {
  const MishkatApp({
    super.key,
    this.quran,
    this.mosques,
    this.onlineMap = false,
    this.saved,
  });

  final Quran? quran;
  final MosqueIndex? mosques;
  final bool onlineMap;
  final Map<String, dynamic>? saved;

  @override
  State<MishkatApp> createState() => _MishkatAppState();
}

class _MishkatAppState extends State<MishkatApp> with WidgetsBindingObserver {
  final GlobalKey<NavigatorState> _navigatorKey = GlobalKey<NavigatorState>();
  bool _routeOpen = false;
  String? _queuedRoute;
  Timer? _dayTimer;
  bool _mosquesFailed = false;

  late final AppState _state = AppState(
    quran: widget.quran,
    mosques: widget.mosques,
    onlineMap: widget.onlineMap,
    saved: widget.saved,
  );

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    // الضغط على إشعار الصلاة على النبي يفتح شاشتها مباشرة.
    NavigationService.listen(_openRoute);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      _checkPendingRoute();
      _state.syncAyahFromNative();
      _initNative();
    });
    // التطبيق ممكن يفضل مفتوح بعد منتصف الليل — نحدّث فترات الإحصائيات
    // وعلامات الصلوات كل دقيقة بدل ما تفضل بقيم اليوم اللي فات.
    _dayTimer = Timer.periodic(
      const Duration(minutes: 1),
      (_) => _state.refreshDaily(),
    );
    // تحميل المساجد في الخلفية بعد أول إطار — مش بيأخّر الإقلاع.
    if (widget.mosques == null) _loadMosques();
  }

  /// تحميل فهرس المساجد — الفشل بيظهر للمستخدم مع زر إعادة محاولة
  /// بدل ما يتبلع بصمت وتفضل «أقرب جامع» فاضية للأبد.
  Future<void> _loadMosques() async {
    try {
      final index = await MosqueIndex.load();
      if (!mounted) return;
      if (_mosquesFailed) setState(() => _mosquesFailed = false);
      _state.attachMosques(index);
    } catch (error, stack) {
      debugPrint('Mishkat: فشل تحميل فهرس المساجد — $error\n$stack');
      if (mounted) setState(() => _mosquesFailed = true);
    }
  }

  Future<void> _checkPendingRoute() async {
    final route = _queuedRoute ?? await NavigationService.takePendingRoute();
    if (route == null || route.isEmpty) return;
    await _openRoute(route);
  }

  Future<void> _openRoute(String route) async {
    if (!mounted) return;
    if (_routeOpen) return;
    if (route != 'salawat' && route != 'adhan') return;
    final nav = _navigatorKey.currentState;
    if (nav == null) {
      _queuedRoute = route;
      return;
    }
    _queuedRoute = null;
    _routeOpen = true;
    final Widget screen = route == 'adhan'
        ? const AdhanScreen()
        : const SalawatScreen();
    // لا ننتظر إغلاق الشاشة — لازم النداء يرجع فورًا للقناة الأصلية.
    unawaited(
      nav
          .push(MaterialPageRoute<void>(builder: (_) => screen))
          .whenComplete(() => _routeOpen = false),
    );
  }

  bool? _lastExact;

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPendingRoute();
      _state.syncAyahFromNative();
      _state.refreshDaily();
      // لو المستخدم رجع من إعدادات النظام بعد ما فعّل «المنبّهات الدقيقة»،
      // نعيد تسجيل المنبّهات فورًا بدل ما تفضل مؤجّلة لحد فتح التطبيق الجاي.
      NotificationService.canExact().then((exact) {
        if (_lastExact != null && _lastExact != exact) {
          NotificationService.rearm();
        }
        _lastExact = exact;
      });
    }
  }

  /// أول فحص بعد الإقلاع: نطلب إذن الإشعارات وبعدها نزامن كل الإعدادات
  /// من الحالة الحالية (مش من نسخة قديمة) — عشان أي تعديل عمله المستخدم
  /// بسرعة ما يتكتبش فوقه.
  Future<void> _initNative() async {
    await NotificationService.requestPermission();
    await _state.applyNativeSettings();
  }

  @override
  void dispose() {
    _dayTimer?.cancel();
    WidgetsBinding.instance.removeObserver(this);
    NavigationService.clear();
    _state.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: _state,
      child: AnimatedBuilder(
        animation: _state,
        builder: (context, _) {
          return MaterialApp(
            navigatorKey: _navigatorKey,
            title: 'مِشكاة',
            debugShowCheckedModeBanner: false,
            theme: buildMishkatTheme(),
            locale: const Locale('ar', 'EG'),
            supportedLocales: const [Locale('ar', 'EG'), Locale('en', 'US')],
            localizationsDelegates: const [
              GlobalMaterialLocalizations.delegate,
              GlobalWidgetsLocalizations.delegate,
              GlobalCupertinoLocalizations.delegate,
            ],
            builder: (context, child) {
              final media = MediaQuery.of(context);
              return Directionality(
                textDirection: TextDirection.rtl,
                child: MediaQuery(
                  data: media.copyWith(
                    // مقياس التطبيق بيتركّب فوق مقياس خط النظام بدل ما
                    // يلغيه — إعداد إمكانية الوصول في الجهاز يفضل محترمًا.
                    textScaler: _CombinedTextScaler(
                      base: media.textScaler,
                      factor: _state.textScale,
                    ),
                  ),
                  child: Stack(
                    children: [
                      child ?? const SizedBox.shrink(),
                      if (_mosquesFailed)
                        Positioned(
                          left: 16,
                          right: 16,
                          bottom: 96 + media.padding.bottom,
                          child: Material(
                            color: Colors.transparent,
                            child: Container(
                              padding: const EdgeInsets.fromLTRB(14, 10, 8, 10),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(16),
                                color: const Color(0xE61A2430),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.14),
                                ),
                              ),
                              child: Row(
                                children: [
                                  const Icon(
                                    Icons.mosque_outlined,
                                    size: 18,
                                    color: Color(0xFFE8B45A),
                                  ),
                                  const SizedBox(width: 10),
                                  const Expanded(
                                    child: Text(
                                      'تعذّر تحميل فهرس المساجد — «أقرب جامع» مش متاح دلوقتي.',
                                      style: TextStyle(
                                        fontSize: 12,
                                        color: Colors.white,
                                      ),
                                    ),
                                  ),
                                  TextButton(
                                    onPressed: () {
                                      setState(() => _mosquesFailed = false);
                                      _loadMosques();
                                    },
                                    child: const Text('إعادة المحاولة'),
                                  ),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              );
            },
            home: NotificationGate(
              child: _state.onboarded
                  ? const RootShell()
                  : OnboardingScreen(onDone: _state.finishOnboarding),
            ),
          );
        },
      ),
    );
  }
}

/// مقياس خط مركّب: مقياس نظام التشغيل (إمكانية الوصول) مضروبًا في مقياس
/// التطبيق، مع قصّ الناتج الكلي عشان التخطيط ما يتكسرش عند القيم القصوى.
class _CombinedTextScaler extends TextScaler {
  const _CombinedTextScaler({required this.base, required this.factor});

  final TextScaler base;
  final double factor;

  @override
  double scale(double fontSize) {
    final safeFactor = factor.isFinite ? factor.clamp(0.8, 1.5) : 1.0;
    final scaled = base.scale(fontSize) * safeFactor;
    return scaled.clamp(fontSize * 0.8, fontSize * 2.2);
  }

  @override
  double get textScaleFactor => scale(1);

  @override
  bool operator ==(Object other) =>
      other is _CombinedTextScaler &&
      other.base == base &&
      other.factor == factor;

  @override
  int get hashCode => Object.hash(base, factor);
}
