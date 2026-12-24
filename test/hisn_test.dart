import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/hisn.dart';

void main() {
  TestWidgetsFlutterBinding.ensureInitialized();

  test('hisn.json: أبواب كاملة وكل ذكر له نص وعدّاد', () async {
    final data = await Hisn.load();

    expect(data.categories.length, greaterThan(100));
    expect(data.itemCount, greaterThan(250));
    expect(data.source, contains('حصن المسلم'));

    for (final category in data.categories) {
      expect(category.name.trim(), isNotEmpty);
      expect(category.items, isNotEmpty);
      for (final item in category.items) {
        expect(item.text.trim(), isNotEmpty);
        expect(item.count, greaterThanOrEqualTo(1));
      }
    }
  });
}