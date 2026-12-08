import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'app.dart';
import 'data.dart';
import 'notifications.dart';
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
  try {
    saved = await Store.load();
  } catch (_) {
    saved = null;
  }

  runApp(MishkatApp(quran: quran, saved: saved));

  // جدولة الإشعارات بعد إقلاع الواجهة — حسب الإعدادات المحفوظة.
  _initNotifications(saved);
}

/// يطلب إذن الإشعارات ويجدول الأذان وتذكير الصلاة على النبي.
Future<void> _initNotifications(Map<String, dynamic>? saved) async {
  final azan = saved?['azanEnabled'] as bool? ?? true;
  final preAlert = saved?['preAlert'] as bool? ?? true;
  final fridayKahf = saved?['fridayKahf'] as bool? ?? true;
  final adhkarReminder = saved?['adhkarReminder'] as bool? ?? true;
  final quiet = saved?['quietHours'] as bool? ?? true;
  final quietStart = (saved?['quietStartHour'] as num?)?.toInt() ?? 23;
  final quietEnd = (saved?['quietEndHour'] as num?)?.toInt() ?? 6;
  final voiceMode = saved?['salawatVoiceMode'] as String? ?? 'rotate';
  final interval = (saved?['salawatInterval'] as num?)?.toInt() ?? 5;
  final ayah = saved?['ayahOnUnlock'] as bool? ?? true;
  final loud = saved?['salawatLoud'] as bool? ?? true;
  final area = egyptAreaByName(saved?['prayerAreaName'] as String?);

  await NotificationService.requestPermission();
  await NotificationService.setQuietHours(quiet);
  await NotificationService.setQuietWindow(quietStart, quietEnd);
  await NotificationService.setSalawatVoiceMode(voiceMode);
  await NotificationService.setSalawatLoud(loud);
  await NotificationService.schedulePrayers(
    enabled: azan,
    area: area,
    preAlert: preAlert,
  );
  await NotificationService.setKahfReminder(fridayKahf);
  await NotificationService.setAdhkarReminder(adhkarReminder);
  final savedReciter = saved?['reciter'] as String?;
  if (savedReciter != null && savedReciter.isNotEmpty) {
    await NotificationService.setReciter(savedReciter);
  }
  await NotificationService.setSalawat(
    interval > 0,
    interval > 0 ? interval : 5,
  );
  await NotificationService.setAyahUnlock(ayah);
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
