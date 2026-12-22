import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Saved stops, kept as {stop id or "lat,lon": name}.
class Saved {
  static const _key = 'stops';

  static Future<Map<String, String>> all() async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(_key);
    return raw == null ? {} : Map<String, String>.from(jsonDecode(raw));
  }

  /// Adds the stop, or removes it if already saved. Returns true if added.
  static Future<bool> toggle(String id, String name) async {
    final stops = await all();
    final added = stops.remove(id) == null;
    if (added) stops[id] = name;
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(_key, jsonEncode(stops));
    return added;
  }
}
