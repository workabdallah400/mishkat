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

class _MountedChild extends StatefulWidget {
  const _MountedChild();

  static int mounts = 0;

  @override
  State<_MountedChild> createState() => _MountedChildState();
}

class _MountedChildState extends State<_MountedChild> {
  @override
  void initState() {
    super.initState();
    _MountedChild.mounts++;
  }

  @override
  Widget build(BuildContext context) => const Text('HOME');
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

  testWidgets('إعادة الفحص عند العودة ما تفككش الشجرة', (tester) async {
    _MountedChild.mounts = 0;
    var calls = 0;
    final second = Completer<Map<String, dynamic>>();

    Future<Map<String, dynamic>> loader() {
      calls++;
      if (calls == 1) return Future.value({'enabled': true});
      return second.future;
    }

    await tester.pumpWidget(
      MaterialApp(
        home: NotificationGate(
          androidOverride: true,
          statusLoader: loader,
          child: const _MountedChild(),
        ),
      ),
    );
    await tester.pump();

    expect(find.text('HOME'), findsOneWidget);
    expect(_MountedChild.mounts, 1);

    tester.binding.handleAppLifecycleStateChanged(AppLifecycleState.resumed);
    await tester.pump();

    // مفيش شاشة تحميل ومفيش إعادة تركيب — الحالة بتتحدّث في مكانها.
    expect(find.byType(CircularProgressIndicator), findsNothing);
    expect(find.text('HOME'), findsOneWidget);
    expect(_MountedChild.mounts, 1);

    second.complete({'enabled': true});
    await tester.pump();
    expect(find.text('HOME'), findsOneWidget);
    expect(_MountedChild.mounts, 1);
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
