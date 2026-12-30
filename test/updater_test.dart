import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/updater.dart';

/// اختبارات الغلاف Dart لقناة `mishkat/updater` (الأصلية في UpdateBridge.kt).
void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('mishkat/updater');
  final messenger =
      TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger;
  final log = <MethodCall>[];

  void mock(Object? Function(MethodCall) handler) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      log.add(call);
      return handler(call);
    });
  }

  void mockThrows(Object error) {
    messenger.setMockMethodCallHandler(channel, (call) async {
      log.add(call);
      throw error;
    });
  }

  setUp(() => log.clear());
  tearDown(() => messenger.setMockMethodCallHandler(channel, null));

  const snapshot = <String, Object?>{
    'versionName': '1.0.4',
    'versionCode': 5,
    'lastDownloaded': 'mishkat-1.0.6+7.apk',
    // بقية حققات اللقطة الكاملة من الأصلية.
    'status': 'ready',
    'installedVersionName': '1.0.4',
    'latestVersionName': '1.0.6',
    'scheduled': true,
  };

  test('status يبعت status ويحوّل الـmap إلى UpdateInfo', () async {
    mock((_) => snapshot);

    final info = await AppUpdater.status();

    expect(log, hasLength(1));
    expect(log.single.method, 'status');
    expect(info, isNotNull);
    expect(info!.versionName, '1.0.4');
    expect(info.versionCode, 5);
    expect(info.lastDownloaded, 'mishkat-1.0.6+7.apk');
    expect(info.hasDownload, isTrue);
  });

  test('status بلا تنزيل سابق → lastDownloaded null', () async {
    mock((_) => <String, Object?>{
      'versionName': '1.0.4',
      'versionCode': 5,
      'lastDownloaded': null,
      'status': 'none',
    });

    final info = await AppUpdater.status();

    expect(info, isNotNull);
    expect(info!.lastDownloaded, isNull);
    expect(info.hasDownload, isFalse);
  });

  test('checkNow يبعت checkNow ويعيد true لما يطلع إصدار أحدث', () async {
    mock((call) => call.method == 'checkNow');

    expect(await AppUpdater.checkNow(), isTrue);
    expect(log.single.method, 'checkNow');
  });

  test('checkNow يعيد false لما ما يطلعش إصدار أحدث أو ترد null', () async {
    mock((_) => false);
    expect(await AppUpdater.checkNow(), isFalse);

    mock((_) => null);
    expect(await AppUpdater.checkNow(), isFalse);
  });

  test('«جاهز للتثبيت» بس لما الحالة ready وملف منزّل فعلًا', () async {
    mock((_) => <String, Object?>{
      'versionName': '1.0.4',
      'versionCode': 5,
      // حتى لو الكود القديم بعت اسم أحدث نسخة، مش معنى إنها منزّلة.
      'lastDownloaded': 'mishkat-1.0.6+7.apk',
      'status': 'available',
      'latestVersionName': '1.0.6',
      'sizeBytes': 5242880,
      'needsMeteredConsent': true,
    });

    final info = await AppUpdater.status();

    expect(info, isNotNull);
    expect(info!.hasDownload, isFalse);
    expect(info.lastDownloaded, isNull);
    expect(info.latestVersionName, '1.0.6');
    expect(info.sizeBytes, 5242880);
    expect(info.needsMeteredConsent, isTrue);
  });

  test('downloadOnMetered يبعت الأمر ويعيد نتيجة الأصلية', () async {
    mock((call) => call.method == 'downloadOnMetered');
    expect(await AppUpdater.downloadOnMetered(), isTrue);
    expect(log.single.method, 'downloadOnMetered');

    mock((_) => null);
    expect(await AppUpdater.downloadOnMetered(), isFalse);
  });

  test('installNow يبعت installNow ويعيد نتيجة الأصلية', () async {
    mock((call) => call.method == 'installNow');
    expect(await AppUpdater.installNow(), isTrue);
    expect(log.single.method, 'installNow');

    mock((_) => false);
    expect(await AppUpdater.installNow(), isFalse);
  });

  test('PlatformException ما يرميش: status → null، checkNow/installNow → false', () async {
    mockThrows(PlatformException(code: 'boom'));

    expect(await AppUpdater.status(), isNull);
    expect(await AppUpdater.checkNow(), isFalse);
    expect(await AppUpdater.downloadOnMetered(), isFalse);
    expect(await AppUpdater.installNow(), isFalse);
  });

  test('القناة غير مسجّلة (MissingPluginException) آمنة', () async {
    // بدون أي mock: الأصلية مش متاحة في الاختبارات.
    expect(await AppUpdater.status(), isNull);
    expect(await AppUpdater.checkNow(), isFalse);
    expect(await AppUpdater.downloadOnMetered(), isFalse);
    expect(await AppUpdater.installNow(), isFalse);
  });

  test('رد غير متوقّع (مش map / ناقص) → null بدل الاستثناء', () async {
    mock((_) => null);
    expect(await AppUpdater.status(), isNull);

    mock((_) => 'not-a-map');
    expect(await AppUpdater.status(), isNull);

    mock((_) => <String, Object?>{'versionName': '1.0.4'});
    expect(await AppUpdater.status(), isNull);
  });
}
