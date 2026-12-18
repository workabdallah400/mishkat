import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'app.dart';
import 'quran.dart';
import 'store.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();

  _registerLicenses();

  // نحمّل المصحف والإعدادات قبل الإقلاع؛ فهرس المساجد بيتحمّل في الخلفية
  // بعد أول إطار (compute/isolate) عشان الإقلاع ما يتأخرش.
  Quran? quran;
  Map<String, dynamic>? saved;
  try {
    quran = await Quran.load();
  } catch (_) {
    quran = null;
  }
  final loaded = await Store.load();
  if (loaded.status == StoreLoadStatus.recovered) {
    debugPrint('Mishkat: البيانات المحفوظة كانت تالفة — اترجعت النسخة الاحتياطية.');
  } else if (loaded.status == StoreLoadStatus.corrupt) {
    debugPrint(
      'Mishkat: البيانات تالفة ومفيش نسخة صالحة — وضع الحماية شغّال: '
      'الحفظ في مفتاح منفصل والأصل التالف محفوظ للاسترجاع.',
    );
  } else if (loaded.status == StoreLoadStatus.failed) {
    debugPrint(
      'Mishkat: فشل تحميل البيانات — وضع الحماية شغّال: هنبدأ مؤقتًا '
      'بدون الكتابة فوق الأصل أو النسخة الاحتياطية.',
    );
  }
  saved = loaded.data;

  runApp(MishkatApp(quran: quran, saved: saved));
}

/// يسجّل تراخيص المصادر لتظهر في صفحة «التراخيص» داخل التطبيق.
void _registerLicenses() {
  LicenseRegistry.addLicense(() async* {
    final amiri = await rootBundle.loadString('assets/fonts/OFL-Amiri.txt');
    yield LicenseEntryWithLineBreaks(['Amiri'], amiri);
    final plex = await rootBundle.loadString('assets/fonts/OFL-IBMPlex.txt');
    yield LicenseEntryWithLineBreaks(['IBM Plex Sans Arabic'], plex);
    final attribution = await rootBundle.loadString('assets/ATTRIBUTION.txt');
    yield LicenseEntryWithLineBreaks(['مِشكاة'], attribution);
  });
}
