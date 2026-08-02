import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';

class ScanHistoryEntry {
  const ScanHistoryEntry({required this.value, required this.scannedAt});

  final String value;
  final DateTime scannedAt;

  Map<String, Object> toJson() => <String, Object>{
    'value': value,
    'scannedAt': scannedAt.toUtc().toIso8601String(),
  };

  static ScanHistoryEntry? fromJson(Object? json) {
    if (json case <String, Object?>{
      'value': final String value,
      'scannedAt': final String scannedAt,
    }) {
      final parsedTime = DateTime.tryParse(scannedAt);
      if (value.isNotEmpty && parsedTime != null) {
        return ScanHistoryEntry(value: value, scannedAt: parsedTime.toLocal());
      }
    }
    return null;
  }
}

class ScanHistoryRepository {
  ScanHistoryRepository(this._preferences);

  static const int maxEntries = 240;
  static const Duration retentionPeriod = Duration(days: 90);
  static const String _storageKey = 'scan_history_v1';

  final SharedPreferences _preferences;

  static Future<ScanHistoryRepository> create() async {
    return ScanHistoryRepository(await SharedPreferences.getInstance());
  }

  List<ScanHistoryEntry> load({DateTime? now}) {
    final encoded = _preferences.getString(_storageKey);
    if (encoded == null) return const <ScanHistoryEntry>[];

    try {
      final decoded = jsonDecode(encoded);
      if (decoded is! List<Object?>) return const <ScanHistoryEntry>[];

      final cutoff = (now ?? DateTime.now()).subtract(retentionPeriod);
      final entries = decoded
          .map(ScanHistoryEntry.fromJson)
          .whereType<ScanHistoryEntry>()
          .where((entry) => !entry.scannedAt.isBefore(cutoff))
          .toList(growable: false);
      entries.sort((a, b) => b.scannedAt.compareTo(a.scannedAt));
      return entries.take(maxEntries).toList(growable: false);
    } on FormatException {
      return const <ScanHistoryEntry>[];
    }
  }

  Future<List<ScanHistoryEntry>> loadAndPrune({DateTime? now}) async {
    final entries = load(now: now);
    if (_preferences.containsKey(_storageKey)) {
      await _save(entries);
    }
    return entries;
  }

  Future<List<ScanHistoryEntry>> add(
    String value, {
    DateTime? scannedAt,
  }) async {
    final normalizedValue = value.trim();
    if (normalizedValue.isEmpty) return load();

    final entryTime = scannedAt ?? DateTime.now();
    final updated = <ScanHistoryEntry>[
      ScanHistoryEntry(value: normalizedValue, scannedAt: entryTime),
      ...load(now: entryTime),
    ].take(maxEntries).toList(growable: false);

    await _save(updated);
    return updated;
  }

  Future<void> _save(List<ScanHistoryEntry> entries) async {
    await _preferences.setString(
      _storageKey,
      jsonEncode(entries.map((entry) => entry.toJson()).toList()),
    );
  }
}
