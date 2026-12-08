import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/app.dart';

/// Mock بسيط لقنوات الأصلية — يمنع رسائل MissingPluginException في بيئة الاختبار.
void _mockChannels() {
  for (final ch in const [
    'mishkat/store',
    'mishkat/notifications',
    'mishkat/location',
    'mishkat/navigation',
  ]) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(MethodChannel(ch), (call) async {
          if (call.method == 'load') return null;
          if (call.method == 'notificationStatus') return <String, dynamic>{};
          if (call.method == 'enabled') return false;
          return null;
        });
  }
}

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  setUp(_mockChannels);

  tearDown(() {
    for (final ch in const [
      'mishkat/store',
      'mishkat/notifications',
      'mishkat/location',
      'mishkat/navigation',
    ]) {
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
          .setMockMethodCallHandler(MethodChannel(ch), null);
    }
  });

  testWidgets('onboarding pages and CTA', (tester) async {
    await tester.pumpWidget(const MishkatApp());
    await tester.pump(const Duration(milliseconds: 300));

    expect(find.text('نور عند كل فتحة'), findsOneWidget);
    expect(find.text('تخطّي'), findsOneWidget);

    await tester.tap(find.text('التالي'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('صلاة في وقتها'), findsOneWidget);

    await tester.tap(find.text('التالي'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));
    expect(find.text('أقرب جامع، وذكر دائم'), findsOneWidget);
    expect(find.text('ابدأ رحلتك'), findsOneWidget);
  });

  testWidgets('theme uses RTL direction', (tester) async {
    await tester.pumpWidget(const MishkatApp());
    await tester.pump(const Duration(milliseconds: 200));
    final dir = Directionality.of(tester.element(find.text('مِشكاة').first));
    expect(dir, TextDirection.rtl);
  });
}
