import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('mishkat/notifications');
  const storeChannel = MethodChannel('mishkat/store');
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, (call) async {
          calls.add(call);
          if (call.method == 'takeAyahAdvances') {
            return {'index': 15, 'advances': 4};
          }
          return true;
        });
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(storeChannel, (call) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(storeChannel, null);
  });

  test('completeAyah وcompleteDaily يحدثان الفهرس والتقدم بدقة', () {
    final state = AppState();
    state.completeAyah();
    expect(state.ayahIndex, 1);
    expect(state.ayahsDone, 1);

    final daily = state.dailyTarget;
    state.completeDaily();
    expect(state.ayahIndex, 1 + daily);
    expect(state.ayahsDone, 1 + daily);
    expect(calls.where((c) => c.method == 'setAyahIndex').length, 2);
  });

  test('syncAyahFromNative يزامن التقدم المسجل من آية الفتح', () async {
    final state = AppState();
    state.ayahIndex = 11;
    state.ayahsDone = 11;

    await state.syncAyahFromNative();

    expect(state.ayahIndex, 15);
    expect(state.ayahsDone, 15);
  });
}
