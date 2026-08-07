// Wires up Riverpod providers for services, controllers, and app state.
import 'dart:async';
import 'dart:convert';
import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:shared_preferences/shared_preferences.dart';
import '../core/models/cart_item.dart';
import '../core/models/order.dart';
import '../core/models/product.dart';
import '../core/models/user.dart';
import '../core/services/auth_service.dart';
import '../core/services/data_service.dart';
import '../core/services/location_service.dart';
import '../core/services/places_service.dart';
import '../core/services/notification_service.dart';
import '../core/services/order_service.dart';
import '../core/services/storage_service.dart';
import '../core/utils/formatters.dart';

final authServiceProvider = Provider<AuthService>((ref) {
  final auth = AuthService(firebaseAuth: FirebaseAuth.instance);
  ref.onDispose(auth.dispose);
  return auth;
});

final authStateProvider = StreamProvider<AppUser?>((ref) {
  final service = ref.watch(authServiceProvider);
  return service.authStateChanges;
});

final currentUserProvider = Provider<AppUser?>((ref) {
  final asyncValue = ref.watch(authStateProvider);
  return asyncValue.maybeWhen(data: (user) => user, orElse: () => null);
});

final locationServiceProvider = Provider<LocationService>((ref) => LocationService());

final currentLocationProvider = FutureProvider<String>((ref) async {
  final service = ref.watch(locationServiceProvider);
  return service.getCurrentAddress();
});

final fullDetailedLocationProvider = FutureProvider<String>((ref) async {
  final service = ref.watch(locationServiceProvider);
  return service.getCurrentDetailedAddress();
});

final placesServiceProvider = Provider<PlacesService>((ref) => PlacesService());

final placePhotoProvider = FutureProvider.family<String?, LatLng>((ref, coordinates) async {
  final service = ref.watch(placesServiceProvider);
  return service.getPlacePhotoUrl(coordinates);
});

/// Swiggy/Blinkit style location: "Near [Landmark], [Area]"
final swiggyStyleLocationProvider = FutureProvider<String>((ref) async {
  final locationService = ref.watch(locationServiceProvider);

  try {
    // Single GPS + server-side reverse geocode for accurate location string.
    final coordinates = await locationService.getCurrentPosition();
    final areaAddress = await locationService.getAddressFromCoordinates(coordinates);

    // Treat 'Location not found' as empty so we don't display that string.
    final addressValid = areaAddress.isNotEmpty && areaAddress != 'Location not found';

    if (addressValid) {
      return areaAddress;
    }

    return 'Location not available';
  } catch (_) {
    // Permission denied or GPS error — home page error() shows city name.
    rethrow;
  }
});

final dataServiceProvider = Provider<DataService>((ref) => DataService());

final orderServiceProvider = Provider<OrderService>((ref) => OrderService());

final storageServiceProvider = Provider<StorageService>((ref) => StorageService());

final notificationServiceProvider = Provider<NotificationService>((ref) {
  return NotificationService();
});

class CartController extends StateNotifier<List<CartItem>> {
  CartController() : super(const []) {
    unawaited(_restoreCart());
  }

  static const String _cartStorageKey = 'zudex_user_cart_v1';

  Future<void> _restoreCart() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final raw = prefs.getString(_cartStorageKey);
      if (raw == null || raw.trim().isEmpty) return;

      final decoded = jsonDecode(raw);
      if (decoded is! List) return;

      final restored = <CartItem>[];
      for (final entry in decoded) {
        if (entry is! Map) continue;
        final map = Map<String, dynamic>.from(entry.cast<dynamic, dynamic>());
        final productRaw = map['product'];
        if (productRaw is! Map) continue;
        final productMap = Map<String, dynamic>.from(productRaw.cast<dynamic, dynamic>());
        final product = _productFromMap(productMap);
        if (product == null) continue;
        final qty = _toInt(map['quantity']) ?? 1;
        if (qty <= 0) continue;
        restored.add(
          CartItem(
            product: product,
            quantity: qty,
            note: map['note']?.toString(),
          ),
        );
      }

      if (restored.isNotEmpty) {
        state = restored;
      }
    } catch (_) {
      // If cache is malformed, ignore and continue with empty cart.
    }
  }

  Future<void> _persistCart() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      if (state.isEmpty) {
        await prefs.remove(_cartStorageKey);
        return;
      }
      final payload = state
          .map(
            (item) => <String, dynamic>{
              'product': _productToMap(item.product),
              'quantity': item.quantity,
              'note': item.note,
            },
          )
          .toList();
      await prefs.setString(_cartStorageKey, jsonEncode(payload));
    } catch (_) {
      // Best-effort persistence; skip errors to keep cart usable.
    }
  }

  void _setStateAndPersist(List<CartItem> items) {
    state = items;
    unawaited(_persistCart());
  }

  int? _toInt(dynamic value) {
    if (value is int) return value;
    if (value is num) return value.toInt();
    if (value is String) return int.tryParse(value);
    return null;
  }

  double _toDouble(dynamic value, {double fallback = 0}) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value) ?? fallback;
    return fallback;
  }

  double? _toNullableDouble(dynamic value) {
    if (value == null) return null;
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }

  Map<String, dynamic> _productToMap(Product product) {
    return <String, dynamic>{
      'id': product.id,
      'vendorId': product.vendorId,
      'name': product.name,
      'category': product.category,
      'subcategory': product.subcategory,
      'imageUrl': product.imageUrl,
      'price': product.price,
      'rating': product.rating,
      'stock': product.stock,
      'description': product.description,
      'stockUnit': product.stockUnit,
      'status': product.status,
      'approvalStatus': product.approvalStatus,
      'hasMrp': product.hasMrp,
      'mrp': product.mrp,
      'hasSellerDiscount': product.hasSellerDiscount,
      'sellerDiscountPercent': product.sellerDiscountPercent,
      'listPrice': product.listPrice,
      'isPopular': product.isPopular,
    };
  }

  Product? _productFromMap(Map<String, dynamic> map) {
    final id = (map['id'] ?? '').toString().trim();
    final vendorId = (map['vendorId'] ?? '').toString().trim();
    final name = (map['name'] ?? '').toString().trim();
    if (id.isEmpty || vendorId.isEmpty || name.isEmpty) {
      return null;
    }

    return Product(
      id: id,
      vendorId: vendorId,
      name: name,
      category: (map['category'] ?? 'General').toString(),
      subcategory: (map['subcategory'] ?? '').toString(),
      imageUrl: (map['imageUrl'] ?? '').toString(),
      price: _toDouble(map['price']),
      rating: _toDouble(map['rating']),
      stock: _toInt(map['stock']) ?? 0,
      description: (map['description'] ?? '').toString(),
      stockUnit: (map['stockUnit'] ?? 'unit').toString(),
      status: (map['status'] ?? '').toString(),
      approvalStatus: (map['approvalStatus'] ?? '').toString(),
      hasMrp: map['hasMrp'] == true,
      mrp: _toNullableDouble(map['mrp']),
      hasSellerDiscount: map['hasSellerDiscount'] == true,
      sellerDiscountPercent: _toNullableDouble(map['sellerDiscountPercent']),
      listPrice: _toNullableDouble(map['listPrice']),
      isPopular: map['isPopular'] == true,
    );
  }

  void addProduct(Product product) {
    final index = state.indexWhere((item) => item.product.id == product.id);
    if (index >= 0) {
      final updated = [...state];
      updated[index] = updated[index].copyWith(quantity: updated[index].quantity + 1);
      _setStateAndPersist(updated);
    } else {
      _setStateAndPersist([...state, CartItem(product: product, quantity: 1)]);
    }
  }

  void updateQuantity(Product product, int quantity) {
    if (quantity <= 0) {
      removeProduct(product);
      return;
    }
    final index = state.indexWhere((item) => item.product.id == product.id);
    if (index >= 0) {
      final updated = [...state];
      updated[index] = updated[index].copyWith(quantity: quantity);
      _setStateAndPersist(updated);
    }
  }

  void removeProduct(Product product) {
    _setStateAndPersist(state.where((item) => item.product.id != product.id).toList());
  }

  void clear() {
    _setStateAndPersist(const []);
  }

  double get subtotal => state.fold<double>(0.0, (total, item) => total + item.totalPrice);

  double get discount => 0.0;

  double get deliveryFee => 0.0;

  double get total => subtotal;

  String get totalFormatted => formatCurrency(total);
}

final cartProvider = StateNotifierProvider<CartController, List<CartItem>>((ref) => CartController());

final cartSummaryProvider = Provider<CartSummary>((ref) {
  final items = ref.watch(cartProvider);
  final subtotal = items.fold<double>(0.0, (total, item) => total + item.totalPrice);
  final discount = 0.0;
  final deliveryFee = 0.0;
  final total = subtotal;
  return CartSummary(
    subtotal: subtotal,
    discount: discount,
    deliveryFee: deliveryFee,
    total: total,
  );
});

class CartSummary {
  CartSummary({
    required this.subtotal,
    required this.discount,
    required this.deliveryFee,
    required this.total,
  });

  final double subtotal;
  final double discount;
  final double deliveryFee;
  final double total;
}

class OrdersController extends StateNotifier<List<Order>> {
  OrdersController() : super(const []);

  void addOrder(Order order) {
    state = [...state, order];
  }

  void updateOrder(Order order) {
    state = [
      for (final existing in state)
        if (existing.id == order.id) order else existing,
    ];
  }
}

final ordersProvider = StateNotifierProvider<OrdersController, List<Order>>((ref) => OrdersController());

final persistedOrdersProvider = StreamProvider<List<Order>>((ref) {
  final currentUser = ref.watch(currentUserProvider);
  if (currentUser == null) {
    return Stream.value(const <Order>[]);
  }
  final orderService = ref.watch(orderServiceProvider);
  return orderService.streamUserOrders(currentUser.id);
});

final effectiveOrdersProvider = Provider<List<Order>>((ref) {
  final localOrders = ref.watch(ordersProvider);
  final persistedOrders = ref.watch(persistedOrdersProvider).valueOrNull ?? const <Order>[];

  final merged = <String, Order>{
    for (final order in localOrders) order.id: order,
    for (final order in persistedOrders) order.id: order,
  };

  final results = merged.values.toList();
  results.sort((a, b) => b.placedAt.compareTo(a.placedAt));
  return results;
});

final orderByIdProvider = Provider.family<Order?, String>((ref, id) {
  final orders = ref.watch(effectiveOrdersProvider);
  for (final order in orders) {
    if (order.id == id) {
      return order;
    }
  }
  return null;
});

/// Direct per-document Firestore stream for a single order.
/// Use this on the tracking page so status/timeline updates propagate immediately
/// without depending on the composite-index list query.
final liveOrderByIdProvider = StreamProvider.family<Order?, String>((ref, orderId) {
  final currentUser = ref.watch(currentUserProvider);
  if (currentUser == null) return Stream.value(null);
  final orderService = ref.watch(orderServiceProvider);
  return orderService.streamOrderById(orderId: orderId, userId: currentUser.id);
});
