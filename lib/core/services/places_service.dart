// Fetches place photos and details using Google Places API
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';

class PlacesService {
  PlacesService({http.Client? client, FirebaseAuth? auth})
      : _client = client ?? http.Client(),
        _auth = auth ?? FirebaseAuth.instance;

  final http.Client _client;
  final FirebaseAuth _auth;

  static const String _resolveAddressEndpoint =
      'https://asia-south1-zudex-76d12.cloudfunctions.net/resolveAddressFromCoordinates';

  final Map<String, PlaceLatLng> _cachedPredictions = <String, PlaceLatLng>{};

  Future<Map<String, dynamic>> _lookup({double? lat, double? lng, String? query}) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('User not authenticated');
    final token = await user.getIdToken();

    final body = <String, dynamic>{};
    if (lat != null && lng != null) {
      body['lat'] = lat;
      body['lng'] = lng;
    }
    if (query != null && query.trim().isNotEmpty) {
      body['query'] = query.trim();
    }

    final response = await _client
        .post(
          Uri.parse(_resolveAddressEndpoint),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode(body),
        )
        .timeout(const Duration(seconds: 15));

    final payload = jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final msg = payload is Map<String, dynamic>
          ? (payload['message']?.toString() ?? 'Address lookup failed')
          : 'Address lookup failed';
      throw Exception(msg);
    }
    if (payload is! Map<String, dynamic>) {
      throw Exception('Invalid lookup response');
    }
    final data = payload['data'] as Map<String, dynamic>?;
    if (data == null) throw Exception('Missing lookup data');
    return data;
  }

  /// Get place details and photo URL for current location
  /// Returns a URL to the place's photo, or null if not available
  Future<String?> getPlacePhotoUrl(LatLng coordinates) async {
    return null;
  }

  /// Get place name for current location
  /// Useful for showing what landmark/area user is in
  Future<String?> getPlaceName(LatLng coordinates) async {
    try {
      final data = await _lookup(lat: coordinates.latitude, lng: coordinates.longitude);
      final shortAddress = (data['shortAddress'] as String?)?.trim() ?? '';
      if (shortAddress.isEmpty || shortAddress == 'Location not found') return null;
      return shortAddress;
    } catch (_) {
      return null;
    }
  }

  /// Autocomplete address predictions using the Google Places Autocomplete API.
  /// Returns a list of [PlacePrediction] results (description + place_id).
  Future<List<PlacePrediction>> autocomplete(String input) async {
    final trimmed = input.trim();
    if (trimmed.isEmpty) return const [];
    try {
      final data = await _lookup(query: trimmed);
      final suggestions = data['suggestions'] as List<dynamic>?;
      if (suggestions == null || suggestions.isEmpty) return const [];

      final result = <PlacePrediction>[];
      _cachedPredictions.clear();
      for (final item in suggestions) {
        final record = item as Map<String, dynamic>;
        final id = (record['id'] as String?)?.trim() ?? '';
        final description = (record['description'] as String?)?.trim() ?? '';
        final lat = (record['lat'] as num?)?.toDouble();
        final lng = (record['lng'] as num?)?.toDouble();
        if (id.isEmpty || description.isEmpty || lat == null || lng == null) continue;
        _cachedPredictions[id] = PlaceLatLng(lat: lat, lng: lng);
        result.add(PlacePrediction(placeId: id, description: description));
      }
      return result;
    } catch (_) {
      return const [];
    }
  }

  /// Fetch lat/lng for a given [placeId] using the Places Details API.
  /// Returns null if lookup fails.
  Future<PlaceLatLng?> getPlaceLatLng(String placeId) async {
    final key = placeId.trim();
    if (key.isEmpty) return null;
    return _cachedPredictions[key];
  }
}

class PlacePrediction {
  const PlacePrediction({required this.placeId, required this.description});
  final String placeId;
  final String description;
}

class PlaceLatLng {
  const PlaceLatLng({required this.lat, required this.lng});
  final double lat;
  final double lng;
}
