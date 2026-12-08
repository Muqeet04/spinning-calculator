import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Calculator inputs, one JSON object per preference key.
class SavedInputs {
  static SharedPreferences? _prefs;

  static Future<void> init() async {
    _prefs = await SharedPreferences.getInstance();
  }

  static Map<String, dynamic> read(String key) {
    // Bare catch: a non-string preference throws a TypeError, not an Exception.
    try {
      return jsonDecode(_prefs!.getString(key)!) as Map<String, dynamic>;
    } catch (_) {
      return {};
    }
  }

  static Future<bool> write(String key, Map<String, dynamic> data) async {
    try {
      final prefs = _prefs ??= await SharedPreferences.getInstance();
      return await prefs.setString(key, jsonEncode(data));
    } catch (_) {
      return false;
    }
  }
}

// Stored values are untrusted: anything of the wrong type keeps the fallback.
double savedDouble(Object? value, double fallback) =>
    value is num ? value.toDouble() : fallback;

int savedInt(Object? value, int fallback) => value is int ? value : fallback;

String savedText(Object? value, String fallback) =>
    value is String ? value : fallback;

/// For dropdowns, which assert on a value that is not one of their items.
String savedChoice(Object? value, List<String> options, String fallback) =>
    value is String && options.contains(value) ? value : fallback;
