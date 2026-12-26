import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/data.dart';
import 'package:mishkat/notifications.dart';

/// اختبارات إصلاحات الجدولة (ع٢/م١٠/ص١) — من غير تشغيل فعلي على جهاز.
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('mishkat/notifications');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;

  tearDown(() {
    messenger.setMockMethodCallHandler(channel, null);
    appNow = DateTime.now;
  });

  test('عنوان تنبيه قبل الصلاة سليم (ص١)', () {
    expect(NotificationService.prePrayerTitle('الفجر'), 'اقترب وقت الفجر');
    expect(NotificationService.prePrayerTitle('العشاء'), 'اقترب وقت العشاء');
  });

  test('قائمة الجدولة: معرّفات وعناوين وتنبيه قبل الصلاة بـ١٠ دقائق', () {
    appNow = () => DateTime(2026, 12, 19, 0, 30);
    final prayers = NotificationService.buildPrayersForTesting(2, null);
    expect(prayers, isNotEmpty);
    // أول يوم: الفجر ١٠٠، الظهر ١٠٢ (الشروق ١٠١ مش صلاة)، العشاء ١٠٥.
    final ids = prayers.map((p) => p['id']).toList();
    expect(ids, containsAll(<int>[100, 102, 103, 104, 105]));
    expect(ids, isNot(contains(101)));
    for (final p in prayers) {
      final title = p['title']! as String;
      final preTitle = p['preTitle']! as String;
      expect(title, startsWith('حان وقت '));
      expect(preTitle, startsWith('اقترب وقت '));
      expect(preTitle, isNot(contains('حان وقت')));
      final pre = p['preTimeMillis'] as int?;
      if (pre != null) {
        expect((p['timeMillis']! as int) - pre, 10 * 60 * 1000);
      }
    }
    // كل الأوقات في المستقبل بالنسبة لساعة الاختبار.
    final nowMillis = DateTime(2026, 12, 19, 0, 30).millisecondsSinceEpoch;
    for (final p in prayers) {
      expect(p['timeMillis']! as int, greaterThan(nowMillis));
    }
  });

  test('إيقاف تنبيه قبل الصلاة ما يبعتش preTimeMillis', () {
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

  test('إعدادات الحساب الأصلية: محافظة وإحداثيات وتنبيه (ع٢)', () {
    final area = egyptAreaByName('الإسكندرية')!;
    final config = NotificationService.prayerConfig(
      enabled: true,
      days: 30,
      area: area,
      preAlertMinutes: 0,
    );
    expect(config['enabled'], isTrue);
    expect(config['days'], 30);
    expect(config['latitude'], area.lat);
    expect(config['longitude'], area.lon);
    expect(config['areaName'], 'الإسكندرية');
    expect(config['preAlert'], isFalse);

    final fallback = NotificationService.prayerConfig(
      enabled: false,
      days: 30,
      preAlertMinutes: 10,
    );
    expect(fallback['enabled'], isFalse);
    expect(fallback['latitude'], defaultLatitude);
    expect(fallback['longitude'], defaultLongitude);
    expect(fallback['areaName'], 'القاهرة');
  });

  test('الجدولة تبعت القائمة والإعدادات معًا للقناة الأصلية', () async {
    appNow = () => DateTime(2026, 12, 19, 0, 30);
    MethodCall? captured;
    messenger.setMockMethodCallHandler(channel, (call) async {
      captured = call;
      return true;
    });
    await NotificationService.schedulePrayers(days: 3, preAlertMinutes: 10);
    expect(captured?.method, 'schedulePrayers');
    final args = captured!.arguments as Map<dynamic, dynamic>;
    expect(args['prayers'], isNotEmpty);
    final config = args['config'] as Map<dynamic, dynamic>;
    expect(config['enabled'], isTrue);
    expect(config['days'], 3);
    expect(config['latitude'], defaultLatitude);
  });

  test('إيقاف الأذان يبعت قائمة فاضية وإعدادات مقفولة', () async {
    MethodCall? captured;
    messenger.setMockMethodCallHandler(channel, (call) async {
      captured = call;
      return true;
    });
    await NotificationService.schedulePrayers(enabled: false);
    final args = captured!.arguments as Map<dynamic, dynamic>;
    expect(args['prayers'], isEmpty);
    final config = args['config'] as Map<dynamic, dynamic>;
    expect(config['enabled'], isFalse);
  });

  test('خطأ الجدولة يتسجّل أصليةً بدل ما يتبلع (م١٠)', () async {
    final calls = <MethodCall>[];
    messenger.setMockMethodCallHandler(channel, (call) async {
      calls.add(call);
      if (call.method == 'schedulePrayers') {
        throw PlatformException(code: 'exact_denied', message: 'مرفوض');
      }
      return true;
    });
    await NotificationService.schedulePrayers(days: 1);
    // التسجيل بيتبعت من غير انتظار — ندي فرصة للمهام المعلّقة.
    await Future<void>.delayed(Duration.zero);
    await Future<void>.delayed(Duration.zero);
    final record = calls.where((c) => c.method == 'recordScheduleError');
    expect(record, hasLength(1));
    final args = record.single.arguments as Map<dynamic, dynamic>;
    expect(args['where'], 'schedulePrayers');
    expect(args['message'], contains('exact_denied'));
  });
}
