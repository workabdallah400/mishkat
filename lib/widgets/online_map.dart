import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../mosques.dart';

/// خريطة حيّة داخل WebView أصلي (بدون أي حزمة خارجية).
///
/// الصفحة وLeaflet محفوظان داخل التطبيق؛ الإنترنت يُستخدم لبلاطات الخريطة فقط.
/// لو النظام مش أندرويد (أو الويب) نعرض الخريطة التخطيطية البديلة.
class MosqueMapView extends StatefulWidget {
  const MosqueMapView({
    super.key,
    required this.lat,
    required this.lon,
    required this.hasYou,
    required this.mosques,
    required this.fallback,
    this.index,
  });

  final double lat;
  final double lon;
  final bool hasYou;
  final List<Map<String, Object>> mosques;
  final MosqueIndex? index;
  final Widget fallback;

  @override
  State<MosqueMapView> createState() => _MosqueMapViewState();
}

class _MosqueMapViewState extends State<MosqueMapView> {
  MethodChannel? _channel;

  /// آخر تحديث مطلوب — بيتحفظ لو الـPlatformView لسه ما اتعملش،
  /// وبيتطبّق أول ما يجهز بدل ما يضيع.
  Map<String, Object>? _pending;
  bool _failed = false;
  int _viewGeneration = 0;

  Map<String, Object> get _params => <String, Object>{
    'lat': widget.lat,
    'lon': widget.lon,
    'hasYou': widget.hasYou,
    'zoom': 15,
    'mosques': widget.mosques,
  };

  static String _signature(List<Map<String, Object>> list) =>
      list.map((m) => '${m['n']}|${m['la']}|${m['lo']}|${m['sel']}').join('~');

  Future<void> _push() async {
    _pending = _params;
    final channel = _channel;
    if (channel == null) return;
    try {
      await channel.invokeMethod<void>('setData', _pending);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    }
  }

  void _retry() {
    setState(() {
      _failed = false;
      _channel = null;
      _pending = _params;
      _viewGeneration++;
    });
  } 

  /// يرد على طلب الخريطة: «إيه المساجد داخل الحدود المعروضة؟»
  Future<void> _onViewport(MethodCall call) async {
    final index = widget.index;
    if (index == null || call.arguments is! Map) return;
    final args = call.arguments as Map;
    double? toNum(String key) => (args[key] as num?)?.toDouble();
    final north = toNum('n');
    final south = toNum('s');
    final east = toNum('e');
    final west = toNum('w');
    final zoom = (args['z'] as num?)?.toInt() ?? 13;
    if (north == null || south == null || east == null || west == null) {
      return;
    }
    // كل ما تقرّب، نعرض مساجد أكتر. في الزوم البعيد نكتفي بعدد صغير.
    final limit = zoom >= 14
        ? 450
        : zoom >= 12
        ? 260
        : zoom >= 10
        ? 140
        : 70;
    final found = index.inBounds(north, south, east, west, limit: limit);
    final payload = <Map<String, Object>>[
      for (final m in found)
        {'n': m.name, 'la': m.lat, 'lo': m.lon, 'a': m.area},
    ];
    try {
      await _channel?.invokeMethod<void>('setViewport', payload);
    } catch (_) {
      if (mounted) setState(() => _failed = true);
    } 
  }

  @override
  void didUpdateWidget(covariant MosqueMapView oldWidget) {
    super.didUpdateWidget(oldWidget);
    final moved = oldWidget.lat != widget.lat || oldWidget.lon != widget.lon;
    final changed =
        oldWidget.hasYou != widget.hasYou ||
        _signature(oldWidget.mosques) != _signature(widget.mosques);
    if (moved || changed) _push();
  }

  @override
  Widget build(BuildContext context) {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) {
      return widget.fallback;
    }
    if (_failed) {
      return Stack(
        fit: StackFit.expand,
        children: [
          widget.fallback,
          Positioned(
            left: 16,
            right: 16,
            bottom: 14,
            child: Center(
              child: TextButton.icon(
                onPressed: _retry,
                icon: const Icon(Icons.refresh_rounded, size: 16),
                label: const Text('إعادة محاولة الخريطة'),
              ),
            ),
          ),
        ],
      );
    }
    return AndroidView(
      key: ValueKey<int>(_viewGeneration),
      viewType: 'mishkat/map',
      creationParams: _pending ?? _params,
      creationParamsCodec: const StandardMessageCodec(),
      onPlatformViewCreated: (id) {
        final channel = MethodChannel('mishkat/map_$id');
        channel.setMethodCallHandler((call) async {
          if (call.method == 'viewport') {
            await _onViewport(call);
          } else if (call.method == 'mapError' || call.method == 'error') {
            // فشل صفحة الخريطة نفسها (mainFrame) بس هو اللي يعرض
            // البديل؛ فشل بلاطة واحدة ما يوقعش الخريطة كلها.
            final args = call.arguments;
            final mainFrame = args is Map ? args['mainFrame'] : null;
            if (mainFrame != false && mounted) {
              setState(() => _failed = true);
            }
          }
        });
        _channel = channel;
        // طبّق آخر تحديث وصل قبل جاهزية الـPlatformView.
        _push();
      },
      // نسلّم كل اللمسات للخريطة: سحب وتكبير/تصغير بالصوابع يشتغلوا
      // بدل ما الـSingleChildScrollView يخطف السحب العمودي.
      gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
        Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
      },
    );
  }

  @override
  void dispose() {
    _channel?.setMethodCallHandler(null);
    super.dispose();
  }
}
