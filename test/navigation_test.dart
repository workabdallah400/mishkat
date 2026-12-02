import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/app.dart';
import 'package:mishkat/mosques.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  testWidgets('الضغط على إشعار الصلاة على النبي يفتح شاشتها', (tester) async {
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    const channel = MethodChannel('mishkat/navigation');
    final messenger =
        TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
    messenger.setMockMethodCallHandler(channel, (call) async => null);
    addTearDown(() => messenger.setMockMethodCallHandler(channel, null));

    await tester.pumpWidget(
      MishkatApp(mosques: MosqueIndex.fromPlaces(const [])),
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    await messenger.handlePlatformMessage(
      'mishkat/navigation',
      const StandardMethodCodec().encodeMethodCall(
        const MethodCall('openRoute', 'salawat'),
      ),
      (_) {},
    );
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    expect(find.text('الصلاة على النبي ﷺ'), findsOneWidget);
  });
}
