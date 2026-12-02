import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

/// Local auto-save for an in-progress visit form (manager name, CR, notes...).
///
/// The visit fields only reach the server when the visit is completed, so if
/// the app is closed or killed mid-visit everything typed was lost (field
/// report, Mohammed 2026-12-02). Drafts are kept per visit id on the device and
/// removed once the visit is completed successfully.
class VisitDraftStore {
  static const String _prefix = 'marketer_visit_draft_';

  /// Drafts older than this are ignored (a visit can't stay open that long).
  static const Duration maxAge = Duration(days: 2);

  static String keyFor(String visitId) => '$_prefix$visitId';

  static String encode(Map<String, dynamic> values, {DateTime? savedAt}) {
    return jsonEncode({
      'saved_at': (savedAt ?? DateTime.now()).toIso8601String(),
      'values': values,
    });
  }

  /// Returns the stored values, or null when missing, corrupt or expired.
  static Map<String, dynamic>? decode(String? raw, {DateTime? now}) {
    if (raw == null || raw.isEmpty) return null;
    try {
      final data = jsonDecode(raw);
      if (data is! Map) return null;
      final savedAt = DateTime.tryParse('${data['saved_at']}');
      if (savedAt == null ||
          (now ?? DateTime.now()).difference(savedAt) > maxAge) return null;
      final values = data['values'];
      return values is Map ? Map<String, dynamic>.from(values) : null;
    } catch (_) {
      return null;
    }
  }

  static Future<void> save(String visitId, Map<String, dynamic> values) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setString(keyFor(visitId), encode(values));
  }

  static Future<Map<String, dynamic>?> load(String visitId) async {
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getString(keyFor(visitId));
    final values = decode(raw);
    if (values == null && raw != null) await prefs.remove(keyFor(visitId));
    return values;
  }

  static Future<void> clear(String visitId) async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.remove(keyFor(visitId));
  }
}
