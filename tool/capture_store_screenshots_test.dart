import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/app.dart';
import 'package:mishkat/data.dart';
import 'package:mishkat/mosques.dart';
import 'package:mishkat/quran.dart';

/// أداة توليد لقطات المتجر (1080×1920) من التطبيق الحقيقي — ليست جزءًا من
/// مجموعة الاختبارات العادية (تحت tools/، لا يلتقطها `flutter test`).
///
/// التشغيل:
///   flutter test tool/capture_store_screenshots_test.dart --update-goldens
///
/// الناتج في store/screenshots/ — انظر docs/STORE.md.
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
  testWidgets('store screenshots 1080x1920', (tester) async {
    appNow = () => DateTime(2026, 12, 5, 4, 30);
    addTearDown(() => appNow = DateTime.now);
    await _loadFonts();
    // 1080×1920 بكسل فعلية = 432×768 منطقية × 2.5 (نسبة 9:16 المطلوبة للمتجر).
    tester.view.physicalSize = const Size(1080, 1920);
    tester.view.devicePixelRatio = 2.5;
    addTearDown(tester.view.reset);

    // نحاول تحميل المصحف نفسه اللي بيحمّله التشغيل الحقيقي عشان اللقطات
    // تعرض آية حقيقية مش رسالة «تعذّر تحميل المصحف». لازم runAsync لأن
    // اختبارات الودجت بتستخدم ساعة وهمية وقراءة الأصول الحقيقية بتحتاج وقت حقيقي.
    Quran? quran;
    try {
      quran = await tester.runAsync(Quran.load);
    } catch (_) {
      quran = null;
    }

    await tester.pumpWidget(
      MishkatApp(
        quran: quran,
        mosques: _fixtureMosques,
        onlineMap: false,
      ),
    );
    await tester.pump(const Duration(milliseconds: 700));
    await expectLater(
      find.byType(MishkatApp),
      matchesGoldenFile('../store/screenshots/01_onboarding.png'),
    );

    await tester.tap(find.text('تخطّي'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1400));
    await expectLater(
      find.byType(MishkatApp),
      matchesGoldenFile('../store/screenshots/02_home.png'),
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
      matchesGoldenFile('../store/screenshots/03_prayer.png'),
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
      matchesGoldenFile('../store/screenshots/04_salawat.png'),
    );
    navigator.pop();
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 600));

    await tester.tap(find.text('النور'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(
      find.byType(MishkatApp),
      matchesGoldenFile('../store/screenshots/05_light.png'),
    );

    await tester.tap(find.text('الختمة'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 1100));
    await expectLater(
      find.byType(MishkatApp),
      matchesGoldenFile('../store/screenshots/06_khatma.png'),
    );

    await tester.tap(find.text('الجامع'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(
      find.byType(MishkatApp),
      matchesGoldenFile('../store/screenshots/07_mosque.png'),
    );

    await tester.tap(find.text('المزيد'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 900));
    await expectLater(
      find.byType(MishkatApp),
      matchesGoldenFile('../store/screenshots/08_settings.png'),
    );

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });
}
