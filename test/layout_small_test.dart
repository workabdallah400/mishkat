import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/screens/adhkar.dart';
import 'package:mishkat/screens/qibla.dart';
import 'package:mishkat/state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  void smallScreen(WidgetTester tester) {
    tester.view.physicalSize = const Size(320, 480);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.resetPhysicalSize);
    addTearDown(tester.view.resetDevicePixelRatio);
  }

  testWidgets('القبلة ما تعملش overflow على شاشة قصيرة', (tester) async {
    smallScreen(tester);
    final state = AppState();
    await tester.pumpWidget(
      MaterialApp(
        home: AppScope(state: state, child: const QiblaScreen()),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('اتجاه القبلة'), findsOneWidget);
  });

  testWidgets('المسبحة ما تعملش overflow على شاشة قصيرة', (tester) async {
    smallScreen(tester);
    final state = AppState();
    await tester.pumpWidget(
      MaterialApp(
        home: AppScope(state: state, child: const AdhkarScreen(initialTab: 1)),
      ),
    );
    await tester.pump();
    expect(tester.takeException(), isNull);
    expect(find.text('من ٣٣'), findsOneWidget);
  });
}