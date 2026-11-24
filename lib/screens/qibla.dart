import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../state.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import 'root.dart';

/// بوصلة القبلة أوفلاين عبر مستشعر الدوران (`mishkat/compass`).
class QiblaScreen extends StatefulWidget {
  const QiblaScreen({super.key});

  @override
  State<QiblaScreen> createState() => _QiblaScreenState();
}

class _QiblaScreenState extends State<QiblaScreen> {
  static const _channel = EventChannel('mishkat/compass');
  StreamSubscription<dynamic>? _sub;
  double? _heading;
  String? _error;

  @override
  void initState() {
    super.initState();
    _sub = _channel.receiveBroadcastStream().listen(
      (event) {
        if (!mounted) return;
        if (event is num) {
          setState(() {
            _heading = event.toDouble();
            _error = null;
          });
        }
      },
      onError: (_) {
        if (!mounted) return;
        setState(() => _error = 'مستشعر البوصلة غير متاح على هذا الجهاز.');
      },
    );
  }

  @override
  void dispose() {
    _sub?.cancel();
    super.dispose();
  }

  /// زاوية القبلة من موقع المستخدم بالدرجات (0 = شمال، 90 = شرق).
  static double _qiblaBearing(double latDeg, double lonDeg) {
    const kaabaLat = 21.4225 * math.pi / 180.0;
    const kaabaLon = 39.8262 * math.pi / 180.0;
    final lat = latDeg * math.pi / 180.0;
    final dLon = kaabaLon - lonDeg * math.pi / 180.0;
    final y = math.sin(dLon);
    final x =
        math.cos(lat) * math.tan(kaabaLat) - math.sin(lat) * math.cos(dLon);
    final brng = math.atan2(y, x) * 180.0 / math.pi;
    return (brng + 360.0) % 360.0;
  }

  @override
  Widget build(BuildContext context) {
    final state = AppScope.of(context);
    final loc = state.myLocation;
    final lat = loc?.lat ?? state.prayerArea.lat;
    final lon = loc?.lon ?? state.prayerArea.lon;
    final qibla = _qiblaBearing(lat, lon);
    final heading = _heading;
    final diff = heading == null
        ? 0.0
        : ((qibla - heading + 540.0) % 360.0) - 180.0;
    final aligned = heading != null && diff.abs() <= 6.0;

    return GlassPage(
      title: 'اتجاه القبلة',
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
        child: Column(
          children: [
            GlassPanel(
              radius: 22,
              blur: 18,
              opacity: 0.06,
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
              child: Row(
                children: [
                  Icon(
                    Icons.place_outlined,
                    size: 18,
                    color: AppColors.goldLight,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      loc != null
                          ? 'حسب موقعك الحالي · زاوية القبلة ${arabicDigits('${qibla.round()}')}°'
                          : '${state.prayerArea.name} · زاوية القبلة ${arabicDigits('${qibla.round()}')}°',
                      style: AppText.bodySoft.copyWith(fontSize: 12.5),
                    ),
                  ),
                ],
              ),
            ),
            const Spacer(),
            if (_error != null)
              GlassPanel(
                radius: 24,
                blur: 20,
                opacity: 0.07,
                padding: const EdgeInsets.all(20),
                child: Text(
                  _error!,
                  textAlign: TextAlign.center,
                  style: AppText.bodySoft,
                ),
              )
            else
              SizedBox(
                width: 260,
                height: 260,
                child: Stack(
                  alignment: Alignment.center,
                  children: [
                    GlassPanel(
                      radius: 130,
                      blur: 22,
                      opacity: aligned ? 0.14 : 0.07,
                      accent: aligned ? AppColors.emerald : AppColors.gold,
                      child: const SizedBox(width: 250, height: 250),
                    ),
                    Transform.rotate(
                      angle: (diff * math.pi / 180.0),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.navigation_rounded,
                            size: 82,
                            color: aligned ? AppColors.emerald : AppColors.gold,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            'الكعبة المشرفة',
                            style: AppText.label.copyWith(
                              color: aligned
                                  ? AppColors.emerald
                                  : AppColors.goldLight,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            const SizedBox(height: 22),
            Text(
              heading == null
                  ? 'حرّك الموبايل في شكل ٨ لمعايرة البوصلة...'
                  : aligned
                  ? 'أنت الآن متجه نحو القبلة'
                  : 'أدر الجهاز ${diff > 0 ? 'يمينًا' : 'يسارًا'} (${arabicDigits('${diff.abs().round()}')}°)',
              style: AppText.title.copyWith(
                fontSize: 16,
                color: aligned ? AppColors.emerald : AppColors.textPrimary,
              ),
            ),
            const Spacer(),
            Text(
              'احرص على إبعاد الهاتف عن المعادن والمغناطيس لدقة أعلى.',
              style: AppText.label.copyWith(
                fontSize: 11,
                color: AppColors.textMuted,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
