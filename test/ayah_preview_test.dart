import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/notifications.dart';

/// «جرّب آية الفتح» في الإعدادات بينادي NotificationService.showAyahNow()
/// اللي بيبعت أمر `showAyahNow` على قناة `mishkat/notifications` الأصلية؛
/// وهناك (NotificationBridge) بيفتح شاشة AyahActivity الحقيقية في وضع
/// المعاينة مباشرةً بدل إشعار ملء الشاشة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('mishkat/notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('showAyahNow يبعت أمر showAyahNow على قناة mishkat/notifications', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });

    await NotificationService.showAyahNow();

    expect(calls, hasLength(1));
    expect(calls.single.method, 'showAyahNow');
    // من غير وسائط: الأصلية بتقرأ الفهرس الحالي بنفسها وتمرّر علم المعاينة.
    expect(calls.single.arguments, isNull);
  });

  test('كل ضغطة «جرّب آية الفتح» تبعت الأمر من جديد', () async {
    var count = 0;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'showAyahNow') count++;
      return true;
    });

    await NotificationService.showAyahNow();
    await NotificationService.showAyahNow();

    expect(count, 2);
  });

  test('فشل القناة (PlatformException) ما يرميش خطأ من showAyahNow', () async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      throw PlatformException(code: 'error', message: 'channel down');
    });

    await expectLater(NotificationService.showAyahNow(), completes);
  });

  test('القناة مش متاحة خالص ما ترميش خطأ', () async {
    // بدون mock: القناة غير المسجّلة بترجع MissingPluginException،
    // وshowAyahNow بيبتلعها بهدوء.
    await expectLater(NotificationService.showAyahNow(), completes);
  });
}
