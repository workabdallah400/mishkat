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

  /// دقة المستشعر لو الجسر بعتها (٠–٣ زي SensorManager) — null يعني
  /// الجسر الحالي بيبعت الاتجاه بس، فما ندّعيش دقة مش معروفة.
  int? _accuracy;

  /// هل الاتجاه مصحّح للشمال الحقيقي بالانحراف المغناطيسي؟
  /// null = الجسر ما بعتش المعلومة (رقم قديم) فما ندّعيش تصحيح.
  bool? _declinationApplied;

  /// تقدير خطأ الاتجاه بالدرجات لو المستشعر بعتّه.
  double? _headingAccuracyDeg;

  @override
  void initState() {
    super.initState();
    _subscribe();
  }

  /// الاشتراك في مستشعر البوصلة — بيتنادى عند الفتح وعند «إعادة المحاولة».
  void _subscribe() {
    _sub?.cancel();
    _sub = _channel.receiveBroadcastStream().listen(
      (event) {
        if (!mounted) return;
        if (event is num) {
          // صيغة قديمة دفاعية: رقم الاتجاه بس.
          setState(() {
            _heading = event.toDouble();
            _accuracy = null;
            _declinationApplied = null;
            _headingAccuracyDeg = null;
            _error = null;
          });
        } else if (event is Map) {
          // صيغة الجسر الحالية: {heading, magneticHeading, accuracy,
          // headingAccuracyDeg, declination, declinationApplied}.
          final rawHeading =
              event['heading'] ?? event['deg'] ?? event['azimuth'];
          final heading = rawHeading is num ? rawHeading : null;
          final rawAccuracy = event['accuracy'];
          final accuracy = rawAccuracy is num ? rawAccuracy : null;
          final rawHeadingAccuracy = event['headingAccuracyDeg'];
          if (heading == null) return;
          setState(() {
            _heading = heading.toDouble();
            _accuracy = accuracy?.toInt();
            _declinationApplied = event['declinationApplied'] is bool
                ? event['declinationApplied'] as bool
                : null;
            _headingAccuracyDeg = rawHeadingAccuracy is num
                ? rawHeadingAccuracy.toDouble()
                : null;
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

  void _retry() {
    setState(() {
      _error = null;
      _heading = null;
      _accuracy = null;
      _declinationApplied = null;
      _headingAccuracyDeg = null;
    });
    _subscribe();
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

  String get _accuracyLabel {
    final deg = _headingAccuracyDeg;
    final degSuffix = (deg != null && deg.isFinite && deg > 0)
        ? ' (هامش خطأ حوالي ${arabicDigits('${deg.round()}')}°)'
        : '';
    switch (_accuracy) {
      case 3:
        return 'دقة البوصلة عالية$degSuffix';
      case 2:
        return 'دقة البوصلة متوسطة — المعايرة تحسّنها$degSuffix';
      case 1:
        return 'دقة البوصلة منخفضة — حرّك الموبايل في شكل ٨ للمعايرة$degSuffix';
      case 0:
        return 'البوصلة غير موثوقة دلوقتي — حرّك الموبايل في شكل ٨ للمعايرة$degSuffix';
      default:
        return 'للمعايرة: حرّك الموبايل في شكل ٨ بعيدًا عن المعادن والمغناطيس$degSuffix';
    }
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
      child: LayoutBuilder(
        builder: (context, constraints) => SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(20, 12, 20, 28),
          child: ConstrainedBox(
            constraints: BoxConstraints(
              minHeight: (constraints.maxHeight - 40).clamp(0.0, 10000.0),
            ),
            child: IntrinsicHeight(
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
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Text(
                      _error!,
                      textAlign: TextAlign.center,
                      style: AppText.bodySoft,
                    ),
                    const SizedBox(height: 14),
                    GlassButton(
                      label: 'إعادة المحاولة',
                      icon: Icons.refresh_rounded,
                      primary: false,
                      onTap: _retry,
                    ),
                  ],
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
              _accuracyLabel,
              textAlign: TextAlign.center,
              style: AppText.label.copyWith(
                fontSize: 11,
                color: (_accuracy != null && _accuracy! <= 1)
                    ? AppColors.goldLight
                    : AppColors.textMuted,
              ),
            ),
            const SizedBox(height: 6),
            Text(
              _declinationApplied == true
                  ? 'الاتجاه مصحّح للشمال الحقيقي بالانحراف المغناطيسي '
                        'حسب آخر موقع معروف، ولسه تقريبي حسب دقة المستشعر.'
                  : 'البوصلة مغناطيسية ومش مصحّحة للانحراف المغناطيسي '
                        '(في مصر حوالي ٤–٥ درجات) لعدم توفر موقع حديث، '
                        'فالاتجاه تقريبي.',
              textAlign: TextAlign.center,
              style: AppText.label.copyWith(
                fontSize: 11,
                color: AppColors.textMuted,
              ),
            ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
