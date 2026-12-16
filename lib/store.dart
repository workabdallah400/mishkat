import 'dart:convert';

import 'package:flutter/services.dart';

/// نتيجة تحميل التخزين — بتميّز بين «مفيش بيانات» و«فشل/تلف»،
/// عشان التطبيق ما يبدأش بالافتراضي ويكتب فوق بيانات المستخدم بالغلط.
enum StoreLoadStatus {
  /// أول تشغيل — مفيش أي بيانات محفوظة.
  empty,

  /// بيانات سليمة.
  ok,

  /// بيانات تالفة لكن اتُرجعت نسخة احتياطية سليمة.
  recovered,

  /// بيانات تالفة ومفيش نسخة احتياطية (الأصل محفوظ في state_corrupt).
  corrupt,

  /// فشل الاتصال بالطبقة الأصلية نفسها.
  failed,
}

class StoreLoadResult {
  const StoreLoadResult(this.status, this.data, {this.corruptRaw});

  final StoreLoadStatus status;
  final Map<String, dynamic>? data;

  /// النص التالف الأصلي (state_corrupt) لو متاح — للاسترجاع/النسخ اليدوي.
  final String? corruptRaw;
}

/// تخزين محلي دائم (SharedPreferences الأصلية) — بدون أي حزمة خارجية.
class Store {
  static const MethodChannel _channel = MethodChannel('mishkat/store');

  /// وضع الحماية: لو التحميل فشل (failed) أو البيانات تالفة بدون نسخة
  /// صالحة (corrupt)، ممنوع الحفظ فوق الأصل أو تدوير النسخة الاحتياطية
  /// بقيم افتراضية. الحفظ بيتحوّل لمفتاح منفصل (state_recovery) لحد ما
  /// المستخدم يختار صراحةً: استيراد نسخة، أو اعتماد البيانات الحالية،
  /// أو حذف كل البيانات.
  static bool _writeProtected = false;
  static String? _corruptRaw;

  static bool get writeProtected => _writeProtected;
  static String? get corruptRaw => _corruptRaw;

  static Future<StoreLoadResult> load() async {
    try {
      final envelope = await _channel.invokeMethod<Map<dynamic, dynamic>>(
        'load',
      );
      if (envelope == null) {
        _writeProtected = true;
        return const StoreLoadResult(StoreLoadStatus.failed, null);
      }
      final statusRaw = envelope['status']?.toString() ?? 'empty';
      final raw = envelope['json']?.toString();
      final corrupt = envelope['corrupt']?.toString();
      Map<String, dynamic>? data;
      if (raw != null && raw.isNotEmpty) {
        final decoded = json.decode(raw);
        if (decoded is Map<String, dynamic>) {
          data = decoded;
        } else if (decoded is Map) {
          data = Map<String, dynamic>.from(decoded);
        }
      }
      final status = switch (statusRaw) {
        'ok' => StoreLoadStatus.ok,
        'recovered' => StoreLoadStatus.recovered,
        'corrupt' => StoreLoadStatus.corrupt,
        _ => data == null ? StoreLoadStatus.empty : StoreLoadStatus.ok,
      };
      // محاولة إنقاذ أخيرة: النص «التالف» عند الطبقة الأصلية ممكن يكون
      // JSON صالح عند Dart — نستخدمه للعرض، لكن الحماية تفضل شغّالة.
      if (status == StoreLoadStatus.corrupt &&
          data == null &&
          corrupt != null &&
          corrupt.isNotEmpty) {
        try {
          final decoded = json.decode(corrupt);
          if (decoded is Map<String, dynamic>) data = decoded;
        } catch (_) {
          // تالف فعلًا — يفضل محفوظ في state_corrupt للنسخ اليدوي.
        }
      }
      _writeProtected =
          status == StoreLoadStatus.corrupt ||
          status == StoreLoadStatus.failed;
      _corruptRaw = _writeProtected ? corrupt : null;
      return StoreLoadResult(status, data, corruptRaw: _corruptRaw);
    } catch (_) {
      // فشل التحميل مش معناه «مفيش بيانات» — نحمي الأصل من الكتابة فوقه.
      _writeProtected = true;
      return const StoreLoadResult(StoreLoadStatus.failed, null);
    }
  }

  /// بيرمي أي فشل للمستدعي (بدل ما يبلّعه) عشان يظهر في السجلات.
  /// في وضع الحماية الحفظ بيروح لمفتاح الاسترجاع المنفصل بس، ومش بيلمس
  /// الأصل (state) ولا النسخة الاحتياطية (state_backup) ولا التالف.
  static Future<void> save(Map<String, dynamic> data) async {
    final method = _writeProtected ? 'saveProtected' : 'save';
    final result = await _channel.invokeMethod(method, {
      'json': json.encode(data),
    });
    if (result == false) {
      throw StateError('Mishkat: الطبقة الأصلية رفضت الحفظ ($method).');
    }
  }

  /// إنهاء وضع الحماية بقرار صريح من المستخدم فقط (استيراد/حذف/اعتماد
  /// البيانات الحالية). بيرمي لو الطبقة الأصلية ما أكّدتش، والحماية
  /// بتفضل شغّالة في الحالة دي.
  static Future<void> clearWriteProtection() async {
    final result = await _channel.invokeMethod('clearProtection');
    if (result == false) {
      throw StateError('Mishkat: تعذّر إنهاء وضع حماية البيانات.');
    }
    _writeProtected = false;
    _corruptRaw = null;
  }

  /// مشاركة نص النسخة الاحتياطية عبر قائمة النظام. بيرجع true بس لو
  /// الطبقة الأصلية أكّدت فتح قائمة المشاركة — اختيار الوجهة نفسه
  /// بيحصل بعد كده عند المستخدم، فممنوع إعلان «اتحفظت» بناءً عليه.
  static Future<bool> shareBackup(String jsonText) async {
    try {
      final result = await _channel.invokeMethod<bool>('shareBackup', {
        'json': jsonText,
      });
      return result ?? false;
    } catch (_) {
      return false;
    }
  }

  /// مشاركة نص عادي (مثل نص حديث) عبر قائمة المشاركة في النظام.
  /// بترجع true بس لو قائمة المشاركة اتفتحت فعلًا.
  static Future<bool> shareText(
    String text, {
    String subject = 'مشاركة',
  }) async {
    try {
      final result = await _channel.invokeMethod<bool>('shareText', {
        'text': text,
        'subject': subject,
      });
      return result ?? false;
    } catch (_) {
      return false;
    }
  }
}