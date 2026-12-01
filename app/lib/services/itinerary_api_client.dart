import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:http/http.dart' as http;
import 'package:travelapp/models/destination.dart';
import 'package:travelapp/models/itinerary.dart';
import 'package:travelapp/models/review_feed.dart';

abstract interface class ItineraryApiClient {
  Future<Itinerary> generateItinerary(GenerateItineraryRequest request);
}

abstract interface class PlaceReviewsApiClient {
  Future<PlaceReviewsPage> fetchPlaceReviews(
    String placeId, {
    int offset = 0,
    int limit = 5,
  });

  Future<DestinationReviewsPage> fetchDestinationReviews(
    String destinationId, {
    int offset = 0,
    int limit = 5,
  });
}

abstract interface class DestinationsApiClient {
  Future<DestinationsPage> fetchDestinations({
    int offset = 0,
    int limit = 20,
  });

  Future<PlacesPage> listDestinationPlaces(
    String destinationId, {
    int offset = 0,
    int limit = 20,
    PlaceType? placeType,
    BudgetTier? budgetTier,
  });
}

class ApiClientException implements Exception {
  const ApiClientException(this.message);
  final String message;

  @override
  String toString() => message;
}

String defaultApiBaseUrl() {
  const configured = String.fromEnvironment('API_BASE_URL');
  if (configured.isNotEmpty) {
    return configured;
  }
  if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
    return 'http://10.0.2.2:3000';
  }
  return 'http://127.0.0.1:3000';
}

class HttpItineraryApiClient
    implements
        ItineraryApiClient,
        PlaceReviewsApiClient,
        DestinationsApiClient {
  HttpItineraryApiClient({
    String? baseUrl,
    http.Client? httpClient,
  })  : _baseUrl = baseUrl ?? defaultApiBaseUrl(),
        _httpClient = httpClient ?? http.Client();

  final String _baseUrl;
  final http.Client _httpClient;

  @override
  Future<Itinerary> generateItinerary(GenerateItineraryRequest request) async {
    final uri = Uri.parse('$_baseUrl/api/itineraries/generate');
    final response = await _httpClient.post(
      uri,
      headers: const {'Content-Type': 'application/json'},
      body: jsonEncode(request.toJson()),
    );

    if (response.statusCode != 200) {
      throw ApiClientException(_extractErrorMessage(response));
    }

    final decoded =
        jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
    return Itinerary.fromJson(decoded);
  }

  Future<Map<String, dynamic>> _getJsonMap(Uri uri) async {
    final response = await _httpClient.get(uri);
    if (response.statusCode != 200) {
      throw ApiClientException(_extractErrorMessage(response));
    }
    return jsonDecode(utf8.decode(response.bodyBytes)) as Map<String, dynamic>;
  }

  @override
  Future<PlaceReviewsPage> fetchPlaceReviews(
    String placeId, {
    int offset = 0,
    int limit = 5,
  }) async {
    final encodedPlaceId = Uri.encodeComponent(placeId);
    final uri = Uri.parse(
      '$_baseUrl/api/places/$encodedPlaceId/reviews?offset=$offset&limit=$limit',
    );
    return PlaceReviewsPage.fromJson(await _getJsonMap(uri));
  }

  @override
  Future<DestinationReviewsPage> fetchDestinationReviews(
    String destinationId, {
    int offset = 0,
    int limit = 5,
  }) async {
    final encodedDestinationId = Uri.encodeComponent(destinationId);
    final uri = Uri.parse(
      '$_baseUrl/api/destinations/$encodedDestinationId/reviews?offset=$offset&limit=$limit',
    );
    return DestinationReviewsPage.fromJson(await _getJsonMap(uri));
  }

  @override
  Future<DestinationsPage> fetchDestinations({
    int offset = 0,
    int limit = 20,
  }) async {
    final uri = Uri.parse(
      '$_baseUrl/api/destinations?offset=$offset&limit=$limit',
    );
    return DestinationsPage.fromJson(await _getJsonMap(uri));
  }

  @override
  Future<PlacesPage> listDestinationPlaces(
    String destinationId, {
    int offset = 0,
    int limit = 20,
    PlaceType? placeType,
    BudgetTier? budgetTier,
  }) async {
    final encodedDestinationId = Uri.encodeComponent(destinationId);
    final queryParams = <String, String>{
      'offset': '$offset',
      'limit': '$limit',
      if (placeType != null) 'place_type': placeType.wireValue,
      if (budgetTier != null) 'budget_tier': budgetTier.wireValue,
    };
    final uri = Uri.parse(
      '$_baseUrl/api/destinations/$encodedDestinationId/places',
    ).replace(queryParameters: queryParams);
    return PlacesPage.fromJson(await _getJsonMap(uri));
  }

  String _extractErrorMessage(http.Response response) {
    try {
      final decoded = jsonDecode(utf8.decode(response.bodyBytes));
      if (decoded is Map<String, dynamic> && decoded['message'] is String) {
        return decoded['message'] as String;
      }
    } catch (_) {
      // Fall back to HTTP status when error body is not JSON.
    }
    return 'Server returned HTTP ${response.statusCode}';
  }
}
