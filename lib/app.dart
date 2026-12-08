import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'mosques.dart';
import 'navigation.dart';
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
    this.onlineMap = true,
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
    });
    // تحميل المساجد في الخلفية بعد أول إطار — مش بيأخّر الإقلاع.
    if (widget.mosques == null) {
      MosqueIndex.load()
          .then((index) {
            if (mounted) _state.attachMosques(index);
          })
          .catchError((Object _) {});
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
    nav
        .push(MaterialPageRoute<void>(builder: (_) => screen))
        .whenComplete(() => _routeOpen = false);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) {
      _checkPendingRoute();
      _state.syncAyahFromNative();
    }
  }

  @override
  void dispose() {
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
                    textScaler: TextScaler.linear(_state.textScale),
                  ),
                  child: child ?? const SizedBox.shrink(),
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
