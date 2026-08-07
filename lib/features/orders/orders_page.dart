import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:url_launcher/url_launcher.dart';

import '../../core/models/order.dart';
import '../../core/models/order_status.dart';
import '../../core/models/vendor.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/providers.dart';

const String _userSupportPhone = '+919366922141';
const String _userSupportEmail = 'support@zudex.app';

class OrdersPage extends ConsumerStatefulWidget {
  const OrdersPage({super.key});

  @override
  ConsumerState<OrdersPage> createState() => _OrdersPageState();
}

class _OrdersPageState extends ConsumerState<OrdersPage> {
  static const int _pageSize = 2;
  int _visibleCount = _pageSize;

  Future<void> _showSupportSheet() async {
    if (!mounted) return;
    await showModalBottomSheet<void>(
      context: context,
      showDragHandle: true,
      builder: (context) {
        return SafeArea(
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
                  onTap: () async {
                    final launched = await launchUrl(
                      Uri(scheme: 'tel', path: _userSupportPhone),
                      mode: LaunchMode.externalApplication,
                    );
                    if (!launched && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Unable to open dialer right now.')),
                      );
                    }
                  },
                ),
                ListTile(
                  contentPadding: EdgeInsets.zero,
                  leading: const Icon(Icons.email_outlined),
                  title: const Text('Email support'),
                  subtitle: const Text(_userSupportEmail),
                  onTap: () async {
                    final launched = await launchUrl(
                      Uri(
                        scheme: 'mailto',
                        path: _userSupportEmail,
                        queryParameters: const {'subject': 'User app order support'},
                      ),
                    );
                    if (!launched && context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Unable to open email app right now.')),
                      );
                    }
                  },
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final persistedOrders = ref.watch(persistedOrdersProvider);
    final orders = ref.watch(effectiveOrdersProvider);
    final visibleCount = _visibleCount > orders.length ? orders.length : _visibleCount;
    final visibleOrders = orders.take(visibleCount).toList();
    final remainingOrders = orders.length - visibleCount;
    final deliveredCount = orders.where((order) => order.status == OrderStatus.delivered).length;

    if (persistedOrders.isLoading && orders.isEmpty) {
      return Scaffold(
        appBar: _buildAppBar(context),
        body: const Center(child: CircularProgressIndicator()),
      );
    }

    if (orders.isEmpty) {
      return Scaffold(
        appBar: _buildAppBar(context),
        body: _EmptyOrdersState(onBrowse: () => context.go('/home')),
      );
    }

    return Scaffold(
      appBar: _buildAppBar(context),
      body: CustomScrollView(
        slivers: [
          SliverToBoxAdapter(
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 10),
              child: _OrdersSummaryBar(
                totalOrders: orders.length,
                deliveredCount: deliveredCount,
                visibleCount: visibleCount,
              ),
            ),
          ),
          SliverPadding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
            sliver: SliverList.separated(
              itemCount: visibleOrders.length,
              itemBuilder: (context, index) => _SwiggyOrderCard(order: visibleOrders[index]),
              separatorBuilder: (context, index) => const SizedBox(height: 14),
            ),
          ),
          if (remainingOrders > 0)
            SliverToBoxAdapter(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 0, 16, 28),
                child: Center(
                  child: OutlinedButton(
                    onPressed: () {
                      setState(() {
                        _visibleCount += _pageSize;
                      });
                    },
                    style: OutlinedButton.styleFrom(
                      side: const BorderSide(color: Color(0xFFF97316)),
                      foregroundColor: const Color(0xFFF97316),
                      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(14),
                      ),
                    ),
                    child: Text(
                      remainingOrders >= _pageSize ? 'View $_pageSize more' : 'View $remainingOrders more',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                  ),
                ),
              ),
            ),
        ],
      ),
    );
  }

  AppBar _buildAppBar(BuildContext context) {
    return AppBar(
      leading: IconButton(
        icon: const Icon(Icons.arrow_back_rounded),
        onPressed: () {
          if (Navigator.of(context).canPop()) {
            Navigator.of(context).pop();
            return;
          }
          context.go('/home');
        },
      ),
      title: const Text('My Orders'),
      centerTitle: false,
      actions: [
        IconButton(
          tooltip: 'Need support',
          onPressed: _showSupportSheet,
          icon: const Icon(Icons.support_agent_outlined),
        ),
      ],
    );
  }
}

class _OrdersSummaryBar extends StatelessWidget {
  const _OrdersSummaryBar({
    required this.totalOrders,
    required this.deliveredCount,
    required this.visibleCount,
  });

  final int totalOrders;
  final int deliveredCount;
  final int visibleCount;

  @override
  Widget build(BuildContext context) {
    const actionColor = Color(0xFFF97316);

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(18),
        border: Border.all(color: AppColors.border),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(8),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Row(
        children: [
          Container(
            width: 44,
            height: 44,
            decoration: BoxDecoration(
              color: actionColor.withAlpha(22),
              borderRadius: BorderRadius.circular(14),
            ),
            child: const Icon(Icons.receipt_long_rounded, color: actionColor),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  'Order History',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(
                    fontWeight: FontWeight.w700,
                    color: AppColors.textPrimary,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  '$visibleCount of $totalOrders shown • $deliveredCount delivered',
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                    color: AppColors.textSecondary,
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    const Icon(Icons.support_agent_outlined, size: 14, color: AppColors.textSecondary),
                    const SizedBox(width: 6),
                    Expanded(
                      child: Text(
                        'Need help? +919366922141 • support@zudex.app',
                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.textSecondary,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _SwiggyOrderCard extends ConsumerWidget {
  const _SwiggyOrderCard({required this.order});

  final Order order;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final dataService = ref.watch(dataServiceProvider);

    return FutureBuilder<Vendor?>(
      future: dataService.fetchVendorById(order.vendorId),
      builder: (context, snapshot) {
        final vendor = snapshot.data;

        return Container(
          decoration: BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.circular(20),
            border: Border.all(color: AppColors.border),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withAlpha(8),
                blurRadius: 18,
                offset: const Offset(0, 6),
              ),
            ],
          ),
          child: Material(
            color: Colors.transparent,
            child: InkWell(
              borderRadius: BorderRadius.circular(20),
              onTap: () => context.go('/orders/${order.id}'),
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        _StoreImage(imageUrl: vendor?.imageUrl),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                vendor?.name ?? 'Store',
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                  fontWeight: FontWeight.w800,
                                  color: AppColors.textPrimary,
                                ),
                              ),
                              const SizedBox(height: 4),
                              Text(
                                _itemsSummary(order),
                                maxLines: 2,
                                overflow: TextOverflow.ellipsis,
                                style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: AppColors.textSecondary,
                                  height: 1.35,
                                ),
                              ),
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                crossAxisAlignment: WrapCrossAlignment.center,
                                children: [
                                  _StatusPill(status: order.status),
                                  Text(
                                    _relativePlacedText(order.placedAt),
                                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                      color: AppColors.textSecondary,
                                    ),
                                  ),
                                ],
                              ),
                              if (order.status == OrderStatus.cancelled &&
                                  (order.cancelReason?.trim().isNotEmpty ?? false)) ...[
                                const SizedBox(height: 8),
                                Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Icon(Icons.info_outline, size: 14, color: Color(0xFFB91C1C)),
                                    const SizedBox(width: 6),
                                    Expanded(
                                      child: Text(
                                        'Reason: ${order.cancelReason!.trim()}',
                                        maxLines: 2,
                                        overflow: TextOverflow.ellipsis,
                                        style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                          color: const Color(0xFFB91C1C),
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ],
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 14),
                    Container(
                      height: 1,
                      color: AppColors.border.withAlpha(160),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        const Icon(Icons.location_on_outlined, size: 16, color: AppColors.textSecondary),
                        const SizedBox(width: 6),
                        Expanded(
                          child: Text(
                            order.address,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                              color: AppColors.textSecondary,
                              height: 1.35,
                            ),
                          ),
                        ),
                      ],
                    ),
                    if (order.assignedRiderId != null && order.assignedRiderId!.isNotEmpty) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Container(
                            width: 26,
                            height: 26,
                            decoration: BoxDecoration(
                              color: const Color(0xFFDCFCE7),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.two_wheeler_rounded,
                              size: 14,
                              color: Color(0xFF15803D),
                            ),
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Delivery partner: ${order.riderName ?? 'Assigned'}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: const Color(0xFF15803D),
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                    const SizedBox(height: 14),
                    LayoutBuilder(
                      builder: (context, constraints) {
                        final compact = constraints.maxWidth < 340;
                        final actionButton = OutlinedButton(
                          onPressed: () => context.go('/orders/${order.id}'),
                          style: OutlinedButton.styleFrom(
                            side: const BorderSide(color: Color(0xFFF97316)),
                            foregroundColor: const Color(0xFFF97316),
                            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                            minimumSize: Size.zero,
                            tapTargetSize: MaterialTapTargetSize.shrinkWrap,
                            shape: RoundedRectangleBorder(
                              borderRadius: BorderRadius.circular(12),
                            ),
                          ),
                          child: Text(
                            _primaryActionLabel(order.status),
                            style: const TextStyle(fontWeight: FontWeight.w800),
                          ),
                        );

                        final priceBlock = Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              formatCurrency(order.total),
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                fontWeight: FontWeight.w800,
                                color: AppColors.textPrimary,
                              ),
                            ),
                            const SizedBox(height: 2),
                            Text(
                              '${order.items.length} ${order.items.length == 1 ? 'item' : 'items'}',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AppColors.textSecondary,
                              ),
                            ),
                          ],
                        );

                        if (compact) {
                          return Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              priceBlock,
                              const SizedBox(height: 10),
                              actionButton,
                            ],
                          );
                        }

                        return Row(
                          children: [
                            Expanded(child: priceBlock),
                            const SizedBox(width: 12),
                            Flexible(child: actionButton),
                          ],
                        );
                      },
                    ),
                  ],
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  String _itemsSummary(Order order) {
    final names = order.items.map((item) => item.product.name.trim()).where((name) => name.isNotEmpty).toList();
    if (names.isEmpty) {
      return 'Order placed successfully';
    }
    if (names.length == 1) {
      return names.first;
    }
    if (names.length == 2) {
      return '${names[0]}, ${names[1]}';
    }
    return '${names[0]}, ${names[1]} +${names.length - 2} more';
  }

  String _relativePlacedText(DateTime placedAt) {
    final difference = DateTime.now().difference(placedAt);
    if (difference.inMinutes < 60) {
      final minutes = difference.inMinutes.clamp(1, 59);
      return '$minutes min ago';
    }
    if (difference.inHours < 24) {
      return '${difference.inHours} hr ago';
    }
    if (difference.inDays == 1) {
      return 'Yesterday • ${formatDateTime(placedAt)}';
    }
    if (difference.inDays < 7) {
      return '${difference.inDays} days ago • ${formatDateTime(placedAt)}';
    }
    return formatDateTime(placedAt);
  }

  String _primaryActionLabel(OrderStatus status) {
    switch (status) {
      case OrderStatus.delivered:
        return 'Details';
      case OrderStatus.cancelled:
        return 'View';
      case OrderStatus.created:
      case OrderStatus.accepted:
      case OrderStatus.preparing:
      case OrderStatus.riderAssigned:
      case OrderStatus.onTheWay:
        return 'Track order';
    }
  }
}

class _StoreImage extends StatelessWidget {
  const _StoreImage({required this.imageUrl});

  final String? imageUrl;

  @override
  Widget build(BuildContext context) {
    return ClipRRect(
      borderRadius: BorderRadius.circular(16),
      child: Container(
        width: 72,
        height: 72,
        color: const Color(0xFFFFF1E8),
        child: imageUrl != null && imageUrl!.trim().isNotEmpty
            ? Image.network(
                imageUrl!,
                fit: BoxFit.cover,
                errorBuilder: (context, error, stackTrace) => _placeholder(),
              )
            : _placeholder(),
      ),
    );
  }

  Widget _placeholder() {
    return const Icon(
      Icons.storefront_rounded,
      color: Color(0xFFF97316),
      size: 28,
    );
  }
}

class _StatusPill extends StatelessWidget {
  const _StatusPill({required this.status});

  final OrderStatus status;

  @override
  Widget build(BuildContext context) {
    final color = _statusColor(status);

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: color.withAlpha(18),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Text(
        _statusLabel(status),
        style: Theme.of(context).textTheme.bodySmall?.copyWith(
          color: color,
          fontWeight: FontWeight.w800,
        ),
      ),
    );
  }

  String _statusLabel(OrderStatus status) {
    switch (status) {
      case OrderStatus.created:
        return 'PLACED';
      case OrderStatus.accepted:
        return 'CONFIRMED';
      case OrderStatus.preparing:
        return 'PREPARING';
      case OrderStatus.riderAssigned:
        return 'RIDER ASSIGNED';
      case OrderStatus.onTheWay:
        return 'ON THE WAY';
      case OrderStatus.delivered:
        return 'DELIVERED';
      case OrderStatus.cancelled:
        return 'CANCELLED';
    }
  }

  Color _statusColor(OrderStatus status) {
    switch (status) {
      case OrderStatus.created:
      case OrderStatus.accepted:
      case OrderStatus.preparing:
        return const Color(0xFFF97316);
      case OrderStatus.riderAssigned:
      case OrderStatus.onTheWay:
        return const Color(0xFF2563EB);
      case OrderStatus.delivered:
        return const Color(0xFF16A34A);
      case OrderStatus.cancelled:
        return const Color(0xFFDC2626);
    }
  }
}

class _EmptyOrdersState extends StatelessWidget {
  const _EmptyOrdersState({required this.onBrowse});

  final VoidCallback onBrowse;

  @override
  Widget build(BuildContext context) {
    return Center(
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 28),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Container(
              width: 92,
              height: 92,
              decoration: BoxDecoration(
                color: const Color(0xFFFFF1E8),
                borderRadius: BorderRadius.circular(28),
              ),
              child: const Icon(
                Icons.receipt_long_rounded,
                size: 42,
                color: Color(0xFFF97316),
              ),
            ),
            const SizedBox(height: 22),
            Text(
              'No orders yet',
              style: Theme.of(context).textTheme.titleLarge?.copyWith(
                fontWeight: FontWeight.w800,
              ),
            ),
            const SizedBox(height: 8),
            Text(
              'Once you place an order, it will appear here with live status updates.',
              textAlign: TextAlign.center,
              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                color: AppColors.textSecondary,
              ),
            ),
            const SizedBox(height: 20),
            ElevatedButton(
              onPressed: onBrowse,
              style: ElevatedButton.styleFrom(
                backgroundColor: const Color(0xFFF97316),
                foregroundColor: Colors.white,
              ),
              child: const Text('Browse stores'),
            ),
          ],
        ),
      ),
    );
  }
}
