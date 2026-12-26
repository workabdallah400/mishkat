import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/state.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const notif = MethodChannel('mishkat/notifications');
  const store = MethodChannel('mishkat/store');

  setUp(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notif, (call) async => true);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(store, (call) async => null);
  });

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(notif, null);
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(store, null);
  });

  test('الاسترجاع آمن مع أنواع تالفة وقيم خارج المدى', () {
    final state = AppState(
      saved: {
        'ayahIndex': 'bad',
        'ayahsDone': -10,
        'todayAyahs': 999999,
        'textScale': 'big',
        'quietStartHour': 99,
        'quietEndHour': -3,
        'salawatInterval': 99999,
        'statsDay': 123,
        'bookmarks': ['x', 3, 99999, 3],
        'completedPrayers': ['الفجر', 5],
        'reciter': 'evil',
        'prayerAreaName': 'Nowhere',
        'completedPrayersDay': 42,
        'completedWards': 'abc',
      },
    );

    expect(state.ayahIndex, 0);
    expect(state.ayahsDone, 0);
    // statsDay تالف/مجهول ⇒ فترات الإحصائيات تبدأ من جديد (بدون رمي خطأ).
    expect(state.todayAyahs, 0);
    expect(state.textScale, 1.0);
    expect(state.quietStartHour, 23);
    expect(state.quietEndHour, 0);
    expect(state.salawatInterval, 1440);
    expect(state.bookmarks, [3]);
    expect(state.completedPrayers, {'الفجر'});
    expect(state.reciter, 'Alafasy_128kbps');
    expect(state.prayerAreaName, isNull);
    expect(state.completedWards, 0);
  });

  test('آخر فترة للصلاة على النبي بتترجع حتى لو التذكير متوقف', () {
    final state = AppState(
      saved: {'salawatInterval': 0, 'salawatLastInterval': 60},
    );
    expect(state.salawatInterval, 0);
    expect(state.salawatLastInterval, 60);
  });

  test('الأحاديث المحفوظة بتترجع كاملة بعد النسخ والاسترجاع', () {
    final first = AppState();
    first.toggleSavedHadeeth(120);
    first.toggleSavedHadeeth(45);
    first.toggleSavedHadeeth(900);
    // الأحدث أولًا.
    expect(first.savedHadeeths, [900, 45, 120]);

    final backup = first.toBackupJson();
    final json = jsonDecode(jsonEncode(backup)) as Map<String, dynamic>;
    final restored = AppState(saved: AppState.validateBackup(json)!);

    expect(restored.savedHadeeths, [900, 45, 120]);
    expect(restored.isHadeethSaved(45), isTrue);
    expect(restored.isHadeethSaved(901), isFalse);
  });

  test('علامات الصلوات بتتصفّر لما اليوم يتغير', () {
    final state = AppState(
      saved: {
        'completedPrayers': ['الفجر', 'الظهر'],
        'completedPrayersDay': '2000-01-01',
      },
    );
    expect(state.completedPrayers, isEmpty);
  });

  test('ترحيل العلامات القديمة بدون تاريخ ما يمسحش علامات اليوم', () {
    final state = AppState(
      saved: {
        'completedPrayers': ['الفجر'],
      },
    );
    expect(state.completedPrayers, {'الفجر'});
  });

  test('ورد اليوم ما يتكررش في نفس اليوم وبيقص عند نهاية المصحف', () {
    final state = AppState();
    state.ayahsDone = AppState.totalAyahs - 6;
    state.completedWards = 29;

    expect(state.completeDaily(), isTrue);
    expect(state.ayahsDone, AppState.totalAyahs);
    expect(state.completedWards, state.khatmaDays);
    expect(state.khatmaComplete, isTrue);

    // نفس اليوم — ممنوع يضيف تاني.
    expect(state.completeDaily(), isFalse);
    expect(state.ayahsDone, AppState.totalAyahs);
  });

  test('بدء ختمة جديدة بيصفّر تقدّم الختمة فقط', () {
    final state = AppState();
    state.ayahsDone = AppState.totalAyahs;
    state.ayahIndex = 100;
    state.completedWards = 30;
    state.salawatCount = 42;

    state.startNewKhatma();

    expect(state.ayahsDone, 0);
    expect(state.ayahIndex, 0);
    expect(state.completedWards, 0);
    expect(state.dayNumber, 1);
    expect(state.salawatCount, 42);
  });

  test('الاستيراد بيستبدل كل الحالة ومفيش بقايا', () async {
    final state = AppState();
    state.toggleBookmark(5);
    state.togglePrayer('الفجر');
    state.setTextScale(1.3);

    final ok = await state.restoreFromJson({
      'ayahIndex': 10,
      'ayahsDone': 10,
      'salawatCount': 3,
      'tasbihCount': 4,
      'todayAyahs': 2,
      'weekAyahs': 9,
      'reciter': 'Alafasy_128kbps',
      'khatmaDays': 30,
      'onboarded': true,
    });

    expect(ok, isTrue);
    expect(state.bookmarks, isEmpty);
    expect(state.completedPrayers, isEmpty);
    expect(state.ayahsDone, 10);
    // قيمة ناقصة في النسخة ترجع للافتراضي مش تتسرب من الحالة الحالية.
    expect(state.textScale, 1.0);
  });

  test('استيراد JSON مش نسخة صالحة بيترفض من غير ما يلمس الحالة', () async {
    final state = AppState();
    state.ayahsDone = 77;

    expect(await state.restoreFromJson({}), isFalse);
    expect(await state.restoreFromJson({'foo': 1, 'bar': 2}), isFalse);
    expect(state.ayahsDone, 77);
  });
}