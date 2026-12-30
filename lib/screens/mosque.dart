import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../data.dart';
import '../location.dart';
import '../mosques.dart';
import '../state.dart';
import '../theme.dart';
import '../widgets/glass.dart';
import '../widgets/online_map.dart';
import 'qibla.dart';

class MosqueScreen extends StatefulWidget {
  const MosqueScreen({super.key});

  @override
  State<MosqueScreen> createState() => _MosqueScreenState();
}

class _MosqueScreenState extends State<MosqueScreen> {
  static const _mapPins = 12;

  bool _started = false;
  bool _locating = false;
  bool _servicesOn = true;
  GeoPoint _origin = const GeoPoint(defaultLatitude, defaultLongitude);
  bool _usingDevice = false;
  EgyptArea? _area;
  List<MosquePlace> _near = const [];
  int _selected = 0;
  MosqueIndex? _lastIndex;

  /// بيزيد مع كل اختيار صريح من المستخدم (منطقة يدوية/موقعي) — نتيجة
  /// _load() المتأخرة ما تكتبش فوق اختيار أحدث منها.
  int _originGeneration = 0;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    WidgetsBinding.instance.addPostFrameCallback((_) => _load());
  }

  Future<void> _load() async {
    if (!mounted) return;
    final generation = _originGeneration;
    _recompute();
    final services = await LocationService.servicesEnabled();
    final granted = await LocationService.granted();
    if (!mounted) return;
    // اختيار المستخدم أثناء التحميل يكسب — ما نكتبش فوقه.
    if (generation != _originGeneration) return;
    setState(() => _servicesOn = services);
    if (!services || !granted) return;
    final point = await LocationService.current();
    if (!mounted || point == null) return;
    if (generation != _originGeneration) return;
    setState(() {
      _origin = point;
      _usingDevice = true;
      _selected = 0;
    });
    _recompute();
  }

  void _recompute() {
    if (!mounted) return;
    final index = AppScope.of(context).mosques;
    var found = const <MosquePlace>[];
    if (index != null) {
      found = index.nearest(_origin.lat, _origin.lon, limit: 12, maxKm: 30);
      if (found.isEmpty) {
        found = index.nearest(_origin.lat, _origin.lon, limit: 12, maxKm: 200);
      }
    }
    setState(() {
      _near = found;
      if (_selected >= found.length) _selected = 0;
    });
  }

  Future<void> _useMyLocation() async {
    if (_locating) return;
    final generation = ++_originGeneration;
    setState(() => _locating = true);
    final services = await LocationService.servicesEnabled();
    if (!mounted) return;
    if (generation != _originGeneration) {
      // المستخدم اختار منطقة يدويًا أثناء التحديد — اختياره يكسب.
      setState(() => _locating = false);
      return;
    }
    setState(() => _servicesOn = services);
    if (!services) {
      setState(() => _locating = false);
      await LocationService.openSettings();
      if (mounted) {
        showGlassToast(
          context,
          'فعّل الموقع من الإعدادات، وبعدين اضغط «حدّد موقعي» تاني.',
          icon: Icons.location_off_outlined,
        );
      }
      return;
    }
    var allowed = await LocationService.granted();
    if (!allowed) allowed = await LocationService.requestPermission();
    GeoPoint? point;
    if (allowed) point = await LocationService.current();
    if (!mounted) return;
    setState(() => _locating = false);
    if (generation != _originGeneration) return;
    if (point == null) {
      showGlassToast(
        context,
        allowed
            ? 'مفيش موقع دقيق دلوقتي — استخدم «اختار منطقتك» أو جرّب في الهوا الطلق.'
            : 'من غير إذن الموقع، اختار منطقتك من الزر جنب «موقعي».',
        icon: Icons.location_off_outlined,
      );
      return;
    }
    final located = point;
    _originGeneration++;
    setState(() {
      _origin = located;
      _usingDevice = true;
      _area = null;
      _selected = 0;
    });
    _recompute();
    if (mounted) {
      showGlassToast(
        context,
        'اتحدّد موقعك — دي أقرب المساجد ليك.',
        icon: Icons.my_location_rounded,
      );
    }
  }

  /// اختيار المحافظة يدويًا — لو GPS مقفول أو مش دقيق.
  Future<void> _pickArea() async {
    final picked = await showModalBottomSheet<EgyptArea>(
      context: context,
      backgroundColor: Colors.transparent,
      isScrollControlled: true,
      builder: (context) {
        final height = MediaQuery.sizeOf(context).height * 0.72;
        return SafeArea(
          child: Container(
            height: height,
            margin: const EdgeInsets.fromLTRB(10, 0, 10, 10),
            child: GlassPanel(
              radius: 30,
              blur: 28,
              opacity: 0.10,
              padding: const EdgeInsets.fromLTRB(16, 16, 16, 8),
              child: Column(
                children: [
                  Text(
                    'اختار منطقتك',
                    style: AppText.title.copyWith(fontSize: 19),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    'هنعرض أقرب المساجد حول مركز المحافظة — مفيد لو GPS مش متاح.',
                    textAlign: TextAlign.center,
                    style: AppText.bodySoft.copyWith(fontSize: 12),
                  ),
                  const SizedBox(height: 10),
                  Expanded(
                    child: ListView.separated(
                      itemCount: egyptAreas.length,
                      separatorBuilder: (_, _) => Divider(
                        height: 1,
                        color: Colors.white.withValues(alpha: 0.05),
                      ),
                      itemBuilder: (context, i) {
                        final area = egyptAreas[i];
                        final active = _area?.name == area.name;
                        return ListTile(
                          dense: true,
                          onTap: () => Navigator.pop(context, area),
                          leading: Icon(
                            Icons.place_outlined,
                            size: 19,
                            color: active
                                ? AppColors.goldLight
                                : AppColors.textSecondary,
                          ),
                          title: Text(
                            area.name,
                            style: AppText.label.copyWith(
                              color: active
                                  ? AppColors.goldLight
                                  : AppColors.textPrimary,
                            ),
                          ),
                          trailing: active
                              ? const Icon(
                                  Icons.check_rounded,
                                  size: 19,
                                  color: AppColors.goldLight,
                                )
                              : null,
                        );
                      },
                    ),
                  ),
                ],
              ),
            ),
          ),
        );
      },
    );
    if (picked == null || !mounted) return;
    _originGeneration++;
    setState(() {
      _area = picked;
      _origin = GeoPoint(picked.lat, picked.lon);
      _usingDevice = false;
      _selected = 0;
    });
    _recompute();
    if (mounted) {
      showGlassToast(
        context,
        'اخترت ${picked.name} — دي أقرب المساجد فيها.',
        icon: Icons.public_rounded,
      );
    }
  }

  Future<void> _directions(MosquePlace mosque) async {
    await LocationService.openMaps(
      lat: mosque.lat,
      lon: mosque.lon,
      label: mosque.name,
    );
  }

  Future<void> _searchMosques() async {
    final index = AppScope.of(context).mosques;
    if (index == null) {
      showGlassToast(context, 'فهرس المساجد بيتحمّل — جرّب بعد لحظة.');
      return;
    }
    var query = '';
    final picked = await showGlassSheet<MosquePlace>(
      context,
      child: StatefulBuilder(
        builder: (ctx, setSheet) {
          final results = index.search(
            query,
            _origin.lat,
            _origin.lon,
            limit: 25,
          );
          return SizedBox(
            height: 440,
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text('بحث في المساجد', style: AppText.title),
                const SizedBox(height: 10),
                TextField(
                  autofocus: true,
                  style: AppText.body.copyWith(fontSize: 14),
                  decoration: InputDecoration(
                    hintText: 'اكتب اسم المسجد أو المنطقة...',
                    hintStyle: AppText.bodySoft.copyWith(fontSize: 13),
                    prefixIcon: Icon(
                      Icons.search_rounded,
                      color: AppColors.goldLight,
                    ),
                    filled: true,
                    fillColor: Colors.white.withValues(alpha: 0.06),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(14),
                      borderSide: BorderSide(
                        color: Colors.white.withValues(alpha: 0.14),
                      ),
                    ),
                  ),
                  onChanged: (v) => setSheet(() => query = v),
                ),
                const SizedBox(height: 12),
                Expanded(
                  child: query.trim().isEmpty
                      ? Center(
                          child: Text(
                            'ابحث في ٥٤٬١١٦ مسجدٍ في مصر أوفلاين.',
                            style: AppText.bodySoft.copyWith(fontSize: 12.5),
                          ),
                        )
                      : results.isEmpty
                      ? Center(
                          child: Text(
                            'مفيش نتائج مطابقة.',
                            style: AppText.bodySoft.copyWith(fontSize: 13),
                          ),
                        )
                      : ListView.separated(
                          itemCount: results.length,
                          separatorBuilder: (_, _) => const SizedBox(height: 8),
                          itemBuilder: (_, i) {
                            final m = results[i];
                            final km =
                                m.distanceMeters(_origin.lat, _origin.lon) /
                                1000.0;
                            final sub = [
                              m.area,
                              m.city,
                              m.gov,
                            ].where((s) => s.isNotEmpty).join(' · ');
                            return GlassPanel(
                              radius: 16,
                              blur: 0,
                              opacity: 0.06,
                              elevated: false,
                              padding: const EdgeInsets.all(12),
                              onTap: () => Navigator.pop(ctx, m),
                              child: Row(
                                children: [
                                  Icon(
                                    Icons.mosque_rounded,
                                    size: 18,
                                    color: AppColors.goldLight,
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Column(
                                      crossAxisAlignment:
                                          CrossAxisAlignment.start,
                                      children: [
                                        Text(
                                          m.name,
                                          style: AppText.body.copyWith(
                                            fontSize: 13.5,
                                          ),
                                        ),
                                        if (sub.isNotEmpty)
                                          Text(
                                            sub,
                                            style: AppText.label.copyWith(
                                              fontSize: 10.5,
                                              color: AppColors.textMuted,
                                            ),
                                          ),
                                      ],
                                    ),
                                  ),
                                  Text(
                                    '${arabicDigits(km.toStringAsFixed(1))} كم',
                                    style: AppText.label.copyWith(
                                      fontSize: 11,
                                      color: AppColors.gold,
                                    ),
                                  ),
                                ],
                              ),
                            );
                          },
                        ),
                ),
              ],
            ),
          );
        },
      ),
    );
    if (picked == null || !mounted) return;
    unawaited(_directions(picked));
  }

  @override
  Widget build(BuildContext context) {
    // الفهرس بيوصل في الخلفية بعد أول إطار. أول ما يوصل (أو يتغيّر) نعيد
    // حساب القائمة تلقائيًا — بدون ما المستخدم يضغط أي زر.
    final index = AppScope.of(context).mosques;
    if (!identical(index, _lastIndex)) {
      _lastIndex = index;
      if (index != null) {
        WidgetsBinding.instance.addPostFrameCallback((_) {
          if (mounted) _recompute();
        });
      }
    }

    final selected = _near.isEmpty
        ? null
        : _near[_selected < _near.length ? _selected : 0];
    final place = selected;

    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 10, 20, 132),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              // Flexible + scale down: على الشاشات الضيقة (٣٦٠dp) العنوان يقصر
              // بدل ما الصف يعمل overflow مع الأزرار الأربعة.
              Expanded(
                child: Align(
                  alignment: AlignmentDirectional.centerStart,
                  child: FittedBox(
                    fit: BoxFit.scaleDown,
                    alignment: AlignmentDirectional.centerStart,
                    child: Text(
                      'أقرب جامع',
                      style: AppText.display.copyWith(fontSize: 28),
                      maxLines: 1,
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GlassIconButton(
                icon: Icons.public_rounded,
                tooltip: 'اختار منطقتك',
                onTap: _pickArea,
              ),
              const SizedBox(width: 8),
              GlassIconButton(
                icon: Icons.explore_rounded,
                tooltip: 'اتجاه القبلة',
                onTap: () => Navigator.of(context).push(
                  MaterialPageRoute<void>(builder: (_) => const QiblaScreen()),
                ),
              ),
              const SizedBox(width: 8),
              GlassIconButton(
                icon: Icons.search_rounded,
                tooltip: 'بحث عن مسجد',
                onTap: _searchMosques,
              ),
              const SizedBox(width: 8),
              GlassIconButton(
                icon: _locating
                    ? Icons.location_searching_rounded
                    : Icons.my_location_rounded,
                tooltip: 'تحديد موقعي',
                onTap: _useMyLocation,
              ),
            ],
          ),
          const SizedBox(height: 4),
          Text(
            _usingDevice
                ? 'موقعك · ${_countLabel(_near.length)}'
                : _area != null
                ? '${_area!.name} (اختيارك) · ${_countLabel(_near.length)}'
                : _servicesOn
                ? 'القاهرة (افتراضي) · ${_countLabel(_near.length)} · اضغط 🌐 لاختيار منطقتك'
                : 'خدمة الموقع مقفولة · ${_area?.name ?? 'القاهرة'} · ${_countLabel(_near.length)}',
            style: AppText.bodySoft.copyWith(fontSize: 13),
          ),
          if (!_servicesOn) ...[
            const SizedBox(height: 10),
            GlassPanel(
              radius: 18,
              blur: 16,
              opacity: 0.07,
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Row(
                children: [
                  const Icon(
                    Icons.location_off_outlined,
                    size: 19,
                    color: AppColors.goldLight,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      'فعّل خدمة الموقع عشان نعرض المساجد حوالين مكانك بدل ${_area?.name ?? 'القاهرة'}.',
                      style: AppText.bodySoft.copyWith(fontSize: 12),
                    ),
                  ),
                  const SizedBox(width: 8),
                  GestureDetector(
                    onTap: LocationService.openSettings,
                    child: Text(
                      'افتح الإعدادات',
                      style: AppText.label.copyWith(
                        fontSize: 11,
                        color: AppColors.goldLight,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
          const SizedBox(height: 18),
          ClipRRect(
            borderRadius: BorderRadius.circular(30),
            child: SizedBox(
              height: 310,
              child: LayoutBuilder(
                builder: (context, constraints) {
                  final size = constraints.biggest;
                  final online = AppScope.of(context).onlineMap;
                  return Stack(
                    fit: StackFit.expand,
                    children: [
                      Container(
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(30),
                          gradient: const LinearGradient(
                            begin: Alignment.topRight,
                            end: Alignment.bottomLeft,
                            colors: [Color(0xFF0C1A17), Color(0xFF0A1420)],
                          ),
                        ),
                        // الخريطة المرسومة بديل أوفلاين؛ لو الأونلاين متاحة نعرض
                        // WebView فوق الخلفية، والشرائح فوق الاتنين.
                        child: online
                            ? null
                            : LayoutBuilder(
                                builder: (context, constraints) {
                                  final pins = _pinsFor(constraints.biggest);
                                  return GestureDetector(
                                    onTapUp: (details) {
                                      final pos = details.localPosition;
                                      var best = -1;
                                      var bestDist = 46.0;
                                      for (var i = 0; i < pins.length; i++) {
                                        final d = (pins[i].at - pos).distance;
                                        if (d < bestDist) {
                                          bestDist = d;
                                          best = i;
                                        }
                                      }
                                      if (best >= 0) {
                                        setState(() => _selected = best);
                                      }
                                    },
                                    child: CustomPaint(
                                      painter: _MapPainter(pins: pins),
                                    ),
                                  );
                                },
                              ),
                      ),
                      if (online)
                        MosqueMapView(
                          lat: _origin.lat,
                          lon: _origin.lon,
                          hasYou: _usingDevice || _area != null,
                          mosques: _mapData(),
                          index: AppScope.of(context).mosques,
                          fallback: Center(
                            child: Padding(
                              padding: const EdgeInsets.all(24),
                              child: Text(
                                'الخريطة الأونلاين مش متاحة دلوقتي — قائمة المساجد تحت شغّالة عادي.',
                                textAlign: TextAlign.center,
                                style: AppText.bodySoft.copyWith(fontSize: 13),
                              ),
                            ),
                          ),
                        ),
                      if (place != null)
                        Positioned(
                          top: 14,
                          right: 14,
                          child: GlassPanel(
                            radius: 14,
                            blur: 18,
                            opacity: 0.10,
                            elevated: false,
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 8,
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Icon(
                                  Icons.mosque_rounded,
                                  size: 15,
                                  color: AppColors.goldLight,
                                ),
                                const SizedBox(width: 7),
                                ConstrainedBox(
                                  constraints: BoxConstraints(
                                    maxWidth: size.width * 0.55,
                                  ),
                                  child: Text(
                                    place.name,
                                    maxLines: 1,
                                    overflow: TextOverflow.ellipsis,
                                    style: AppText.label.copyWith(
                                      fontSize: 11,
                                      color: AppColors.textPrimary,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      Positioned(
                        bottom: 48,
                        left: 14,
                        child: GlassPanel(
                          radius: 12,
                          blur: 16,
                          opacity: 0.08,
                          elevated: false,
                          padding: const EdgeInsets.symmetric(
                            horizontal: 10,
                            vertical: 6,
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Container(
                                width: 7,
                                height: 7,
                                decoration: const BoxDecoration(
                                  shape: BoxShape.circle,
                                  color: AppColors.emerald,
                                ),
                              ),
                              const SizedBox(width: 6),
                              Text(
                                _usingDevice
                                    ? 'أنت هنا'
                                    : (_area?.name ?? 'القاهرة'),
                                style: AppText.label.copyWith(fontSize: 10),
                              ),
                            ],
                          ),
                        ),
                      ),
                    ],
                  );
                },
              ),
            ),
          ),
          const SizedBox(height: 16),
          if (place == null)
            _EmptyCard(
              onUseMyLocation: _useMyLocation,
              loading: index == null,
            )
          else
            GlassPanel(
              radius: 26,
              blur: 24,
              opacity: 0.075,
              padding: const EdgeInsets.all(18),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          place.name,
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: AppText.title.copyWith(fontSize: 18),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Text(
                        distanceLabel(_metersOf(place).round()),
                        style: AppText.title.copyWith(
                          fontSize: 16,
                          color: AppColors.goldLight,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  Text(
                    place.area.isEmpty
                        ? '${walkLabel(_metersOf(place).round())} · مصر'
                        : '${place.area} · ${walkLabel(_metersOf(place).round())}',
                    style: AppText.bodySoft.copyWith(fontSize: 12.5),
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      _Tag(
                        label:
                            'إحداثيات ${arabicDigits(place.lat.toStringAsFixed(4).replaceAll('.', '٫'))}، ${arabicDigits(place.lon.toStringAsFixed(4).replaceAll('.', '٫'))}',
                        icon: Icons.place_outlined,
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  Row(
                    children: [
                      Expanded(
                        child: GlassButton(
                          label: 'الاتجاهات',
                          icon: Icons.navigation_rounded,
                          onTap: () => _directions(place),
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: GlassButton(
                          label: 'تفاصيل',
                          icon: Icons.info_outline_rounded,
                          primary: false,
                          onTap: () => _showDetails(place),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          const SizedBox(height: 22),
          SectionTitle(title: 'كل المساجد القريبة'),
          if (_near.isEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(vertical: 12),
              child: Text(
                index == null
                    ? 'بنحمّل فهرس المساجد…'
                    : 'مفيش مساجد مسجّلة قريبة منك. جرّب تحديد موقعك أو اختار منطقتك.',
                style: AppText.bodySoft.copyWith(fontSize: 13),
              ),
            )
          else
            Column(
              children: [
                for (var i = 0; i < _near.length; i++) ...[
                  _MosqueRow(
                    mosque: _near[i],
                    meters: _metersOf(_near[i]),
                    selected: i == _selected,
                    onTap: () => setState(() => _selected = i),
                  ),
                  if (i != _near.length - 1) const SizedBox(height: 8),
                ],
              ],
            ),
          const SizedBox(height: 16),
          Row(
            children: [
              Icon(
                Icons.lock_outline_rounded,
                size: 13,
                color: AppColors.textMuted,
              ),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  'بيانات المساجد محفوظة على جهازك، والموقع اختياري ومش بيتخزّن ولا بيتشارك. الإنترنت بيُستخدم لبلاطات الخريطة الأونلاين (تقدر تقفلها من الإعدادات) ولتلاوة الآيات من everyayah.com لما تطلبها.',
                  style: AppText.label.copyWith(
                    fontSize: 10,
                    color: AppColors.textMuted,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  double _metersOf(MosquePlace place) =>
      place.distanceMeters(_origin.lat, _origin.lon);

  /// بيانات الدبابيس المرسلة للخريطة الحيّة.
  List<Map<String, Object>> _mapData() {
    final visible = _near.take(40).toList();
    return [
      for (var i = 0; i < visible.length; i++)
        {
          'n': visible[i].name,
          'la': visible[i].lat,
          'lo': visible[i].lon,
          'd': distanceLabel(_metersOf(visible[i]).round()),
          'sel': i == _selected,
        },
    ];
  }

  /// صياغة عدد المساجد بالعربية سليمة لكل المدى المعروض (٠–١٢).
  String _countLabel(int count) {
    if (_lastIndex == null) return 'بنحمّل المساجد…';
    if (count <= 0) return 'مفيش مساجد قريبة'; 
    if (count == 1) return 'مسجد واحد قريب';
    if (count == 2) return 'مسجدان قريبان';
    final digits = arabicDigits('$count');
    if (count >= 3 && count <= 10) return '$digits مساجد قريبة';
    return '$digits مسجدًا قريبًا';
  }

  /// يحوّل أقرب المساجد إلى نقاط على الخريطة المصغّرة.
  List<_Pin> _pinsFor(Size size) {
    final visible = _near.take(_mapPins).toList();
    if (visible.isEmpty) return const [];
    final origin = _origin;
    var extent = 200.0;
    for (final m in visible) {
      final d = m.distanceMeters(origin.lat, origin.lon);
      if (d > extent) extent = d;
    }
    extent *= 1.35;
    final cosLat = math.cos(origin.lat * math.pi / 180);

    Offset project(MosquePlace m) {
      final north = (m.lat - origin.lat) * 111320.0;
      final east = (m.lon - origin.lon) * 111320.0 * cosLat;
      final dx = 0.5 + east / (2 * extent);
      final dy = 0.5 - north / (2 * extent);
      return Offset(
        dx.clamp(0.06, 0.94) * size.width,
        dy.clamp(0.08, 0.92) * size.height,
      );
    }

    return [
      for (var i = 0; i < visible.length; i++)
        _Pin(
          name: visible[i].name,
          at: project(visible[i]),
          selected: i == _selected,
        ),
    ];
  }

  void _showDetails(MosquePlace place) {
    final meters = _metersOf(place).round();
    final placeLabel = _placeLine(place);
    showGlassSheet(
      context,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(place.name, style: AppText.headline.copyWith(fontSize: 22)),
          const SizedBox(height: 6),
          Text(placeLabel, style: AppText.bodySoft),
          const SizedBox(height: 16),
          _SheetLine(
            icon: Icons.place_outlined,
            text:
                'الإحداثيات: ${arabicDigits(place.lat.toStringAsFixed(5).replaceAll('.', '٫'))}، ${arabicDigits(place.lon.toStringAsFixed(5).replaceAll('.', '٫'))}',
          ),
          _SheetLine(
            icon: Icons.directions_walk_rounded,
            text: walkLabel(meters),
          ),
        ],
      ),
    );
  }

  /// القرية · المدينة · المحافظة (بدون تكرار).
  String _placeLine(MosquePlace place) {
    final parts = <String>[];
    for (final part in [place.area, place.city, place.gov]) {
      if (part.isEmpty || parts.contains(part)) continue;
      parts.add(part);
    }
    return parts.isEmpty ? 'مصر' : parts.join(' · ');
  }
}

class _EmptyCard extends StatelessWidget {
  final VoidCallback onUseMyLocation;
  const _EmptyCard({required this.onUseMyLocation, this.loading = false});

  final bool loading;

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 26,
      blur: 24,
      opacity: 0.075,
      padding: const EdgeInsets.all(18),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          if (loading) ...[
            const SizedBox(
              width: 22,
              height: 22,
              child: CircularProgressIndicator(strokeWidth: 2.4),
            ),
            const SizedBox(height: 12),
          ],
          Text(
            loading ? 'بنحمّل فهرس المساجد…' : 'مفيش مساجد قريبة',
            style: AppText.title.copyWith(fontSize: 18),
          ),
          const SizedBox(height: 6),
          Text(
            loading
                ? 'استنى لحظة — بنجهّز أقرب المساجد ليك.'
                : 'بيانات المساجد المضمّنة مفيهاش مساجد مسجّلة حوالين موقعك الحالي.',
            style: AppText.bodySoft.copyWith(fontSize: 12.5),
          ),
          if (!loading) ...[
            const SizedBox(height: 14),
            GlassButton(
              label: 'حدّد موقعي',
              icon: Icons.my_location_rounded,
              onTap: onUseMyLocation,
            ),
          ],
        ],
      ),
    );
  }
}

class _Pin {
  final String name;
  final Offset at;
  final bool selected;
  const _Pin({required this.name, required this.at, required this.selected});
}

class _Tag extends StatelessWidget {
  final String label;
  final IconData icon;
  const _Tag({required this.label, required this.icon});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(10),
        color: Colors.white.withValues(alpha: 0.05),
        border: Border.all(color: Colors.white.withValues(alpha: 0.08)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 12, color: AppColors.textSecondary),
          const SizedBox(width: 5),
          Flexible(
            child: Text(
              label,
              style: AppText.label.copyWith(fontSize: 10),
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
        ],
      ),
    );
  }
}

class _SheetLine extends StatelessWidget {
  final IconData icon;
  final String text;
  const _SheetLine({required this.icon, required this.text});

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 7),
      child: Row(
        children: [
          Icon(icon, size: 17, color: AppColors.goldLight),
          const SizedBox(width: 10),
          Expanded(
            child: Text(text, style: AppText.body.copyWith(fontSize: 13.5)),
          ),
        ],
      ),
    );
  }
}

class _MosqueRow extends StatelessWidget {
  final MosquePlace mosque;
  final double meters;
  final bool selected;
  final VoidCallback onTap;

  const _MosqueRow({
    required this.mosque,
    required this.meters,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return GlassPanel(
      radius: 20,
      blur: 18,
      opacity: selected ? 0.11 : 0.05,
      accent: AppColors.gold,
      elevated: false,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      onTap: onTap,
      child: Row(
        children: [
          Container(
            width: 38,
            height: 38,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: (selected ? AppColors.gold : AppColors.textMuted)
                  .withValues(alpha: 0.16),
            ),
            child: Icon(
              Icons.mosque_rounded,
              size: 18,
              color: selected ? AppColors.goldLight : AppColors.textSecondary,
            ),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  mosque.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: AppText.body.copyWith(fontSize: 14.5),
                ),
                const SizedBox(height: 1),
                Text(
                  mosque.area.isEmpty ? 'مصر' : mosque.area,
                  style: AppText.label.copyWith(
                    fontSize: 10,
                    color: AppColors.textMuted,
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Text(
                distanceLabel(meters.round()),
                style: AppText.label.copyWith(
                  fontSize: 11.5,
                  color: selected
                      ? AppColors.goldLight
                      : AppColors.textSecondary,
                ),
              ),
              const SizedBox(height: 1),
              Text(
                walkLabel(meters.round()),
                style: AppText.label.copyWith(
                  fontSize: 9.5,
                  color: AppColors.textMuted,
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MapPainter extends CustomPainter {
  final List<_Pin> pins;
  _MapPainter({required this.pins});

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;

    final blockPaint = Paint()..color = Colors.white.withValues(alpha: 0.028);
    final blockStroke = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = Colors.white.withValues(alpha: 0.05);

    for (var row = 0; row < 5; row++) {
      for (var col = 0; col < 4; col++) {
        final rect = Rect.fromLTWH(
          col * (w / 4) + 10,
          row * (h / 5) + 10,
          w / 4 - 26,
          h / 5 - 24,
        );
        final rrect = RRect.fromRectAndRadius(rect, const Radius.circular(8));
        canvas.drawRRect(rrect, blockPaint);
        canvas.drawRRect(rrect, blockStroke);
      }
    }

    final road = Paint()
      ..color = Colors.white.withValues(alpha: 0.055)
      ..strokeWidth = 7
      ..strokeCap = StrokeCap.round;
    canvas.drawLine(Offset(0, h * 0.30), Offset(w, h * 0.34), road);
    canvas.drawLine(Offset(0, h * 0.70), Offset(w, h * 0.64), road);
    canvas.drawLine(Offset(w * 0.28, 0), Offset(w * 0.34, h), road);
    canvas.drawLine(Offset(w * 0.72, 0), Offset(w * 0.66, h), road);

    final parkPaint = Paint()
      ..color = AppColors.emerald.withValues(alpha: 0.10);
    canvas.drawRRect(
      RRect.fromRectAndRadius(
        Rect.fromLTWH(w * 0.04, h * 0.40, w * 0.18, h * 0.20),
        const Radius.circular(14),
      ),
      parkPaint,
    );

    final user = Offset(w * 0.50, h * 0.50);
    for (var i = 3; i >= 1; i--) {
      canvas.drawCircle(
        user,
        10.0 + i * 9,
        Paint()..color = AppColors.emerald.withValues(alpha: 0.05 * i),
      );
    }
    canvas.drawCircle(user, 6, Paint()..color = AppColors.emerald);
    canvas.drawCircle(user, 2.4, Paint()..color = AppColors.cream);

    for (final pin in pins) {
      final p = pin.at;
      final isSel = pin.selected;
      final color = isSel
          ? AppColors.goldLight
          : AppColors.gold.withValues(alpha: 0.75);

      if (isSel) {
        canvas.drawCircle(
          p,
          26,
          Paint()..color = AppColors.gold.withValues(alpha: 0.12),
        );
        canvas.drawCircle(
          p,
          26,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = AppColors.gold.withValues(alpha: 0.45),
        );
      }

      final path = Path()
        ..moveTo(p.dx, p.dy + 15)
        ..cubicTo(p.dx - 12, p.dy + 3, p.dx - 11, p.dy - 12, p.dx, p.dy - 12)
        ..cubicTo(p.dx + 11, p.dy - 12, p.dx + 12, p.dy + 3, p.dx, p.dy + 15)
        ..close();
      canvas.drawPath(path, Paint()..color = color.withValues(alpha: 0.95));
      canvas.drawCircle(
        Offset(p.dx, p.dy - 2),
        4.2,
        Paint()..color = AppColors.ink.withValues(alpha: 0.85),
      );

      if (isSel) {
        final tp = TextPainter(
          text: TextSpan(
            text: pin.name,
            style: const TextStyle(
              fontFamily: 'PlexArabic',
              fontSize: 11,
              color: AppColors.textPrimary,
            ),
          ),
          textDirection: TextDirection.rtl,
        )..layout();
        final labelW = tp.width + 16;
        final maxX = w - labelW - 8;
        final rawX = p.dx - labelW / 2;
        final labelX = rawX.clamp(8.0, maxX < 8 ? 8.0 : maxX);
        final labelRect = Rect.fromLTWH(
          labelX,
          p.dy + 20,
          labelW,
          tp.height + 10,
        );
        canvas.drawRRect(
          RRect.fromRectAndRadius(labelRect, const Radius.circular(8)),
          Paint()..color = AppColors.night.withValues(alpha: 0.88),
        );
        tp.paint(canvas, Offset(labelRect.left + 8, labelRect.top + 5));
      }
    }

    final north = TextPainter(
      text: const TextSpan(
        text: 'ش',
        style: TextStyle(
          fontFamily: 'PlexArabic',
          fontSize: 12,
          color: AppColors.textMuted,
        ),
      ),
      textDirection: TextDirection.rtl,
    )..layout();
    north.paint(canvas, Offset(w - 26, 22));

    final compass = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1
      ..color = AppColors.textMuted.withValues(alpha: 0.4);
    canvas.drawCircle(Offset(w - 21, 17), 12, compass);
    final arrow = Path()
      ..moveTo(w - 21, 9)
      ..lineTo(w - 25, 20)
      ..lineTo(w - 21, 17)
      ..lineTo(w - 17, 20)
      ..close();
    canvas.drawPath(
      arrow,
      Paint()..color = AppColors.textMuted.withValues(alpha: 0.5),
    );
  }

  @override
  bool shouldRepaint(covariant _MapPainter oldDelegate) {
    if (oldDelegate.pins.length != pins.length) return true;
    for (var i = 0; i < pins.length; i++) {
      final a = oldDelegate.pins[i];
      final b = pins[i];
      if (a.selected != b.selected || a.at != b.at || a.name != b.name) {
        return true;
      }
    }
    return false;
  }
}
