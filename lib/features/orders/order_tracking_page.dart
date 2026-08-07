// Visualises the active order timeline alongside simulated rider location.
import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart' hide Order;
import 'package:flutter/foundation.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/order.dart';
import '../../core/models/order_status.dart';
import '../../core/models/vendor.dart';
import '../../core/services/data_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/providers.dart';

const String _userSupportPhone = '+919366922141';
const String _userSupportEmail = 'support@zudex.app';

Future<void> _launchPhoneDialer(BuildContext context, String? phoneNumber) async {
  final sanitizedNumber = (phoneNumber ?? '').trim();
  if (sanitizedNumber.isEmpty) {
    if (context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Rider phone number is not available yet.')),
      );
    }
    return;
  }

  final uri = Uri(scheme: 'tel', path: sanitizedNumber);
  final launched = await launchUrl(uri, mode: LaunchMode.externalApplication);
  if (!launched && context.mounted) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Unable to open the dialer right now.')),
    );
  }
}

class OrderTrackingPage extends ConsumerStatefulWidget {
  const OrderTrackingPage({super.key, required this.orderId});

  final String orderId;

  @override
  ConsumerState<OrderTrackingPage> createState() => _OrderTrackingPageState();
}

class _OrderTrackingPageState extends ConsumerState<OrderTrackingPage> {
  LatLng? _riderPosition;

  Future<void> _showSupportSheet() async {
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) => SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Text(
                'Need support?',
                style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
              ),
              const SizedBox(height: 6),
              const Text('Call +919366922141 or email support@zudex.app'),
              const SizedBox(height: 14),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.call_outlined),
                title: const Text('Call support'),
                subtitle: const Text(_userSupportPhone),
                onTap: () => _launchSupportCall(context),
              ),
              ListTile(
                contentPadding: EdgeInsets.zero,
                leading: const Icon(Icons.email_outlined),
                title: const Text('Email support'),
                subtitle: const Text(_userSupportEmail),
                onTap: () => _launchSupportEmail(context),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Future<void> _launchSupportCall(BuildContext context) async {
    final launched = await launchUrl(
      Uri(scheme: 'tel', path: _userSupportPhone),
      mode: LaunchMode.externalApplication,
    );
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to open dialer right now.')),
      );
    }
  }

  Future<void> _launchSupportEmail(BuildContext context) async {
    final launched = await launchUrl(
      Uri(
        scheme: 'mailto',
        path: _userSupportEmail,
        queryParameters: const {'subject': 'User app live order support'},
      ),
    );
    if (!launched && context.mounted) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Unable to open email app right now.')),
      );
    }
  }

  Future<void> _handleSystemBack() async {
    if (context.canPop()) {
      context.pop();
      return;
    }
    context.go('/orders');
  }

  @override
  Widget build(BuildContext context) {
    final orderAsync = ref.watch(liveOrderByIdProvider(widget.orderId));

    if (orderAsync.isLoading) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) async {
          if (didPop) return;
          await _handleSystemBack();
        },
        child: Scaffold(
          appBar: AppBar(title: const Text('Track order')),
          body: const Center(child: CircularProgressIndicator()),
        ),
      );
    }

    final order = orderAsync.valueOrNull;
    if (order == null) {
      return PopScope(
        canPop: false,
        onPopInvokedWithResult: (didPop, result) async {
          if (didPop) return;
          await _handleSystemBack();
        },
        child: Scaffold(
          appBar: AppBar(title: const Text('Track order')),
          body: const Center(child: Text('Order not found. Please try again.')),
        ),
      );
    }

    final dataService = ref.watch(dataServiceProvider);
    final vendor = _resolveVendor(order, dataService);
    final rawTimeline = order.timeline.isEmpty
        ? [
            OrderStep(status: OrderStatus.created, timestamp: order.placedAt, message: 'We are processing your order'),
          ]
        : order.timeline;
    final timeline = rawTimeline.where(_shouldShowTimelineStep).toList();
    final currentTimelineIndex = timeline.lastIndexWhere((step) => step.status == order.status);
    final progressValue = timeline.isEmpty
        ? 0.0
        : ((currentTimelineIndex >= 0 ? currentTimelineIndex : timeline.length - 1) + 1) / timeline.length;
    final isDelivered = order.status == OrderStatus.delivered;
    final isCancelled = order.status == OrderStatus.cancelled;
    final activeColor = _statusColor(order.status);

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
          title: Text('Order ${order.id.split('-').last}'),
          actions: [
            IconButton(
              tooltip: 'Need support',
              onPressed: _showSupportSheet,
              icon: const Icon(Icons.support_agent_outlined),
            ),
          ],
        ),
        body: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Row(
              children: [
                Expanded(
                  child: Card(
                    shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    child: Padding(
                      padding: const EdgeInsets.all(12),
                      child: Row(
                        children: [
                          CircleAvatar(
                            radius: 22,
                            backgroundImage: NetworkImage(vendor.imageUrl),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(vendor.name, style: Theme.of(context).textTheme.titleMedium),
                                Text('Store', style: Theme.of(context).textTheme.bodySmall),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(child: _RiderInfoCard(order: order)),
              ],
            ),
            const SizedBox(height: 20),
            _OrderSummaryCard(order: order, vendor: vendor, statusColor: activeColor),
            const SizedBox(height: 20),
            if (!isDelivered && !isCancelled)
              SizedBox(
                height: 240,
                child: _LocationMap(
                  orderId: order.id,
                  order: order,
                  vendor: vendor,
                  onLocationUpdate: (position) => setState(() => _riderPosition = position),
                ),
              ),
            const SizedBox(height: 24),
            Text(
              'Order Progress',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 12),
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              padding: const EdgeInsets.symmetric(vertical: 16, horizontal: 12),
              child: Column(
                children: [
                  SizedBox(
                    height: 8,
                    child: LinearProgressIndicator(
                      value: progressValue,
                      backgroundColor: AppColors.border,
                      valueColor: AlwaysStoppedAnimation<Color>(activeColor),
                    ),
                  ),
                  const SizedBox(height: 18),
                  for (int index = 0; index < timeline.length; index++) ...[
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        CircleAvatar(
                          radius: 22,
                          backgroundColor: _statusColor(timeline[index].status).withAlpha((0.14 * 255).round()),
                          child: index == timeline.length - 1 && order.status == OrderStatus.delivered
                              ? Icon(Icons.check_circle, color: _statusColor(timeline[index].status), size: 28)
                              : Icon(
                                  _iconForStatus(timeline[index].status),
                                  color: _statusColor(timeline[index].status),
                                  size: 22,
                                ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Row(
                                children: [
                                  Expanded(
                                    child: Text(
                                      _timelineTitle(timeline[index]),
                                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                            color: AppColors.textPrimary,
                                            fontWeight: FontWeight.w600,
                                          ),
                                    ),
                                  ),
                                  if (timeline[index].status == order.status)
                                    Padding(
                                      padding: const EdgeInsets.only(left: 6),
                                      child: Icon(Icons.timelapse, color: activeColor, size: 18),
                                    ),
                                ],
                              ),
                              const SizedBox(height: 2),
                              Text(
                                formatDateTime(timeline[index].timestamp),
                                style: Theme.of(context).textTheme.bodySmall,
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                    if (index != timeline.length - 1)
                      Padding(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Container(
                          height: 24,
                          width: 2,
                          color: AppColors.border,
                        ),
                      ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(12),
                border: Border.all(color: AppColors.border),
              ),
              child: Row(
                children: [
                  const Icon(Icons.support_agent_outlined, size: 18, color: AppColors.textSecondary),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      'Need support? +919366922141 • support@zudex.app',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 12),
            if (!isDelivered && !isCancelled && _riderPosition != null)
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: AppColors.border),
                ),
                child: Text(
                  'Tracking update: ${_riderPosition!.latitude.toStringAsFixed(4)}, ${_riderPosition!.longitude.toStringAsFixed(4)}',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
          ],
        ),
      ),
    );
  }

  Color _statusColor(OrderStatus status) {
    switch (status) {
      case OrderStatus.created:
      case OrderStatus.accepted:
      case OrderStatus.preparing:
        return AppColors.primaryDark;
      case OrderStatus.riderAssigned:
      case OrderStatus.onTheWay:
        return const Color(0xFF2563EB);
      case OrderStatus.delivered:
        return const Color(0xFF16A34A);
      case OrderStatus.cancelled:
        return const Color(0xFFDC2626);
    }
  }

  Vendor _resolveVendor(Order order, DataService dataService) {
    final firstProduct = order.items.first.product;
    final cachedVendors = dataService.getVendors();
    for (final vendor in cachedVendors) {
      if (vendor.id == firstProduct.vendorId) {
        return vendor;
      }
    }
    return Vendor(
      id: firstProduct.vendorId,
      name: 'Zudex Store',
      description: 'Your order is being prepared.',
      imageUrl: 'https://images.unsplash.com/photo-1542838132-92c53300491e?w=800',
      latitude: 12.9716,
      longitude: 77.5946,
      rating: 4.2,
      deliveryTime: '20-30 min',
      isOpen: true,
      address: order.address,
      cityId: '',
      tags: const ['Quick delivery'],
    );
  }

  IconData _iconForStatus(OrderStatus status) {
    switch (status) {
      case OrderStatus.created:
        return Icons.receipt_long;
      case OrderStatus.accepted:
        return Icons.store;
      case OrderStatus.preparing:
        return Icons.kitchen;
      case OrderStatus.riderAssigned:
        return Icons.delivery_dining;
      case OrderStatus.onTheWay:
        return Icons.directions_bike;
      case OrderStatus.delivered:
        return Icons.check_circle;
      case OrderStatus.cancelled:
        return Icons.cancel;
    }
  }

  bool _shouldShowTimelineStep(OrderStep step) {
    final message = (step.message ?? '').trim().toLowerCase();
    if (message.isEmpty) {
      return true;
    }
    return !message.contains('timeout') &&
        !message.contains('assigned by admin') &&
        !message.contains('assignment expired') &&
        !message.contains('offer expired');
  }

  String _timelineTitle(OrderStep step) {
    final message = (step.message ?? '').trim();
    if (message.isNotEmpty) {
      return message;
    }

    switch (step.status) {
      case OrderStatus.created:
        return 'Order placed';
      case OrderStatus.accepted:
        return 'Store confirmed your order';
      case OrderStatus.preparing:
        return 'Order is being prepared';
      case OrderStatus.riderAssigned:
        return 'Delivery partner assigned';
      case OrderStatus.onTheWay:
        return 'Order is on the way';
      case OrderStatus.delivered:
        return 'Order delivered';
      case OrderStatus.cancelled:
        return 'Order cancelled';
    }
  }
}

class _OrderSummaryCard extends StatelessWidget {
  const _OrderSummaryCard({required this.order, required this.vendor, required this.statusColor});

  final Order order;
  final Vendor vendor;
  final Color statusColor;

  String _calculateETA() {
    final now = DateTime.now();
    final placedAt = order.placedAt;
    final elapsedMinutes = now.difference(placedAt).inMinutes;
    
    final estimatedTotalMinutes = order.etaMinutes;
    final remainingMinutes = (estimatedTotalMinutes - elapsedMinutes).clamp(0, estimatedTotalMinutes);

    if (order.status == OrderStatus.cancelled) {
      return 'Cancelled';
    }
    
    if (order.status == OrderStatus.delivered) {
      for (final step in order.timeline.reversed) {
        if (step.status == OrderStatus.delivered) {
          final deliveryMinutes = step.timestamp.difference(placedAt).inMinutes;
          return 'Delivered in $deliveryMinutes min';
        }
      }
      return 'Delivered';
    }
    
    if (remainingMinutes <= 0) return 'Arriving soon';
    return 'Est. $remainingMinutes min';
  }

  @override
  Widget build(BuildContext context) {
    final isDelivered = order.status == OrderStatus.delivered;
    final cancelReason = order.cancelReason?.trim() ?? '';
    final isCancelled = order.status == OrderStatus.cancelled;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(vendor.name, style: Theme.of(context).textTheme.titleMedium),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
                  decoration: BoxDecoration(
                    color: statusColor.withAlpha((0.12 * 255).round()),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    order.status.name.toUpperCase(),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: statusColor,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 6),
            Text(order.address, style: Theme.of(context).textTheme.bodyMedium),
            if (isCancelled && cancelReason.isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFDC2626).withAlpha((0.08 * 255).round()),
                  borderRadius: BorderRadius.circular(10),
                  border: Border.all(color: const Color(0xFFDC2626).withAlpha((0.2 * 255).round())),
                ),
                child: Text(
                  'Cancellation reason: $cancelReason',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: const Color(0xFF991B1B),
                        fontWeight: FontWeight.w700,
                      ),
                ),
              ),
            ],
            const Divider(height: 20),
            if (isDelivered) ...[
              // ── Full receipt when delivered ───────────────────────────
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: const Color(0xFF16A34A).withAlpha((0.07 * 255).round()),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: const Color(0xFF16A34A).withAlpha((0.22 * 255).round())),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.receipt_long_rounded, color: Color(0xFF16A34A), size: 18),
                        const SizedBox(width: 6),
                        Text(
                          'Zudex — Delivery Receipt',
                          style: Theme.of(context).textTheme.titleSmall?.copyWith(
                                color: const Color(0xFF16A34A),
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      vendor.name,
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                            fontWeight: FontWeight.w600,
                          ),
                    ),
                    Text(
                      'Order #${order.id.split('-').last}  •  ${formatDateTime(order.placedAt)}',
                      style: Theme.of(context).textTheme.bodySmall?.copyWith(
                            color: AppColors.textSecondary,
                          ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 14),
              // Item list
              ...order.items.map((item) => Padding(
                    padding: const EdgeInsets.symmetric(vertical: 4),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            '${item.product.name} ×${item.quantity}',
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: AppColors.textPrimary,
                                  fontWeight: FontWeight.w500,
                                ),
                          ),
                        ),
                        Text(
                          formatCurrency(item.totalPrice),
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
                        ),
                      ],
                    ),
                  )),
              const Divider(height: 20),
              // Fee lines
              if (order.subtotal != null)
                _ReceiptRow(label: 'Items subtotal', value: formatCurrency(order.subtotal!)),
              if (order.deliveryFee != null) ...[
                const SizedBox(height: 4),
                _ReceiptRow(label: 'Delivery fee', value: formatCurrency(order.deliveryFee!)),
              ],
              if ((order.platformFee ?? 0) > 0 || (order.otherFee ?? 0) > 0) ...[
                const SizedBox(height: 4),
                _ReceiptRow(
                  label: 'Platform & convenience fee',
                  value: formatCurrency((order.platformFee ?? 0) + (order.otherFee ?? 0)),
                ),
              ],
              const Divider(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('Total paid',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800)),
                  Text(
                    formatCurrency(order.total),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(
                          color: const Color(0xFF16A34A),
                          fontWeight: FontWeight.w800,
                        ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Text(
                'Payment: ${order.paymentMethod}',
                style: Theme.of(context).textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
              ),
            ] else ...[
              // ── Standard "to pay / ETA" view for active orders ────────
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('To pay', style: Theme.of(context).textTheme.bodyMedium),
                  Text(
                    formatCurrency(order.total),
                    style: Theme.of(context).textTheme.titleMedium?.copyWith(color: AppColors.primaryDark),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text('ETA', style: Theme.of(context).textTheme.bodyMedium),
                  Text(
                    _calculateETA(),
                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                          fontWeight: FontWeight.w600,
                          color: statusColor,
                        ),
                  ),
                ],
              ),
              if ((order.customerDeliveryCode ?? '').isNotEmpty &&
                  order.status == OrderStatus.onTheWay) ...[
                const SizedBox(height: 12),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: const Color(0xFFFFF7ED),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: const Color(0xFFFED7AA)),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'Share this delivery code with rider',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: const Color(0xFF9A3412),
                              fontWeight: FontWeight.w700,
                            ),
                      ),
                      const SizedBox(height: 6),
                      Text(
                        order.customerDeliveryCode!,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              color: const Color(0xFFEA580C),
                              fontWeight: FontWeight.w900,
                              letterSpacing: 2,
                            ),
                      ),
                    ],
                  ),
                ),
              ],
            ],
          ],
        ),
      ),
    );
  }
}

class _ReceiptRow extends StatelessWidget {
  const _ReceiptRow({required this.label, required this.value});
  final String label;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Row(
      mainAxisAlignment: MainAxisAlignment.spaceBetween,
      children: [
        Text(label, style: Theme.of(context).textTheme.bodyMedium),
        Text(value,
            style: Theme.of(context).textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600)),
      ],
    );
  }
}

class _LocationMap extends ConsumerStatefulWidget {
  const _LocationMap({
    required this.orderId,
    required this.order,
    required this.vendor,
    required this.onLocationUpdate,
  });

  final String orderId;
  final Order order;
  final Vendor vendor;
  final ValueChanged<LatLng> onLocationUpdate;

  @override
  ConsumerState<_LocationMap> createState() => _LocationMapState();
}

class _LocationMapState extends ConsumerState<_LocationMap> {
  GoogleMapController? _controller;
  StreamSubscription<DocumentSnapshot<Map<String, dynamic>>>? _orderSubscription;
  StreamSubscription<LatLng>? _riderSubscription;
  List<LatLng> _polylinePoints = const <LatLng>[];
  LatLng? _riderLatLng;
  bool _loading = true;
  String? _hint;
  int _distanceMeters = 0;
  int _durationSeconds = 0;
  DateTime? _lastRouteComputeAt;
  LatLng? _lastRouteOrigin;
  LatLng? _pickup;
  LatLng? _drop;
  String _activeRiderId = '';

  static const int _minRouteRefreshSeconds = 45;
  static const double _minMoveForRefreshMeters = 250;

  @override
  void initState() {
    super.initState();
    Future<void>.microtask(_setupTracking);
  }

  Future<void> _setupTracking() async {
    try {
      final orderDoc = await FirebaseFirestore.instance
          .collection('orders')
          .doc(widget.orderId)
          .get();
      final data = orderDoc.data() ?? <String, dynamic>{};

      _pickup = _extractPoint(data, const [
            'pickupLocation',
            'storeLocation',
            'location',
          ]) ??
          LatLng(widget.vendor.latitude, widget.vendor.longitude);

      _drop = _extractPoint(data, const [
        'deliveryLocation',
        'dropLocation',
        'customerLocation',
        'drop',
        'addressLocation',
        'deliveryAddressSnapshot',
      ]);

      if (_drop == null) {
        if (mounted) {
          setState(() {
            _hint = 'Delivery route coordinates are not available yet.';
            _loading = false;
          });
        }
        return;
      }

      try {
        await _showFallbackRoute();
      } catch (_) {
        // Route API failed; still proceed so RTDB listener can show rider position.
        if (mounted) {
          setState(() {
            _hint = 'Route preview unavailable. Rider location will appear once assigned.';
            _loading = false;
          });
        }
      }
      _watchOrderForAssignment();
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _hint = 'Unable to connect. Check your internet and try again.';
        _loading = false;
      });
    }
  }

  void _watchOrderForAssignment() {
    _orderSubscription?.cancel();
    _orderSubscription = FirebaseFirestore.instance
        .collection('orders')
        .doc(widget.orderId)
        .snapshots()
        .listen((snap) async {
      final data = snap.data() ?? <String, dynamic>{};
      final riderId = (data['assignedRiderId'] ?? '').toString().trim();

      if (riderId.isEmpty) {
        if (_activeRiderId.isNotEmpty) {
          _activeRiderId = '';
          await _riderSubscription?.cancel();
          _riderSubscription = null;
          if (mounted) setState(() => _riderLatLng = null);
        }
        try {
          await _showFallbackRoute();
        } catch (_) {
          if (mounted) {
            setState(() {
              _hint = 'Route preview unavailable. Rider location will appear once assigned.';
              _loading = false;
            });
          }
        }
        return;
      }

      if (_activeRiderId == riderId && _riderSubscription != null) {
        return;
      }

      _activeRiderId = riderId;
      await _riderSubscription?.cancel();
      _attachRiderStream(riderId);
    }, onError: (_) {
      // Order stream error — keep existing state.
    });
  }

  Future<void> _showFallbackRoute() async {
    final locationService = ref.read(locationServiceProvider);
    final pickup = _pickup;
    final drop = _drop;
    if (pickup == null || drop == null) return;

    final route = await locationService.computeRouteMetrics(
      origin: pickup,
      destination: drop,
    );
    if (!mounted) return;
    setState(() {
      _polylinePoints = route.polylinePoints;
      _distanceMeters = route.distanceMeters;
      _durationSeconds = route.durationSeconds;
      _hint = 'Rider not assigned yet. Showing store-to-drop route.';
      _loading = false;
    });
  }

  void _attachRiderStream(String riderId) {
    final locationService = ref.read(locationServiceProvider);
    final pickup = _pickup;
    final drop = _drop;
    if (pickup == null || drop == null) return;

    _riderSubscription = locationService
        .streamRiderLiveLocation(orderId: widget.orderId, riderId: riderId)
        .listen((riderPoint) async {
          // Always update the rider pin and animate the camera immediately —
          // regardless of whether route computation succeeds.
          widget.onLocationUpdate(riderPoint);
          if (!mounted) return;
          setState(() {
            _riderLatLng = riderPoint;
            _loading = false;
          });
          _controller?.animateCamera(CameraUpdate.newLatLng(riderPoint));

          // Route refresh (best-effort; failure does not hide rider position).
          try {
            final now = DateTime.now();
            final from = _lastRouteOrigin;
            final lastAt = _lastRouteComputeAt;
            final secondsSince =
                lastAt == null ? 9999 : now.difference(lastAt).inSeconds;
            final movedMeters = from == null
                ? 99999.0
                : Geolocator.distanceBetween(
                    from.latitude,
                    from.longitude,
                    riderPoint.latitude,
                    riderPoint.longitude,
                  );
            final shouldRefreshRoute =
                _polylinePoints.isEmpty ||
                secondsSince >= _minRouteRefreshSeconds ||
                movedMeters >= _minMoveForRefreshMeters;

            if (shouldRefreshRoute) {
              final route = await locationService.computeRouteMetrics(
                origin: riderPoint,
                destination: drop,
                waypoints: <LatLng>[pickup],
              );
              _lastRouteComputeAt = now;
              _lastRouteOrigin = riderPoint;
              if (!mounted) return;
              setState(() {
                _polylinePoints = route.polylinePoints;
                _distanceMeters = route.distanceMeters;
                _durationSeconds = route.durationSeconds;
                _hint = null;
              });
            } else {
              if (!mounted) return;
              setState(() {
                _hint = null;
              });
            }
          } catch (_) {
            if (!mounted) return;
            // Route failed but rider pin is already showing — just clear loading.
            setState(() {
              _hint = null;
            });
          }
        }, onError: (_) {
          if (!mounted) return;
          setState(() {
            _hint = 'Waiting for rider to come online...';
            _loading = false;
          });
        });

    if (mounted) {
      setState(() {
        _hint = 'Waiting for rider live location...';
        _loading = false;
      });
    }
  }

  @override
  void dispose() {
    _orderSubscription?.cancel();
    _riderSubscription?.cancel();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final progressValue = _polylinePoints.isEmpty
        ? 0.0
        : (_polylinePoints.length / 120).clamp(0.0, 1.0);

    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Stack(
        children: [
          GoogleMap(
            gestureRecognizers: <Factory<OneSequenceGestureRecognizer>>{
              Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
            },
            onMapCreated: (controller) => _controller = controller,
            markers: {
              // Vendor marker
              Marker(
                markerId: const MarkerId('vendor'),
                position: LatLng(widget.vendor.latitude, widget.vendor.longitude),
                icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueAzure),
                infoWindow: InfoWindow(title: widget.vendor.name),
              ),
              // Rider marker — uses actual RTDB position when available,
              // falls back to the first polyline point (origin) as a placeholder.
              if (_riderLatLng != null)
                Marker(
                  markerId: const MarkerId('rider'),
                  position: _riderLatLng!,
                  icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
                  infoWindow: const InfoWindow(title: 'Rider'),
                )
              else if (_polylinePoints.isNotEmpty)
                Marker(
                  markerId: const MarkerId('rider'),
                  position: _polylinePoints.first,
                  icon: BitmapDescriptor.defaultMarkerWithHue(BitmapDescriptor.hueGreen),
                  infoWindow: const InfoWindow(title: 'Rider (estimated position)'),
                ),
            },
            polylines: {
              if (_polylinePoints.isNotEmpty)
                Polyline(
                  polylineId: const PolylineId('route'),
                  points: _polylinePoints,
                  color: Colors.green,
                  width: 4,
                ),
            },
            initialCameraPosition: CameraPosition(
              target: LatLng(widget.vendor.latitude, widget.vendor.longitude),
              zoom: 13.5,
            ),
            zoomControlsEnabled: false,
          ),
          // Progress overlay
          Positioned(
            left: 12,
            right: 12,
            bottom: 12,
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
              decoration: BoxDecoration(
                color: Colors.white.withValues(alpha: 0.85),
                borderRadius: BorderRadius.circular(12),
                boxShadow: [
                  BoxShadow(
                    color: Colors.black12,
                    blurRadius: 6,
                    offset: Offset(0, 2),
                  ),
                ],
              ),
              child: Row(
                children: [
                  // Vendor avatar
                  CircleAvatar(
                    radius: 18,
                    backgroundImage: NetworkImage(widget.vendor.imageUrl),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        LinearProgressIndicator(
                          value: progressValue,
                          backgroundColor: AppColors.border,
                          valueColor: AlwaysStoppedAnimation<Color>(Colors.green),
                        ),
                        const SizedBox(height: 6),
                        Text(
                          _loading
                              ? 'Loading live route...'
                              : _hint ?? '${_distanceText(_distanceMeters)} • ${_durationText(_durationSeconds)}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(width: 10),
                  // Rider avatar
                  CircleAvatar(
                    radius: 18,
                    backgroundColor: Colors.green,
                    child: Icon(Icons.delivery_dining, color: Colors.white, size: 22),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }

  String _distanceText(int meters) {
    if (meters <= 0) return '-';
    if (meters < 1000) return '$meters m';
    return '${(meters / 1000).toStringAsFixed(1)} km';
  }

  String _durationText(int seconds) {
    if (seconds <= 0) return '-';
    final minutes = (seconds / 60).round();
    if (minutes < 60) return '$minutes min';
    final hour = minutes ~/ 60;
    final rem = minutes % 60;
    return rem == 0 ? '$hour h' : '$hour h $rem min';
  }

  LatLng? _extractPoint(Map<String, dynamic> order, List<String> keys) {
    for (final key in keys) {
      final raw = order[key];
      final point = _toLatLng(raw);
      if (point != null) return point;
    }

    final vendorSnapshot = order['vendorSnapshot'];
    if (vendorSnapshot is Map<String, dynamic>) {
      final location = vendorSnapshot['location'];
      final point = _toLatLng(location);
      if (point != null) return point;
    }

    return null;
  }

  LatLng? _toLatLng(dynamic raw) {
    if (raw is GeoPoint) {
      return LatLng(raw.latitude, raw.longitude);
    }
    if (raw is! Map) return null;
    final lat = _toDouble(raw['lat'] ?? raw['latitude']);
    final lng = _toDouble(raw['lng'] ?? raw['longitude'] ?? raw['lon']);
    if (lat == null || lng == null) return null;
    return LatLng(lat, lng);
  }

  double? _toDouble(dynamic value) {
    if (value is num) return value.toDouble();
    if (value is String) return double.tryParse(value);
    return null;
  }
}

class _RiderInfoCard extends StatefulWidget {
  const _RiderInfoCard({required this.order});

  final Order order;

  @override
  State<_RiderInfoCard> createState() => _RiderInfoCardState();
}

class _RiderInfoCardState extends State<_RiderInfoCard> {
  late Future<String?> _effectivePhoneFuture;

  @override
  void initState() {
    super.initState();
    _effectivePhoneFuture = _resolveEffectivePhone();
  }

  @override
  void didUpdateWidget(covariant _RiderInfoCard oldWidget) {
    super.didUpdateWidget(oldWidget);
    final previousRiderId = oldWidget.order.assignedRiderId ?? '';
    final nextRiderId = widget.order.assignedRiderId ?? '';
    final previousPhone = oldWidget.order.riderPhone ?? '';
    final nextPhone = widget.order.riderPhone ?? '';
    if (previousRiderId != nextRiderId || previousPhone != nextPhone) {
      _effectivePhoneFuture = _resolveEffectivePhone();
    }
  }

  Future<String?> _resolveEffectivePhone() async {
    final directPhone = (widget.order.riderPhone ?? '').trim();
    if (directPhone.isNotEmpty) {
      return directPhone;
    }

    final riderId = (widget.order.assignedRiderId ?? '').trim();
    if (riderId.isEmpty) {
      return null;
    }

    try {
      final snap = await FirebaseFirestore.instance.collection('riders').doc(riderId).get();
      final data = snap.data() ?? const <String, dynamic>{};
      final fromPhone = (data['phone'] ?? '').toString().trim();
      if (fromPhone.isNotEmpty) return fromPhone;
      final fromPhoneNumber = (data['phoneNumber'] ?? '').toString().trim();
      if (fromPhoneNumber.isNotEmpty) return fromPhoneNumber;
      final fromContact = (data['contactNumber'] ?? '').toString().trim();
      if (fromContact.isNotEmpty) return fromContact;
      return null;
    } catch (_) {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final order = widget.order;
    final hasRider = order.assignedRiderId != null && order.assignedRiderId!.isNotEmpty;

    return Card(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            if (!hasRider)
              Column(
                children: [
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: Colors.grey[300],
                    child: Icon(Icons.delivery_dining, color: Colors.grey[600], size: 22),
                  ),
                  const SizedBox(height: 8),
                  Text('Rider', style: Theme.of(context).textTheme.titleSmall),
                  Text('Searching...', style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.grey[600])),
                ],
              )
            else
              Column(
                crossAxisAlignment: CrossAxisAlignment.center,
                children: [
                  // Rider avatar
                  CircleAvatar(
                    radius: 22,
                    backgroundColor: Colors.green[100],
                    backgroundImage: order.riderPhotoUrl != null && order.riderPhotoUrl!.isNotEmpty
                        ? NetworkImage(order.riderPhotoUrl!)
                        : null,
                    child: order.riderPhotoUrl == null || order.riderPhotoUrl!.isEmpty
                        ? Icon(Icons.person, color: Colors.green[700], size: 20)
                        : null,
                  ),
                  const SizedBox(height: 8),
                  // Rider name
                  Text(
                    order.riderName ?? 'Rider',
                    style: Theme.of(context).textTheme.titleSmall?.copyWith(fontWeight: FontWeight.w600),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  // Rider status
                  Text(
                    _getRiderStatus(order.status),
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: Colors.green[700],
                          fontWeight: FontWeight.w500,
                        ),
                  ),
                  const SizedBox(height: 8),
                  // Call button
                  FutureBuilder<String?>(
                    future: _effectivePhoneFuture,
                    builder: (context, snapshot) {
                      final effectivePhone = (snapshot.data ?? '').trim();
                      return SizedBox(
                        height: 32,
                        child: OutlinedButton.icon(
                          onPressed: hasRider ? () => _launchPhoneDialer(context, effectivePhone) : null,
                          icon: const Icon(Icons.call, size: 16),
                          label: const Text('Call'),
                          style: OutlinedButton.styleFrom(
                            padding: const EdgeInsets.symmetric(horizontal: 8),
                            side: const BorderSide(color: Colors.green),
                          ),
                        ),
                      );
                    },
                  ),
                ],
              ),
          ],
        ),
      ),
    );
  }

  String _getRiderStatus(OrderStatus status) {
    switch (status) {
      case OrderStatus.riderAssigned:
        return 'Arriving';
      case OrderStatus.onTheWay:
        return 'On the way';
      case OrderStatus.delivered:
        return 'Delivered';
      default:
        return 'Arriving';
    }
  }
}
