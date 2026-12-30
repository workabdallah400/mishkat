import 'package:flutter/services.dart';

/// غلاف رقيق لقناة `mishkat/updater` الأصلية (Kotlin) — بدون أي حزمة خارجية.
///
/// الشغل كله في الأصلية: فحص GitHub Releases (`vX.Y.Z+N` أو مقارنة الاسم)،
/// الجدولة الدورية عبر JobScheduler (مرة كل ١٢ ساعة)، التنزيل عبر
/// DownloadManager (Wi‑Fi افتراضيًا أو بموافقة صريحة على بيانات الهاتف)،
/// التحقق من SHA-256 وتوقيع الـAPK، وفتح مثبّت النظام عبر FileProvider. هنا بس
/// استدعاء القناة وتحويل الرد.
///
/// حدّ أندرويد الواقعي: خارج Google Play لا يمكن تثبيت APK بدون ضغطة تأكيد
/// نظامية — الفحص والتنزيل ذاتيان بالكامل (طالما فيه إنترنت)، والتثبيت يحتاج
/// ضغطة «تثبيت» واحدة من حوار النظام.
class UpdateInfo {
  const UpdateInfo({
    required this.versionName,
    required this.versionCode,
    this.status,
    this.lastDownloaded,
    this.latestVersionName,
    this.sizeBytes = 0,
    this.needsMeteredConsent = false,
    this.error,
  });

  /// النسخة المثبّتة حاليًا (مثال: `1.0.4`).
  final String versionName;

  /// رقم النسخة المثبّتة (versionCode من PackageManager).
  final int versionCode;

  /// حالة التحديث الأصلية (none/available/downloading/ready/failed…).
  final String? status;

  /// اسم ملف APK منزّل ومتحقَّق منه فعلًا، أو null لو مفيش ملف جاهز.
  final String? lastDownloaded;

  /// اسم أحدث نسخة ظهرت على GitHub (مش معنى إنها اتزّلت).
  final String? latestVersionName;

  /// حجم ملف التحديث بالبايت (0 لو غير معروف).
  final int sizeBytes;

  /// أحدث نسخة موجودة بس التنزيل محتاج موافقة صريحة على بيانات الهاتف.
  final bool needsMeteredConsent;

  /// آخر خطأ من الطبقة الأصلية (لو موجود).
  final String? error;

  /// فيه نسخة منزّلة ومتحقَّق منها تنتظر ضغطة التثبيت.
  bool get hasDownload =>
      lastDownloaded != null && (status == null || status == 'ready');

  bool get isDownloading => status == 'downloading';

  static UpdateInfo? tryParse(Object? raw) {
    if (raw is! Map) return null;
    final map = raw.cast<Object?, Object?>();
    final name = map['versionName'];
    final code = map['versionCode'];
    if (name is! String || code is! num) return null;
    final status = map['status']?.toString();
    final ready = status == null || status == 'ready';
    return UpdateInfo(
      versionName: name,
      versionCode: code.toInt(),
      status: status,
      // «آخر تنزيل» لا يُقبل إلا لما تكون الحالة ready فعلًا.
      lastDownloaded: ready
          ? switch (map['lastDownloaded']) {
              final String s when s.isNotEmpty => s,
              final num n => '$n',
              _ => null,
            }
          : null,
      latestVersionName: switch (map['latestVersionName']) {
        final String s when s.isNotEmpty => s,
        _ => null,
      },
      sizeBytes: switch (map['sizeBytes']) {
        final num n when n > 0 => n.toInt(),
        _ => 0,
      },
      needsMeteredConsent: map['needsMeteredConsent'] == true,
      error: switch (map['error']) {
        final String s when s.isNotEmpty => s,
        _ => null,
      },
    );
  }
}

class AppUpdater {
  AppUpdater._();

  static const MethodChannel channel = MethodChannel('mishkat/updater');

  /// حالة النسخة المثبّتة وآخر تنزيل/تحديث. أي خطأ/قناة غير متاحة/تأخير → null.
  static Future<UpdateInfo?> status() async {
    try {
      final raw = await channel
          .invokeMethod<Object?>('status')
          .timeout(const Duration(seconds: 5));
      return UpdateInfo.tryParse(raw);
    } catch (_) {
      // PlatformException / MissingPluginException / TimeoutException — آمن.
      return null;
    }
  }

  /// فحص يدوي فوري من GitHub Releases (يتخطى خنق الـ١٢ ساعة).
  /// true = طلع إصدار أحدث (سواء اتنزّل أو محتاج Wi‑Fi/موافقة بيانات). أي خطأ → false.
  static Future<bool> checkNow() async {
    try {
      final ok = await channel
          .invokeMethod<bool>('checkNow')
          .timeout(const Duration(seconds: 30));
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// موافقة صريحة على تنزيل التحديث الحالي عبر بيانات الهاتف.
  /// true = بدأ التنزيل أو النسخة جاهزة. أي خطأ → false.
  static Future<bool> downloadOnMetered() async {
    try {
      final ok = await channel
          .invokeMethod<bool>('downloadOnMetered')
          .timeout(const Duration(seconds: 15));
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }

  /// يفتح مثبّت النظام للنسخة المنزّلة (أو شاشة إذن التطبيقات غير المعروفة).
  /// true = الشاشة اتفتحت فعلًا. أي خطأ → false.
  static Future<bool> installNow() async {
    try {
      final ok = await channel
          .invokeMethod<bool>('installNow')
          .timeout(const Duration(seconds: 15));
      return ok ?? false;
    } catch (_) {
      return false;
    }
  }
}
