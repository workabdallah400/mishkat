import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/mosques.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('قياس أداء تحميل المساجد والبحث', () async {
    final loadWatch = Stopwatch()..start();
    final index = await MosqueIndex.load();
    loadWatch.stop();

    // تسخين
    index.nearest(30.0444, 31.2357, limit: 12, maxKm: 25);

    final nearestWatch = Stopwatch()..start();
    for (var i = 0; i < 20; i++) {
      index.nearest(30.0444 + i * 0.0001, 31.2357, limit: 12, maxKm: 25);
    }
    nearestWatch.stop();

    final boundsWatch = Stopwatch()..start();
    for (var i = 0; i < 20; i++) {
      index.inBounds(30.08, 30.00, 31.30, 31.20, limit: 400);
    }
    boundsWatch.stop();

    // ignore: avoid_print
    print(
      'PERF load=${loadWatch.elapsedMilliseconds}ms '
      'nearest(avg)=${(nearestWatch.elapsedMicroseconds / 20 / 1000).toStringAsFixed(2)}ms '
      'inBounds(avg)=${(boundsWatch.elapsedMicroseconds / 20 / 1000).toStringAsFixed(2)}ms '
      'count=${index.places.length}',
    );

    expect(index.places, isNotEmpty);
  });
}
