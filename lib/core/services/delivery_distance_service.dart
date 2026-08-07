// Server-side Google Maps delivery distance service.
// Uses Firebase Auth token + Cloud Function to compute real road distance
// between a store and a user's saved delivery address.
import 'dart:convert';

import 'package:firebase_auth/firebase_auth.dart';
import 'package:http/http.dart' as http;

class DeliveryQuoteItem {
  const DeliveryQuoteItem({
    required this.productId,
    required this.lineSubtotal,
  });

  final String productId;
  final double lineSubtotal;

  Map<String, Object> toJson() {
    return {
      'productId': productId,
      'lineSubtotal': lineSubtotal,
    };
  }
}

class DeliveryDistanceResult {
  const DeliveryDistanceResult({
    required this.distanceKm,
    required this.distanceMeters,
    required this.durationSeconds,
    this.deliveryFee,
    this.rawDeliveryFee,
    this.platformFee,
    this.otherFee,
    this.otherFeeBreakdown,
    this.total,
    this.freeDelivery,
  });

  final double distanceKm;
  final int distanceMeters;
  final int durationSeconds;
  final double? deliveryFee;
  final double? rawDeliveryFee;
  final double? platformFee;
  final double? otherFee;
  final List<DeliveryFeeBreakdownItem>? otherFeeBreakdown;
  final double? total;
  final bool? freeDelivery;
}

class DeliveryFeeBreakdownItem {
  const DeliveryFeeBreakdownItem({
    required this.key,
    required this.label,
    required this.amount,
  });

  final String key;
  final String label;
  final double amount;
}

class DeliveryDistanceService {
  DeliveryDistanceService({http.Client? client, FirebaseAuth? auth})
      : _client = client ?? http.Client(),
        _auth = auth ?? FirebaseAuth.instance;

  final http.Client _client;
  final FirebaseAuth _auth;

  static const _endpoint =
      'https://asia-south1-zudex-76d12.cloudfunctions.net/getDeliveryDistance';

  /// Returns Google Maps road distance between the store and user's address.
  /// Throws on network error or API failure — callers should catch and fall back.
  Future<DeliveryDistanceResult> getDistance({
    required double storeLat,
    required double storeLng,
    required double userLat,
    required double userLng,
    String? vendorId,
    String? cityId,
    double? subtotal,
    List<DeliveryQuoteItem>? items,
  }) async {
    final user = _auth.currentUser;
    if (user == null) throw Exception('User not authenticated');

    final idToken = await user.getIdToken();

    final response = await _client.post(
      Uri.parse(_endpoint),
      headers: {
        'Content-Type': 'application/json',
        'Authorization': 'Bearer $idToken',
      },
      body: jsonEncode({
        'storeLat': storeLat,
        'storeLng': storeLng,
        'userLat': userLat,
        'userLng': userLng,
        if (vendorId != null && vendorId.trim().isNotEmpty) 'vendorId': vendorId.trim(),
        if (cityId != null && cityId.trim().isNotEmpty) 'cityId': cityId.trim().toLowerCase(),
        if (subtotal != null) 'subtotal': subtotal,
        if (items != null && items.isNotEmpty) 'items': items.map((item) => item.toJson()).toList(),
      }),
    );

    final payload = jsonDecode(response.body);
    if (response.statusCode < 200 || response.statusCode >= 300) {
      final msg = payload is Map<String, dynamic>
          ? (payload['message']?.toString() ?? 'Distance API failed')
          : 'Distance API failed';
      throw Exception(msg);
    }

    if (payload is! Map<String, dynamic>) {
      throw Exception('Invalid response format from distance API');
    }

    final data = payload['data'] as Map<String, dynamic>?;
    if (data == null) throw Exception('Missing data in distance response');
    final pricing = data['pricing'] as Map<String, dynamic>?;
    final rawOtherFeeBreakdown = pricing?['otherFeeBreakdown'] as List<dynamic>?;
    final otherFeeBreakdown = rawOtherFeeBreakdown
        ?.whereType<Map>()
        .map((entry) {
          final record = Map<String, dynamic>.from(entry);
          final amount = (record['amount'] as num?)?.toDouble() ?? 0;
          if (amount <= 0) return null;
          return DeliveryFeeBreakdownItem(
            key: (record['key'] as String?)?.trim() ?? 'extra',
            label: (record['label'] as String?)?.trim().isNotEmpty == true
                ? (record['label'] as String)
                : 'Extra fee',
            amount: amount,
          );
        })
        .whereType<DeliveryFeeBreakdownItem>()
        .toList();

    return DeliveryDistanceResult(
      distanceKm: (data['distanceKm'] as num?)?.toDouble() ?? 0.0,
      distanceMeters: (data['distanceMeters'] as num?)?.toInt() ?? 0,
      durationSeconds: (data['durationSeconds'] as num?)?.toInt() ?? 0,
      deliveryFee: (pricing?['deliveryFee'] as num?)?.toDouble(),
      rawDeliveryFee: (pricing?['rawDeliveryFee'] as num?)?.toDouble(),
      platformFee: (pricing?['platformFee'] as num?)?.toDouble(),
      otherFee: (pricing?['otherFee'] as num?)?.toDouble(),
      otherFeeBreakdown: otherFeeBreakdown,
      total: (pricing?['total'] as num?)?.toDouble(),
      freeDelivery: pricing?['freeDelivery'] as bool?,
    );
  }
}
