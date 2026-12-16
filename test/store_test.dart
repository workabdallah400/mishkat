import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/store.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  const channel = MethodChannel('mishkat/store');

  void mock(Future<Object?> Function(MethodCall call) handler) {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, handler);
  }

  tearDown(() {
    TestDefaultBinaryMessengerBinding.instance.defaultBinaryMessenger
        .setMockMethodCallHandler(channel, null);
  });

  test('ok: بترجع البيانات مع الحالة الصحيحة', () async {
    mock((call) async => {
      'status': 'ok',
      'json': '{"ayahsDone":5,"khatmaDays":30}',
    });
    final result = await Store.load();
    expect(result.status, StoreLoadStatus.ok);
    expect(result.data?['ayahsDone'], 5);
  });

  test('recovered: البيانات التالفة بترجع نسخة احتياطية', () async {
    mock((call) async => {
      'status': 'recovered',
      'json': '{"ayahsDone":12}',
    });
    final result = await Store.load();
    expect(result.status, StoreLoadStatus.recovered);
    expect(result.data?['ayahsDone'], 12);
  });

  test('corrupt: مفيش بيانات ومفيش نسخة — منرجعش null كأنه أول تشغيل', () async {
    mock((call) async => {'status': 'corrupt', 'corrupt': '{تالف'});
    final result = await Store.load();
    expect(result.status, StoreLoadStatus.corrupt);
    expect(result.data, isNull);
    expect(result.corruptRaw, '{تالف');
    expect(Store.writeProtected, isTrue);
  });

  test('empty: أول تشغيل', () async {
    mock((call) async => {'status': 'empty'});
    final result = await Store.load();
    expect(result.status, StoreLoadStatus.empty);
    expect(result.data, isNull);
  });

  test('failed: فشل القناة الأصلية بيتميّز عن أول تشغيل', () async {
    mock((call) async => throw PlatformException(code: 'boom'));
    final result = await Store.load();
    expect(result.status, StoreLoadStatus.failed);
    expect(result.data, isNull);
  });
}