import 'dart:convert';

import 'package:shared_preferences/shared_preferences.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';

/// Immutable locally bookmarked [Place] summary stored on-device.
class FavoritePlace {
  const FavoritePlace({
    required this.placeId,
    this.destinationName,
    required this.name,
    required this.placeType,
    required this.budgetTier,
    this.currency = 'VND',
    required this.estCost,
    required this.priceMin,
    required this.priceMax,
    required this.avgDurationMins,
    this.durationIsEstimate = false,
    required this.lat,
    required this.lng,
    this.verificationStatus = ReviewVerificationStatus.unverified,
    required this.savedAt,
  });

  final String placeId;
  final String? destinationName;
  final String name;
  final PlaceType placeType;
  final BudgetTier budgetTier;
  final String currency;
  // Nullable: unknown when saved from a `Review` feed item without a DB summary.
  final int? estCost;
  final int? priceMin;
  final int? priceMax;
  final int? avgDurationMins;
  final bool durationIsEstimate;
  final double lat;
  final double lng;
  final ReviewVerificationStatus verificationStatus;
  final DateTime savedAt;

  factory FavoritePlace.fromItineraryItem(
    ItineraryItem item, {
    String? destinationName,
    String currency = 'VND',
    DateTime? savedAt,
  }) {
    return FavoritePlace(
      placeId: item.placeId,
      destinationName: destinationName,
      name: item.name,
      placeType: item.placeType,
      budgetTier: item.budgetTier,
      currency: currency,
      estCost: item.estCost,
      priceMin: item.priceMin,
      priceMax: item.priceMax,
      avgDurationMins: item.avgDurationMins,
      durationIsEstimate: item.durationIsEstimate,
      lat: item.lat,
      lng: item.lng,
      verificationStatus: item.reviewSummary?.verificationStatus ??
          ReviewVerificationStatus.unverified,
      savedAt: (savedAt ?? DateTime.now()).toUtc(),
    );
  }

  factory FavoritePlace.fromPlaceSummary(
    PlaceSummary place, {
    String? destinationName,
    String currency = 'VND',
    DateTime? savedAt,
  }) {
    return FavoritePlace(
      placeId: place.placeId,
      destinationName: destinationName,
      name: place.name,
      placeType: place.placeType,
      budgetTier: place.budgetTier,
      currency: currency,
      estCost: place.estCost,
      priceMin: place.priceMin,
      priceMax: place.priceMax,
      avgDurationMins: place.avgDurationMins,
      durationIsEstimate: place.durationIsEstimate,
      lat: place.lat,
      lng: place.lng,
      verificationStatus: place.verificationStatus,
      savedAt: (savedAt ?? DateTime.now()).toUtc(),
    );
  }

  FavoritePlace copyWith({DateTime? savedAt}) {
    return FavoritePlace(
      placeId: placeId,
      destinationName: destinationName,
      name: name,
      placeType: placeType,
      budgetTier: budgetTier,
      currency: currency,
      estCost: estCost,
      priceMin: priceMin,
      priceMax: priceMax,
      avgDurationMins: avgDurationMins,
      durationIsEstimate: durationIsEstimate,
      lat: lat,
      lng: lng,
      verificationStatus: verificationStatus,
      savedAt: (savedAt ?? this.savedAt).toUtc(),
    );
  }

  factory FavoritePlace.fromJson(Map<String, dynamic> json) {
    final estCost = (json['est_cost'] as num?)?.toInt();
    final rawStatus = json['verification_status'] as String?;
    return FavoritePlace(
      placeId: json['place_id'] as String,
      destinationName: json['destination_name'] as String?,
      name: json['name'] as String,
      placeType: PlaceType.fromWire(json['place_type'] as String),
      budgetTier: BudgetTier.fromWire(json['budget_tier'] as String),
      currency: json['currency'] as String? ?? 'VND',
      estCost: estCost,
      priceMin: (json['price_min'] as num?)?.toInt(),
      priceMax: (json['price_max'] as num?)?.toInt(),
      avgDurationMins: (json['avg_duration_mins'] as num?)?.toInt(),
      durationIsEstimate: json['duration_is_estimate'] as bool? ?? false,
      lat: (json['lat'] as num).toDouble(),
      lng: (json['lng'] as num).toDouble(),
      verificationStatus: rawStatus != null
          ? ReviewVerificationStatus.fromWire(rawStatus)
          : ReviewVerificationStatus.unverified,
      savedAt: DateTime.parse(json['saved_at'] as String).toUtc(),
    );
  }

  Map<String, dynamic> toJson() => {
        'place_id': placeId,
        if (destinationName != null) 'destination_name': destinationName,
        'name': name,
        'place_type': placeType.wireValue,
        'budget_tier': budgetTier.wireValue,
        'currency': currency,
        'est_cost': estCost,
        'price_min': priceMin,
        'price_max': priceMax,
        'avg_duration_mins': avgDurationMins,
        if (durationIsEstimate) 'duration_is_estimate': true,
        'lat': lat,
        'lng': lng,
        'verification_status': verificationStatus.wireValue,
        'saved_at': savedAt.toUtc().toIso8601String(),
      };
}

/// Local favorite [Place] persistence interface (zero remote server sync in MVP).
abstract interface class FavoritePlacesStore {
  Future<List<FavoritePlace>> listFavorites();
  Future<bool> isFavorite(String placeId);
  Future<FavoritePlace> saveFavorite(FavoritePlace place);
  Future<void> removeFavorite(String placeId);
  Future<bool> toggleFavorite(FavoritePlace place);
}

List<FavoritePlace> _sortedNewestFirst(Iterable<FavoritePlace> favorites) {
  final list = favorites.toList()
    ..sort((a, b) => b.savedAt.compareTo(a.savedAt));
  return List.unmodifiable(list);
}

List<FavoritePlace> _upsertByPlaceId(
  List<FavoritePlace> existing,
  FavoritePlace incoming,
) {
  final updated = existing.where((item) => item.placeId != incoming.placeId).toList()
    ..insert(0, incoming);
  return updated;
}

Future<bool> _toggleFavoriteInStore(
  FavoritePlacesStore store,
  FavoritePlace place,
) async {
  if (await store.isFavorite(place.placeId)) {
    await store.removeFavorite(place.placeId);
    return false;
  }
  await store.saveFavorite(place);
  return true;
}

/// Deterministic in-memory [FavoritePlacesStore] for widget tests.
class InMemoryFavoritePlacesStore implements FavoritePlacesStore {
  InMemoryFavoritePlacesStore({
    List<FavoritePlace> initialFavorites = const [],
    DateTime Function()? clock,
  })  : _favorites = initialFavorites.toList(),
        _clock = clock ?? (() => DateTime.now().toUtc());

  final List<FavoritePlace> _favorites;
  final DateTime Function() _clock;

  @override
  Future<List<FavoritePlace>> listFavorites() async =>
      _sortedNewestFirst(_favorites);

  @override
  Future<bool> isFavorite(String placeId) async =>
      _favorites.any((item) => item.placeId == placeId);

  @override
  Future<FavoritePlace> saveFavorite(FavoritePlace place) async {
    final normalized = place.copyWith(savedAt: _clock());
    final next = _upsertByPlaceId(_favorites, normalized);
    _favorites
      ..clear()
      ..addAll(next);
    return normalized;
  }

  @override
  Future<void> removeFavorite(String placeId) async {
    _favorites.removeWhere((item) => item.placeId == placeId);
  }

  @override
  Future<bool> toggleFavorite(FavoritePlace place) =>
      _toggleFavoriteInStore(this, place);
}

/// Persistent local [FavoritePlacesStore] backed by [SharedPreferences].
class SharedPreferencesFavoritePlacesStore implements FavoritePlacesStore {
  SharedPreferencesFavoritePlacesStore({
    Future<SharedPreferences> Function()? preferencesProvider,
    DateTime Function()? clock,
  })  : _preferencesProvider =
            preferencesProvider ?? SharedPreferences.getInstance,
        _clock = clock ?? (() => DateTime.now().toUtc());

  static const String defaultStorageKey = 'travelapp.favorite_places.v1';

  final Future<SharedPreferences> Function() _preferencesProvider;
  final DateTime Function() _clock;

  @override
  Future<List<FavoritePlace>> listFavorites() async {
    final prefs = await _preferencesProvider();
    final raw = prefs.getString(defaultStorageKey);
    if (raw == null || raw.isEmpty) {
      return const [];
    }
    try {
      final decoded = jsonDecode(raw) as List<dynamic>;
      final parsed = decoded
          .map(
            (entry) => FavoritePlace.fromJson(entry as Map<String, dynamic>),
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
  Future<bool> isFavorite(String placeId) async {
    final items = await listFavorites();
    return items.any((item) => item.placeId == placeId);
  }

  @override
  Future<FavoritePlace> saveFavorite(FavoritePlace place) async {
    final normalized = place.copyWith(savedAt: _clock());
    final existing = await listFavorites();
    final next = _upsertByPlaceId(existing, normalized);
    await _persist(next);
    return normalized;
  }

  @override
  Future<void> removeFavorite(String placeId) async {
    final existing = await listFavorites();
    final remaining =
        existing.where((item) => item.placeId != placeId).toList();
    await _persist(remaining);
  }

  @override
  Future<bool> toggleFavorite(FavoritePlace place) =>
      _toggleFavoriteInStore(this, place);

  Future<void> _persist(List<FavoritePlace> favorites) async {
    final prefs = await _preferencesProvider();
    final encoded = jsonEncode(
      favorites.map((item) => item.toJson()).toList(),
    );
    await prefs.setString(defaultStorageKey, encoded);
  }
}
