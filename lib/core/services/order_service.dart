// Persists user orders to Firestore and creates vendor inbox projections.
import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'dart:math' as math;
import '../models/cart_item.dart';
import '../models/order.dart';
import '../models/order_status.dart';
import '../models/user.dart';
import 'delivery_distance_service.dart';

class OrderService {
  OrderService({FirebaseFirestore? firestore, DeliveryDistanceService? distanceService})
      : _firestore = firestore ?? FirebaseFirestore.instance,
        _distanceService = distanceService ?? DeliveryDistanceService();

  final FirebaseFirestore _firestore;
  final DeliveryDistanceService _distanceService;

  static const double _flatDeliveryFee = 20;
  static const double _flatDeliveryKmCap = 3;
  static const double _deliveryRateAboveCap = 8;
  static const double _platformFeeBase = 10;
  static const double _platformFeeMax = 10;
  static const double _otherFeeMax = 10;
  static const double _minZudexProfit = 20;
  static const double _defaultCommissionPercent = 20;
  static const double _minOrderSubtotal = 100.0;
  static const double _minZudexEarningForFreeDelivery = 40.0;

  Future<Order> placeOrder({
    required AppUser user,
    required List<CartItem> items,
    required double subtotal,
    required double discount,
    required double deliveryFee,
    required double grandTotal,
    required String deliveryAddress,
    double? deliveryLat,
    double? deliveryLng,
    required String paymentMethod,
  }) async {
    if (items.isEmpty) {
      throw FirebaseException(plugin: 'cloud_firestore', message: 'Cart is empty.');
    }

    final vendorId = items.first.product.vendorId;
    if (vendorId.trim().isEmpty) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'invalid-vendor',
        message: 'Store information is missing for selected product.',
      );
    }
    final hasMultipleVendors = items.any((item) => item.product.vendorId != vendorId);
    if (hasMultipleVendors) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        message: 'Please place separate orders for different stores.',
      );
    }

    // Minimum order check — must match server-side constant
    if (subtotal < _minOrderSubtotal) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'min-order-required',
        message: 'Minimum order amount is ₹${_minOrderSubtotal.toStringAsFixed(0)}.',
      );
    }

    final now = DateTime.now();
    final orderRef = _firestore.collection('orders').doc();
    final orderId = orderRef.id;
    final vendorRef = _firestore.collection('vendors').doc(vendorId);
    final eventRef = orderRef.collection('events').doc();
    final vendorInboxRef = _firestore.collection('vendor_inbox').doc(vendorId).collection('orders').doc(orderId);
    final vendorProductsRef = _firestore.collection('vendors').doc(vendorId).collection('products');

    final itemsPayload = items
        .map((item) => {
              'productId': item.product.id,
              'vendorId': item.product.vendorId,
              'name': item.product.name,
              'imageUrl': item.product.imageUrl,
              'price': item.product.price,
              'quantity': item.quantity,
              'note': item.note,
            })
        .toList();

    var computedGrandTotal = grandTotal;

    // ── Pre-fetch vendor location & resolve road distance (server-side Google Maps)
    // This runs outside the Firestore transaction so we can call the Cloud Function.
    // Falls back to Haversine if the function is unavailable.
    double precomputedDistanceKm = 0.0;
    double? prequotedDeliveryFee;
    double? prequotedRawDeliveryFee;
    double? prequotedPlatformFee;
    double? prequotedOtherFee;
    bool? prequotedFreeDelivery;
    {
      final vendorPreSnap = await _firestore.collection('vendors').doc(vendorId).get();
      final vendorPreData = vendorPreSnap.data() ?? const <String, dynamic>{};
      final rawPreLoc = vendorPreData['location'];
      final vendorPreLoc =
          rawPreLoc is Map ? Map<String, dynamic>.from(rawPreLoc) : const <String, dynamic>{};
      final preVendorLat = (vendorPreLoc['lat'] as num?)?.toDouble() ?? 0.0;
      final preVendorLng = (vendorPreLoc['lng'] as num?)?.toDouble() ?? 0.0;

      final uLat = deliveryLat ?? 0.0;
      final uLng = deliveryLng ?? 0.0;
      final quoteSubtotal = (subtotal - discount).clamp(0, double.infinity).toDouble();

      if (deliveryLat != null && deliveryLng != null && (preVendorLat != 0 || preVendorLng != 0)) {
        try {
          final result = await _distanceService.getDistance(
            storeLat: preVendorLat,
            storeLng: preVendorLng,
            userLat: uLat,
            userLng: uLng,
            vendorId: vendorId,
            subtotal: quoteSubtotal,
            items: items
                .map((item) => DeliveryQuoteItem(
                      productId: item.product.id,
                      lineSubtotal: item.totalPrice,
                    ))
                .toList(),
          );
          precomputedDistanceKm = result.distanceKm;
          prequotedDeliveryFee = result.deliveryFee;
          prequotedRawDeliveryFee = result.rawDeliveryFee;
          prequotedPlatformFee = result.platformFee;
          prequotedOtherFee = result.otherFee;
          prequotedFreeDelivery = result.freeDelivery;
        } catch (_) {
          // Cloud Function unavailable — fall back to straight-line distance.
          precomputedDistanceKm = _haversineDistanceKm(
            fromLat: preVendorLat,
            fromLng: preVendorLng,
            toLat: uLat,
            toLng: uLng,
          );
        }
      }
    }

    try {
      await _firestore.runTransaction((transaction) async {
        final vendorSnapshot = await transaction.get(vendorRef);
        final vendorData = vendorSnapshot.data() ?? const <String, dynamic>{};
        final rawLocation = vendorData['location'];
        final vendorLocation = rawLocation is Map
            ? Map<String, dynamic>.from(rawLocation)
            : const <String, dynamic>{};
        final vendorLat = (vendorLocation['lat'] as num?)?.toDouble() ?? 0;
        final vendorLng = (vendorLocation['lng'] as num?)?.toDouble() ?? 0;

        final itemTotal = subtotal.clamp(0, double.infinity);
        final productTotal = (subtotal - discount).clamp(0, double.infinity);

        double weightedCommissionAmountOnSubtotal = 0;
        for (final item in items) {
          final productSnap = await transaction.get(vendorProductsRef.doc(item.product.id));
          final productData = productSnap.data() ?? const <String, dynamic>{};
          final commissionPercent = (productData['commissionPercent'] as num?)?.toDouble() ?? _defaultCommissionPercent;
          weightedCommissionAmountOnSubtotal += item.totalPrice * (commissionPercent / 100);
        }

        final weightedCommissionPercent =
            itemTotal > 0 ? (weightedCommissionAmountOnSubtotal / itemTotal) * 100 : _defaultCommissionPercent;

        final distanceKm = precomputedDistanceKm > 0
            ? precomputedDistanceKm
            : _haversineDistanceKm(
                fromLat: vendorLat,
                fromLng: vendorLng,
                toLat: deliveryLat ?? vendorLat,
                toLng: deliveryLng ?? vendorLng,
              );
        final rawDeliveryFee = prequotedRawDeliveryFee ?? _calculateDeliveryFee(distanceKm);

        final vendorCommissionAmount = productTotal * (weightedCommissionPercent / 100);
        var platformFee = prequotedPlatformFee ?? _platformFeeBase;
        var otherFee = prequotedOtherFee ?? 0.0;

        var shortfall = _minZudexProfit - (vendorCommissionAmount + platformFee);
        if (prequotedPlatformFee == null || prequotedOtherFee == null) {
          if (shortfall > 0) {
            final platformBoost = math.min(_platformFeeMax - _platformFeeBase, shortfall);
            platformFee += platformBoost;
            shortfall -= platformBoost;
          }
          if (shortfall > 0) {
            final otherBoost = math.min(_otherFeeMax, shortfall);
            otherFee += otherBoost;
            shortfall -= otherBoost;
          }
        }

        final zudexGrossEarning = vendorCommissionAmount + platformFee + otherFee;
        final netZudexIfFreeDelivery = zudexGrossEarning - rawDeliveryFee;
        final freeDelivery = prequotedFreeDelivery ??
            (productTotal >= _minOrderSubtotal &&
                netZudexIfFreeDelivery >= _minZudexEarningForFreeDelivery);
        final deliveryFeeToUser = prequotedDeliveryFee ?? (freeDelivery ? 0.0 : rawDeliveryFee);
        final riderPayout = rawDeliveryFee; // rider always gets paid
        final zudexTotalEarning = freeDelivery ? netZudexIfFreeDelivery : zudexGrossEarning;
        final vendorPayout =
          (productTotal - vendorCommissionAmount).clamp(0, double.infinity).toDouble();
        final totalUserPay = productTotal + deliveryFeeToUser + platformFee + otherFee;
        final isCod = paymentMethod.trim().toUpperCase() == 'COD';

        computedGrandTotal = totalUserPay;

        transaction.set(orderRef, {
          'orderId': orderId,
          'customerId': user.id,
          'vendorId': vendorId,
          'customerSnapshot': {
            'name': user.displayName,
            'phone': user.phoneNumber,
          },
          'vendorSnapshot': {
            'shopName': (vendorData['shopName'] as String?) ?? 'Zudex Store',
            'phone': (vendorData['phone'] as String?) ?? '',
            'location': {
              'lat': vendorLat,
              'lng': vendorLng,
              'formattedAddress': (vendorLocation['formattedAddress'] as String?) ?? ((vendorData['address'] as String?) ?? ''),
            },
          },
          'deliveryAddressSnapshot': {
            'label': 'Home',
            'formattedAddress': deliveryAddress,
            'lat': deliveryLat,
            'lng': deliveryLng,
          },
          // Normalized routing points used by dispatch + rider map flows.
          'pickupLocation': {
            'lat': vendorLat,
            'lng': vendorLng,
          },
          'deliveryLocation': {
            'lat': deliveryLat,
            'lng': deliveryLng,
          },
          'dropLocation': {
            'lat': deliveryLat,
            'lng': deliveryLng,
          },
          'items': itemsPayload,
          'pricing': {
            'itemTotal': itemTotal,
            'productTotal': productTotal,
            'deliveryFee': deliveryFeeToUser,
            'platformFee': platformFee,
            'otherFee': otherFee,
            'taxes': 0,
            'discount': discount,
            'grandTotal': totalUserPay,
            'distanceKm': distanceKm,
            'commissionPercentWeighted': weightedCommissionPercent,
            'freeDelivery': freeDelivery,
          },
          'financials': {
            'productTotal': productTotal,
            'distanceKm': distanceKm,
            'commissionPercent': weightedCommissionPercent,
            'vendorCommissionAmount': vendorCommissionAmount,
            'vendorPayout': vendorPayout,
            'riderPayout': riderPayout,
            'deliveryFeeCharged': deliveryFeeToUser,
            'rawDeliveryFee': rawDeliveryFee,
            'freeDelivery': freeDelivery,
            'platformFee': platformFee,
            'otherFee': otherFee,
            'zudexTotalEarning': zudexTotalEarning,
            'codCollectAmount': isCod ? totalUserPay : 0,
            'belowProfitGuarantee': shortfall > 0,
            'settlementStatus': 'pending',
            'settledAt': null,
          },
          'payment': {
            'method': paymentMethod,
            'status': isCod ? 'awaiting_collection' : 'pending',
            'transactionId': null,
            'codCollectAmount': isCod ? totalUserPay : 0,
            'collectedByRiderId': null,
            'collectedAt': null,
          },
          'status': 'placed',
          'cancelReason': null,
          'etaMinutes': 30,
          'timeline': [
            {
              'status': 'placed',
              'message': 'Order placed successfully',
              'timestamp': Timestamp.fromDate(now),
            }
          ],
          'createdAt': FieldValue.serverTimestamp(),
          'acceptedAt': null,
          'readyAt': null,
          'riderAssignedAt': null,
          'pickedUpAt': null,
          'deliveredAt': null,
          'cancelledAt': null,
          'updatedAt': FieldValue.serverTimestamp(),
        });

        transaction.set(eventRef, {
          'action': 'placed',
          'actorType': 'customer',
          'actorId': user.id,
          'note': 'Order placed from user app',
          'timestamp': FieldValue.serverTimestamp(),
        });

        transaction.set(vendorInboxRef, {
          'orderId': orderId,
          'customerId': user.id,
          'vendorId': vendorId,
          'status': 'placed',
          'grandTotal': totalUserPay,
          'vendorPayout': vendorPayout,
          'deliveryFee': rawDeliveryFee,
          'itemCount': items.fold<int>(0, (totalCount, item) => totalCount + item.quantity),
          'deliveryAddress': deliveryAddress,
          'paymentMethod': paymentMethod,
          'createdAt': FieldValue.serverTimestamp(),
          'updatedAt': FieldValue.serverTimestamp(),
        }, SetOptions(merge: true));
      });
    } on FirebaseException {
      rethrow;
    } catch (e) {
      throw FirebaseException(
        plugin: 'cloud_firestore',
        code: 'order-placement-failed',
        message: e.toString().replaceFirst('Exception: ', ''),
      );
    }

    return Order(
      id: orderId,
      userId: user.id,
      vendorId: vendorId,
      items: items,
      total: computedGrandTotal,
      address: deliveryAddress,
      status: OrderStatus.created,
      placedAt: now,
      timeline: [
        OrderStep(
          status: OrderStatus.created,
          timestamp: now,
          message: 'Order placed successfully',
        ),
      ],
      paymentMethod: paymentMethod,
      etaMinutes: 30,
    );
  }

  double _calculateDeliveryFee(double distanceKm) {
    if (distanceKm <= 0) return _flatDeliveryFee;
    if (distanceKm <= _flatDeliveryKmCap) return _flatDeliveryFee;
    return (distanceKm * _deliveryRateAboveCap).ceilToDouble();
  }

  double _haversineDistanceKm({
    required double fromLat,
    required double fromLng,
    required double toLat,
    required double toLng,
  }) {
    const earthRadiusKm = 6371.0;
    final dLat = _toRadians(toLat - fromLat);
    final dLng = _toRadians(toLng - fromLng);
    final a = math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(_toRadians(fromLat)) *
            math.cos(_toRadians(toLat)) *
            math.sin(dLng / 2) *
            math.sin(dLng / 2);
    final c = 2 * math.atan2(math.sqrt(a), math.sqrt(1 - a));
    return earthRadiusKm * c;
  }

  double _toRadians(double degrees) => degrees * (math.pi / 180.0);

  Stream<List<Order>> streamUserOrders(String userId) {
    if (userId.trim().isEmpty) {
      return Stream.value(const []);
    }

    return _firestore
        .collection('orders')
        .where('customerId', isEqualTo: userId)
        .snapshots()
        .map((snapshot) {
      final orders = snapshot.docs.map((doc) => Order.fromFirestore(doc.id, doc.data())).toList();
      orders.sort((a, b) => b.placedAt.compareTo(a.placedAt));
      return orders;
    });
  }

  Stream<Order?> streamOrderById({
    required String orderId,
    required String userId,
  }) {
    if (orderId.trim().isEmpty || userId.trim().isEmpty) {
      return Stream.value(null);
    }

    return _firestore.collection('orders').doc(orderId).snapshots().map((doc) {
      final data = doc.data();
      if (!doc.exists || data == null) {
        return null;
      }
      if ((data['customerId'] as String?) != userId) {
        return null;
      }
      return Order.fromFirestore(doc.id, data);
    });
  }
}
