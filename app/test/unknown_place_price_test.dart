import 'package:flutter_test/flutter_test.dart';
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';

// Real OSM Places often have no known price: the API omits it and the app keeps it unknown.
void main() {
  const base = {
    'place_id': 'osm-node-1',
    'name': 'Cà Phê Tùng',
    'place_type': 'cafe',
    'budget_tier': 'moderate',
    'lat': 11.94,
    'lng': 108.43,
    'avg_duration_mins': 60,
  };

  test('itinerary stop without price keeps price unknown', () {
    final item = ItineraryItem.fromJson({
      ...base,
      'order': 1,
      'time_slot': 'morning',
      'movement_est_cost': 0,
      'movement_mode': 'none',
    });
    expect(item.estCost, isNull);
    expect(item.priceMin, isNull);
    expect(item.priceMax, isNull);
    expect(ItineraryItem.fromJson(item.toJson()).estCost, isNull);
  });

  test('destination Place without price keeps price unknown', () {
    final place = PlaceSummary.fromJson({
      ...base,
      'verified_review_count': 0,
      'unverified_review_count': 1,
      'verification_status': 'unverified',
      'is_sample': false,
    });
    expect(place.estCost, isNull);
    expect(place.priceMin, isNull);
  });
}
