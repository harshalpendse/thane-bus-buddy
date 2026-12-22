import 'dart:convert';

import 'package:http/http.dart' as http;
import 'package:shared_preferences/shared_preferences.dart';

/// Client for the unofficial reclaim.city transit API (no key, 120 req/min).
class Api {
  static const _prefix = 'cache:';
  static const _maxStored = 60;

  static final _memory = <String, ({DateTime at, Map<String, dynamic> body})>{};
  static final _pending = <String, Future<Map<String, dynamic>>>{};

  /// Returns a cached reply younger than [ttl], otherwise asks the server.
  /// With [persist] (stops and routes) the reply survives restarts and an old
  /// copy is used when the network or rate limit fails. Departures and live
  /// positions are never served old.
  static Future<Map<String, dynamic>> get(
      String path, Map<String, String> query,
      {required Duration ttl, bool persist = false}) {
    final uri = Uri.https('api.reclaim.city', '/transit/v1/$path',
        {'system': 'mumbai', ...query});
    final key = uri.toString();
    // Two screens asking at once share one request.
    return _pending[key] ??= _cached(uri, key, ttl, persist)
        .whenComplete(() {
      // A block body: returning the removed future here would deadlock.
      _pending.remove(key);
    });
  }

  static Future<Map<String, dynamic>> _cached(
      Uri uri, String key, Duration ttl, bool persist) async {
    var hit = _memory[key];
    if (hit == null && persist) hit = await _read(key);
    if (hit != null && DateTime.now().difference(hit.at) < ttl) {
      return hit.body;
    }
    try {
      final body = await _fetch(uri);
      final now = DateTime.now();
      _memory.removeWhere(
          (_, v) => now.difference(v.at) > const Duration(hours: 24));
      _memory[key] = (at: now, body: body);
      if (persist) await _write(key, body);
      return body;
    } catch (_) {
      if (persist && hit != null) return hit.body;
      rethrow;
    }
  }

  static Future<Map<String, dynamic>> _fetch(Uri uri) async {
    final res = await http.get(uri).timeout(const Duration(seconds: 20));
    final body = jsonDecode(utf8.decode(res.bodyBytes));
    if (body is! Map<String, dynamic>) throw Exception('Unexpected reply');
    if (body['error'] != null) throw Exception(body['error']);
    if (res.statusCode >= 400) throw Exception('Server error ${res.statusCode}');
    return body;
  }

  static Future<({DateTime at, Map<String, dynamic> body})?> _read(
      String key) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString('$_prefix$key');
      if (raw == null) return null;
      final m = jsonDecode(raw) as Map<String, dynamic>;
      return (
        at: DateTime.fromMillisecondsSinceEpoch(m['at'] as int),
        body: m['body'] as Map<String, dynamic>
      );
    } catch (_) {
      return null;
    }
  }

  static Future<void> _write(String key, Map<String, dynamic> body) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString('$_prefix$key',
          jsonEncode({'at': DateTime.now().millisecondsSinceEpoch, 'body': body}));
      final keys =
          prefs.getKeys().where((k) => k.startsWith(_prefix)).toList();
      if (keys.length <= _maxStored) return;
      int age(String k) =>
          (jsonDecode(prefs.getString(k)!) as Map)['at'] as int;
      keys.sort((a, b) => age(a).compareTo(age(b)));
      for (final k in keys.take(keys.length - _maxStored)) {
        await prefs.remove(k);
      }
    } catch (_) {
      // A full or broken cache must not break the app.
    }
  }

  // Rounded to about 100 m so that standing still reuses the same reply.
  static Future<Map<String, dynamic>> nearby(double lat, double lon) => get(
      'stops',
      {'lat': lat.toStringAsFixed(3), 'lon': lon.toStringAsFixed(3)},
      ttl: const Duration(hours: 24),
      persist: true);

  static Future<Map<String, dynamic>> search(String q) =>
      get('stops', {'q': q.toLowerCase()},
          ttl: const Duration(hours: 24), persist: true);

  static Future<Map<String, dynamic>> departures(String stop) =>
      get('departures', {'stop': stop, 'window_min': '90'},
          ttl: const Duration(seconds: 25));

  static Future<Map<String, dynamic>> route(String route) =>
      get('route', {'route': route},
          ttl: const Duration(hours: 12), persist: true);
}

/// The JSON objects in a list, or an empty list if the field is missing.
List<Map<String, dynamic>> objects(Object? value) =>
    value is List ? value.whereType<Map<String, dynamic>>().toList() : const [];

Future<Map<String, dynamic>> liveBuses(String route) =>
    Api.get('buses', {'route': route}, ttl: const Duration(seconds: 15));
