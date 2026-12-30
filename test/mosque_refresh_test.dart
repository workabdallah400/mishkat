import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/mosques.dart';
import 'package:mishkat/screens/mosque.dart';
import 'package:mishkat/state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  late MosqueIndex index;

  setUpAll(() async {
    index = await MosqueIndex.load();
  });

  testWidgets('قائمة أقرب جامع تتحدث تلقائيًا عند وصول الفهرس', (tester) async {
    final state = AppState();

    await tester.pumpWidget(
      MaterialApp(
        home: AppScope(
          state: state,
          child: const MosqueScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));

    // الفهرس لسه مش جاي — حالة تحميل صريحة، مش «مفيش مساجد».
    expect(find.textContaining('بنحمّل فهرس المساجد'), findsWidgets);
    expect(find.textContaining('مفيش مساجد مسجّلة قريبة'), findsNothing); 

    state.attachMosques(index);

    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    // بدون أي ضغطة من المستخدم القائمة اتملّت.
    expect(
      find.textContaining('مفيش مساجد مسجّلة قريبة'),
      findsNothing,
    );
  });

  testWidgets('رأس «أقرب جامع» ما يعملش overflow على عرض ٣٦٠dp', (tester) async {
    // شاشات كتير (زي Realme RMX3834) عرضها ٣٦٠dp — الصف لازم يتقلّص بأمان.
    tester.view.physicalSize = const Size(720, 1600);
    tester.view.devicePixelRatio = 2.0;
    addTearDown(tester.view.reset);

    final state = AppState();
    state.attachMosques(index);
    await tester.pumpWidget(
      MaterialApp(
        home: AppScope(
          state: state,
          child: const MosqueScreen(),
        ),
      ),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 100));

    expect(tester.takeException(), isNull);
    expect(find.text('أقرب جامع'), findsOneWidget);
  });
}