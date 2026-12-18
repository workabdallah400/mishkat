import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/data.dart';
import 'package:mishkat/state.dart';
import 'package:mishkat/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const notif = MethodChannel('mishkat/notifications');
  const store = MethodChannel('mishkat/store');

  final storeCalls = <String>[];
  Map<String, Object?> loadEnvelope = {'status': 'empty'};
  var loadThrows = false;

  setUp(() async {
    storeCalls.clear();
    loadEnvelope = {'status': 'empty'};
    loadThrows = false;
    appNow = DateTime.now;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notif, (call) async => true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(store, (call) async {
          storeCalls.add(call.method);
          if (call.method == 'load') {
            if (loadThrows) throw PlatformException(code: 'boom');
            return loadEnvelope;
          }
          return true;
        });
    // تصفير أي وضع حماية متبقي من اختبار سابق.
    await Store.load();
    storeCalls.clear();
  });

  tearDown(() {
    appNow = DateTime.now;
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notif, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(store, null);
  });

  test('textScale بيتقص لمدى السلايدر عند الاسترجاع والتعيين', () {
    expect(AppState(saved: {'textScale': 2.0}).textScale, 1.3);
    expect(AppState(saved: {'textScale': 0.5}).textScale, 0.9);
    final state = AppState();
    state.setTextScale(5);
    expect(state.textScale, 1.3);
    state.setTextScale(0.1);
    expect(state.textScale, 0.9);
  });

  test('عدّاد الصلاة على النبي بيتصفّر مع تغيّر اليوم', () {
    appNow = () => DateTime(2026, 12, 19, 10);
    final old = AppState(
      saved: {'salawatCount': 50, 'salawatDay': '2026-12-18'},
    );
    expect(old.salawatCount, 0);
    old.addSalawat();
    expect(old.salawatCount, 1);
    expect(old.toJson()['salawatDay'], '2026-12-19');

    // ترحيل بيانات قديمة بدون يوم: العدّاد يفضل باعتباره بتاع النهارده.
    final legacy = AppState(saved: {'salawatCount': 50});
    expect(legacy.salawatCount, 50);
  });

  test('عدّادات الأذكار بتتحفظ وتترجع وتتمسح بالصفر', () {
    final state = AppState();
    state.setAdhkarCounter('adhkar:morning:0', 33);
    state.setAdhkarCounter('tasbih:cycle', 2);
    expect(state.toJson()['adhkarCounters'], {
      'adhkar:morning:0': 33,
      'tasbih:cycle': 2,
    });

    final restored = AppState(saved: state.toJson());
    expect(restored.adhkarCounters['adhkar:morning:0'], 33);

    restored.setAdhkarCounter('adhkar:morning:0', 0);
    expect(restored.adhkarCounters.containsKey('adhkar:morning:0'), isFalse);
  });

  test('تم بعد الاكتمال ما تزودش إحصائيات والسابقة بتنقص باتساق', () {
    appNow = () => DateTime(2026, 12, 19, 10);
    final state = AppState(
      saved: {
        'ayahIndex': 10,
        'ayahsDone': AppState.totalAyahs,
        'todayAyahs': 3,
        'todayLetters': 105,
        'weekAyahs': 5,
        'totalLetters': 1000,
        'statsDay': '2026-12-19',
        'statsWeek': '2026-W50',
      },
    );
    state.completeAyah();
    state.completeAyah();
    expect(state.ayahsDone, AppState.totalAyahs);
    expect(state.todayAyahs, 3);
    expect(state.weekAyahs, 5);
    expect(state.todayLetters, 105);
    expect(state.totalLetters, 1000);

    state.previousAyah();
    expect(state.ayahsDone, AppState.totalAyahs - 1);
    expect(state.todayAyahs, 2);
    expect(state.weekAyahs, 4);
    expect(state.todayLetters, 70);
    expect(state.totalLetters, 965);
  });

  test('التحقق من النسخة: غلاف بإصدار ونسخة قديمة صالحة بس', () {
    final state = AppState();
    state.ayahsDone = 42;
    final exported = state.toBackupJson();
    expect(exported['mishkatBackupVersion'], AppState.backupVersion);
    expect(AppState.validateBackup(exported)?['ayahsDone'], 42);
    expect(AppState.validateBackup(state.toJson())?['ayahsDone'], 42);
    expect(AppState.validateBackup({}), isNull);
    expect(AppState.validateBackup({'ayahsDone': 1}), isNull);
    expect(
      AppState.validateBackup({
        'mishkatBackupVersion': 99,
        'data': state.toJson(),
      }),
      isNull,
    );
    expect(
      AppState.validateBackup({'mishkatBackupVersion': 1, 'data': {}}),
      isNull,
    );
  });

  test('تلف بدون نسخة: الحفظ يتحول للاسترجاع ومش بيلمس الأصل', () async {
    loadEnvelope = {
      'status': 'corrupt',
      'json': '{"ayahsDone":9}',
      'corrupt': '{تالف',
    };
    final loaded = await Store.load();
    expect(loaded.status, StoreLoadStatus.corrupt);
    expect(loaded.data?['ayahsDone'], 9);
    expect(loaded.corruptRaw, '{تالف');
    expect(Store.writeProtected, isTrue);

    storeCalls.clear();
    await Store.save({'ayahsDone': 0});
    expect(storeCalls, ['saveProtected']);

    await Store.clearWriteProtection();
    expect(Store.writeProtected, isFalse);
    storeCalls.clear();
    await Store.save({'ayahsDone': 1});
    expect(storeCalls, ['save']);
  });

  test('فشل التحميل بيفعّل الحماية بدل البدء الافتراضي فوق الأصل', () async {
    loadThrows = true;
    final loaded = await Store.load();
    expect(loaded.status, StoreLoadStatus.failed);
    expect(Store.writeProtected, isTrue);
    storeCalls.clear();
    await Store.save({'ayahsDone': 0});
    expect(storeCalls, ['saveProtected']);
  });
}
