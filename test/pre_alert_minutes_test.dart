import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/data.dart';
import 'package:mishkat/notifications.dart';
import 'package:mishkat/state.dart';

/// تنبيه ما قبل الأذان صار عدّاد دقائق يختاره المستخدم (٠–٣٠ دقيقة).
/// ٠ معناه «التنبيه متوقف» — نفس معنى المفتاح القديم `preAlert = false`.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('mishkat/notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    appNow = DateTime.now;
  });

  test('المدى المسموح: ٠–٣٠ دقيقة، والافتراضي ١٠', () {
    expect(AppState.preAlertMinutesMin, 0);
    expect(AppState.preAlertMinutesMax, 30);
    expect(AppState.preAlertMinutesDefault, 10);
  });

  test('قيمة الدقائق تدخل في فرق الوقت المرسل للقناة الأصلية', () {
    appNow = () => DateTime(2026, 12, 19, 0, 30);
    final prayers = NotificationService.buildPrayersForTesting(
      1,
      null,
      preAlertMinutes: 25,
    );
    expect(prayers, isNotEmpty);
    for (final p in prayers) {
      final pre = p['preTimeMillis'] as int?;
      expect(pre, isNotNull);
      expect((p['timeMillis']! as int) - pre!, 25 * 60 * 1000);
    }
  });

  test('٠ دقيقة يوقف التنبيه تمامًا', () {
    appNow = () => DateTime(2026, 12, 19, 0, 30);
    final prayers = NotificationService.buildPrayersForTesting(
      1,
      null,
      preAlertMinutes: 0,
    );
    expect(prayers, isNotEmpty);
    for (final p in prayers) {
      expect(p.containsKey('preTimeMillis'), isFalse);
    }
  });

  test('إعدادات الحساب تحمل الدقائق بدل العَلم', () {
    final config = NotificationService.prayerConfig(
      enabled: true,
      days: 30,
      preAlertMinutes: 7,
    );
    expect(config['preAlertMinutes'], 7);
    expect(config['preAlert'], isTrue);

    final off = NotificationService.prayerConfig(
      enabled: true,
      days: 30,
      preAlertMinutes: 0,
    );
    expect(off['preAlertMinutes'], 0);
    expect(off['preAlert'], isFalse);
  });

  test('الحالة: الدقائق تُقصّ للمدى وتُحفظ وتُسترجع', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => true);
    final state = AppState();
    expect(state.preAlertMinutes, 10);
    expect(state.preAlertEnabled, isTrue);

    state.setPreAlertMinutes(99);
    expect(state.preAlertMinutes, 30);
    state.setPreAlertMinutes(-5);
    expect(state.preAlertMinutes, 0);

    state.setPreAlertMinutes(20);
    state.togglePreAlertEnabled(false);
    final restored = AppState();
    await restored.restoreFromJson(state.toJson());
    expect(restored.preAlertMinutes, 20);
    expect(restored.preAlertEnabled, isFalse);

    // ٠ دقيقة يعني مفيش تنبيه حتى لو العَلم مفتوح.
    expect(restored.effectivePreAlertMinutes, 0);
  });

  test('ترحيل النسخ القديمة: preAlert=false ⇒ ٠، preAlert=true ⇒ ١٠', () async {
    messenger.setMockMethodCallHandler(channel, (call) async => true);
    // خريطة نسخة قديمة صالحة (٨ مفاتيح معروفة على الأقل) بمفتاح preAlert فقط.
    Map<String, dynamic> legacy(bool preAlert) => {
          'preAlert': preAlert,
          'azanEnabled': true,
          'quietHours': true,
          'fridayKahf': true,
          'adhkarReminder': true,
          'ayahOnUnlock': true,
          'salawatLoud': true,
          'glassMotion': true,
          'paperMode': false,
        };

    final off = AppState();
    expect(await off.restoreFromJson(legacy(false)), isTrue);
    expect(off.preAlertEnabled, isFalse);
    expect(off.preAlertMinutes, 10);
    expect(off.effectivePreAlertMinutes, 0);

    final on = AppState();
    expect(await on.restoreFromJson(legacy(true)), isTrue);
    expect(on.preAlertEnabled, isTrue);
    expect(on.preAlertMinutes, 10);
    expect(on.effectivePreAlertMinutes, 10);
  });

  test('الجدولة تبعت الدقائق في الإعدادات', () async {
    appNow = () => DateTime(2026, 12, 19, 0, 30);
    MethodCall? captured;
    messenger.setMockMethodCallHandler(channel, (call) async {
      if (call.method == 'schedulePrayers') captured = call;
      return true;
    });
    await NotificationService.schedulePrayers(days: 1, preAlertMinutes: 15);
    final args = captured!.arguments as Map<dynamic, dynamic>;
    final config = args['config'] as Map<dynamic, dynamic>;
    expect(config['preAlertMinutes'], 15);
    final first = (args['prayers'] as List).first as Map<dynamic, dynamic>;
    expect(
      (first['timeMillis'] as int) - (first['preTimeMillis'] as int),
      15 * 60 * 1000,
    );
  });
}
