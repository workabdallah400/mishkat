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
    } catch (_) {}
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

  /// يجدول أذان الصلوات القادمة لعدد [days] يوم.
  ///
  /// ٣٠ يومًا بدل ٧: الجهاز بيعيد جدولة المتبقي عند كل أذان، فالأذان ما يقفش
  /// بعد أسبوع حتى لو التطبيق ما اتفتحش.
  static Future<void> schedulePrayers({
    bool enabled = true,
    int days = 30,
    EgyptArea? area,
    bool preAlert = true,
  }) async {
    try {
      if (!enabled) {
        await _channel.invokeMethod('schedulePrayers', {
          'prayers': <Map<String, Object>>[],
        });
        return;
      }
      await _channel.invokeMethod('schedulePrayers', {
        'prayers': _buildPrayers(days, area, preAlert: preAlert),
      });
    } catch (_) {}
  }

  static Future<void> setSalawat(bool enabled, int intervalMinutes) async {
    try {
      await _channel.invokeMethod('scheduleSalawat', {
        'enabled': enabled,
        'intervalMinutes': intervalMinutes,
      });
    } catch (_) {}
  }

  /// أوقات الهدوء توقف صوت التذكير فقط، والإشعار يفضل يوصل.
  static Future<void> setQuietHours(bool enabled) async {
    try {
      await _channel.invokeMethod('setQuietHours', {'enabled': enabled});
    } catch (_) {}
  }

  static Future<void> setQuietWindow(int startHour, int endHour) async {
    try {
      await _channel.invokeMethod('setQuietWindow', {
        'start': startHour,
        'end': endHour,
      });
    } catch (_) {}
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
    } catch (_) {}
  }

  static Future<void> setKahfReminder(bool enabled) async {
    try {
      await _channel.invokeMethod('setKahfReminder', {'enabled': enabled});
    } catch (_) {}
  }

  static Future<void> setAdhkarReminder(bool enabled) async {
    try {
      await _channel.invokeMethod('setAdhkarReminder', {'enabled': enabled});
    } catch (_) {}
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

  /// إيقاف الأذان الجاري — بيوقف الخدمة الأمامية وصوت الأذان معًا.
  static Future<void> stopAdhan() async {
    try {
      await _channel.invokeMethod('stopAdhan');
    } catch (_) {}
  }

  static Future<void> setReciter(String id) async {
    try {
      await _channel.invokeMethod('setReciter', {'id': id});
    } catch (_) {}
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
    } catch (_) {}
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
    } catch (_) {}
  }

  /// تجربة صوت معيّن بدون ما يتغيّر الاختيار المحفوظ.
  static Future<void> testAdhanVoice(String id) async {
    try {
      await _channel.invokeMethod('testAdhanVoice', {'id': id});
    } catch (_) {}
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
    } catch (_) {}
  }

  /// آية الفتح: خدمة خفيفة تعرض آية جديدة عند كل فتح للجهاز.
  static Future<void> setAyahUnlock(bool enabled) async {
    try {
      await _channel.invokeMethod('setAyahUnlock', {'enabled': enabled});
    } catch (_) {}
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
    } catch (_) {}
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
    } catch (_) {}
  }

  static Future<void> openNotificationSettings() async {
    try {
      await _channel.invokeMethod('openNotificationSettings');
    } catch (_) {}
  }

  /// يعرض آية الفتح الآن للتجربة.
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

  static Future<void> openOverlaySettings() async {
    try {
      await _channel.invokeMethod('openOverlaySettings');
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

  static List<Map<String, Object>> _buildPrayers(
    int days,
    EgyptArea? area, {
    bool preAlert = true,
  }) {
    final out = <Map<String, Object>>[];
    final now = appNow();
    for (var d = 0; d < days; d++) {
      final day = DateTime(now.year, now.month, now.day).add(Duration(days: d));
      final list = buildTodayPrayers(day, area);
      for (var i = 0; i < list.length; i++) {
        final p = list[i];
        if (!p.isPrayer) continue;
        if (!p.at.isAfter(now)) continue;
        final preAt = p.at.subtract(const Duration(minutes: 10));
        final item = <String, Object>{
          'id': 100 + d * 10 + i,
          'timeMillis': p.at.millisecondsSinceEpoch,
          'title': 'حان وقت ${p.name}',
          'body': '${p.name} — ${timeLabel(p.at)}. تقبّل الله.',
        };
        if (preAlert && preAt.isAfter(now)) {
          item['preTimeMillis'] = preAt.millisecondsSinceEpoch;
        }
        out.add(item);
      }
    }
    return out;
  }
}
