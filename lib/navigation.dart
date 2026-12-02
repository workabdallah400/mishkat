import 'package:flutter/services.dart';

/// جسر التنقّل من الإشعارات الأصلية إلى واجهة Flutter.
/// مثال: الضغط على إشعار «صلي على النبي ﷺ» يفتح شاشة الصلاة على النبي.
class NavigationService {
  static const MethodChannel _channel = MethodChannel('mishkat/navigation');

  /// مسار معلّق من الإقلاع البارد (الإشعار فتح التطبيق لأول مرة).
  static Future<String?> takePendingRoute() async {
    try {
      return await _channel.invokeMethod<String>('takePendingRoute');
    } catch (_) {
      return null;
    }
  }

  /// استقبال مسار جديد والتطبيق شغّال (onNewIntent).
  static void listen(Future<void> Function(String route) onRoute) {
    _channel.setMethodCallHandler((call) async {
      if (call.method == 'openRoute') {
        final route = call.arguments;
        if (route is String && route.isNotEmpty) await onRoute(route);
      }
      return null;
    });
  }

  static void clear() {
    _channel.setMethodCallHandler(null);
  }
}
