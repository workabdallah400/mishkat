import 'package:flutter/services.dart';

/// نقطة جغرافية.
class GeoPoint {
  final double lat;
  final double lon;
  const GeoPoint(this.lat, this.lon);
}

/// جسر الموقع والخرائط إلى كود Android الأصلي.
///
/// الموقع اختياري، ويُستخدم لحظة عرض أقرب جامع واختيار أقرب محافظة للمواقيت،
/// ولا يُخزَّن ولا يُرسَل. الإنترنت في التطبيق لبلاطات الخريطة الأونلاين
/// ولتلاوة الآيات من everyayah.com عند طلبها فقط — الموقع مش بيتبعت لأي جهة.
class LocationService {
  static const MethodChannel _channel = MethodChannel('mishkat/location');

  /// هل إذن الموقع ممنوح حاليًا؟ (لا يظهر أي مربّع حوار)
  static Future<bool> granted() async {
    try {
      return await _channel.invokeMethod<bool>('granted') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// يطلب إذن الموقع من المستخدم. يرجع true لو اتسمح.
  static Future<bool> requestPermission() async {
    try {
      return await _channel.invokeMethod<bool>('requestPermission') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// آخر موقع معروف للجهاز، أو null لو مفيش إذن/موقع.
  static Future<GeoPoint?> current() async {
    try {
      final map = await _channel.invokeMethod<Map<dynamic, dynamic>>('current');
      if (map == null) return null;
      final lat = (map['lat'] as num?)?.toDouble();
      final lon = (map['lon'] as num?)?.toDouble();
      if (lat == null || lon == null) return null;
      if (!lat.isFinite || !lon.isFinite) return null;
      if (lat < -90 || lat > 90 || lon < -180 || lon > 180) return null;
      if (lat == 0 && lon == 0) return null;
      return GeoPoint(lat, lon);
    } catch (_) {
      return null;
    }
  }

  /// هل خدمة الموقع مفعّلة في النظام أصلًا؟
  static Future<bool> servicesEnabled() async {
    try {
      return await _channel.invokeMethod<bool>('servicesEnabled') ?? false;
    } catch (_) {
      return false;
    }
  }

  /// يفتح إعدادات الموقع في النظام لو كانت مقفولة.
  static Future<void> openSettings() async {
    try {
      await _channel.invokeMethod('openLocationSettings');
    } catch (_) {}
  }

  /// يفتح المسجد في تطبيق خرائط الجهاز (بدون إنترنت من مِشكاة نفسها).
  static Future<void> openMaps({
    required double lat,
    required double lon,
    required String label,
  }) async {
    try {
      await _channel.invokeMethod('openMaps', {
        'lat': lat,
        'lon': lon,
        'label': label,
      });
    } catch (_) {}
  }
}
