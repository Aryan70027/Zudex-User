// Highlights vendor story, location, and catalogue with add-to-cart hooks.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/models/product.dart';
import '../../core/models/vendor.dart';
import '../../core/services/data_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/providers.dart';
import '../../utils/cart_conflict_handler.dart';
import '../../widgets/product_grid_item.dart';

class StoreDetailPage extends ConsumerStatefulWidget {
  const StoreDetailPage({super.key, required this.vendorId, this.vendor});

  final String vendorId;
  final Vendor? vendor;

  @override
  ConsumerState<StoreDetailPage> createState() => _StoreDetailPageState();
}

class _StoreDetailPageState extends ConsumerState<StoreDetailPage> {
  String? _selectedCategory;
  String? _selectedSubcategory;
  late Future<Vendor?> _vendorFuture;
  Future<List<Product>>? _productsFuture;
  String? _productsVendorId;
  final ScrollController _outerScrollController = ScrollController();

  @override
  void initState() {
    super.initState();
    final data = ref.read(dataServiceProvider);
    _vendorFuture = widget.vendor != null
        ? Future.value(widget.vendor)
        : data.fetchVendorById(widget.vendorId);
  }

  @override
  void didUpdateWidget(covariant StoreDetailPage oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.vendorId != widget.vendorId || oldWidget.vendor != widget.vendor) {
      final data = ref.read(dataServiceProvider);
      _vendorFuture = widget.vendor != null
          ? Future.value(widget.vendor)
          : data.fetchVendorById(widget.vendorId);
      _productsFuture = null;
      _productsVendorId = null;
      _selectedCategory = null;
      _selectedSubcategory = null;
    }
  }

  @override
  void dispose() {
    _outerScrollController.dispose();
    super.dispose();
  }

  Future<List<Product>> _getProductsFuture(String vendorId, DataService data) {
    if (_productsFuture == null || _productsVendorId != vendorId) {
      _productsVendorId = vendorId;
      _productsFuture = data.fetchProductsByVendor(vendorId);
    }
    return _productsFuture!;
  }

  @override
  Widget build(BuildContext context) {
    final DataService data = ref.watch(dataServiceProvider);
    return FutureBuilder<Vendor?>(
      future: _vendorFuture,
      builder: (context, vendorSnapshot) {
        if (vendorSnapshot.connectionState != ConnectionState.done) {
          return const Scaffold(
            body: SafeArea(
              child: Padding(
                padding: EdgeInsets.all(16),
                child: _StoreDetailSkeleton(),
              ),
            ),
          );
        }
        final vendorData = vendorSnapshot.data;
        if (vendorData == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Store')),
            body: const Center(child: Text('Store not found.')),
          );
        }
        return FutureBuilder<List<Product>>(
          future: _getProductsFuture(vendorData.id, data),
          builder: (context, productsSnapshot) {
            final products = productsSnapshot.data ?? const <Product>[];
            final storeProducts = products.where((product) => product.vendorId == vendorData.id).toList();
            final loadingProducts = productsSnapshot.connectionState != ConnectionState.done;
            final hasProductError = productsSnapshot.hasError;
            final cartItems = ref.watch(cartProvider);
            final cartQtyByProductId = <String, int>{
              for (final item in cartItems) item.product.id: item.quantity,
            };
            final groupedProducts = <String, Map<String, List<Product>>>{};
            for (final product in storeProducts) {
              final category = _groupLabel(product.category, fallback: 'Other');
              final subcategory = _groupLabel(product.subcategory, fallback: 'All');
              final categoryMap = groupedProducts.putIfAbsent(category, () => <String, List<Product>>{});
              final subList = categoryMap.putIfAbsent(subcategory, () => <Product>[]);
              subList.add(product);
            }

            final sortedCategories = groupedProducts.keys.toList()
              ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));

            final effectiveCategory = (_selectedCategory != null && groupedProducts.containsKey(_selectedCategory))
                ? _selectedCategory!
                : (sortedCategories.isNotEmpty ? sortedCategories.first : null);

            final sortedSubcategories = effectiveCategory == null
                ? <String>[]
                : (groupedProducts[effectiveCategory]!.keys.toList()
                  ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase())));

            final effectiveSubcategory = (_selectedSubcategory != null && sortedSubcategories.contains(_selectedSubcategory))
                ? _selectedSubcategory!
                : (sortedSubcategories.isNotEmpty ? sortedSubcategories.first : null);

            final visibleProducts = (effectiveCategory == null || effectiveSubcategory == null)
                ? const <Product>[]
                : groupedProducts[effectiveCategory]![effectiveSubcategory]!;

            return Scaffold(
              backgroundColor: AppColors.background,
              appBar: AppBar(title: Text(vendorData.name)),
              body: ListView(
                key: PageStorageKey<String>('store-detail-scroll-${widget.vendorId}'),
                controller: _outerScrollController,
                padding: const EdgeInsets.all(16),
                children: [
                  ClipRRect(
                    borderRadius: BorderRadius.circular(16),
                    child: Image.network(
                      vendorData.imageUrl,
                      height: 200,
                      width: double.infinity,
                      fit: BoxFit.cover,
                      loadingBuilder: (context, child, loadingProgress) {
                        if (loadingProgress == null) {
                          return child;
                        }
                        return Container(
                          height: 200,
                          color: AppColors.surface,
                          alignment: Alignment.center,
                          child: const CircularProgressIndicator(),
                        );
                      },
                      errorBuilder: (context, error, stackTrace) => Container(
                        height: 200,
                        color: AppColors.surface,
                        alignment: Alignment.center,
                        child: const Icon(Icons.store_mall_directory, size: 48),
                      ),
                    ),
                  ),
                  const SizedBox(height: 16),
                  Text(
                    vendorData.description.trim().isEmpty ? 'Fresh essentials from this store.' : vendorData.description,
                    style: Theme.of(context).textTheme.bodyLarge,
                  ),
                  if (!vendorData.isOpen) ...[
                    const SizedBox(height: 12),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.red.withAlpha((0.08 * 255).round()),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: Colors.red.withAlpha((0.24 * 255).round())),
                      ),
                      child: Row(
                        children: [
                          Icon(Icons.power_settings_new_rounded, color: Colors.red.shade700, size: 18),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              'Store is currently not accepting orders. You can still browse and add items to cart.',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: Colors.red.shade700,
                                    fontWeight: FontWeight.w700,
                                  ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                  const SizedBox(height: 12),
                  if (vendorData.tags.isNotEmpty)
                    Wrap(
                      spacing: 8,
                      children: vendorData.tags.map((tag) => Chip(label: Text(tag), backgroundColor: AppColors.surface)).toList(),
                    ),
                  const SizedBox(height: 16),
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            const Icon(Icons.location_on_outlined, size: 18, color: AppColors.primaryDark),
                            const SizedBox(width: 6),
                            Expanded(
                              child: Text(
                                vendorData.address.trim().isEmpty ? 'Address unavailable' : vendorData.address,
                                style: Theme.of(context).textTheme.bodyMedium,
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Text(
                          'Estimated delivery: ${vendorData.deliveryTime}',
                          style: Theme.of(context).textTheme.bodySmall,
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 24),
                  Text('Store products', style: Theme.of(context).textTheme.titleLarge),
                  const SizedBox(height: 12),
                  if (loadingProducts)
                    const _StoreCatalogSkeleton()
                  else if (hasProductError)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: const Text('Unable to load products right now.'),
                    )
                  else if (storeProducts.isEmpty)
                    Container(
                      padding: const EdgeInsets.all(14),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: const Text('No products available for this store right now.'),
                    )
                  else
                    Column(
                      children: [
                        SingleChildScrollView(
                          scrollDirection: Axis.horizontal,
                          child: Row(
                            children: sortedCategories.map((category) {
                              final selected = category == effectiveCategory;
                              return Padding(
                                padding: const EdgeInsets.only(right: 8),
                                child: ChoiceChip(
                                  label: Text(_limitText(category, 22)),
                                  selected: selected,
                                  onSelected: (_) {
                                    final nextSubcategories = groupedProducts[category]!.keys.toList()
                                      ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
                                    setState(() {
                                      _selectedCategory = category;
                                      _selectedSubcategory = nextSubcategories.isNotEmpty ? nextSubcategories.first : null;
                                    });
                                  },
                                ),
                              );
                            }).toList(),
                          ),
                        ),
                        const SizedBox(height: 12),
                        Container(
                          height: 460,
                          decoration: BoxDecoration(
                            color: Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(color: AppColors.border),
                          ),
                          child: Row(
                            children: [
                              Container(
                                width: 106,
                                decoration: BoxDecoration(
                                  color: AppColors.surface,
                                  borderRadius: const BorderRadius.horizontal(left: Radius.circular(14)),
                                  border: Border(right: BorderSide(color: AppColors.border)),
                                ),
                                child: ListView.builder(
                                  primary: false,
                                  physics: const ClampingScrollPhysics(),
                                  itemCount: sortedSubcategories.length,
                                  itemBuilder: (context, index) {
                                    final sub = sortedSubcategories[index];
                                    final selected = sub == effectiveSubcategory;
                                    return Material(
                                      color: selected ? Colors.white : Colors.transparent,
                                      child: InkWell(
                                        onTap: () => setState(() => _selectedSubcategory = sub),
                                        child: Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 12),
                                          decoration: BoxDecoration(
                                            border: Border(
                                              left: BorderSide(
                                                color: selected ? AppColors.primary : Colors.transparent,
                                                width: 3,
                                              ),
                                            ),
                                          ),
                                          child: Text(
                                            _limitText(sub, 18),
                                            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                              fontWeight: selected ? FontWeight.w700 : FontWeight.w500,
                                              color: selected ? AppColors.primaryDark : AppColors.textSecondary,
                                            ),
                                          ),
                                        ),
                                      ),
                                    );
                                  },
                                ),
                              ),
                              Expanded(
                                child: visibleProducts.isEmpty
                                    ? const Center(child: Text('No products in this subcategory.'))
                                    : LayoutBuilder(
                                        builder: (context, constraints) {
                                          final crossAxisCount = constraints.maxWidth < 300 ? 1 : 2;
                                          return GridView.builder(
                                            primary: false,
                                            physics: const ClampingScrollPhysics(),
                                            padding: const EdgeInsets.all(10),
                                            itemCount: visibleProducts.length,
                                            gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                              crossAxisCount: crossAxisCount,
                                              mainAxisSpacing: 10,
                                              crossAxisSpacing: 10,
                                              childAspectRatio: crossAxisCount == 1 ? 0.95 : 0.66,
                                            ),
                                            itemBuilder: (context, index) {
                                              final product = visibleProducts[index];
                                              final quantity = cartQtyByProductId[product.id] ?? 0;
                                              return ProductGridItem(
                                                product: product,
                                                storeName: vendorData.name,
                                                dimmed: !vendorData.isOpen,
                                                quantity: quantity,
                                                onTap: () async {
                                                  await context.push('/home/product/${product.id}', extra: product);
                                                },
                                                onAdd: () => unawaited(handleAddToCart(context: context, ref: ref, product: product)),
                                                onIncrement: () => unawaited(handleAddToCart(context: context, ref: ref, product: product)),
                                                onDecrement: () => ref.read(cartProvider.notifier).updateQuantity(product, quantity - 1),
                                              );
                                            },
                                          );
                                        },
                                      ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  const SizedBox(height: 12),
                  SizedBox(
                    width: double.infinity,
                    child: ElevatedButton(
                      onPressed: () => context.go('/cart'),
                      child: Text('View cart • ${formatCurrency(ref.watch(cartSummaryProvider).subtotal)}'),
                    ),
                  ),
                ],
              ),
            );
          },
        );
      },
    );
  }
}

String _limitText(String raw, int maxLength) {
  final text = raw.trim();
  if (text.length <= maxLength) return text;
  return '${text.substring(0, maxLength - 1)}...';
}

String _groupLabel(String raw, {required String fallback}) {
  final text = raw.trim();
  if (text.isEmpty) return fallback;
  return text;
}

class _StoreDetailSkeleton extends StatelessWidget {
  const _StoreDetailSkeleton();

  @override
  Widget build(BuildContext context) {
    return ListView(
      children: const [
        _SkeletonBox(borderRadius: 16, height: 200),
        SizedBox(height: 16),
        _SkeletonBox(borderRadius: 10, height: 18),
        SizedBox(height: 8),
        _SkeletonBox(borderRadius: 10, height: 18, width: 220),
        SizedBox(height: 14),
        _SkeletonBox(borderRadius: 14, height: 84),
        SizedBox(height: 18),
        _StoreCatalogSkeleton(),
      ],
    );
  }
}

class _StoreCatalogSkeleton extends StatelessWidget {
  const _StoreCatalogSkeleton();

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 460,
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        children: [
          Container(
            width: 106,
            decoration: BoxDecoration(
              color: AppColors.surface,
              borderRadius: const BorderRadius.horizontal(left: Radius.circular(14)),
              border: Border(right: BorderSide(color: AppColors.border)),
            ),
            child: ListView.separated(
              itemCount: 6,
              padding: const EdgeInsets.all(10),
              separatorBuilder: (_, __) => const SizedBox(height: 10),
              itemBuilder: (_, __) => const _SkeletonBox(borderRadius: 8, height: 34),
            ),
          ),
          Expanded(
            child: GridView.builder(
              padding: const EdgeInsets.all(10),
              itemCount: 4,
              gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                crossAxisCount: 2,
                mainAxisSpacing: 10,
                crossAxisSpacing: 10,
                childAspectRatio: 0.66,
              ),
              itemBuilder: (_, __) => const _SkeletonBox(borderRadius: 14),
            ),
          ),
        ],
      ),
    );
  }
}

class _SkeletonBox extends StatefulWidget {
  const _SkeletonBox({required this.borderRadius, this.height, this.width});

  final double borderRadius;
  final double? height;
  final double? width;

  @override
  State<_SkeletonBox> createState() => _SkeletonBoxState();
}

class _SkeletonBoxState extends State<_SkeletonBox> with SingleTickerProviderStateMixin {
  late final AnimationController _controller;

  @override
  void initState() {
    super.initState();
    _controller = AnimationController(vsync: this, duration: const Duration(milliseconds: 950))
      ..repeat(reverse: true);
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final value = _controller.value;
        final base = Color.lerp(const Color(0xFFEDEFF3), const Color(0xFFF7F8FA), value) ?? const Color(0xFFEDEFF3);
        return Container(
          width: widget.width,
          height: widget.height,
          decoration: BoxDecoration(
            color: base,
            borderRadius: BorderRadius.circular(widget.borderRadius),
            border: Border.all(color: const Color(0xFFE4E7EC)),
          ),
        );
      },
    );
  }
}
