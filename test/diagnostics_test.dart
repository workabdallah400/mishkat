import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/screens/diagnostics.dart';

/// اختبارات شاشة تشخيص التنبيه: التحميل، رسالة التأخير بعد ٤ ثوانٍ،
/// الفشل مع زر إعادة المحاولة، ونجاح المحاولة الثانية.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();
  const channel = MethodChannel('mishkat/notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  Widget wrap() => const MaterialApp(
        home: Directionality(
          textDirection: TextDirection.rtl,
          child: DiagnosticsScreen(),
        ),
      );

  testWidgets('يعرض حالة النظام بعد وصول التشخيص', (tester) async {
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'diagnostics') {
        return <String, dynamic>{
          'notifications': true,
          'exact': true,
          'healJob': true,
          'ringerMode': 'normal',
          'dnd': 1,
          'powerSave': false,
          'ignoringBattery': true,
          'quietEnabled': false,
          'quietNow': false,
          'salawatLoud': true,
          'ayahService': true,
          'overlay': true,
          'adhanVoice': 'harak',
          'channels': <String, dynamic>{},
        };
      }
      return null;
    });

    await tester.pumpWidget(wrap());
    await tester.pump();
    await tester.pump();

    expect(find.text('تشخيص التنبيه'), findsOneWidget);
    expect(find.text('الإشعارات'), findsOneWidget);
    expect(find.text('مفعّلة'), findsOneWidget);
    expect(find.text('تعذّر قراءة حالة التنبيهات من النظام — جرّب تاني.'), findsNothing);
  });

  testWidgets('الرد البطيء يعرض رسالة التأخير وزر إعادة المحاولة', (
    tester,
  ) async {
    final pending = Completer<Map<String, dynamic>>();
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'diagnostics') return pending.future;
      return null;
    });

    await tester.pumpWidget(wrap());
    await tester.pump(const Duration(seconds: 1));
    expect(find.textContaining('بنقرأ حالة التنبيهات'), findsOneWidget);

    // بعد ٤ ثوانٍ تظهر رسالة «الرد بيتأخر» وزر المحاولة.
    await tester.pump(const Duration(seconds: 4));
    expect(find.textContaining('الرد بيتأخر'), findsOneWidget);
    expect(find.text('إعادة المحاولة'), findsOneWidget);

    // لما الرد يوصل الشاشة تعرض البيانات بدل حالة الانتظار.
    pending.complete(<String, dynamic>{
      'notifications': true,
      'ringerMode': 'normal',
      'dnd': 1,
    });
    await tester.pump();
    await tester.pump();
    expect(find.text('مفعّلة'), findsOneWidget);
    expect(find.textContaining('الرد بيتأخر'), findsNothing);
  });

  testWidgets('الفشل يعرض الرسالة وزر إعادة المحاولة يعمل', (tester) async {
    var fail = true;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'diagnostics') {
        if (fail) throw PlatformException(code: 'boom');
        return <String, dynamic>{
          'notifications': true,
          'ringerMode': 'normal',
          'dnd': 1,
        };
      }
      return null;
    });

    await tester.pumpWidget(wrap());
    await tester.pump();
    await tester.pump();

    expect(
      find.text('تعذّر قراءة حالة التنبيهات من النظام — جرّب تاني.'),
      findsOneWidget,
    );
    expect(find.text('إعادة المحاولة'), findsOneWidget);

    fail = false;
    await tester.tap(find.text('إعادة المحاولة'));
    await tester.pump();
    await tester.pump();
    await tester.pump();

    expect(find.text('مفعّلة'), findsOneWidget);
    expect(
      find.text('تعذّر قراءة حالة التنبيهات من النظام — جرّب تاني.'),
      findsNothing,
    );
  });
}
