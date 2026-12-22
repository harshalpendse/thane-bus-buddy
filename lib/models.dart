import 'dart:convert';

import 'package:latlong2/latlong.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'api.dart';

LatLng? pointOf(Map<String, dynamic> m) {
  final lat = m['lat'], lon = m['lon'];
  return lat is num && lon is num
      ? LatLng(lat.toDouble(), lon.toDouble())
      : null;
}

/// Where the rider was last seen; the middle of Thane until then.
LatLng lastKnown = const LatLng(19.2183, 72.9781);

/// The API covers the whole Mumbai region, where operators reuse numbers:
/// TMT 9 and BEST 9 are different buses. Keeps the directions that pass within
/// 8 km of [near], or all of them if none does.
List<Map<String, dynamic>> localDirections(
    List<Map<String, dynamic>> directions, LatLng near) {
  const distance = Distance();
  final local = [
    for (final d in directions)
      if (objects(d['stops']).any((s) {
        final p = pointOf(s);
        return p != null && distance(near, p) < 8000;
      }))
        d
  ];
  return local.isEmpty ? directions : local;
}

/// One stop as a rider sees it: all platforms and operators with the same name.
class Stop {
  Stop(this.name, this.point, [Set<String>? ids, Set<String>? routes])
      : ids = ids ?? {},
        routes = routes ?? {};

  final String name;
  final LatLng point;
  final Set<String> ids;
  final Set<String> routes;
  double metres = 0;

  Map<String, dynamic> toJson() => {
        'name': name,
        'lat': point.latitude,
        'lon': point.longitude,
        'ids': ids.toList(),
      };
}

/// Merges entries that share a name and are within 500 m of each other.
List<Stop> groupStops(Iterable<Map<String, dynamic>> raw) {
  const distance = Distance();
  final groups = <Stop>[];
  for (final m in raw) {
    final point = pointOf(m);
    if (point == null) continue;
    final name = '${m['name']}'.trim().replaceAll(RegExp(r'\s+'), ' ');
    Stop? group;
    for (final g in groups) {
      if (g.name.toLowerCase() == name.toLowerCase() &&
          distance(g.point, point) < 500) {
        group = g;
        break;
      }
    }
    if (group == null) {
      group = Stop(name, point);
      groups.add(group);
    }
    if (m['id'] != null) group.ids.add('${m['id']}');
    for (final id in m['stop_ids'] as List? ?? const []) {
      group.ids.add('$id');
    }
    for (final r in m['routes'] as List? ?? const []) {
      group.routes.add(r is Map ? '${r['route'] ?? r['name']}' : '$r');
    }
  }
  return groups;
}

class Bus {
  Bus(this.route, this.towards, this.at, this.minutes,
      {this.live = false, this.delay = 0, this.ac = false});

  final String route, towards, at;
  final int minutes, delay;
  final bool live, ac;
}

int? _clock(Object? hhmm) {
  final parts = '$hhmm'.split(':');
  if (parts.length != 2) return null;
  final h = int.tryParse(parts[0]), m = int.tryParse(parts[1]);
  return h == null || m == null ? null : h * 60 + m;
}

int _minutesUntil(int clock) {
  final ist = DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30));
  var d = clock - (ist.hour * 60 + ist.minute);
  if (d < -720) d += 1440;
  return d;
}

/// Next buses from every platform of a stop, live estimates replacing the
/// timetable entry they belong to.
Future<List<Bus>> nextBuses(Stop stop, {int maxRequests = 8}) async {
  final ids = stop.ids.isEmpty
      ? ['${stop.point.latitude},${stop.point.longitude}']
      : stop.ids.toList();
  final covered = <String>{};
  final live = <String, Map<String, dynamic>>{};
  final planned = <String, Map<String, dynamic>>{};
  var requests = 0;

  for (final id in ids) {
    // One reply often covers several platforms; don't ask for those again.
    if (covered.contains(id) || requests >= maxRequests) continue;
    Map<String, dynamic> data;
    try {
      data = await Api.departures(id);
    } catch (_) {
      if (requests == 0) rethrow;
      continue;
    }
    requests++;
    covered.add(id);
    final info = data['stop'];
    if (info is Map) {
      for (final other in info['stop_ids'] as List? ?? const []) {
        covered.add('$other');
      }
    }
    final liveData = data['live'], table = data['timetable'];
    for (final b in objects(liveData is Map ? liveData['buses'] : null)) {
      live['${b['route']}|${b['towards']}|${b['at']}'] = b;
    }
    for (final d in objects(table is Map ? table['departures'] : null)) {
      planned['${d['route']}|${d['towards']}|${d['at']}'] = d;
    }
  }

  final buses = <Bus>[];
  for (final b in live.values) {
    final at = _clock(b['at']);
    final delay = (b['delay_min'] as num?)?.toInt() ?? 0;
    final minutes = (b['in_min'] as num?)?.toInt() ??
        (at == null ? null : _minutesUntil(at));
    if (minutes == null) continue;
    if (at != null) {
      planned.removeWhere((_, d) {
        final t = _clock(d['at']);
        return d['route'] == b['route'] &&
            d['towards'] == b['towards'] &&
            t != null &&
            (t - (at - delay)).abs() <= 1;
      });
    }
    buses.add(Bus('${b['route']}', '${b['towards']}', '${b['at']}', minutes,
        live: true, delay: delay, ac: b['ac'] == true));
  }
  for (final d in planned.values) {
    final at = _clock(d['at']);
    if (at == null) continue;
    buses.add(Bus(
        '${d['route']}', '${d['towards']}', '${d['at']}', _minutesUntil(at)));
  }
  buses.removeWhere((b) => b.minutes < 0);
  buses.sort((a, b) => a.minutes.compareTo(b.minutes));
  return buses;
}

/// Saved stops, keyed by name and position.
class Saved {
  static const _key = 'stops_v2';

  static String keyOf(Stop s) =>
      '${s.name}@${s.point.latitude.toStringAsFixed(3)},'
      '${s.point.longitude.toStringAsFixed(3)}';

  static Future<Map<String, dynamic>> _read() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    return raw == null ? {} : Map<String, dynamic>.from(jsonDecode(raw));
  }

  static Future<List<Stop>> all() async => [
        for (final m in (await _read()).values)
          Stop(
            m['name'] as String,
            LatLng((m['lat'] as num).toDouble(), (m['lon'] as num).toDouble()),
            Set<String>.from(m['ids'] as List),
          ),
      ];

  static Future<bool> contains(Stop s) async =>
      (await _read()).containsKey(keyOf(s));

  /// Adds the stop, or removes it if already saved. Returns true if added.
  static Future<bool> toggle(Stop s) async {
    final stops = await _read();
    final added = stops.remove(keyOf(s)) == null;
    if (added) stops[keyOf(s)] = s.toJson();
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(stops));
    return added;
  }
}
