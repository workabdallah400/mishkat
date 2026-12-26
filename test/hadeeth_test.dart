import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mishkat/app.dart';
import 'package:mishkat/hadeeth.dart';
import 'package:mishkat/mosques.dart';
import 'package:mishkat/quran.dart';
import 'package:mishkat/state.dart';

final _fixtureMosques = MosqueIndex.fromPlaces([
  MosquePlace(name: 'مسجد النور', lat: 30.0500, lon: 31.2400),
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

  testWidgets('بيانات الأحاديث ما بتتحملش قبل فتح القسم', (tester) async {
    Hadeeth.debugReset();
    await _loadFonts();
    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MishkatApp(
        mosques: _fixtureMosques,
        saved: const {'onboarded': true},
      ),
    );
    await tester.pump(const Duration(milliseconds: 800));
    expect(Hadeeth.isLoaded, isFalse);
    expect(Hadeeth.loaded, isNull);

    await tester.ensureVisible(find.text('الأحاديث النبوية'));
    await tester.pump();
    await tester.tap(find.text('الأحاديث النبوية'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('جارٍ تحميل الأحاديث النبوية...'), findsOneWidget);

    for (var i = 0; i < 120 && !Hadeeth.isLoaded; i++) {
      await tester.runAsync(
        () => Future<void>.delayed(const Duration(milliseconds: 100)),
      );
      await tester.pump();
    }
    expect(Hadeeth.isLoaded, isTrue);
    await tester.pump();
    expect(find.text('كل الأحاديث'), findsOneWidget);
    expect(find.text('التصنيفات'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  testWidgets('فتح قائمة ثم حديث وحفظه والتنقل للسابق/التالي', (tester) async {
    await _loadFonts();
    await tester.runAsync(() async {
      await Hadeeth.load();
    });
    final data = Hadeeth.loaded;
    expect(data, isNotNull);

    tester.view.physicalSize = const Size(390, 844);
    tester.view.devicePixelRatio = 1.0;
    addTearDown(tester.view.reset);

    await tester.pumpWidget(
      MishkatApp(
        mosques: _fixtureMosques,
        saved: const {'onboarded': true},
      ),
    );
    await tester.pump(const Duration(milliseconds: 800));

    await tester.ensureVisible(find.text('الأحاديث النبوية'));
    await tester.pump();
    await tester.tap(find.text('الأحاديث النبوية'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('كل الأحاديث'), findsOneWidget);

    await tester.tap(find.text('كل الأحاديث'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));
    await tester.pump(const Duration(milliseconds: 400));
    expect(find.text('٣٥٨٢ حديثًا'), findsOneWidget);

    final firstTitle = data!.hadeeths.first.title;
    await tester.tap(find.text(firstTitle).first);
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 400));

    // نص الحديث بياخد الشاشة؛ ننزل بالتدريج لأزرار الحفظ ثم للدرجة والتخريج.
    expect(find.text('التالي'), findsOneWidget);
    await tester.dragUntilVisible(
      find.text('حفظ'),
      find.byType(Scrollable).last,
      const Offset(0, -260),
    );
    await tester.pump();
    await tester.tap(find.text('حفظ'));
    await tester.pump();
    expect(find.text('محفوظ'), findsOneWidget);

    await tester.dragUntilVisible(
      find.text('الدرجة'),
      find.byType(Scrollable).last,
      const Offset(0, -260),
    );
    await tester.pump();
    expect(find.text('الدرجة'), findsOneWidget);
    expect(find.textContaining('التخريج'), findsWidgets);

    await tester.dragUntilVisible(
      find.textContaining('HadeethEnc.com'),
      find.byType(Scrollable).last,
      const Offset(0, -260),
    );
    await tester.pump();
    expect(find.textContaining('HadeethEnc.com'), findsWidgets);

    await tester.tap(find.text('التالي'));
    await tester.pump();
    expect(find.text('٢ / ٣٬٥٨٢'), findsOneWidget);

    await tester.pumpWidget(const SizedBox.shrink());
    await tester.pump();
  });

  test('البيانات كاملة: ٣٬٥٨٢ حديثًا و٤٩٣ تصنيفًا وسلامة العلاقات', () async {
    final data = await Hadeeth.load();

    expect(data.count, 3582);
    expect(data.categoryCount, 493);
    expect(data.rootCategoryIds.length, 7);
    expect(data.uncategorizedCount, 8);
    expect(data.source, contains('HadeethEnc.com'));
    expect(Hadeeth.loaded, same(data));

    // معرّفات الأحاديث فريدة وكل حديث له حقوله الأساسية.
    final ids = <int>{};
    for (final entry in data.hadeeths) {
      expect(ids.add(entry.id), isTrue, reason: 'معرّف مكرر ${entry.id}');
      expect(entry.title.trim(), isNotEmpty);
      expect(entry.text.trim(), isNotEmpty);
      expect(entry.grade.trim(), isNotEmpty);
      expect(entry.attribution.trim(), isNotEmpty);
      expect(entry.explanation.trim(), isNotEmpty);
      expect(entry.categories.toSet().length, entry.categories.length);
    }
    expect(ids.length, 3582);

    // كل تصنيف مرجعي موجود، والأعداد تطابق الشجرة الفرعية بلا تكرار.
    final categoryIds = data.categories.map((c) => c.id).toSet();
    expect(categoryIds.length, 493);
    for (final category in data.categories) {
      if (category.parentId != 0) {
        expect(categoryIds.contains(category.parentId), isTrue);
      }
      final indices = data.hadeethIndicesInCategory(category.id)!;
      expect(indices.length, category.count, reason: category.title);
      expect(indices.toSet().length, indices.length, reason: category.title);
      for (final index in indices) {
        expect(index, inInclusiveRange(0, data.count - 1));
      }
    }

    // كل حديث مصنّف موجود في كل تصنيف مرتبط به، وغير المصنّف عددهم ٨.
    var relations = 0;
    var uncategorized = 0;
    for (var i = 0; i < data.count; i++) {
      final entry = data.hadeeths[i];
      relations += entry.categories.length;
      if (entry.categories.isEmpty) uncategorized++;
      for (final cid in entry.categories) {
        expect(data.hadeethIndicesInCategory(cid), contains(i));
      }
    }
    expect(relations, 4896);
    expect(uncategorized, 8);

    // الجذور السبعة تغطي كل الأحاديث المصنّفة.
    final covered = <int>{};
    for (final root in data.rootCategoryIds) {
      covered.addAll(data.hadeethIndicesInCategory(root)!);
    }
    expect(covered.length, 3582 - 8);

    // الصلاة والصيام تحت فقه العبادات تحت الفقه وأصوله.
    final prayer = data.categoryById[134]!;
    final fasting = data.categoryById[137]!;
    final worship = data.categoryById[121]!;
    final fiqh = data.categoryById[4]!;
    expect(prayer.title, 'الصلاة');
    expect(fasting.title, 'الصيام');
    expect(worship.title, 'فقه العبادات');
    expect(fiqh.title, 'الفقه وأصوله');
    expect(prayer.parentId, 121);
    expect(fasting.parentId, 121);
    expect(worship.parentId, 4);
    expect(prayer.count, 560);
    expect(fasting.count, 107);
    expect(worship.count, 1194);
  });

  test('أحاديث التصنيف شاملة الفرعيات بلا تكرار', () async {
    final data = await Hadeeth.load();

    // «العقيدة» (3): أحاديث مباشرة + فرعيات = ٧٢٥.
    const root = 3;
    final rootIndex = data.categoryById[root]!;
    expect(rootIndex.count, 725);
    final list = data.hadeethIndicesInCategory(root)!;
    expect(list.length, 725);
    expect(list.toSet().length, 725);

    final direct = <int>[];
    final fromChildren = <int>{};
    final children = data.childrenOf(root).toSet();
    for (var i = 0; i < data.count; i++) {
      final entry = data.hadeeths[i];
      if (entry.categories.contains(root)) direct.add(i);
      if (entry.categories.any(children.contains)) fromChildren.add(i);
    }
    expect(direct.length, 3);
    expect(fromChildren, isNotEmpty);
    for (final index in direct) {
      expect(list, contains(index));
    }
    for (final index in fromChildren) {
      expect(list, contains(index));
    }

    // كل أحاديث «الصلاة» (134) جزء من أحاديث جدها «الفقه وأصوله» (4).
    final prayerIndices = data.hadeethIndicesInCategory(134)!;
    final fiqhIndices = data.hadeethIndicesInCategory(4)!.toSet();
    expect(prayerIndices.length, 560);
    expect(fiqhIndices.containsAll(prayerIndices), isTrue);
  });

  test('البحث بتطبيع عربي في العنوان والنص والشرح', () async {
    final data = await Hadeeth.load();

    expect(data.normalizedSearch.length, data.count);
    for (final index in [0, 100, 1500, data.count - 1]) {
      final entry = data.hadeeths[index];
      expect(
        data.normalizedSearch[index],
        Quran.normalizeArabic(
          '${entry.title}\n${entry.text}\n${entry.explanation}',
        ),
      );
    }

    expect(data.search(''), isEmpty);
    expect(data.search('   '), isEmpty);

    // التاء المربوطة والهاء والتشكيل ما بيفرقوش في النتيجة.
    final plain = data.search('الصلاة');
    final withHa = data.search('الصلاه');
    final withDiacritics = data.search('الصَّلَاة');
    expect(plain, isNotEmpty);
    expect(withHa, plain);
    expect(withDiacritics, plain);

    // كلمة من الشرح بس (مش في العنوان ولا النص) لازم تلاقي حديثها.
    var found = false;
    for (var i = 0; i < data.count && !found; i++) {
      final entry = data.hadeeths[i];
      final titleAndText = Quran.normalizeArabic(
        '${entry.title}\n${entry.text}',
      );
      for (final token in Quran.normalizeArabic(entry.explanation).split(
        RegExp(r'\s+'),
      )) {
        if (token.length >= 5 && !titleAndText.contains(token)) {
          expect(data.search(token), contains(i));
          found = true;
          break;
        }
      }
    }
    expect(found, isTrue);
  });

  test('نص المشاركة فيه النص والدرجة والتخريج ونسبة المصدر', () async {
    final data = await Hadeeth.load();
    final entry = data.hadeeths.first;
    final text = hadithShareText(entry);
    expect(text, contains(entry.title));
    expect(text, contains(entry.text));
    expect(text, contains(entry.grade.trim()));
    expect(text, contains(entry.attribution.trim()));
    expect(text, contains('HadeethEnc.com'));
  });

  test('المحفوظة: نسخة قديمة بدون المفتاح ما تفقدش بيانات', () {
    final state = AppState(
      saved: {
        'ayahsDone': 12,
        'bookmarks': [3],
        'onboarded': true,
      },
    );
    expect(state.ayahsDone, 12);
    expect(state.bookmarks, [3]);
    expect(state.onboarded, isTrue);
    expect(state.savedHadeeths, isEmpty);
  });

  test('المحفوظة: الحفظ والترتيب والتنظيف والاسترجاع', () async {
    final state = AppState();
    state.toggleSavedHadeeth(65048);
    state.toggleSavedHadeeth(0);
    state.toggleSavedHadeeth(-5);
    expect(state.savedHadeeths, [65048]);
    expect(state.isHadeethSaved(65048), isTrue);
    state.toggleSavedHadeeth(100);
    expect(state.savedHadeeths, [100, 65048]);
    state.toggleSavedHadeeth(65048);
    expect(state.savedHadeeths, [100]);
    expect(state.isHadeethSaved(65048), isFalse);

    final json = state.toJson();
    expect(json['savedHadeeths'], [100]);
    final restored = AppState(saved: json);
    expect(restored.savedHadeeths, [100]);
    expect(restored.isHadeethSaved(100), isTrue);

    final dirty = AppState(
      saved: {
        'savedHadeeths': ['x', -1, 0, 100, 100, 3.0, 99999999999, 7],
      },
    );
    expect(dirty.savedHadeeths, [100, 3, 7]);
  });

  test('المحفوظة: النسخ الاحتياطي والاستيراد وإعادة الضبط', () async {
    final state = AppState();
    state.toggleSavedHadeeth(65048);
    final backup = state.toBackupJson();
    expect(AppState.validateBackup(backup), isNotNull);

    final target = AppState();
    target.toggleSavedHadeeth(999);
    expect(await target.restoreFromJson(backup), isTrue);
    expect(target.savedHadeeths, [65048]);

    // استيراد نسخة قديمة بدون savedHadeeths يمسح المحفوظة من غير ما يرمي.
    final oldBackup = state.toBackupJson();
    (oldBackup['data'] as Map<String, dynamic>).remove('savedHadeeths');
    expect(AppState.validateBackup(oldBackup), isNotNull);
    expect(await target.restoreFromJson(oldBackup), isTrue);
    expect(target.savedHadeeths, isEmpty);

    target.toggleSavedHadeeth(65048);
    await target.resetAll();
    expect(target.savedHadeeths, isEmpty);
  });
}
