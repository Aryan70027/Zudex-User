// Facilitates address selection, payment choice, and order placement.
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/cart_item.dart';
import '../../core/services/delivery_distance_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/models/user.dart';
import '../../core/utils/formatters.dart';
import '../../utils/territory_validation.dart';
import '../../providers/city_provider.dart';
import '../../providers/providers.dart';

class CheckoutPage extends ConsumerStatefulWidget {
  const CheckoutPage({super.key});

  @override
  ConsumerState<CheckoutPage> createState() => _CheckoutPageState();
}

class _CheckoutPageState extends ConsumerState<CheckoutPage> {
  String _selectedPayment = 'COD';
  int _selectedAddressIndex = 0;
  bool _placingOrder = false;

  Future<void> _handleSystemBack() async {
    if (context.canPop()) {
      context.pop();
      return;
    }
    context.go('/cart');
  }

  @override
  Widget build(BuildContext context) {
    final cartItems = ref.watch(cartProvider);
    final summary = ref.watch(cartSummaryProvider);
    final user = ref.watch(currentUserProvider);
    final cityState = ref.watch(cityProvider);

    if (cartItems.isEmpty) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) async {
          if (didPop) return;
          await _handleSystemBack();
        },
        child: Scaffold(
          appBar: AppBar(
            leading: IconButton(
              icon: const Icon(Icons.arrow_back_ios_new_rounded),
              onPressed: _handleSystemBack,
            ),
            title: const Text('Checkout'),
          ),
          body: Center(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.shopping_bag_outlined,
                  size: 56,
                  color: AppColors.textSecondary.withAlpha((0.5 * 255).round()),
                ),
                const SizedBox(height: 12),
                Text(
                  'Your cart is empty.',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ],
            ),
          ),
        ),
      );
    }

    final addressOptions = (user?.addresses ?? const <String>[])
        .map(_CheckoutAddressOption.fromStorage)
        .toList();
    final hasAddress = addressOptions.isNotEmpty;
    if (_selectedAddressIndex >= addressOptions.length && hasAddress) {
      _selectedAddressIndex = 0;
    }

    final bool placeOrderDisabled =
        !hasAddress || user == null || _placingOrder || summary.subtotal < 100;
    String? placeOrderDisableReason;
    if (!hasAddress) {
      placeOrderDisableReason =
          'Please add address if not added, or please select address to place order.';
    } else if (user == null) {
      placeOrderDisableReason = 'Please sign in to place order.';
    }

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _handleSystemBack();
      },
      child: Scaffold(
        appBar: AppBar(
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded),
            onPressed: _handleSystemBack,
          ),
          title: const Text('Checkout'),
        ),
        body: ListView(
        padding: const EdgeInsets.all(20),
        children: [
          Container(
            padding: const EdgeInsets.all(16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topLeft,
                end: Alignment.bottomRight,
                colors: [
                  AppColors.primary.withAlpha((0.08 * 255).round()),
                  AppColors.accent.withAlpha((0.06 * 255).round()),
                ],
              ),
              borderRadius: BorderRadius.circular(18),
              border: Border.all(color: AppColors.border),
            ),
            child: Row(
              children: [
                Container(
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(Icons.lock_clock_rounded, size: 18, color: AppColors.primaryDark),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text('Fast & secure checkout', style: Theme.of(context).textTheme.titleMedium),
                      const SizedBox(height: 2),
                      Text(
                        '${cartItems.length} items • ${formatCurrency(summary.subtotal)} items total',
                        style: Theme.of(context).textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),
          const SizedBox(height: 20),
          if ((cityState.cityName ?? '').trim().isNotEmpty)
            Container(
              margin: const EdgeInsets.only(bottom: 14),
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: AppColors.primary.withAlpha((0.08 * 255).round()),
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.primary.withAlpha((0.18 * 255).round())),
              ),
              child: Row(
                children: [
                  const Icon(Icons.location_city_rounded, color: AppColors.primaryDark, size: 18),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Ordering in ${cityState.cityName}',
                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                            color: AppColors.primaryDark,
                            fontWeight: FontWeight.w700,
                          ),
                    ),
                  ),
                ],
              ),
            ),
          Text('Delivery address', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: TextButton.icon(
              onPressed: () => context.go('/profile/edit'),
              icon: const Icon(Icons.add_location_alt_rounded),
              label: const Text('Add address'),
            ),
          ),
          if (!hasAddress)
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: AppColors.surface,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Text('No saved address found.'),
                ],
              ),
            )
          else
            ...List.generate(addressOptions.length, (index) {
              final address = addressOptions[index];
              final selected = _selectedAddressIndex == index;
              return _SelectionTile(
                title: address.title,
                subtitle: address.subtitle,
                selected: selected,
                onTap: () => setState(() => _selectedAddressIndex = index),
              );
            }),
          const SizedBox(height: 24),
          Text('Payment method', style: Theme.of(context).textTheme.titleLarge),
          const SizedBox(height: 12),
          _SelectionTile(
            title: 'UPI - Google Pay / PhonePe',
            subtitle: 'Temporarily unavailable',
            selected: _selectedPayment == 'UPI',
            onTap: () {},
          ),
          _SelectionTile(
            title: 'Cash on delivery',
            subtitle: 'Pay after you receive the order',
            selected: _selectedPayment == 'COD',
            onTap: () => setState(() => _selectedPayment = 'COD'),
          ),
          const SizedBox(height: 24),
          _FreeDeliveryBanner(subtotal: summary.subtotal),
          const SizedBox(height: 8),
          _PriceBreakdownCard(
            cartItems: cartItems,
            selectedAddress: hasAddress ? addressOptions[_selectedAddressIndex] : null,
          ),
        ],
      ),
      bottomNavigationBar: Container(
        padding: const EdgeInsets.fromLTRB(20, 12, 20, 16),
        decoration: const BoxDecoration(
          color: Colors.white,
          border: Border(top: BorderSide(color: AppColors.border)),
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (placeOrderDisabled && placeOrderDisableReason != null) ...[
              Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFFFFF7ED),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFFF59E0B)),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Padding(
                      padding: EdgeInsets.only(top: 1),
                      child: Icon(
                        Icons.info_outline_rounded,
                        size: 18,
                        color: Color(0xFFB45309),
                      ),
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            placeOrderDisableReason,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                  color: const Color(0xFF9A3412),
                                  fontWeight: FontWeight.w600,
                                ),
                          ),
                          if (!hasAddress)
                            TextButton.icon(
                              onPressed: () => context.go('/profile/edit'),
                              icon: const Icon(
                                Icons.add_location_alt_rounded,
                                size: 16,
                                color: Color(0xFFB45309),
                              ),
                              label: const Text(
                                'Add address now',
                                style: TextStyle(
                                  color: Color(0xFFB45309),
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              style: TextButton.styleFrom(
                                padding: const EdgeInsets.symmetric(horizontal: 0, vertical: 4),
                                minimumSize: const Size(0, 0),
                                tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                                alignment: Alignment.centerLeft,
                              ),
                            ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ],
            ElevatedButton(
              onPressed: placeOrderDisabled
                  ? null
                  : () => _placeOrder(user, addressOptions[_selectedAddressIndex]),
              child: _placingOrder
                  ? const SizedBox(
                      width: 22,
                      height: 22,
                      child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                    )
                  : summary.subtotal < 100
                      ? Text(
                          'Add \u20b9${(100 - summary.subtotal).ceil()} more (min \u20b9100)',
                        )
                      : const Text('Place order'),
            ),
          ],
        ),
        ),
      ),
    );
  }

  Future<void> _placeOrder(AppUser? user, _CheckoutAddressOption addressOption) async {
    if (user == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please sign in before placing your order.')),
      );
      return;
    }

    final cityState = ref.read(cityProvider);
    final selectedCityId = cityState.cityId?.trim() ?? '';
    if (selectedCityId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please select your city before checkout.')),
      );
      return;
    }

    final addressCityId = addressOption.cityId.trim();
    if (addressCityId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Please update this address from Profile so city can be verified.')),
      );
      return;
    }

    if (addressCityId != selectedCityId) {
      if (!mounted) return;
      final mismatchCity = addressOption.cityName.isEmpty ? 'another city' : addressOption.cityName;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Selected address belongs to $mismatchCity. Change city or choose matching address.')),
      );
      return;
    }

    final addressLat = addressOption.latitude;
    final addressLng = addressOption.longitude;
    if (addressLat == null || addressLng == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This address is missing map coordinates. Re-save it from Profile using map pin.'),
        ),
      );
      return;
    }

    final cartItems = ref.read(cartProvider);
    final vendorId = cartItems.isNotEmpty ? cartItems.first.product.vendorId : '';
    if (vendorId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to verify cart store city. Please refresh cart.')),
      );
      return;
    }

    final vendorMeta = await _fetchVendorCheckoutMeta(vendorId);
    if (vendorMeta == null) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to verify store status. Please try again.')),
      );
      return;
    }

    if (!vendorMeta.acceptingOrders) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('This store is currently not accepting orders. You can try again later.'),
        ),
      );
      return;
    }

    final vendorCityId = vendorMeta.cityId.trim();
    if (vendorCityId.isEmpty) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to verify store city. Please try again.')),
      );
      return;
    }

    if (vendorCityId != selectedCityId) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Your cart store belongs to another city. Clear cart or switch city to continue.')),
      );
      return;
    }

    if (addressCityId != vendorCityId) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Address city does not match store city. Choose an address in the same city.')),
      );
      return;
    }

    final addressInVendorCity = await _validateAddressInsideCity(
      cityId: vendorCityId,
      lat: addressLat,
      lng: addressLng,
    );
    if (!addressInVendorCity) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Selected address is outside store city service area. Please select a valid in-city address.'),
        ),
      );
      return;
    }

    final summary = ref.read(cartSummaryProvider);
    // Safety guard — button should already be disabled for subtotal < 100
    if (summary.subtotal < 100) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'Minimum order amount is ₹100. Add ₹${(100 - summary.subtotal).ceil()} more.',
          ),
        ),
      );
      return;
    }
    final orderService = ref.read(orderServiceProvider);
    final ordersController = ref.read(ordersProvider.notifier);
    setState(() => _placingOrder = true);
    dynamic placementError;
    
    // Step 1: Place order only
    final order = await (() async {
      try {
        return await orderService.placeOrder(
          user: user,
          items: cartItems,
          subtotal: summary.subtotal,
          discount: summary.discount,
          deliveryFee: summary.deliveryFee,
          grandTotal: summary.total,
          deliveryAddress: addressOption.deliveryAddress,
          deliveryLat: addressOption.latitude,
          deliveryLng: addressOption.longitude,
          paymentMethod: 'COD',
        );
      } catch (error) {
        placementError = error;
        return null;
      }
    })();

    if (order == null) {
      if (mounted) {
        final message = _orderErrorMessage(placementError ?? 'Unknown error');
        debugPrint('ORDER_PLACEMENT_ERROR: $placementError');
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(message),
            backgroundColor: Colors.red,
            duration: const Duration(seconds: 6),
          ),
        );
        setState(() => _placingOrder = false);
      }
      return;
    }

    // Step 2: Local state update + navigation (separate from place-order error)
    try {
      ordersController.addOrder(order);
      ref.read(cartProvider.notifier).clear();
      if (!mounted) return;
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (mounted) {
          context.go('/orders/${order.id}');
        }
      });
    } catch (error) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text('Order placed, but unable to open tracking page.'),
          backgroundColor: Colors.orange,
          duration: const Duration(seconds: 3),
        ),
      );
    } finally {
      if (mounted) {
        setState(() => _placingOrder = false);
      }
    }
  }

  Future<_VendorCheckoutMeta?> _fetchVendorCheckoutMeta(String vendorId) async {
    try {
      final doc = await FirebaseFirestore.instance.collection('vendors').doc(vendorId).get();
      final data = doc.data();
      if (data == null) return null;
      final status = (data['status'] ?? '').toString().trim().toLowerCase();
      final kycStatus = (data['kycStatus'] ?? '').toString().trim().toLowerCase();
      final isOnline = data['isOnline'] == true;
      final acceptingRaw = data['acceptingOrders'];
      final accepts = acceptingRaw == null ? isOnline : acceptingRaw == true;
      final canAcceptOrders = status == 'approved' && kycStatus == 'approved' && isOnline && accepts;
      return _VendorCheckoutMeta(
        cityId: (data['cityId'] ?? '').toString(),
        acceptingOrders: canAcceptOrders,
      );
    } catch (_) {
      return null;
    }
  }

  Future<bool> _validateAddressInsideCity({
    required String cityId,
    required double lat,
    required double lng,
  }) async {
    try {
      final cityDoc = await FirebaseFirestore.instance.collection('cities').doc(cityId).get();
      final result = validateTerritoryInCityDoc(
        cityId: cityId,
        cityData: cityDoc.data(),
        lat: lat,
        lng: lng,
      );
      return result.serviceable;
    } catch (_) {
      return false;
    }
  }

  String _orderErrorMessage(Object error) {
    if (error is FirebaseException) {
      final msg = (error.message ?? '').toLowerCase();
      switch (error.code) {
        case 'permission-denied':
          return 'Order failed [permission-denied]: ${error.message ?? 'Write blocked by Firestore rules.'}';
        case 'unavailable':
        case 'network-request-failed':
          return 'Order failed [${error.code}]: ${error.message ?? 'Network unavailable.'}';
        case 'failed-precondition':
          return 'Order failed [failed-precondition]: ${error.message ?? 'Missing index or backend precondition.'}';
        case 'invalid-vendor':
          return 'Order failed [invalid-vendor]: ${error.message ?? 'Store info missing.'}';
        case 'order-placement-failed':
          return 'Order failed [order-placement-failed]: ${error.message ?? 'Unknown placement failure.'}';
        default:
          if (msg.contains('different stores')) {
            return 'Please place separate orders for different stores.';
          }
          if (msg.contains('permission')) {
            return 'Order failed [permission]: ${error.message ?? 'Permission issue.'}';
          }
          return 'Order failed [${error.code}]: ${error.message ?? 'Unknown Firebase error.'}';
      }
    }
    final raw = error.toString().toLowerCase();
    if (raw.contains('different stores')) {
      return 'Please place separate orders for different stores.';
    }
    final original = error.toString().replaceFirst('Exception: ', '').trim();
    if (original.isNotEmpty && original.toLowerCase() != 'null') {
      return 'Order failed: $original';
    }
    return 'Order failed: Unknown error.';
  }
}

class _VendorCheckoutMeta {
  const _VendorCheckoutMeta({required this.cityId, required this.acceptingOrders});

  final String cityId;
  final bool acceptingOrders;
}

class _CheckoutAddressOption {
  const _CheckoutAddressOption({
    required this.title,
    required this.subtitle,
    required this.deliveryAddress,
    required this.cityId,
    required this.cityName,
    required this.latitude,
    required this.longitude,
  });

  final String title;
  final String subtitle;
  final String deliveryAddress;
  final String cityId;
  final String cityName;
  final double? latitude;
  final double? longitude;

  factory _CheckoutAddressOption.fromStorage(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        final type = (decoded['type'] ?? '').toString().trim();
        final addressLine = (decoded['addressLine'] ?? '').toString().trim();
        final details = (decoded['details'] ?? '').toString().trim();
        final cityName = (decoded['cityName'] ?? '').toString().trim();
        final cityId = (decoded['cityId'] ?? '').toString().trim();
        final latitude = _toDouble(decoded['lat']);
        final longitude = _toDouble(decoded['lng']);

        final typeLabel = type.isEmpty ? 'Address' : '${type[0].toUpperCase()}${type.substring(1)}';
        final title = addressLine.isEmpty ? 'Saved address' : '$typeLabel • $addressLine';

        final subtitleParts = <String>[];
        if (details.isNotEmpty) subtitleParts.add(details);
        if (cityName.isNotEmpty) subtitleParts.add(cityName);
        final subtitle = subtitleParts.isEmpty ? 'Selected for this order' : subtitleParts.join(' • ');

        final deliveryParts = <String>[];
        if (addressLine.isNotEmpty) deliveryParts.add(addressLine);
        if (details.isNotEmpty) deliveryParts.add(details);
        if (cityName.isNotEmpty) deliveryParts.add(cityName);
        final deliveryAddress = deliveryParts.isEmpty ? raw : deliveryParts.join(', ');

        return _CheckoutAddressOption(
          title: title,
          subtitle: subtitle,
          deliveryAddress: deliveryAddress,
          cityId: cityId,
          cityName: cityName,
          latitude: latitude,
          longitude: longitude,
        );
      }
    } catch (_) {
      // Legacy plain-string address format.
    }

    return _CheckoutAddressOption(
      title: raw,
      subtitle: 'Selected for this order',
      deliveryAddress: raw,
      cityId: '',
      cityName: '',
      latitude: null,
      longitude: null,
    );
  }

  static double? _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }
}

class _SelectionTile extends StatelessWidget {
  const _SelectionTile({
    required this.title,
    this.subtitle,
    required this.selected,
    required this.onTap,
  });

  final String title;
  final String? subtitle;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final borderColor = selected
        ? theme.colorScheme.primary
        : theme.colorScheme.outline.withAlpha((0.35 * 255).round());
    return AnimatedContainer(
      duration: const Duration(milliseconds: 200),
      curve: Curves.easeInOut,
      margin: const EdgeInsets.symmetric(vertical: 6),
      decoration: BoxDecoration(
        color: selected ? theme.colorScheme.surface : Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: borderColor, width: 1.4),
        boxShadow: selected
            ? [
                BoxShadow(
                  color: theme.colorScheme.primary.withAlpha((0.14 * 255).round()),
                  blurRadius: 20,
                  offset: const Offset(0, 10),
                ),
              ]
            : const [],
      ),
      child: ListTile(
        leading: Icon(
          selected ? Icons.radio_button_checked : Icons.radio_button_off,
          color: selected ? theme.colorScheme.primary : theme.colorScheme.outline,
        ),
        title: Text(title),
        subtitle: subtitle != null ? Text(subtitle!) : null,
        onTap: onTap,
      ),
    );
  }
}

// ── Price breakdown card shown before placing order ──────────────────────────
class _FeeResult {
  const _FeeResult({
    required this.subtotal,
    required this.deliveryFee,
    required this.platformFee,
    required this.otherFee,
    required this.total,
    required this.distanceKm,
    required this.freeDelivery,
    required this.otherFeeBreakdown,
  });
  final double subtotal;
  final double deliveryFee;
  final double platformFee;
  final double otherFee;
  final double total;
  final double distanceKm;
  final bool freeDelivery;
  final List<DeliveryFeeBreakdownItem> otherFeeBreakdown;
}

class _PriceBreakdownCard extends StatefulWidget {
  const _PriceBreakdownCard({required this.cartItems, required this.selectedAddress});

  final List<CartItem> cartItems;
  final _CheckoutAddressOption? selectedAddress;

  @override
  State<_PriceBreakdownCard> createState() => _PriceBreakdownCardState();
}

class _PriceBreakdownCardState extends State<_PriceBreakdownCard> {
  static const double _fallbackDeliveryFee = 20.0;
  static const double _fallbackPlatformFee = 7.0;

  Future<_FeeResult>? _future;
  String? _lastKey;

  @override
  void didUpdateWidget(_PriceBreakdownCard old) {
    super.didUpdateWidget(old);
    _tryLoad();
  }

  @override
  void initState() {
    super.initState();
    _tryLoad();
  }

  void _tryLoad() {
    final key = _buildKey();
    if (key == _lastKey) return;
    _lastKey = key;
    if (key == null) {
      setState(() => _future = null);
      return;
    }
    setState(() => _future = _estimate());
  }

  String? _buildKey() {
    if (widget.cartItems.isEmpty) return null;
    final addr = widget.selectedAddress;
    if (addr == null || addr.latitude == null || addr.longitude == null) return null;
    final vendorId = widget.cartItems.first.product.vendorId.trim();
    if (vendorId.isEmpty) return null;
    final cartKey = widget.cartItems
        .map((item) => '${item.product.id}:${item.quantity}:${item.totalPrice}')
        .join('|');
    return '$vendorId|${addr.latitude}|${addr.longitude}|$cartKey';
  }

  Future<_FeeResult> _estimate() async {
    final vendorId = widget.cartItems.first.product.vendorId.trim();
    final addr = widget.selectedAddress!;
    final uLat = addr.latitude!;
    final uLng = addr.longitude!;

    final subtotal =
        widget.cartItems.fold<double>(0.0, (s, item) => s + item.totalPrice);

    // Fetch vendor location from Firestore
    double vLat = 0, vLng = 0;
    try {
      final snap = await FirebaseFirestore.instance.collection('vendors').doc(vendorId).get();
      final loc = snap.data()?['location'];
      if (loc is Map) {
        vLat = (loc['lat'] as num?)?.toDouble() ?? 0;
        vLng = (loc['lng'] as num?)?.toDouble() ?? 0;
      }
    } catch (_) {}

    if (vLat == 0 && vLng == 0) {
      final fallbackTotal = subtotal + _fallbackDeliveryFee + _fallbackPlatformFee;
      return _FeeResult(
        subtotal: subtotal,
        deliveryFee: _fallbackDeliveryFee,
        platformFee: _fallbackPlatformFee,
        otherFee: 0,
        total: fallbackTotal,
        distanceKm: 0,
        freeDelivery: false,
        otherFeeBreakdown: const [],
      );
    }

    final quoteItems = widget.cartItems
        .map((item) => DeliveryQuoteItem(
              productId: item.product.id,
              lineSubtotal: item.totalPrice,
            ))
        .toList();

    final quote = await DeliveryDistanceService().getDistance(
      storeLat: vLat,
      storeLng: vLng,
      userLat: uLat,
      userLng: uLng,
      vendorId: vendorId,
      cityId: addr.cityId,
      subtotal: subtotal,
      items: quoteItems,
    );

    final deliveryFee = quote.deliveryFee ?? _fallbackDeliveryFee;
    final platformFee = quote.platformFee ?? _fallbackPlatformFee;
    final otherFee = quote.otherFee ?? 0;
    final total = quote.total ?? (subtotal + deliveryFee + platformFee + otherFee);

    return _FeeResult(
      subtotal: subtotal,
      deliveryFee: deliveryFee,
      platformFee: platformFee,
      otherFee: otherFee,
      total: total,
      distanceKm: quote.distanceKm,
      freeDelivery: quote.freeDelivery ?? false,
      otherFeeBreakdown: quote.otherFeeBreakdown ?? const [],
    );
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                const Icon(Icons.receipt_long_rounded, color: AppColors.primaryDark, size: 20),
                const SizedBox(width: 8),
                Text('Order summary', style: theme.textTheme.titleMedium),
              ],
            ),
            const SizedBox(height: 14),
            // Item rows
            ...widget.cartItems.map((item) => Padding(
                  padding: const EdgeInsets.symmetric(vertical: 5),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Expanded(
                        child: Text(
                          '${item.product.name} ×${item.quantity}',
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: theme.textTheme.bodyMedium?.copyWith(
                                color: AppColors.textPrimary,
                                fontWeight: FontWeight.w500,
                              ),
                        ),
                      ),
                      Text(
                        formatCurrency(item.totalPrice),
                        style: theme.textTheme.bodyMedium?.copyWith(
                              fontWeight: FontWeight.w600,
                            ),
                      ),
                    ],
                  ),
                )),
            const Divider(height: 24),
            // Fee section
            if (_future == null) ...[
              _SummaryRow(label: 'Items subtotal',
                  value: formatCurrency(widget.cartItems.fold<double>(
                      0.0, (s, item) => s + item.totalPrice))),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text('Delivery + platform fees'),
                  Container(
                    padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: AppColors.surface,
                      borderRadius: BorderRadius.circular(999),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Text(
                      'Select address to estimate',
                      style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
                    ),
                  ),
                ],
              ),
            ] else
              FutureBuilder<_FeeResult>(
                future: _future,
                builder: (context, snap) {
                  if (snap.connectionState == ConnectionState.waiting) {
                    return Column(
                      children: [
                        _SummaryRow(
                          label: 'Items subtotal',
                          value: formatCurrency(widget.cartItems.fold<double>(
                              0.0, (s, item) => s + item.totalPrice)),
                        ),
                        const SizedBox(height: 8),
                        const LinearProgressIndicator(minHeight: 2),
                        const SizedBox(height: 4),
                        Text('Calculating fees...', style: theme.textTheme.bodySmall),
                      ],
                    );
                  }

                  if (snap.hasError || !snap.hasData) {
                    final subtotal = widget.cartItems.fold<double>(
                        0.0, (s, item) => s + item.totalPrice);
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _SummaryRow(label: 'Items subtotal', value: formatCurrency(subtotal)),
                        const SizedBox(height: 6),
                        Text(
                          'Delivery charges depend on your address.',
                          style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
                        ),
                      ],
                    );
                  }

                  final fee = snap.data!;
                  return Column(
                    children: [
                      _SummaryRow(label: 'Items subtotal', value: formatCurrency(fee.subtotal)),
                      const SizedBox(height: 6),
                      if (fee.freeDelivery)
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            const Text('Delivery fee'),
                            Container(
                              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                              decoration: BoxDecoration(
                                color: Colors.green.shade50,
                                borderRadius: BorderRadius.circular(999),
                                border: Border.all(color: Colors.green.shade200),
                              ),
                              child: Text(
                                'FREE',
                                style: theme.textTheme.bodySmall?.copyWith(
                                  color: Colors.green.shade700,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                          ],
                        )
                      else
                        _SummaryRow(
                          label: 'Delivery fee',
                          value: formatCurrency(fee.deliveryFee),
                          hint: fee.distanceKm > 0
                              ? '(~${fee.distanceKm.toStringAsFixed(1)} km)'
                              : null,
                        ),
                      const SizedBox(height: 6),
                      _SummaryRow(
                        label: 'Platform fee',
                        value: formatCurrency(fee.platformFee),
                      ),
                      if (fee.otherFee > 0) ...[
                        const SizedBox(height: 6),
                        if (fee.otherFeeBreakdown.isEmpty)
                          _SummaryRow(label: 'Convenience fee', value: formatCurrency(fee.otherFee))
                        else
                          ...fee.otherFeeBreakdown.map(
                            (entry) => Padding(
                              padding: const EdgeInsets.only(bottom: 6),
                              child: _SummaryRow(
                                label: entry.label,
                                value: formatCurrency(entry.amount),
                              ),
                            ),
                          ),
                      ],
                      const Divider(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          Text('To pay',
                              style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                          Text(
                            formatCurrency(fee.total),
                            style: theme.textTheme.titleMedium?.copyWith(
                                  color: AppColors.primaryDark,
                                  fontWeight: FontWeight.w800,
                                ),
                          ),
                        ],
                      ),
                    ],
                  );
                },
              ),
            const SizedBox(height: 10),
            Text(
              'Delivery charges are based on road distance from the store to your address.',
              style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
            ),
          ],
        ),
      ),
    );
  }
}

class _SummaryRow extends StatelessWidget {
  const _SummaryRow({required this.label, required this.value, this.hint});
  final String label;
  final String value;
  final String? hint;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Expanded(
          child: RichText(
            text: TextSpan(
              style: Theme.of(context).textTheme.bodyMedium,
              children: [
                TextSpan(text: label),
                if (hint != null)
                  TextSpan(
                    text: ' $hint',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                        ),
                  ),
              ],
            ),
          ),
        ),
        Text(value, style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
      ],
    );
  }
}

// ── Free delivery progress banner ─────────────────────────────────────────────
class _FreeDeliveryBanner extends StatelessWidget {
  const _FreeDeliveryBanner({required this.subtotal});
  final double subtotal;

  static const double _minOrder = 100.0;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);

    if (subtotal < _minOrder) {
      final needed = (_minOrder - subtotal).ceil();
      return Container(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
        decoration: BoxDecoration(
          color: Colors.red.shade50,
          borderRadius: BorderRadius.circular(14),
          border: Border.all(color: Colors.red.shade200),
        ),
        child: Row(
          children: [
            Icon(Icons.warning_amber_rounded, color: Colors.red.shade500, size: 18),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                'Minimum order ₹100 — add ₹$needed more',
                style: theme.textTheme.bodyMedium?.copyWith(
                  color: Colors.red.shade600,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ),
          ],
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          const Icon(Icons.local_shipping_outlined, color: AppColors.primaryDark, size: 18),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              'Your order qualifies — delivery charges shown below.',
              style: theme.textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
                fontWeight: FontWeight.w600,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
