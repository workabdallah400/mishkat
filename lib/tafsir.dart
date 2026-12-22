import 'dart:convert';

import 'package:flutter/services.dart' show rootBundle;

/// التفسير الميسّر (مجمع الملك فهد) — يُقرأ من الأصل المرفق داخل التطبيق
/// (assets/tafsir_muyassar.json) بدون أي اتصال بالإنترنت.
class TafsirStore {
  TafsirStore._();

  static Map<String, String>? _cache;
  static Future<Map<String, String>>? _loading;

  /// يحمّل الملف مرة واحدة ويحفظه في الذاكرة. لو فشل التحميل **ما يخزّنش
  /// الفشل** — المحاولة الجاية بتحاول تاني بدل ما تفضل فاضية طول الجلسة.
  static Future<Map<String, String>> _load() {
    final cached = _cache;
    if (cached != null) return Future.value(cached);
    final pending = _loading;
    if (pending != null) return pending;

    late final Future<Map<String, String>> future;
    future = rootBundle
        .loadString('assets/tafsir_muyassar.json')
        .then<Map<String, String>>((raw) {
          final map = json.decode(raw) as Map<String, dynamic>;
          final out = <String, String>{};
          map.forEach((key, value) {
            if (value is String && value.trim().isNotEmpty) {
              out[key] = value;
            }
          });
          _cache = out;
          return out;
        })
        .catchError((_) {
          if (identical(_loading, future)) _loading = null;
          return <String, String>{};
        });
    _loading = future;
    return future;
  }

  /// يسمح بإعادة المحاولة بعد فشل سابق (بدون مسح البيانات المحمّلة بنجاح).
  static void resetFailure() {
    if (_cache == null) _loading = null;
  }

  /// يرجّع نص التفسير للآية، أو `null` لو غير متاح.
  static Future<String?> at(int surah, int ayah) async {
    final map = await _load();
    final text = map['$surah:$ayah'];
    if (text == null) return null;
    final trimmed = text.trim();
    return trimmed.isEmpty ? null : trimmed;
  }
}
