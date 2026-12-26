import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/notifications.dart';
import 'package:mishkat/state.dart';

/// اهتزاز الأذان: مفتاح تشغيل ومدّة قصوى (٠–٣٠ دقيقة) — مستقل عن وضع الرنين.
/// الطريقة الأصلية هي التي تُشغّل الاهتزاز فعلًا؛ Dexter هنا يتأكد من الحالة
/// والوسائط المرسلة للقناة.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('mishkat/notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final calls = <MethodCall>[];

  setUp(() {
    calls.clear();
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      return true;
    });
  });

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
  });

  test('الافتراضي: الاهتزاز مقفول والمدّة ٣٠ دقيقة داخل المدى', () {
    final state = AppState();
    expect(state.adhanVibration, isFalse);
    expect(state.adhanVibrationDuration, 30);
    expect(state.adhanVibrationDuration.clamp(1, 30), 30);
  });

  test('تفعيل الاهتزاز يبعت الوسائط للقناة الأصلية', () async {
    final state = AppState();
    state.toggleAdhanVibration(true);
    await Future<void>.delayed(Duration.zero);
    final call = calls.firstWhere((c) => c.method == 'setAdhanVibration');
    expect(call.arguments['enabled'], isTrue);
    expect(call.arguments['durationMinutes'], 30);
  });

  test('تغيير المدّة يُقصّ للمدى ١–٣٠ ويُرسَل', () async {
    final state = AppState();
    state.toggleAdhanVibration(true);
    calls.clear();
    state.setAdhanVibrationDuration(99);
    await Future<void>.delayed(Duration.zero);
    expect(state.adhanVibrationDuration, 30);
    final call = calls.firstWhere((c) => c.method == 'setAdhanVibration');
    expect(call.arguments['durationMinutes'], 30);
  });

  test('الاهتزاز والمدّة يُحفظان ويُسترجعان', () async {
    final state = AppState();
    state.toggleAdhanVibration(true);
    state.setAdhanVibrationDuration(5);
    final json = state.toJson();
    expect(json['adhanVibration'], isTrue);
    expect(json['adhanVibrationDuration'], 5);

    final restored = AppState()..restoreFromJson(json);
    expect(restored.adhanVibration, isTrue);
    expect(restored.adhanVibrationDuration, 5);
  });

  test('إعادة الضبط ترجّع الافتراضي (مقفول/٣٠)', () {
    final state = AppState();
    state.toggleAdhanVibration(true);
    state.setAdhanVibrationDuration(3);
    state.resetAll();
    // resetAll غير متزامن — نفحص الحقول فورًا.
    expect(state.adhanVibration, isFalse);
    expect(state.adhanVibrationDuration, 30);
  });
}
