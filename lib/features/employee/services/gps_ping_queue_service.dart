import 'dart:convert';
import 'package:flutter/foundation.dart';
import 'package:shared_preferences/shared_preferences.dart';

/// Persistent local GPS ping queue for Growth Specialist shift tracking (G08 / G17).
/// Buffers pings offline, filters invalid/inaccurate fixes, prevents duplicates,
/// and tracks last successful sync timestamp.
class GpsPingQueueService {
  static const String _queueKey = 'growth_gps_ping_queue_v1';
  static const String _lastSuccessKey = 'growth_gps_last_success_iso';
  static const int maxQueueSize = 500;
  static const double maxAllowedAccuracyMeters = 100.0;

  final SharedPreferences _prefs;

  GpsPingQueueService(this._prefs);

  List<Map<String, dynamic>> getPendingPings() {
    final raw = _prefs.getString(_queueKey);
    if (raw == null || raw.isEmpty) return [];
    try {
      final decoded = jsonDecode(raw);
      if (decoded is List) {
        return decoded
            .whereType<Map>()
            .map((e) => Map<String, dynamic>.from(e))
            .toList();
      }
    } catch (e) {
      debugPrint('❌ [GpsPingQueueService] decode error: $e');
    }
    return [];
  }

  int get pendingCount => getPendingPings().length;

  DateTime? get lastSuccessfulPingAt {
    final raw = _prefs.getString(_lastSuccessKey);
    return raw != null ? DateTime.tryParse(raw) : null;
  }

  /// Validates and enqueues a GPS point. Returns false if rejected (0,0 / poor accuracy).
  Future<bool> enqueue({
    required double lat,
    required double lng,
    double? accuracy,
    double? speed,
    double? heading,
    DateTime? recordedAt,
  }) async {
    if (lat == 0.0 && lng == 0.0) return false;
    if (lat < -90 || lat > 90 || lng < -180 || lng > 180) return false;
    if (accuracy != null && accuracy > maxAllowedAccuracyMeters) return false;

    final now = (recordedAt ?? DateTime.now()).toUtc();
    final queue = getPendingPings();
    final pingId = 'gps_${now.millisecondsSinceEpoch}_${queue.length}';

    queue.add({
      'ping_id': pingId,
      'lat': lat,
      'lng': lng,
      if (accuracy != null) 'accuracy': accuracy,
      if (speed != null && speed >= 0) 'speed': speed,
      if (heading != null && heading >= 0) 'heading': heading,
      'recorded_at': now.toIso8601String(),
    });

    // Cap queue size by dropping oldest if exceeding maxQueueSize
    if (queue.length > maxQueueSize) {
      queue.removeRange(0, queue.length - maxQueueSize);
    }

    await _prefs.setString(_queueKey, jsonEncode(queue));
    return true;
  }

  static bool _isFlushing = false;

  /// Flushes queued pings chronologically using the supplied sender callback.
  /// Stops on first failure to preserve chronological ordering and retry later.
  /// Optional [maxPerBatch] caps how many pings are drained in a single tick
  /// so slow connections are never flooded by hundreds of queued requests at once.
  Future<int> flush(
    Future<bool> Function(Map<String, dynamic> ping) sendFn, {
    int? maxPerBatch,
  }) async {
    if (_isFlushing) return 0;
    _isFlushing = true;
    try {
      final queue = getPendingPings();
      if (queue.isEmpty) return 0;

      int sentCount = 0;
      while (queue.isNotEmpty) {
        if (maxPerBatch != null && sentCount >= maxPerBatch) {
          break;
        }
        final next = queue.first;
        final ok = await sendFn(next);
        if (!ok) break;
        queue.removeAt(0);
        sentCount++;
      }

      await _prefs.setString(_queueKey, jsonEncode(queue));
      if (sentCount > 0) {
        await _prefs.setString(
            _lastSuccessKey, DateTime.now().toUtc().toIso8601String());
      }
      return sentCount;
    } finally {
      _isFlushing = false;
    }
  }

  Future<void> clear() async {
    await _prefs.remove(_queueKey);
  }
}
