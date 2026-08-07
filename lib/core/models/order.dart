// Models order information with timeline details for tracking progress.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'cart_item.dart';
import 'product.dart';
import 'order_status.dart';

class OrderStep {
  const OrderStep({
    required this.status,
    required this.timestamp,
    this.message,
  });

  final OrderStatus status;
  final DateTime timestamp;
  final String? message;

  Map<String, dynamic> toMap() {
    return {
      'status': status.firestoreValue,
      'message': message,
      'timestamp': Timestamp.fromDate(timestamp),
    };
  }

  factory OrderStep.fromMap(Map<String, dynamic> map) {
    return OrderStep(
      status: OrderStatusX.fromFirestore(map['status'] as String?),
      timestamp: _readDateTime(map['timestamp']),
      message: map['message'] as String?,
    );
  }
}

class Order {
  const Order({
    required this.id,
    required this.userId,
    required this.vendorId,
    required this.items,
    required this.total,
    required this.address,
    required this.status,
    required this.placedAt,
    this.timeline = const [],
    this.paymentMethod = 'COD',
    this.etaMinutes = 30,
    this.assignedRiderId,
    this.riderName,
    this.riderPhone,
    this.riderPhotoUrl,
    this.riderAssignedAt,
    this.deliveryFee,
    this.platformFee,
    this.otherFee,
    this.subtotal,
    this.customerDeliveryCode,
    this.cancelReason,
  });

  final String id;
  final String userId;
  final String vendorId;
  final List<CartItem> items;
  final double total;
  final String address;
  final OrderStatus status;
  final DateTime placedAt;
  final List<OrderStep> timeline;
  final String paymentMethod;
  final int etaMinutes;
  final String? assignedRiderId;
  final String? riderName;
  final String? riderPhone;
  final String? riderPhotoUrl;
  final DateTime? riderAssignedAt;
  // Fee breakdown (null for legacy orders created before this field was added)
  final double? deliveryFee;
  final double? platformFee;
  final double? otherFee;
  final double? subtotal;
  final String? customerDeliveryCode;
  final String? cancelReason;

  Order copyWith({
    OrderStatus? status,
    List<OrderStep>? timeline,
    String? assignedRiderId,
    String? riderName,
    String? riderPhone,
    String? riderPhotoUrl,
    DateTime? riderAssignedAt,
    String? customerDeliveryCode,
    String? cancelReason,
  }) {
    return Order(
      id: id,
      userId: userId,
      vendorId: vendorId,
      items: items,
      total: total,
      address: address,
      status: status ?? this.status,
      placedAt: placedAt,
      timeline: timeline ?? this.timeline,
      paymentMethod: paymentMethod,
      etaMinutes: etaMinutes,
      assignedRiderId: assignedRiderId ?? this.assignedRiderId,
      riderName: riderName ?? this.riderName,
      riderPhone: riderPhone ?? this.riderPhone,
      riderPhotoUrl: riderPhotoUrl ?? this.riderPhotoUrl,
      riderAssignedAt: riderAssignedAt ?? this.riderAssignedAt,
      deliveryFee: deliveryFee,
      platformFee: platformFee,
      otherFee: otherFee,
      subtotal: subtotal,
      customerDeliveryCode: customerDeliveryCode ?? this.customerDeliveryCode,
      cancelReason: cancelReason ?? this.cancelReason,
    );
  }

  Map<String, dynamic> toMap() {
    return {
      'orderId': id,
      'customerId': userId,
      'vendorId': vendorId,
      'items': items
          .map(
            (item) => {
              'productId': item.product.id,
              'vendorId': item.product.vendorId,
              'name': item.product.name,
              'price': item.product.price,
              'quantity': item.quantity,
              'imageUrl': item.product.imageUrl,
              'note': item.note,
            },
          )
          .toList(),
      'pricing': {
        'grandTotal': total,
      },
      'deliveryAddressSnapshot': {
        'formattedAddress': address,
      },
      'payment': {
        'method': paymentMethod,
      },
      'status': status.firestoreValue,
      'cancelReason': cancelReason,
      'timeline': timeline.map((step) => step.toMap()).toList(),
      'createdAt': Timestamp.fromDate(placedAt),
      'updatedAt': Timestamp.fromDate(placedAt),
    };
  }

  factory Order.fromFirestore(String id, Map<String, dynamic> map) {
    final rawItems = (map['items'] as List<dynamic>? ?? const []);
    final parsedItems = rawItems.map((entry) {
      final item = Map<String, dynamic>.from(entry as Map);
      final priceValue = item['price'];
      final quantityValue = item['quantity'];
      return CartItem(
        product: Product(
          id: (item['productId'] as String?) ?? '',
          vendorId: (item['vendorId'] as String?) ?? ((map['vendorId'] as String?) ?? ''),
          name: (item['name'] as String?) ?? 'Product',
          category: (item['category'] as String?) ?? 'Groceries',
          imageUrl: (item['imageUrl'] as String?) ?? '',
          price: priceValue is num ? priceValue.toDouble() : 0,
          rating: 0,
          stock: 0,
          description: (item['description'] as String?) ?? '',
          isPopular: false,
        ),
        quantity: quantityValue is num ? quantityValue.toInt() : 1,
        note: item['note'] as String?,
      );
    }).toList();

    final pricing = Map<String, dynamic>.from(map['pricing'] as Map? ?? const {});
    final addressMap = Map<String, dynamic>.from(map['deliveryAddressSnapshot'] as Map? ?? const {});
    final payment = Map<String, dynamic>.from(map['payment'] as Map? ?? const {});
    final timelineRaw = (map['timeline'] as List<dynamic>? ?? const []);
    final timeline = timelineRaw
        .map((entry) => OrderStep.fromMap(Map<String, dynamic>.from(entry as Map)))
        .toList();

    // Extract rider information if available
    final riderSnapshot = Map<String, dynamic>.from(map['assignedRiderSnapshot'] as Map? ?? const {});
    final assignedRiderId = (map['assignedRiderId'] as String?);

    final grandTotal = pricing['grandTotal'];
    final createdAt = _readDateTime(map['createdAt']);

    return Order(
      id: id,
      userId: (map['customerId'] as String?) ?? '',
      vendorId: (map['vendorId'] as String?) ?? '',
      items: parsedItems,
      total: grandTotal is num ? grandTotal.toDouble() : 0,
      address: (addressMap['formattedAddress'] as String?) ?? 'Address unavailable',
      status: OrderStatusX.fromFirestore(map['status'] as String?),
      placedAt: createdAt,
      timeline: timeline,
      paymentMethod: (payment['method'] as String?) ?? 'COD',
      etaMinutes: _readEtaMinutes(map['etaMinutes']),
      assignedRiderId: assignedRiderId,
      riderName: _readString(riderSnapshot['name']) ?? _readString(map['assignedRiderName']),
      riderPhone: _readString(riderSnapshot['phone']) ??
          _readString(riderSnapshot['phoneNumber']) ??
          _readString(map['assignedRiderPhone']) ??
          _readString(map['riderPhone']),
      riderPhotoUrl: _readString(riderSnapshot['photoUrl']) ?? _readString(map['assignedRiderPhotoUrl']),
      riderAssignedAt: _readNullableDateTime(map['riderAssignedAt']),
      deliveryFee: (pricing['deliveryFee'] as num?)?.toDouble(),
      platformFee: (pricing['platformFee'] as num?)?.toDouble(),
      otherFee: (pricing['otherFee'] as num?)?.toDouble(),
      subtotal: (pricing['productTotal'] as num?)?.toDouble() ??
          (pricing['itemTotal'] as num?)?.toDouble(),
      customerDeliveryCode: _readString(map['customerDeliveryCode']),
      cancelReason: _readCancelReason(map),
    );
  }
}

String? _readCancelReason(Map<String, dynamic> map) {
  final direct = _readString(map['cancelReason']);
  if (direct != null) return direct;

  final adminOverride = Map<String, dynamic>.from(map['adminOverride'] as Map? ?? const {});
  return _readString(adminOverride['reason']);
}

String? _readString(dynamic value) {
  if (value == null) return null;
  final text = value.toString().trim();
  if (text.isEmpty) return null;
  return text;
}

DateTime _readDateTime(dynamic value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return DateTime.now();
}

DateTime? _readNullableDateTime(dynamic value) {
  if (value is Timestamp) return value.toDate();
  if (value is DateTime) return value;
  return null;
}

int _readEtaMinutes(dynamic value) {
  if (value is num) return value.toInt();
  return 0;
}
