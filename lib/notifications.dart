import 'dart:async' show unawaited;

import 'package:flutter/foundation.dart' show debugPrint, visibleForTesting;
import 'package:flutter/services.dart';

import 'data.dart';

/// قائمة القرّاء المتاحين لتلاوة الآيات (عبر everyayah.com).
const List<({String id, String name})> quranReciters = [
  (id: 'Alafasy_128kbps', name: 'مشاري راشد العفاسي'),
  (id: 'Husary_128kbps', name: 'محمود خليل الحصري'),
  (id: 'Abdul_Basit_Murattal_192kbps', name: 'عبد الباسط عبد الصمد'),
  (id: 'Minshawy_Murattal_128kbps', name: 'محمد صديق المنشاوي'),
  (id: 'MaherAlMuaiqly128kbps', name: 'ماهر المعيقلي'),
  (id: 'Abdurrahmaan_As-Sudais_192kbps', name: 'عبد الرحمن السديس'),
];

/// جسر الإشعارات إلى كود Kotlin الأصلي (AlarmManager + NotificationManager).
/// لا يعتمد على أي حزمة خارجية.
class NotificationService {
  static const MethodChannel _channel = MethodChannel('mishkat/notifications');

  /// تسجيل خطأ جدولة بدل ابتلاعه بصمت (م١٠): بيظهر في السجل وبيتخزّن
  /// أصليةً عشان شاشة التشخيص تعرض آخر خطأ ووقته.
  static void _recordScheduleError(String where, Object error) {
    debugPrint('Mishkat scheduling error [$where]: $error');
    unawaited(_sendScheduleError(where, error));
  }

  static Future<void> _sendScheduleError(String where, Object error) async {
    try {
      await _channel.invokeMethod('recordScheduleError', {
        'where': where,
        'message': '$error',
      });
    } catch (_) {
      // القناة نفسها مش متاحة — السجل فوق هو آخر ملاذ.
    }
  }

  static Future<bool> requestPermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> enabled() async {
    try {
      return await _channel.invokeMethod<bool>('enabled') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// حالة الإشعارات العامة + حالة كل قناة (أذان/صلاة على النبي/آية).
  static Future<Map<String, dynamic>> status() async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'notificationStatus',
      );
      if (raw == null) return const {};
      return raw.map((key, value) => MapEntry(key.toString(), value));
    } catch (_) {
      return const {};
    }
  }

  static Future<bool> canExact() async {
    try {
      return await _channel.invokeMethod<bool>('canExact') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openExactSettings() async {
    try {
      await _channel.invokeMethod('openExactSettings');
    } catch (e) {
      _recordScheduleError('openExactSettings', e);
    }
  }

  /// إعادة تسجيل كل المنبّهات عند النظام — تتنادى بعد ما المستخدم يمنح إذن
  /// «المنبّهات الدقيقة» أو بعد رجوع التطبيق من إعدادات النظام.
  static Future<void> rearm() async {
    try {
      await _channel.invokeMethod('rearm');
    } catch (e) {
      _recordScheduleError('rearm', e);
    }
  }

  /// إشعار فوري للتجربة.
  static Future<void> test() async {
    try {
      await _channel.invokeMethod('test');
    } catch (_) {}
  }

  /// إشعار مجدول بعد [seconds] ثانية (لاختبار AlarmManager).
  static Future<void> testAlarm({int seconds = 5}) async {
    try {
      await _channel.invokeMethod('testAlarm', {'seconds': seconds});
    } catch (_) {}
  }

  /// إعدادات حساب المواقيت اللي بتتخزّن أصليةً عند الجدولة (ع٢) عشان
  /// الجهاز يعيد الحساب في Kotlin لو التطبيق ما اتفتحش أو المنطقة
  /// الزمنية اتغيرت. من غير محافظة نستخدم القاهرة زي باقي التطبيق.
  @visibleForTesting
  static Map<String, Object> prayerConfig({
    required bool enabled,
    required int days,
    EgyptArea? area,
    int preAlertMinutes = 10,
  }) => {
    'enabled': enabled,
    'days': days,
    'latitude': area?.lat ?? defaultLatitude,
    'longitude': area?.lon ?? defaultLongitude,
    'areaName': area?.name ?? 'القاهرة',
    // نحافظ على العَلم القديم للتوافق مع Kotlin القديم، ونضيف الدقائق الفعلية.
    'preAlert': preAlertMinutes > 0,
    'preAlertMinutes': preAlertMinutes,
  };

  /// عنوان تنبيه قبل الصلاة (ص١): «اقترب وقت الفجر».
  @visibleForTesting
  static String prePrayerTitle(String prayerName) => 'اقترب وقت $prayerName';

  /// يجدول أذان الصلوات القادمة لعدد [days] يوم.
  ///
  /// القائمة المرسلة تغطية أولية بس: الإعدادات بتتخزّن أصليةً والجهاز
  /// بيعيد حساب المواقيت في Kotlin قبل ما التغطية تخلص، فالأذان ما يقفش
  /// بعد ٣٠ يوم حتى لو التطبيق ما اتفتحش (ع٢).
  static Future<void> schedulePrayers({
    bool enabled = true,
    int days = 30,
    EgyptArea? area,
    int preAlertMinutes = 10,
  }) async {
    try {
      final config = prayerConfig(
        enabled: enabled,
        days: days,
        area: area,
        preAlertMinutes: preAlertMinutes,
      );
      if (!enabled) {
        await _channel.invokeMethod('schedulePrayers', {
          'prayers': <Map<String, Object>>[],
          'config': config,
        });
        return;
      }
      await _channel.invokeMethod('schedulePrayers', {
        'prayers': _buildPrayers(days, area, preAlertMinutes: preAlertMinutes),
        'config': config,
      });
    } catch (e) {
      _recordScheduleError('schedulePrayers', e);
    }
  }

  static Future<void> setSalawat(bool enabled, int intervalMinutes) async {
    try {
      await _channel.invokeMethod('scheduleSalawat', {
        'enabled': enabled,
        'intervalMinutes': intervalMinutes,
      });
    } catch (e) {
      _recordScheduleError('scheduleSalawat', e);
    }
  }

  /// أوقات الهدوء توقف صوت التذكير فقط، والإشعار يفضل يوصل.
  static Future<void> setQuietHours(bool enabled) async {
    try {
      await _channel.invokeMethod('setQuietHours', {'enabled': enabled});
    } catch (e) {
      _recordScheduleError('setQuietHours', e);
    }
  }

  static Future<void> setQuietWindow(int startHour, int endHour) async {
    try {
      await _channel.invokeMethod('setQuietWindow', {
        'start': startHour,
        'end': endHour,
      });
    } catch (e) {
      _recordScheduleError('setQuietWindow', e);
    }
  }

  static Future<String> salawatVoiceMode() async {
    try {
      return await _channel.invokeMethod<String>('salawatVoiceMode') ??
          'rotate';
    } catch (_) {
      return 'rotate';
    }
  }

  static Future<void> setSalawatVoiceMode(String mode) async {
    try {
      await _channel.invokeMethod('setSalawatVoiceMode', {'mode': mode});
    } catch (e) {
      _recordScheduleError('setSalawatVoiceMode', e);
    }
  }

  static Future<void> setKahfReminder(bool enabled) async {
    try {
      await _channel.invokeMethod('setKahfReminder', {'enabled': enabled});
    } catch (e) {
      _recordScheduleError('setKahfReminder', e);
    }
  }

  static Future<void> setAdhkarReminder(bool enabled) async {
    try {
      await _channel.invokeMethod('setAdhkarReminder', {'enabled': enabled});
    } catch (e) {
      _recordScheduleError('setAdhkarReminder', e);
    }
  }

  static Future<bool> playAyahAudio(
    int surah,
    int ayah, {
    String? reciter,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('playAyahAudio', {
            'surah': surah,
            'ayah': ayah,
            'reciter': ?reciter,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> stopAyahAudio() async {
    try {
      await _channel.invokeMethod('stopAyahAudio');
    } catch (_) {}
  }

  /// هل تلاوة الآية شغّالة فعلًا؟ (لمزامنة زر التشغيل/الإيقاف)
  static Future<bool> isAyahAudioPlaying() async {
    try {
      return await _channel.invokeMethod<bool>('ayahAudioPlaying') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// إيقاف الأذان الجاري — بيوقف الخدمة الأمامية وصوت الأذان معًا.
  static Future<void> stopAdhan() async {
    try {
      await _channel.invokeMethod('stopAdhan');
    } catch (e) {
      _recordScheduleError('stopAdhan', e);
    }
  }

  static Future<void> setReciter(String id) async {
    try {
      await _channel.invokeMethod('setReciter', {'id': id});
    } catch (e) {
      _recordScheduleError('setReciter', e);
    }
  }

  static Future<void> snoozeAyah(int minutes) async {
    try {
      await _channel.invokeMethod('snoozeAyah', {'minutes': minutes});
    } catch (_) {}
  }

  static Future<String?> fetchTafsir(int surah, int ayah) async {
    try {
      return await _channel.invokeMethod<String>('fetchTafsir', {
        'surah': surah,
        'ayah': ayah,
      });
    } catch (_) {
      return null;
    }
  }

  static Future<bool> isSurahDownloaded(
    int surah,
    int count, {
    String? reciter,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('isSurahDownloaded', {
            'surah': surah,
            'count': count,
            'reciter': ?reciter,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> downloadSurahAudio(
    int surah,
    int count, {
    String? reciter,
  }) async {
    try {
      return await _channel.invokeMethod<bool>('downloadSurahAudio', {
            'surah': surah,
            'count': count,
            'reciter': ?reciter,
          }) ??
          false;
    } catch (_) {
      return false;
    }
  }

  static Future<bool> shareImage(Uint8List bytes, {String text = ''}) async {
    try {
      return await const MethodChannel(
            'mishkat/store',
          ).invokeMethod<bool>('shareImage', {'bytes': bytes, 'text': text}) ??
          false;
    } catch (_) {
      return false;
    }
  }

  /// «صوّت حتى في الوضع الصامت» — افتراضيًا مفعّل.
  static Future<void> setSalawatLoud(bool enabled) async {
    try {
      await _channel.invokeMethod('setSalawatLoud', {'enabled': enabled});
    } catch (e) {
      _recordScheduleError('setSalawatLoud', e);
    }
  }

  /// اهتزاز الأذان: مفتاح ومدّة قصوى بالدقائق (١–٣٠). الاهتزاز مستقل عن وضع
  /// الرنين — بيهزّ مهما كان الصامت، وبطفي نفسه بعد المدّة أو مع إيقاف الأذان.
  static Future<void> setAdhanVibration(
    bool enabled,
    int durationMinutes,
  ) async {
    try {
      await _channel.invokeMethod('setAdhanVibration', {
        'enabled': enabled,
        'durationMinutes': durationMinutes,
      });
    } catch (e) {
      _recordScheduleError('setAdhanVibration', e);
    }
  }

  /// «اختبار الآن»: ينطق ويهزّ دايمًا، ويتخطى أوقات الهدوء.
  static Future<void> testSalawatNow() async {
    try {
      await _channel.invokeMethod('testSalawatNow');
    } catch (_) {}
  }

  /// «اختبار الأذان»: يشغّل نفس صوت وقت الصلاة فورًا.
  static Future<void> testPrayerNow() async {
    try {
      await _channel.invokeMethod('testPrayerNow');
    } catch (_) {}
  }

  /// أصوات الأذان المرفقة داخل التطبيق.
  static Future<List<Map<String, dynamic>>> adhanVoices() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('adhanVoices');
      return (raw ?? const [])
          .whereType<Map<dynamic, dynamic>>()
          .map((m) => m.map((k, v) => MapEntry(k.toString(), v)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  static Future<String> adhanVoice() async {
    try {
      return await _channel.invokeMethod<String>('adhanVoice') ?? 'harak';
    } catch (_) {
      return 'harak';
    }
  }

  /// حالة الأذان الحيّة: الصوت والموضع والعبارة الجارية والعبارات
  /// كلها بتوقيتاتها. تُستدعى من شاشة الأذان عشان تعرض نفس الكلام
  /// اللي بيتنطق في نفس اللحظة.
  static Future<Map<String, dynamic>> adhanState() async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'adhanState',
      );
      if (raw == null) return const {};
      return raw.map((key, value) => MapEntry(key.toString(), value));
    } catch (_) {
      return const {};
    }
  }

  static Future<void> setAdhanVoice(String id) async {
    try {
      await _channel.invokeMethod('setAdhanVoice', {'id': id});
    } catch (e) {
      _recordScheduleError('setAdhanVoice', e);
    }
  }

  /// تجربة صوت معيّن بدون ما يتغيّر الاختيار المحفوظ.
  static Future<void> testAdhanVoice(String id) async {
    try {
      await _channel.invokeMethod('testAdhanVoice', {'id': id});
    } catch (_) {}
  }

  /// أشكال شاشة الأذان المتاحة (id/title/subtitle).
  static Future<List<Map<String, dynamic>>> adhanScreens() async {
    try {
      final raw = await _channel.invokeMethod<List<dynamic>>('adhanScreens');
      return (raw ?? const [])
          .whereType<Map<dynamic, dynamic>>()
          .map((m) => m.map((k, v) => MapEntry(k.toString(), v)))
          .toList();
    } catch (_) {
      return const [];
    }
  }

  /// حفظ شكل شاشة الأذان المختار (يستخدمه Flutter والـoverlay الأصلي).
  static Future<void> setAdhanScreen(String id) async {
    try {
      await _channel.invokeMethod('setAdhanScreen', {'id': id});
    } catch (e) {
      _recordScheduleError('setAdhanScreen', e);
    }
  }

  /// حالة أذونات شاشة الأذان + إذن تحويل وضع الرنين + الأشكال.
  static Future<Map<String, dynamic>> adhanSetup() async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('adhanSetup');
      if (raw == null) return const {};
      return raw.map((k, v) => MapEntry(k.toString(), v));
    } catch (_) {
      return const {};
    }
  }

  static Future<bool> openFullScreenIntentSettings() =>
      _openSetting('openFullScreenIntentSettings');

  static Future<bool> openOverlaySettings() => _openSetting('openOverlaySettings');

  static Future<bool> openNotificationPolicySettings() =>
      _openSetting('openNotificationPolicySettings');

  static Future<bool> _openSetting(String method) async {
    try {
      return await _channel.invokeMethod<bool>(method) ?? false;
    } catch (_) {
      return false;
    }
  }

  /// كتم صوت الأذان الجاري مع إبقاء الشاشة.
  static Future<void> muteAdhan() async {
    try {
      await _channel.invokeMethod('muteAdhan');
    } catch (_) {}
  }

  /// تجربة الأذان بعد [seconds] ثانية بنفس مسار وقت الصلاة
  /// (AlarmManager → AlarmReceiver → AdhanService) — للتحقق من ظهور الشاشة
  /// لوحدها من الخلفية أو وشاشة القفل.
  static Future<void> testAdhanScheduled({int seconds = 5}) async {
    try {
      await _channel.invokeMethod('testAdhanScheduled', {'seconds': seconds});
    } catch (_) {}
  }

  /// «حوّل الموبايل لاهتزاز بعد الأذان» — الاختيار والمدة (١–٣٠ دقيقة).
  static Future<void> setVibrateAfterAdhan(bool enabled, int minutes) async {
    try {
      await _channel.invokeMethod('setVibrateAfterAdhan', {
        'enabled': enabled,
        'minutes': minutes,
      });
    } catch (e) {
      _recordScheduleError('setVibrateAfterAdhan', e);
    }
  }

  /// حالة ميزة الاهتزاز بعد الأذان (enabled/minutes/allowed/active/restoreAt).
  static Future<Map<String, dynamic>> ringerState() async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>('ringerState');
      if (raw == null) return const {};
      return raw.map((k, v) => MapEntry(k.toString(), v));
    } catch (_) {
      return const {};
    }
  }

  /// تشخيص التنبيه: كل الحالات اللي بتحدد إذا كان الصوت هيوصل.
  static Future<Map<String, dynamic>> diagnostics() async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'diagnostics',
      );
      if (raw == null) return const {};
      return raw.map((key, value) => MapEntry(key.toString(), value));
    } catch (_) {
      return const {};
    }
  }

  /// يمسح إعدادات خدمة آية الفتح بالكامل (للحذف الكامل).
  static Future<void> clearAyahPrefs() async {
    try {
      await _channel.invokeMethod('clearAyah');
    } catch (_) {}
  }

  static Future<void> cancelAll() async {
    try {
      await _channel.invokeMethod('cancelAll');
    } catch (e) {
      _recordScheduleError('cancelAll', e);
    }
  }

  /// آية الفتح: خدمة خفيفة تعرض آية جديدة عند كل فتح للجهاز.
  static Future<void> setAyahUnlock(bool enabled) async {
    try {
      await _channel.invokeMethod('setAyahUnlock', {'enabled': enabled});
    } catch (e) {
      _recordScheduleError('setAyahUnlock', e);
    }
  }

  static Future<bool> ayahUnlockEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('ayahUnlockEnabled') ?? true;
    } catch (_) {
      return true;
    }
  }

  /// يأخذ التقدّم المسجّل من شاشة/إشعار آية الفتح في Kotlin لمزامنته مع التطبيق.
  static Future<({int index, int advances})?> takeAyahAdvances() async {
    try {
      final raw = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'takeAyahAdvances',
      );
      if (raw == null) return null;
      final index = (raw['index'] as num?)?.toInt();
      final advances = (raw['advances'] as num?)?.toInt();
      if (index == null || advances == null) return null;
      return (index: index, advances: advances);
    } catch (_) {
      return null;
    }
  }

  static Future<void> setAyahIndex(int index) async {
    try {
      await _channel.invokeMethod('setAyahIndex', {'index': index});
    } catch (e) {
      _recordScheduleError('setAyahIndex', e);
    }
  }

  /// إعادة تشغيل خدمة آية الفتح فورًا (لو النظام قتلها).
  static Future<bool> restartAyahService() async {
    try {
      return await _channel.invokeMethod<bool>('restartAyah') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// هل النظام يسمح بالشاشة الكاملة فوق القفل؟ (أندرويد ١٤+)
  static Future<bool> canFullScreen() async {
    try {
      return await _channel.invokeMethod<bool>('canFullScreen') ?? true;
    } catch (_) {
      return true;
    }
  }

  static Future<void> openFullScreenSettings() async {
    try {
      await _channel.invokeMethod('openFullScreenSettings');
    } catch (e) {
      _recordScheduleError('openFullScreenSettings', e);
    }
  }

  static Future<void> openNotificationSettings() async {
    try {
      await _channel.invokeMethod('openNotificationSettings');
    } catch (e) {
      _recordScheduleError('openNotificationSettings', e);
    }
  }

  /// يعرض آية الفتح الآن للتجربة: يفتح شاشة آية الفتح الحقيقية مباشرة
  /// في وضع معاينة (نفس الشكل والأزرار، من غير ما يقدّم تقدّم الختمة
  /// الحقيقي) — مش إشعار ولا توست، ومن غير الاعتماد على إذن الإشعارات.
  static Future<void> showAyahNow() async {
    try {
      await _channel.invokeMethod('showAyahNow');
    } catch (_) {}
  }

  /// «الظهور فوق التطبيقات» — يسمح بعرض شاشة الآية فور فتح الجهاز.
  static Future<bool> canDrawOverlays() async {
    try {
      return await _channel.invokeMethod<bool>('canDrawOverlays') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// إذن «تثبيت تطبيقات غير معروفة» (أندرويد ٨+) المطلوب لتثبيت التحديث.
  static Future<bool> canInstallPackages() async {
    try {
      return await _channel.invokeMethod<bool>('canInstallPackages') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> openInstallSettings() async {
    try {
      await _channel.invokeMethod('openInstallSettings');
    } catch (_) {}
  }

  /// صفحة التطبيق في النظام — منها «توفير البطارية» نخليها بلا قيود.
  static Future<void> openBatterySettings() async {
    try {
      await _channel.invokeMethod('openBatterySettings');
    } catch (_) {}
  }

  /// هل النظام مستثني التطبيق من توفير البطارية؟
  static Future<bool> isIgnoringBattery() async {
    try {
      return await _channel.invokeMethod<bool>('isIgnoringBattery') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// نسأل مرة واحدة بس عن استثناء البطارية (بعد أول تشغيل).
  static Future<bool> shouldAskBattery() async {
    try {
      return await _channel.invokeMethod<bool>('shouldAskBattery') ?? false;
    } catch (_) {
      return false;
    }
  }

  static Future<void> markBatteryAsked() async {
    try {
      await _channel.invokeMethod('markBatteryAsked');
    } catch (_) {}
  }

  /// يطلب استثناء التطبيق من توفير البطارية (نافذة نظام مباشرة).
  static Future<bool> requestIgnoreBattery() async {
    try {
      return await _channel.invokeMethod<bool>('requestIgnoreBattery') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// إعدادات «التشغيل التلقائي» على شاومي/أوبو/فيفو (أو صفحة التطبيق كبديل).
  static Future<void> openAutostartSettings() async {
    try {
      await _channel.invokeMethod('openAutostart');
    } catch (_) {}
  }

  /// يوم تقويمي بإزاحة [offset] — مستقل عن طول اليوم الفعلي (توقيت صيفي).
  /// مكشوفة للاختبار عشان نثبت إن الأيام مش بتتكرر ولا بتضيع.
  @visibleForTesting
  static DateTime calendarDayOf(DateTime now, int offset) =>
      DateTime(now.year, now.month, now.day + offset);

  /// بناء قائمة الجدولة مكشوف للاختبار (عناوين/معرّفات/تنبيه قبل الصلاة).
  @visibleForTesting
  static List<Map<String, Object>> buildPrayersForTesting(
    int days,
    EgyptArea? area, {
    int preAlertMinutes = 10,
  }) => _buildPrayers(days, area, preAlertMinutes: preAlertMinutes);

  static List<Map<String, Object>> _buildPrayers(
    int days,
    EgyptArea? area, {
    int preAlertMinutes = 10,
  }) {
    final out = <Map<String, Object>>[];
    final now = appNow();
    for (var d = 0; d < days; d++) {
      // يوم تقويمي (مش ٢٤ ساعة مطلقة): يوم تغيير التوقيت الصيفي في مصر
      // بيبقى ٢٣ أو ٢٥ ساعة، والإضافة المطلقة كانت تكرر يومًا وتضيّع آخر يوم.
      final day = calendarDayOf(now, d);
      final list = buildTodayPrayers(day, area);
      for (var i = 0; i < list.length; i++) {
        final p = list[i];
        if (!p.isPrayer) continue;
        if (!p.at.isAfter(now)) continue;
        final preAt = p.at.subtract(Duration(minutes: preAlertMinutes));
        final item = <String, Object>{
          'id': 100 + d * 10 + i,
          'timeMillis': p.at.millisecondsSinceEpoch,
          'title': 'حان وقت ${p.name}',
          'body': '${p.name} — ${timeLabel(p.at)}. تقبّل الله.',
          'preTitle': prePrayerTitle(p.name),
        };
        if (preAlertMinutes > 0 && preAt.isAfter(now)) {
          item['preTimeMillis'] = preAt.millisecondsSinceEpoch;
        }
        out.add(item);
      }
    }
    return out;
  }
}
