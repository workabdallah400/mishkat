import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/screens/notification_gate.dart';

Widget _wrap(Future<Map<String, dynamic>> Function() loader) {
  return MaterialApp(
    home: NotificationGate(
      androidOverride: true,
      statusLoader: loader,
      child: const Scaffold(body: Text('HOME')),
    ),
  );
}

void main() {
  testWidgets('فشل قراءة الحالة بيدخل التطبيق مع بانر إعادة المحاولة', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(() async => throw Exception('channel down')));
    await tester.pump();

    expect(find.text('HOME'), findsOneWidget);
    expect(find.textContaining('تعذّر قراءة حالة الإشعارات'), findsOneWidget);
    expect(find.byType(CircularProgressIndicator), findsNothing);
  });

  testWidgets('حالة مقفولة معروفة بتعرض بوابة الإشعارات وزر إعادة الفحص', (
    tester,
  ) async {
    await tester.pumpWidget(_wrap(() async => {'enabled': false}));
    await tester.pump();

    expect(find.text('فعّل الإشعارات'), findsOneWidget);
    expect(find.text('إعادة الفحص'), findsOneWidget);
    expect(find.text('HOME'), findsNothing);
  });

  testWidgets('لو القناة ما ردّتش في ٣ ثوانٍ بندخل التطبيق (fail-open)', (
    tester,
  ) async {
    final pending = Completer<Map<String, dynamic>>();
    await tester.pumpWidget(_wrap(() => pending.future));
    await tester.pump();

    expect(find.byType(CircularProgressIndicator), findsOneWidget);

    await tester.pump(const Duration(seconds: 4));

    expect(find.text('HOME'), findsOneWidget);
    expect(find.textContaining('تعذّر قراءة حالة الإشعارات'), findsOneWidget);

    pending.complete({'enabled': true});
    await tester.pump();
  });
}
