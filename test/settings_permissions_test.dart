import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/screens/permissions.dart';
import 'package:mishkat/screens/settings.dart';
import 'package:mishkat/state.dart';

/// اختبارات تبسيط الإعدادات وشاشة «الأذونات»:
/// الصفوف المحذوفة مش موجودة، ومدخل «الأذونات» بيفتح شاشة الأذونات بكل
/// الأذونات وحالاتها، والحالة بتتحدّث عند الرجوع للتطبيق وبالسحب للتحديث.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const notif = MethodChannel('mishkat/notifications');
  const location = MethodChannel('mishkat/location');
  const store = MethodChannel('mishkat/store');
  const updater = MethodChannel('mishkat/updater');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  late bool notificationsOn;
  late bool exact;
  late bool overlay;
  late bool fullScreen;
  late bool battery;
  late bool locationGranted;
  late bool installAllowed;
  late List<String> calls;

  setUp(() {
    notificationsOn = true;
    exact = false;
    overlay = true;
    fullScreen = true;
    battery = false;
    locationGranted = false;
    installAllowed = false;
    calls = [];

    messenger.setMockMethodCallHandler(notif, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'notificationStatus':
          return <String, dynamic>{'enabled': notificationsOn};
        case 'enabled':
          return notificationsOn;
        case 'canExact':
          return exact;
        case 'canDrawOverlays':
          return overlay;
        case 'canFullScreen':
          return fullScreen;
        case 'isIgnoringBattery':
          return battery;
        case 'canInstallPackages':
          return installAllowed;
        case 'requestPermission':
          notificationsOn = true;
          return true;
      }
      return null;
    });
    messenger.setMockMethodCallHandler(location, (call) async {
      calls.add('location.${call.method}');
      switch (call.method) {
        case 'granted':
          return locationGranted;
        case 'servicesEnabled':
          return true;
        case 'requestPermission':
          locationGranted = true;
          return true;
        case 'current':
          return <String, dynamic>{'lat': 30.05, 'lon': 31.24};
      }
      return null;
    });
    messenger.setMockMethodCallHandler(store, (call) async => null);
    messenger.setMockMethodCallHandler(updater, (call) async {
      switch (call.method) {
        case 'status':
          return <String, dynamic>{
            'versionName': '1.0.4',
            'versionCode': 5,
            'lastDownloaded': null,
          };
        case 'checkNow':
          return false;
        case 'installNow':
          return false;
      }
      return null;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(notif, null);
    messenger.setMockMethodCallHandler(location, null);
    messenger.setMockMethodCallHandler(store, null);
    messenger.setMockMethodCallHandler(updater, null);
  });

  Widget app(AppState state) => AppScope(
    state: state,
    child: MaterialApp(
      home: const Directionality(
        textDirection: TextDirection.rtl,
        child: Scaffold(body: SettingsScreen()),
      ),
    ),
  );

  Future<void> openPermissions(WidgetTester tester) async {
    await tester.pumpWidget(app(AppState()));
    await tester.pump();
    await tester.ensureVisible(find.text('الأذونات'));
    await tester.pump();
    await tester.tap(find.text('الأذونات'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();
  }

  testWidgets('الإعدادات: الصفوف المحذوفة مش موجودة والمدخلات المطلوبة موجودة', (
    tester,
  ) async {
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(app(state));
    await tester.pump();

    for (final removed in const [
      'بدون حساب',
      'بدون تتبّع',
      'تصدير نسخة احتياطية',
      'استيراد نسخة احتياطية',
      'دقة الأذان',
      'شاشة الآية كاملة',
      'الظهور فوق التطبيقات',
      'تشغيل دائم في الخلفية',
      'التشغيل التلقائي',
    ]) {
      expect(find.text(removed), findsNothing, reason: removed);
    }

    for (final kept in const [
      'الأذونات',
      'الخريطة الأونلاين',
      'حذف كل البيانات',
      'جرّب آية الفتح',
      'آية عند فتح الجهاز',
      'تشخيص التنبيه',
      'سياسة الخصوصية',
      'تحديث التطبيق',
    ]) {
      expect(find.text(kept), findsOneWidget, reason: kept);
    }

    // مفيش أي ذكر للحساب أو التتبّع في نصوص الإعدادات.
    expect(find.textContaining('بدون حساب'), findsNothing);
    expect(find.textContaining('بدون تتبّع'), findsNothing);
    expect(find.textContaining('بدون تتبع'), findsNothing);
    expect(find.textContaining('لا حسابات'), findsNothing);
  });

  testWidgets('سياسة الخصوصية بتذكر التحديث من GitHub وتحمّل السلامة', (
    tester,
  ) async {
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(app(state));
    await tester.pump();

    await tester.ensureVisible(find.text('سياسة الخصوصية'));
    await tester.pump();
    await tester.tap(find.text('سياسة الخصوصية'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.textContaining('GitHub'), findsWidgets);
    expect(find.textContaining('عند توفر الإنترنت'), findsWidgets);
    expect(find.textContaining('توقيعه وبصمته'), findsOneWidget);
    expect(find.textContaining('لا حسابات'), findsNothing);
    expect(find.textContaining('لا تتبّع'), findsNothing);
  });

  testWidgets('«تحديث التطبيق» يفحص فورًا من غير فتح المثبّت', (tester) async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(updater, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'status':
          return <String, dynamic>{
            'versionName': '1.0.4',
            'versionCode': 5,
            'lastDownloaded': null,
          };
        case 'checkNow':
          return false;
      }
      return null;
    });
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(app(state));
    await tester.pump();
    await tester.ensureVisible(find.text('تحديث التطبيق'));
    await tester.pump();
    await tester.tap(find.text('تحديث التطبيق'));
    await tester.pump();
    await tester.pump();
    expect(calls, contains('checkNow'));
    expect(calls, isNot(contains('installNow')));
  });

  testWidgets('«تثبيت التحديث» بيظهر لملف جاهز ويفتح المثبّت', (tester) async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(updater, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'status':
          return <String, dynamic>{
            'versionName': '1.0.4',
            'versionCode': 5,
            'status': 'ready',
            'lastDownloaded': 'mishkat-1.0.6+7.apk',
            'latestVersionName': '1.0.6',
          };
        case 'installNow':
          return true;
      }
      return null;
    });
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(app(state));
    await tester.pump();
    await tester.pump();
    await tester.ensureVisible(find.text('تثبيت التحديث'));
    await tester.pump();
    expect(find.textContaining('جاهز للتثبيت'), findsOneWidget);
    await tester.tap(find.text('تثبيت التحديث'));
    await tester.pump();
    await tester.pump();
    expect(calls, contains('installNow'));
    expect(calls, isNot(contains('checkNow')));
  });

  testWidgets('التنزيل على بيانات الهاتف يطلب موافقة صريحة ويعرض الحجم', (
    tester,
  ) async {
    final calls = <String>[];
    messenger.setMockMethodCallHandler(updater, (call) async {
      calls.add(call.method);
      switch (call.method) {
        case 'status':
          return <String, dynamic>{
            'versionName': '1.0.4',
            'versionCode': 5,
            'status': 'available',
            'lastDownloaded': null,
            'latestVersionName': '1.0.6',
            'sizeBytes': 5242880,
            'needsMeteredConsent': true,
          };
        case 'downloadOnMetered':
          return true;
      }
      return null;
    });
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(app(state));
    await tester.pump();
    await tester.ensureVisible(find.text('تحديث التطبيق'));
    await tester.pump();
    expect(find.textContaining('5.0 ميجابايت'), findsOneWidget);
    await tester.tap(find.text('تحديث التطبيق'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 300));
    expect(find.text('تنزيل على بيانات الهاتف؟'), findsOneWidget);
    expect(find.textContaining('5.0 ميجابايت'), findsWidgets);
    await tester.tap(find.textContaining('تنزيل ('));
    await tester.pump();
    await tester.pump();
    expect(calls, contains('downloadOnMetered'));
    expect(calls, isNot(contains('checkNow')));
  });

  testWidgets('صف التحديث بيتابع التنزيل ويتحول للخطأ من غير ما يقفل التطبيق', (
    tester,
  ) async {
    var failed = false;
    messenger.setMockMethodCallHandler(updater, (call) async {
      if (call.method != 'status') return null;
      return failed
          ? <String, dynamic>{
              'versionName': '1.0.4',
              'versionCode': 5,
              'status': 'failed',
              'lastDownloaded': null,
              'latestVersionName': '1.0.6',
              'error': 'download: فشل التنزيل',
            }
          : <String, dynamic>{
              'versionName': '1.0.4',
              'versionCode': 5,
              'status': 'downloading',
              'lastDownloaded': null,
              'latestVersionName': '1.0.6',
              'needsMeteredConsent': false,
            };
    });
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(app(state));
    await tester.pump();
    await tester.ensureVisible(find.text('تحديث التطبيق'));
    await tester.pump();
    expect(find.textContaining('جارٍ تنزيل التحديث'), findsOneWidget);

    // البث خلص بفشل من DownloadManager والصف بيسأل لوحده كل شوية.
    failed = true;
    await tester.pump(const Duration(seconds: 4));
    await tester.pump();
    expect(find.textContaining('آخر محاولة تعذّرت'), findsOneWidget);
    expect(find.textContaining('جارٍ تنزيل التحديث'), findsNothing);
  });

  testWidgets('«الأذونات» بيفتح PermissionsScreen بكل الأذونات وحالاتها', (
    tester,
  ) async {
    await openPermissions(tester);

    expect(find.byType(PermissionsScreen), findsOneWidget);
    for (final label in const [
      'الإشعارات',
      'المنبّهات الدقيقة',
      'الظهور فوق التطبيقات',
      'شاشة كاملة فوق القفل',
      'تشغيل دائم في الخلفية',
      'التشغيل التلقائي (شاومي/HyperOS)',
      'تثبيت التحديثات',
      'الموقع',
    ]) {
      expect(find.text(label), findsOneWidget, reason: label);
    }
    expect(find.textContaining('مش بيتخزّن ولا بيتشارك'), findsOneWidget);
    expect(find.textContaining('توفير الطاقة الفائق'), findsOneWidget);

    // الحالة الأولية: الإشعارات + فوق التطبيقات + الشاشة الكاملة مفعّلة.
    expect(find.text('مفعّل'), findsNWidgets(3));
    // المنبّهات الدقيقة والبطارية وتثبيت التحديثات محتاجين تفعيل.
    expect(find.text('تفعيل'), findsNWidgets(3));
    // سماح للموقع بس (الإشعارات مفعّلة فمش محتاجة أزرار).
    expect(find.text('سماح'), findsOneWidget);
    // التشغيل التلقائي مش بيتكشف من التطبيق: زر «فتح الإعدادات» بس.
    expect(find.text('فتح الإعدادات'), findsOneWidget);
    expect(find.textContaining('مش ممكن نكشف حالته'), findsOneWidget);
  });

  testWidgets('الحالات بتتحدّث عند الرجوع للتطبيق وبالسحب للتحديث', (
    tester,
  ) async {
    final state = AppState();
    addTearDown(state.dispose);
    await tester.pumpWidget(app(state));
    await tester.pump();
    await tester.ensureVisible(find.text('الأذونات'));
    await tester.pump();
    await tester.tap(find.text('الأذونات'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 500));
    await tester.pump();

    expect(find.text('مفعّل'), findsNWidgets(3));

    // المستخدم فعّل المنبّهات الدقيقة والبطارية من إعدادات النظام ورجع للتطبيق.
    exact = true;
    battery = true;
    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();
    await tester.pump();
    expect(find.text('مفعّل'), findsNWidgets(5));

    // زر «سماح» للموقع بيطلب الإذن وبيحدّث الحالة.
    await tester.tap(find.text('سماح'));
    await tester.pump();
    await tester.pump();
    expect(calls, contains('location.requestPermission'));
    expect(find.text('سماح'), findsNothing);
    expect(find.text('مفعّل'), findsNWidgets(6));

    // لو إذن الإشعارات اتقفل من النظام، السحب للتحديث بيعرض «سماح» و«فتح الإعدادات».
    notificationsOn = false;
    final refresh = tester
        .state<RefreshIndicatorState>(find.byType(RefreshIndicator))
        .show();
    await tester.pump();
    await tester.pump(const Duration(seconds: 1));
    await tester.pump(const Duration(seconds: 1));
    await refresh;

    expect(find.text('سماح'), findsOneWidget);
    expect(find.text('فتح الإعدادات'), findsNWidgets(2));
    expect(find.text('مفعّل'), findsNWidgets(5));
  });
}
