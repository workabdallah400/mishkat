import 'dart:convert';
import 'dart:math' as math;

import 'package:flutter/foundation.dart' show compute;
import 'package:flutter/services.dart' show rootBundle;

/// جامع حقيقي من بيانات مفتوحة (بيانات أوفلاين).
class MosquePlace {
  final String name;
  final double lat;
  final double lon;
  final String area;
  final String city;
  final String gov;

  const MosquePlace({
    required this.name,
    required this.lat,
    required this.lon,
    this.area = '',
    this.city = '',
    this.gov = '',
  });

  /// المسافة بالمتر بين المسجد ونقطة [latitude]/[longitude].
  double distanceMeters(double latitude, double longitude) =>
      haversineMeters(latitude, longitude, lat, lon);
}

/// المسافة على سطح الأرض بالمتر (haversine).
double haversineMeters(double lat1, double lon1, double lat2, double lon2) {
  const earthRadius = 6371000.0;
  double rad(double deg) => deg * math.pi / 180.0;

  final dLat = rad(lat2 - lat1);
  final dLon = rad(lon2 - lon1);
  final a =
      math.sin(dLat / 2) * math.sin(dLat / 2) +
      math.cos(rad(lat1)) *
          math.cos(rad(lat2)) *
          math.sin(dLon / 2) *
          math.sin(dLon / 2);
  final c = 2 * math.asin(math.sqrt(a.clamp(0.0, 1.0)));
  return earthRadius * c;
}

/// تحليل JSON في isolate منفصل حتى لا يبطئ الإقلاع.
List<MosquePlace> _parseMosques(String raw) {
  final doc = json.decode(raw) as Map<String, dynamic>;
  final list = (doc['places'] as List<dynamic>? ?? const [])
      .whereType<List<dynamic>>()
      .map((row) {
        return MosquePlace(
          name: (row[0] as String?)?.trim() ?? 'مسجد',
          lat: (row[1] as num).toDouble(),
          lon: (row[2] as num).toDouble(),
          area: (row.length > 3 ? row[3] as String? : null) ?? '',
          city: (row.length > 4 ? row[4] as String? : null) ?? '',
          gov: (row.length > 5 ? row[5] as String? : null) ?? '',
        );
      })
      .toList(growable: false);
  return list;
}

/// فهرس المساجد المحمّل من `assets/mosques_eg.json` مع شبكة مكانية.
class MosqueIndex {
  /// ~٢٫٢ كم لكل خلية — تكفي لبحث سريع داخل نطاق عشرات الكيلومترات.
  static const double _cell = 0.02;

  final List<MosquePlace> places;
  final Map<int, List<int>> _grid;

  MosqueIndex._(this.places, this._grid);

  /// لبناء فهرس من قائمة جاهزة (اختبارات/معاينات).
  factory MosqueIndex.fromPlaces(List<MosquePlace> places) =>
      MosqueIndex._(places, _buildGrid(places));

  static int _key(int i, int j) => i * 1000000 + j;

  static Map<int, List<int>> _buildGrid(List<MosquePlace> list) {
    final grid = <int, List<int>>{};
    for (var i = 0; i < list.length; i++) {
      final p = list[i];
      final key = _key((p.lat / _cell).floor(), (p.lon / _cell).floor());
      (grid[key] ??= <int>[]).add(i);
    }
    return grid;
  }

  static Future<MosqueIndex> load() async {
    final raw = await rootBundle.loadString('assets/mosques_eg.json');
    final list = await compute(_parseMosques, raw);
    return MosqueIndex._(list, _buildGrid(list));
  }

  /// أقرب [limit] مسجد حول نقطة، مرتبين بالمسافة.
  /// [maxKm] يحدّ نطاق البحث حتى لا تظهر مساجد بعيدة جدًا.
  List<MosquePlace> nearest(
    double latitude,
    double longitude, {
    int limit = 12,
    double maxKm = 25,
  }) {
    final maxMeters = maxKm * 1000;
    final candidates = _within(latitude, longitude, maxKm);
    final found = <({int index, double meters})>[];
    for (final i in candidates) {
      final p = places[i];
      final d = p.distanceMeters(latitude, longitude);
      if (d <= maxMeters) found.add((index: i, meters: d));
    }
    found.sort((a, b) => a.meters.compareTo(b.meters));
    return [for (final f in found.take(limit)) places[f.index]];
  }

  /// المساجد داخل مستطيل حدود الخريطة (للدبابيس أثناء السحب والتكبير).
  /// يرجع أقرب [limit] مسجدًا لمركز الشاشة لو العدد أكبر.
  List<MosquePlace> inBounds(
    double north,
    double south,
    double east,
    double west, {
    int limit = 400,
  }) {
    final centerLat = (north + south) / 2;
    final centerLon = (east + west) / 2;
    final i0 = (south / _cell).floor();
    final i1 = (north / _cell).floor();
    final j0 = (west / _cell).floor();
    final j1 = (east / _cell).floor();
    final found = <({int index, double meters})>[];
    for (var i = i0; i <= i1; i++) {
      for (var j = j0; j <= j1; j++) {
        final bucket = _grid[_key(i, j)];
        if (bucket == null) continue;
        for (final index in bucket) {
          final p = places[index];
          if (p.lat < south || p.lat > north || p.lon < west || p.lon > east) {
            continue;
          }
          found.add((
            index: index,
            meters: p.distanceMeters(centerLat, centerLon),
          ));
        }
      }
    }
    if (found.length > limit) {
      found.sort((a, b) => a.meters.compareTo(b.meters));
      return [for (final f in found.take(limit)) places[f.index]];
    }
    return [for (final f in found) places[f.index]];
  }

  /// فهارس المساجد المرشّحة داخل نطاق [km] حول نقطة (بدون حساب مسافات).
  Iterable<int> _within(double lat, double lon, double km) sync* {
    final dLat = km / 111.0;
    final cosLat = math.cos(lat * math.pi / 180).abs().clamp(0.15, 1.0);
    final dLon = km / (111.0 * cosLat);
    final i0 = ((lat - dLat) / _cell).floor();
    final i1 = ((lat + dLat) / _cell).floor();
    final j0 = ((lon - dLon) / _cell).floor();
    final j1 = ((lon + dLon) / _cell).floor();
    for (var i = i0; i <= i1; i++) {
      for (var j = j0; j <= j1; j++) {
        final bucket = _grid[_key(i, j)];
        if (bucket != null) yield* bucket;
      }
    }
  }

  /// مسافة المسجد الحقيقي بالحساب (تُستخدم للعرض).
  double distanceOf(MosquePlace place, double latitude, double longitude) =>
      place.distanceMeters(latitude, longitude);

  /// بحث بالاسم أو المنطقة/المدينة، مرتّب بالأقرب للموقع.
  List<MosquePlace> search(
    String query,
    double lat,
    double lon, {
    int limit = 25,
  }) {
    final q = query.trim();
    if (q.isEmpty) return const [];
    final matches = <({MosquePlace place, double meters})>[];
    for (final p in places) {
      if (p.name.contains(q) || p.area.contains(q) || p.city.contains(q)) {
        matches.add((place: p, meters: p.distanceMeters(lat, lon)));
      }
    }
    matches.sort((a, b) => a.meters.compareTo(b.meters));
    return [for (final m in matches.take(limit)) m.place];
  }
}
