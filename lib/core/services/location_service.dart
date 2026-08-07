// Wraps geolocation lookups for current user and rider tracking.
import 'dart:async';
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_database/firebase_database.dart';
import 'package:geolocator/geolocator.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:http/http.dart' as http;
import 'package:flutter/foundation.dart';

class RouteMetrics {
  const RouteMetrics({
    required this.polylinePoints,
    required this.distanceMeters,
    required this.durationSeconds,
  });

  final List<LatLng> polylinePoints;
  final int distanceMeters;
  final int durationSeconds;
}

class LocationService {
  LocationService({
    http.Client? client,
    FirebaseDatabase? database,
    FirebaseAuth? auth,
  }) : _client = client ?? http.Client(),
       _database = database ?? FirebaseDatabase.instance,
       _auth = auth ?? FirebaseAuth.instance;

  final http.Client _client;
  final FirebaseDatabase _database;
  final FirebaseAuth _auth;

  // Web browser key (HTTP-referrer restricted — web only).
  static const String _webApiKey = 'AIzaSyB7Us4QsWmT81eL_yaO9KjeLC_YGQ_CxV0';
  // Android Maps key (used for REST geocoding calls on Android).
  static const String _androidApiKey = 'AIzaSyDjgnR9vzvS3YJ_HZlVF5v8ivGkyM4Bjtw';
  static String get googleMapsApiKey => kIsWeb ? _webApiKey : _androidApiKey;
  static const String _resolveAddressEndpoint =
      'https://asia-south1-zudex-76d12.cloudfunctions.net/resolveAddressFromCoordinates';

  Future<LatLng> getCurrentPosition() async {
    var permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.deniedForever) {
      throw Exception('Location access is permanently denied. Please enable it in your device Settings.');
    }
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.deniedForever || permission == LocationPermission.denied) {
        throw Exception('Location permission denied.');
      }
    }
    final position = await Geolocator.getCurrentPosition(desiredAccuracy: LocationAccuracy.high);
    return LatLng(position.latitude, position.longitude);
  }

  Future<Map<String, dynamic>> _resolveAddressFromServer(LatLng coordinates) async {
    final user = _auth.currentUser;
    if (user == null) {
      throw Exception('User not authenticated');
    }
    final token = await user.getIdToken();

    final response = await _client
        .post(
          Uri.parse(_resolveAddressEndpoint),
          headers: {
            'Content-Type': 'application/json',
            'Authorization': 'Bearer $token',
          },
          body: jsonEncode({
            'lat': coordinates.latitude,
            'lng': coordinates.longitude,
          }),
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
      throw Exception('Invalid address response');
    }
    final data = payload['data'] as Map<String, dynamic>?;
    if (data == null) {
      throw Exception('Missing address data');
    }
    return data;
  }

  /// Get human-readable address from coordinates using reverse geocoding
  /// Format: "Street Name, Area Name" (Perfect for fast delivery apps)
  Future<String> getAddressFromCoordinates(LatLng coordinates) async {
    try {
      final data = await _resolveAddressFromServer(coordinates);
      final shortAddress = (data['shortAddress'] as String?)?.trim() ?? '';
      if (shortAddress.isNotEmpty) return shortAddress;
      return 'Location not found';
    } catch (_) {
      return 'Location not found';
    }
  }

  /// Get a detailed human-readable address for full-location view
  /// Format example: "MG Road, Koramangala, Bengaluru, Karnataka 560034"
  Future<String> getDetailedAddressFromCoordinates(LatLng coordinates) async {
    try {
      final data = await _resolveAddressFromServer(coordinates);
      final detailed = (data['detailedAddress'] as String?)?.trim() ?? '';
      if (detailed.isNotEmpty) return detailed;
      return 'Location not found';
    } catch (_) {
      return 'Location not found';
    }
  }

  /// Forward geocode an address string to LatLng using the Google Maps Geocoding REST API.
  Future<LatLng?> geocodeAddress(String query) async {
    if (query.trim().isEmpty) return null;
    try {
      final user = _auth.currentUser;
      if (user == null) return null;
      final token = await user.getIdToken();

      final response = await _client
          .post(
            Uri.parse(_resolveAddressEndpoint),
            headers: {
              'Content-Type': 'application/json',
              'Authorization': 'Bearer $token',
            },
            body: jsonEncode({'query': query.trim()}),
          )
          .timeout(const Duration(seconds: 15));

      if (response.statusCode < 200 || response.statusCode >= 300) return null;
      final payload = jsonDecode(response.body);
      if (payload is! Map<String, dynamic>) return null;
      final data = payload['data'] as Map<String, dynamic>?;
      if (data == null) return null;
      final lat = (data['lat'] as num?)?.toDouble();
      final lng = (data['lng'] as num?)?.toDouble();
      if (lat == null || lng == null) return null;
      return LatLng(lat, lng);
    } catch (_) {
      return null;
    }
  }

  /// Get current address for the user
  Future<String> getCurrentAddress() async {
    try {
      final position = await getCurrentPosition();
      return getAddressFromCoordinates(position);
    } catch (e) {
      throw Exception('Location permission required to fetch address');
    }
  }

  Future<String> getCurrentDetailedAddress() async {
    try {
      final position = await getCurrentPosition();
      return getDetailedAddressFromCoordinates(position);
    } catch (e) {
      throw Exception('Location permission required to fetch address');
    }
  }

  Stream<LatLng> trackRiderProgress(LatLng origin, LatLng destination) async* {
    // Simulate rider moving from origin to destination with timed updates
    final steps = 10;
    final latStep = (destination.latitude - origin.latitude) / steps;
    final lngStep = (destination.longitude - origin.longitude) / steps;
    LatLng current = origin;
    for (int i = 0; i <= steps; i++) {
      yield LatLng(current.latitude, current.longitude);
      await Future.delayed(const Duration(milliseconds: 700));
      current = LatLng(current.latitude + latStep, current.longitude + lngStep);
    }
    // Ensure final destination is yielded
    yield destination;
  }

  Stream<LatLng> streamRiderLiveLocation({
    required String orderId,
    required String riderId,
  }) {
    final ref = _database.ref('live_tracking/$orderId/$riderId');
    return ref.onValue
        .map((event) => _toLatLng(event.snapshot.value))
        .where((point) => point != null)
        .cast<LatLng>();
  }

  Future<RouteMetrics> computeRouteMetrics({
    required LatLng origin,
    required LatLng destination,
    List<LatLng> waypoints = const <LatLng>[],
  }) async {
    if (googleMapsApiKey.trim().isEmpty) {
      throw Exception('Google Maps API key is not configured.');
    }

    final waypointQuery = waypoints.isEmpty
        ? ''
        : '&waypoints=${waypoints.map((p) => '${p.latitude},${p.longitude}').join('|')}';
    final directionsUrl =
        'https://maps.googleapis.com/maps/api/directions/json'
        '?origin=${origin.latitude},${origin.longitude}'
        '&destination=${destination.latitude},${destination.longitude}'
        '$waypointQuery'
        '&mode=driving'
        '&key=$googleMapsApiKey';

    final directionsRes = await _client.get(Uri.parse(directionsUrl));
    if (directionsRes.statusCode < 200 || directionsRes.statusCode >= 300) {
      throw Exception('Route API request failed.');
    }

    final body = jsonDecode(directionsRes.body);
    if (body is! Map<String, dynamic>) {
      throw Exception('Invalid route API response.');
    }

    final routes = body['routes'];
    if (routes is! List || routes.isEmpty) {
      throw Exception('No route available.');
    }

    final route = routes.first;
    final overview = route is Map<String, dynamic> ? route['overview_polyline'] : null;
    final encoded = overview is Map<String, dynamic> ? (overview['points'] ?? '').toString() : '';
    if (encoded.isEmpty) {
      throw Exception('Route polyline unavailable.');
    }

    var distanceMeters = 0;
    var durationSeconds = 0;
    final legs = route is Map<String, dynamic> ? route['legs'] : null;
    if (legs is List) {
      for (final leg in legs) {
        if (leg is! Map<String, dynamic>) continue;
        final distance = leg['distance'];
        final duration = leg['duration'];
        if (distance is Map<String, dynamic> && distance['value'] is num) {
          distanceMeters += (distance['value'] as num).toInt();
        }
        if (duration is Map<String, dynamic> && duration['value'] is num) {
          durationSeconds += (duration['value'] as num).toInt();
        }
      }
    }

    return RouteMetrics(
      polylinePoints: _decodePolyline(encoded),
      distanceMeters: distanceMeters,
      durationSeconds: durationSeconds,
    );
  }

  LatLng? _toLatLng(dynamic value) {
    if (value is! Map) return null;
    final lat = _toDouble(value['lat'] ?? value['latitude']);
    final lng = _toDouble(value['lng'] ?? value['longitude'] ?? value['lon']);
    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }

  double? _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  List<LatLng> _decodePolyline(String encoded) {
    final points = <LatLng>[];
    var index = 0;
    var lat = 0;
    var lng = 0;

    while (index < encoded.length) {
      var shift = 0;
      var result = 0;
      int byte;
      do {
        byte = encoded.codeUnitAt(index++) - 63;
        result |= (byte & 0x1f) << shift;
        shift += 5;
      } while (byte >= 0x20 && index < encoded.length);

      final dLat = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      lat += dLat;

      shift = 0;
      result = 0;
      do {
        byte = encoded.codeUnitAt(index++) - 63;
        result |= (byte & 0x1f) << shift;
        shift += 5;
      } while (byte >= 0x20 && index < encoded.length);

      final dLng = (result & 1) != 0 ? ~(result >> 1) : (result >> 1);
      lng += dLng;

      points.add(LatLng(lat / 1e5, lng / 1e5));
    }

    return points;
  }
}
