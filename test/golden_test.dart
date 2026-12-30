import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/app.dart';
import 'package:mishkat/data.dart';
import 'package:mishkat/mosques.dart';

/// بيانات صغيرة للاختبار البصري فقط (مش محتوى التطبيق).
final _fixtureMosques = MosqueIndex.fromPlaces([
  MosquePlace(name: 'مسجد النور', lat: 30.0500, lon: 31.2400),
  MosquePlace(name: 'جامع الأزهر', lat: 30.0460, lon: 31.2620),
  MosquePlace(name: 'مسجد الرحمة', lat: 30.0400, lon: 31.2300),
  MosquePlace(name: 'جامع الفتح', lat: 30.0700, lon: 31.2200),
  MosquePlace(name: 'مسجد التقوى', lat: 30.0300, lon: 31.2600),
  MosquePlace(name: 'مسجد الإيمان', lat: 30.0550, lon: 31.2100),
]);

Future<void> _loadFonts() async {
  final plex = FontLoader('PlexArabic');
  for (final weight in ['Regular', 'Medium', 'SemiBold', 'Bold']) {
    plex.addFont(rootBundle.load('assets/fonts/IBMPlexSansArabic-$weight.ttf'));
  }
  await plex.load();

  final amiri = FontLoader('Amiri');
  amiri.addFont(rootBundle.load('assets/fonts/Amiri-Regular.ttf'));
  amiri.addFont(rootBundle.load('assets/fonts/Amiri-Bold.ttf'));
  await amiri.load();

  final icons = FontLoader('MaterialIcons');
  icons.addFont(rootBundle.load('assets/fonts/MaterialIcons-Regular.otf'));
  await icons.load();
}

void main() {
  // الـgoldens بتعتمد على رسم الخطوط في المنصة: Windows وLinux بيختلفوا في
  // تنقيط الحروف، فالاختبار موسوم `golden` ومستثنى في CI (Unix) — يتشغّل
  // محليًا بـ`flutter test --tags golden --update-goldens` عند أي تغيير واجهي.
  testWidgets('capture app screens', tags: ['golden'], (tester) async {
    appNow = () => DateTime(2026, 12, 5, 4, 30);
    addTearDown(() => appNow = DateTime.now);
    await _loadFonts();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MishkatApp(mosques: _fixtureMosques, onlineMap: false),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await expectLater(
      find.byType(MishkatApp),
      matchesGoldenFile('goldens/01_onboarding.png'),
    );

    await tester.tap(find.text('تخطّي'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1400));
    await expectLater(
      find.byType(MishkatApp),
      matchesGoldenFile('goldens/02_home.png'),
    );

    final navigator = tester.state<NavigatorState>(
      find.byType(Navigator).first,
    );

    await tester.ensureVisible(find.text('التفاصيل'));
    await tester.pump();
    await tester.tap(find.text('التفاصيل'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(
      find.byType(MishkatApp),
      matchesGoldenFile('goldens/07_prayer.png'),
    );
    navigator.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    await tester.ensureVisible(find.text('صلاة على النبي'));
    await tester.pump();
    await tester.tap(find.text('صلاة على النبي'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(
      find.byType(MishkatApp),
      matchesGoldenFile('goldens/08_salawat.png'),
    );
    navigator.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    await tester.tap(find.text('النور'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(
      find.byType(MishkatApp),
      matchesGoldenFile('goldens/03_light.png'),
    );

    await tester.tap(find.text('الختمة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1100));
    await expectLater(
      find.byType(MishkatApp),
      matchesGoldenFile('goldens/04_khatma.png'),
    );

    await tester.tap(find.text('الجامع'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(
      find.byType(MishkatApp),
      matchesGoldenFile('goldens/05_mosque.png'),
    );

    await tester.tap(find.text('المزيد'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(
      find.byType(MishkatApp),
      matchesGoldenFile('goldens/06_settings.png'),
    );

    // الجزء السفلي: صف «تحديث التطبيق» + الخصوصية من غير عبارات الحساب/التتبّع.
    await tester.ensureVisible(find.text('تحديث التطبيق'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await expectLater(
      find.byType(MishkatApp),
      matchesGoldenFile('goldens/09_settings_privacy.png'),
    );

    // شاشة «الأذونات» الجديدة بكل الأذونات وحالاتها.
    await tester.ensureVisible(find.text('الأذونات'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.tap(find.text('الأذونات'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 800));
    await expectLater(
      find.byType(MishkatApp),
      matchesGoldenFile('goldens/10_permissions.png'),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
