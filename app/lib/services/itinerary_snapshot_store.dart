import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelapp/models/itinerary.dart';

/// Immutable offline snapshot of a generated [Itinerary] stored locally on device.
class SavedItinerarySnapshot {
  const SavedItinerarySnapshot({
    required this.snapshotId,
    required this.savedAt,
    required this.itinerary,
  });

  final String snapshotId;
  final DateTime savedAt;
  final Itinerary itinerary;

  factory SavedItinerarySnapshot.fromJson(Map<String, dynamic> json) {
    return SavedItinerarySnapshot(
      snapshotId: json['snapshot_id'] as String,
      savedAt: DateTime.parse(json['saved_at'] as String).toUtc(),
      itinerary: Itinerary.fromJson(
        json['itinerary'] as Map<String, dynamic>,
      ),
    );
  }

  Map<String, dynamic> toJson() => {
        'snapshot_id': snapshotId,
        'saved_at': savedAt.toUtc().toIso8601String(),
        'itinerary': itinerary.toJson(),
      };
}

/// Local snapshot persistence interface (no remote server sync in MVP).
abstract interface class ItinerarySnapshotStore {
  Future<List<SavedItinerarySnapshot>> listSnapshots();
  Future<SavedItinerarySnapshot> saveSnapshot(Itinerary itinerary);
  Future<void> deleteSnapshot(String snapshotId);
}

SavedItinerarySnapshot _buildImmutableSnapshot(
  Itinerary itinerary,
  DateTime savedAt,
  int sequence,
) {
  final utcSavedAt = savedAt.toUtc();
  final frozenItinerary = Itinerary.fromJson(
    jsonDecode(jsonEncode(itinerary.toJson())) as Map<String, dynamic>,
  );
  return SavedItinerarySnapshot(
    snapshotId: 'snap-${utcSavedAt.microsecondsSinceEpoch}-$sequence',
    savedAt: utcSavedAt,
    itinerary: frozenItinerary,
  );
}

List<SavedItinerarySnapshot> _sortedNewestFirst(
  Iterable<SavedItinerarySnapshot> snapshots,
) {
  final list = snapshots.toList()
    ..sort((a, b) => b.savedAt.compareTo(a.savedAt));
  return List.unmodifiable(list);
}

/// Deterministic in-memory [ItinerarySnapshotStore] for widget tests.
class InMemoryItinerarySnapshotStore implements ItinerarySnapshotStore {
  InMemoryItinerarySnapshotStore({
    List<SavedItinerarySnapshot> initialSnapshots = const [],
    DateTime Function()? clock,
  })  : _snapshots = initialSnapshots.toList(),
        _clock = clock ?? (() => DateTime.now().toUtc());

  final List<SavedItinerarySnapshot> _snapshots;
  final DateTime Function() _clock;
  int _sequence = 0;

  @override
  Future<List<SavedItinerarySnapshot>> listSnapshots() async =>
      _sortedNewestFirst(_snapshots);

  @override
  Future<SavedItinerarySnapshot> saveSnapshot(Itinerary itinerary) async {
    _sequence += 1;
    final snapshot = _buildImmutableSnapshot(itinerary, _clock(), _sequence);
    _snapshots.insert(0, snapshot);
    return snapshot;
  }

  @override
  Future<void> deleteSnapshot(String snapshotId) async {
    _snapshots.removeWhere((item) => item.snapshotId == snapshotId);
  }
}

/// Persistent local [ItinerarySnapshotStore] backed by [SharedPreferences] for iOS + Android.
class SharedPreferencesItinerarySnapshotStore implements ItinerarySnapshotStore {
  SharedPreferencesItinerarySnapshotStore({
    Future<SharedPreferences> Function()? preferencesProvider,
    DateTime Function()? clock,
    this.storageKey = defaultStorageKey,
  })  : _preferencesProvider =
            preferencesProvider ?? SharedPreferences.getInstance,
        _clock = clock ?? (() => DateTime.now().toUtc());

  static const String defaultStorageKey = 'travelapp.saved_itinerary_snapshots.v1';

  final Future<SharedPreferences> Function() _preferencesProvider;
  final DateTime Function() _clock;
  final String storageKey;
  int _sequence = 0;

  @override
  Future<List<SavedItinerarySnapshot>> listSnapshots() async {
    final prefs = await _preferencesProvider();
    final raw = prefs.getString(storageKey);
    if (raw == null || raw.isEmpty) {
      return const [];
    }
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final parsed = decoded
          .map(
            (entry) =>
                SavedItinerarySnapshot.fromJson(entry as Map<String, dynamic>),
          )
          .toList();
      return _sortedNewestFirst(parsed);
    } on FormatException {
      return const [];
    } on TypeError {
      return const [];
    }
  }

  @override
  Future<SavedItinerarySnapshot> saveSnapshot(Itinerary itinerary) async {
    _sequence += 1;
    final snapshot = _buildImmutableSnapshot(itinerary, _clock(), _sequence);
    final existing = (await listSnapshots()).toList();
    existing.insert(0, snapshot);
    await _persist(existing);
    return snapshot;
  }

  @override
  Future<void> deleteSnapshot(String snapshotId) async {
    final existing = (await listSnapshots())
        .where((item) => item.snapshotId != snapshotId)
        .toList();
    await _persist(existing);
  }

  Future<void> _persist(List<SavedItinerarySnapshot> snapshots) async {
    final prefs = await _preferencesProvider();
    final encoded = jsonEncode(
      snapshots.map((snapshot) => snapshot.toJson()).toList(),
    );
    await prefs.setString(storageKey, encoded);
  }
}

String formatSnapshotTimestamp(DateTime timestamp) {
  final local = timestamp.toLocal();
  String pad2(int value) => value.toString().padLeft(2, '0');
  return '${pad2(local.day)}/${pad2(local.month)}/${local.year} '
      '${pad2(local.hour)}:${pad2(local.minute)}';
}
