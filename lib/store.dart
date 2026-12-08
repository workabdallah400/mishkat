import 'dart:convert';

import 'package:flutter/services.dart';

/// تخزين محلي دائم (SharedPreferences الأصلية) — بدون أي حزمة خارجية.
class Store {
  static const MethodChannel _channel = MethodChannel('mishkat/store');

  static Future<Map<String, dynamic>?> load() async {
    try {
      final raw = await _channel.invokeMethod<String>('load');
      if (raw == null || raw.isEmpty) return null;
      final data = json.decode(raw);
      if (data is Map<String, dynamic>) return data;
      if (data is Map) return Map<String, dynamic>.from(data);
      return null;
    } catch (_) {
      return null;
    }
  }

  /// بيرمي أي فشل للمستدعي (بدل ما يبلّعه) عشان يظهر في السجلات.
  static Future<void> save(Map<String, dynamic> data) async {
    await _channel.invokeMethod('save', {'json': json.encode(data)});
  }
}
