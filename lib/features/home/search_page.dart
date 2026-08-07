// Unified search page: finds both stores and products within the user's selected city.
import 'dart:async';

import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/product.dart';
import '../../core/models/vendor.dart';
import '../../core/services/data_service.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/city_provider.dart';
import '../../providers/providers.dart';
import '../../utils/cart_conflict_handler.dart';
import '../../widgets/product_grid_item.dart';

class SearchPage extends ConsumerStatefulWidget {
  const SearchPage({super.key});

  @override
  ConsumerState<SearchPage> createState() => _SearchPageState();
}

class _SearchPageState extends ConsumerState<SearchPage> {
  final _controller = TextEditingController();
  final _focusNode = FocusNode();
  late final DataService _dataService;
  Timer? _debounce;

  String _query = '';
  bool _searching = false;
  List<Vendor> _allVendors = const [];
  List<Vendor> _matchedVendors = const [];
  List<Product> _matchedProducts = const [];
  bool _vendorsLoaded = false;

  @override
  void initState() {
    super.initState();
    _dataService = ref.read(dataServiceProvider);
    _focusNode.requestFocus();
    Future<void>.microtask(_loadVendors);
  }

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    _focusNode.dispose();
    super.dispose();
  }

  Future<void> _loadVendors() async {
    final cityId = ref.read(cityProvider).cityId;
    final vendors = await _dataService.fetchLiveVendors(cityId: cityId, limit: 100);
    if (!mounted) return;
    setState(() {
      _allVendors = vendors;
      _vendorsLoaded = true;
    });
    // Re-run filter if query already entered while loading
    if (_query.length >= 2) _applyFilter(_query);
  }

  void _onQueryChanged(String value) {
    setState(() => _query = value);
    _debounce?.cancel();
    if (value.trim().length < 2) {
      setState(() {
        _matchedVendors = const [];
        _matchedProducts = const [];
        _searching = false;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _applyFilter(value));
  }

  void _applyFilter(String value) {
    if (!mounted) return;
    final q = value.trim().toLowerCase();
    if (q.isEmpty) return;
    final vendorOpenById = {for (final vendor in _allVendors) vendor.id: vendor.isOpen};

    // Filter vendors client-side
    final matchedVendors = _allVendors.where((v) => v.name.toLowerCase().contains(q)).toList()
      ..sort((a, b) {
        final statusCompare = (a.isOpen == b.isOpen) ? 0 : (a.isOpen ? -1 : 1);
        if (statusCompare != 0) return statusCompare;
        return a.name.toLowerCase().compareTo(b.name.toLowerCase());
      });
    setState(() {
      _matchedVendors = matchedVendors;
      _searching = true;
    });

    // Search products via city_products
    final cityId = ref.read(cityProvider).cityId ?? '';
    _dataService.searchCityProducts(cityId: cityId, query: q, limit: 120).then((products) {
      if (!mounted || _query.trim().toLowerCase() != q) return;
      final sortedProducts = [...products]
        ..sort((a, b) {
          final aClosed = vendorOpenById[a.vendorId] == false;
          final bClosed = vendorOpenById[b.vendorId] == false;
          if (aClosed != bClosed) {
            return aClosed ? 1 : -1;
          }
          return a.name.toLowerCase().compareTo(b.name.toLowerCase());
        });
      setState(() {
        _matchedProducts = sortedProducts;
        _searching = false;
      });
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final cartNotifier = ref.read(cartProvider.notifier);
    final cartItems = ref.watch(cartProvider);
    final vendorOpenById = {for (final vendor in _allVendors) vendor.id: vendor.isOpen};
    final qtyByProductId = <String, int>{
      for (final item in cartItems) item.product.id: item.quantity,
    };

    final bool hasQuery = _query.trim().length >= 2;
    final bool noResults = hasQuery && !_searching && _matchedVendors.isEmpty && _matchedProducts.isEmpty;

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.white,
        elevation: 0,
        titleSpacing: 0,
        leading: BackButton(onPressed: () => context.pop()),
        title: TextField(
          controller: _controller,
          focusNode: _focusNode,
          autofocus: true,
          textInputAction: TextInputAction.search,
          onChanged: _onQueryChanged,
          decoration: InputDecoration(
            hintText: 'Search stores and products…',
            hintStyle: theme.textTheme.bodyMedium?.copyWith(color: AppColors.textSecondary),
            border: InputBorder.none,
            contentPadding: const EdgeInsets.symmetric(vertical: 14),
          ),
          style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w600),
        ),
        actions: [
          if (_controller.text.isNotEmpty)
            IconButton(
              icon: const Icon(Icons.close_rounded),
              onPressed: () {
                _controller.clear();
                _onQueryChanged('');
              },
            ),
        ],
      ),
      body: !hasQuery
          ? _buildEmptyPrompt(theme)
          : _searching && _matchedVendors.isEmpty && _matchedProducts.isEmpty
              ? const Center(child: CircularProgressIndicator())
              : noResults
                  ? _buildNoResults(theme)
                  : CustomScrollView(
                      slivers: [
                        if (_matchedVendors.isNotEmpty) ...[
                          _buildSectionHeader(theme, 'Stores', '${_matchedVendors.length} found'),
                          SliverList(
                            delegate: SliverChildBuilderDelegate(
                              (context, index) {
                                final vendor = _matchedVendors[index];
                                return _VendorResultTile(
                                  vendor: vendor,
                                  onTap: () => context.push('/home/store/${vendor.id}', extra: vendor),
                                );
                              },
                              childCount: _matchedVendors.length,
                            ),
                          ),
                        ],
                        if (_matchedProducts.isNotEmpty) ...[
                          _buildSectionHeader(theme, 'Products', '${_matchedProducts.length} found'),
                          SliverPadding(
                            padding: const EdgeInsets.symmetric(horizontal: 16),
                            sliver: SliverGrid(
                              delegate: SliverChildBuilderDelegate(
                                (context, index) {
                                  final product = _matchedProducts[index];
                                  final storeName = product.vendorName.isNotEmpty ? product.vendorName : 'Store';
                                  final qty = qtyByProductId[product.id] ?? 0;
                                  return ProductGridItem(
                                    product: product,
                                    storeName: storeName,
                                    dimmed: vendorOpenById[product.vendorId] == false,
                                    quantity: qty,
                                    onTap: () => context.push('/home/product/${product.id}', extra: product),
                                    onAdd: () => unawaited(handleAddToCart(context: context, ref: ref, product: product)),
                                    onIncrement: () => unawaited(handleAddToCart(context: context, ref: ref, product: product)),
                                    onDecrement: () => cartNotifier.updateQuantity(product, qty - 1),
                                  );
                                },
                                childCount: _matchedProducts.length,
                              ),
                              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                                crossAxisCount: 2,
                                mainAxisSpacing: 12,
                                crossAxisSpacing: 12,
                                childAspectRatio: 0.69,
                              ),
                            ),
                          ),
                          const SliverToBoxAdapter(child: SizedBox(height: 24)),
                        ],
                        if (_searching && (_matchedVendors.isNotEmpty || _matchedProducts.isNotEmpty))
                          const SliverToBoxAdapter(
                            child: Padding(
                              padding: EdgeInsets.symmetric(vertical: 16),
                              child: Center(child: CircularProgressIndicator(strokeWidth: 2)),
                            ),
                          ),
                      ],
                    ),
    );
  }

  Widget _buildEmptyPrompt(ThemeData theme) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_rounded, size: 64, color: AppColors.textSecondary.withAlpha(100)),
          const SizedBox(height: 16),
          Text(
            'Search stores and products',
            style: theme.textTheme.titleMedium?.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          Text(
            'Type at least 2 characters to start searching',
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildNoResults(ThemeData theme) {
    return Center(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.search_off_rounded, size: 64, color: AppColors.textSecondary.withAlpha(100)),
          const SizedBox(height: 16),
          Text(
            'No results for "$_query"',
            style: theme.textTheme.titleMedium?.copyWith(color: AppColors.textSecondary),
          ),
          const SizedBox(height: 8),
          Text(
            'Try a different search term',
            style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textSecondary),
          ),
        ],
      ),
    );
  }

  Widget _buildSectionHeader(ThemeData theme, String title, String subtitle) {
    return SliverToBoxAdapter(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(16, 20, 16, 8),
        child: Row(
          children: [
            Text(title, style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
            const SizedBox(width: 8),
            Text(subtitle, style: theme.textTheme.bodySmall?.copyWith(color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }
}

class _VendorResultTile extends StatelessWidget {
  const _VendorResultTile({required this.vendor, required this.onTap});

  final Vendor vendor;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isClosed = !vendor.isOpen;
    return InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
        child: Row(
          children: [
            ClipRRect(
              borderRadius: BorderRadius.circular(10),
              child: ColorFiltered(
                colorFilter: isClosed
                    ? const ColorFilter.matrix(<double>[
                        0.2126, 0.7152, 0.0722, 0, 0,
                        0.2126, 0.7152, 0.0722, 0, 0,
                        0.2126, 0.7152, 0.0722, 0, 0,
                        0, 0, 0, 1, 0,
                      ])
                    : const ColorFilter.mode(Colors.transparent, BlendMode.dst),
                child: CachedNetworkImage(
                  imageUrl: vendor.imageUrl,
                  width: 54,
                  height: 54,
                  fit: BoxFit.cover,
                  errorWidget: (_, __, ___) => Container(
                    width: 54,
                    height: 54,
                    color: AppColors.background,
                    child: const Icon(Icons.store_mall_directory, size: 28),
                  ),
                ),
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    vendor.name,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      fontWeight: FontWeight.w600,
                      color: isClosed ? Colors.black87 : AppColors.textPrimary,
                    ),
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                  ),
                  if (vendor.description.isNotEmpty) ...[
                    const SizedBox(height: 2),
                    Text(
                      vendor.description,
                      style: theme.textTheme.bodySmall?.copyWith(
                        color: isClosed ? Colors.black54 : AppColors.textSecondary,
                      ),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                    ),
                  ],
                ],
              ),
            ),
            if (isClosed)
              Container(
                margin: const EdgeInsets.only(right: 8),
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: Colors.black.withAlpha((0.08 * 255).round()),
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  'Closed',
                  style: theme.textTheme.bodySmall?.copyWith(
                    color: Colors.black87,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            const Icon(Icons.chevron_right_rounded, color: AppColors.textSecondary, size: 20),
          ],
        ),
      ),
    );
  }
}
