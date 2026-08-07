import 'dart:async';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/models/product.dart';
import '../../core/models/vendor.dart';
import '../../core/services/data_service.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/city_provider.dart';
import '../../providers/providers.dart';
import '../../utils/cart_conflict_handler.dart';
import '../../widgets/category_chip.dart';
import '../../widgets/product_grid_item.dart';
import '../../widgets/store_card.dart';

class HomePage extends ConsumerStatefulWidget {
  const HomePage({super.key});

  @override
  ConsumerState<HomePage> createState() => _HomePageState();
}

class _HomePageState extends ConsumerState<HomePage> {
  static const int _categoryPageSize = 50;

  late final DataService _dataService;
  late final ScrollController _scrollController;
  bool _loading = true;
  bool _loadingCategoryProducts = false;
  bool _navLock = false;
  bool _hasMoreCategoryProducts = false;
  String? _error;
  String _selectedHomeCategory = 'All';
  List<Vendor> _vendors = const [];
  List<Product> _products = const [];
  List<Product> _categoryProducts = const [];
  List<String> _homeCategories = const ['All'];
  QueryDocumentSnapshot<Map<String, dynamic>>? _categoryCursor;

  Future<List<_CityOption>> _fetchAvailableCities() async {
    final snapshot = await FirebaseFirestore.instance
        .collection('cities')
        .where('isActive', isEqualTo: true)
        .get();

    final cities = snapshot.docs
        .map(
          (doc) => _CityOption(
            id: doc.id,
            name: (doc.data()['cityName'] ?? '').toString().trim(),
            state: (doc.data()['state'] ?? '').toString().trim(),
          ),
        )
        .where((city) => city.name.isNotEmpty)
        .toList();

    cities.sort((a, b) => a.name.compareTo(b.name));
    return cities;
  }

  Future<void> _openCityPicker() async {
    final currentCityId = ref.read(cityProvider).cityId;
    final selected = await showModalBottomSheet<_CityOption>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (context) {
        return FractionallySizedBox(
          heightFactor: 0.72,
          child: Container(
            decoration: const BoxDecoration(
              color: Colors.white,
              borderRadius: BorderRadius.vertical(top: Radius.circular(24)),
            ),
            child: Column(
              children: [
                const SizedBox(height: 10),
                Container(
                  width: 42,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(999),
                  ),
                ),
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                  child: Row(
                    children: [
                      const Icon(Icons.location_city_rounded, color: AppColors.primaryDark),
                      const SizedBox(width: 8),
                      Text(
                        'Choose your city',
                        style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                      ),
                    ],
                  ),
                ),
                const Divider(height: 1),
                Expanded(
                  child: FutureBuilder<List<_CityOption>>(
                    future: _fetchAvailableCities(),
                    builder: (context, snapshot) {
                      if (snapshot.connectionState != ConnectionState.done) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      if (snapshot.hasError) {
                        return const Center(child: Text('Unable to load cities right now.'));
                      }
                      final cities = snapshot.data ?? const <_CityOption>[];
                      if (cities.isEmpty) {
                        return const Center(child: Text('No active cities available currently.'));
                      }
                      return ListView.separated(
                        padding: const EdgeInsets.all(14),
                        itemCount: cities.length,
                        separatorBuilder: (_, __) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final city = cities[index];
                          final isSelected = city.id == currentCityId;
                          return Material(
                            color: Colors.transparent,
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => Navigator.of(context).pop(city),
                              child: Ink(
                                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 12),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(12),
                                  border: Border.all(
                                    color: isSelected
                                        ? AppColors.primary.withAlpha((0.45 * 255).round())
                                        : AppColors.border,
                                  ),
                                  color: isSelected
                                      ? AppColors.primary.withAlpha((0.08 * 255).round())
                                      : Colors.white,
                                ),
                                child: Row(
                                  children: [
                                    Icon(
                                      Icons.location_on_rounded,
                                      color: isSelected ? AppColors.primaryDark : AppColors.textSecondary,
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment: CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            city.name,
                                            style: Theme.of(context)
                                                .textTheme
                                                .titleMedium
                                                ?.copyWith(fontWeight: FontWeight.w700),
                                          ),
                                          if (city.state.isNotEmpty)
                                            Text(city.state, style: Theme.of(context).textTheme.bodySmall),
                                        ],
                                      ),
                                    ),
                                    if (isSelected)
                                      const Icon(Icons.check_circle_rounded, color: AppColors.primaryDark),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
                      );
                    },
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );

    if (selected == null || !mounted) return;
    final cityChanged = currentCityId != null && currentCityId.isNotEmpty && currentCityId != selected.id;
    if (cityChanged) {
      ref.read(cartProvider.notifier).clear();
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          const SnackBar(content: Text('City changed. Cart has been cleared.')),
        );
      }
    }
    ref.read(cityProvider.notifier).set(selected.id, selected.name);
    await _loadHomeData();
  }

  void _refreshLocation() {
    ref.invalidate(swiggyStyleLocationProvider);
  }

  @override
  void initState() {
    super.initState();
    _scrollController = ScrollController();
    _scrollController.addListener(_onHomeScroll);
    _dataService = ref.read(dataServiceProvider);
    Future<void>.microtask(_loadHomeData);
  }

  @override
  void dispose() {
    _scrollController.removeListener(_onHomeScroll);
    _scrollController.dispose();
    super.dispose();
  }

  void _onHomeScroll() {
    if (!_scrollController.hasClients || _loadingCategoryProducts || !_hasMoreCategoryProducts) {
      return;
    }
    final maxScroll = _scrollController.position.maxScrollExtent;
    final current = _scrollController.position.pixels;
    if (maxScroll - current <= 420) {
      unawaited(_loadMoreCategoryProducts());
    }
  }

  Future<void> _loadHomeData() async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final cityId = ref.read(cityProvider).cityId;
      if (cityId == null || cityId.trim().isEmpty) {
        if (!mounted) return;
        setState(() {
          _vendors = const [];
          _products = const [];
          _homeCategories = const ['All'];
          _selectedHomeCategory = 'All';
          _categoryProducts = const [];
          _categoryCursor = null;
          _hasMoreCategoryProducts = false;
        });
        return;
      }

      final vendors = await _dataService.fetchLiveVendors(cityId: cityId, limit: 80);
      final scopedVendorIds = vendors.map((vendor) => vendor.id).take(12).toList();
      final products = await _dataService.fetchFeaturedProductsForVendors(
        scopedVendorIds,
        perVendorLimit: 10,
        totalLimit: 120,
      );
      final categories = await _dataService.fetchHomeCategoriesForCity(cityId: cityId);
      final activeCategory = categories.contains(_selectedHomeCategory) ? _selectedHomeCategory : 'All';
      final firstPage = await _dataService.fetchCityProductsPage(
        cityId: cityId,
        category: activeCategory,
        limit: _categoryPageSize,
      );

      if (!mounted) return;
      setState(() {
        _vendors = vendors;
        _products = products;
        _homeCategories = categories;
        _selectedHomeCategory = activeCategory;
        _categoryProducts = firstPage.products;
        _categoryCursor = firstPage.lastDocument;
        _hasMoreCategoryProducts = firstPage.hasMore;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Unable to fetch latest data. Pull to refresh.';
      });
    } finally {
      if (mounted) {
        setState(() => _loading = false);
      }
    }
  }

  Future<void> _onHomeCategorySelected(String category) async {
    if (_loadingCategoryProducts || category == _selectedHomeCategory) {
      return;
    }

    final cityId = ref.read(cityProvider).cityId;
    if (cityId == null || cityId.trim().isEmpty) {
      return;
    }

    setState(() {
      _selectedHomeCategory = category;
      _loadingCategoryProducts = true;
      _categoryProducts = const [];
      _categoryCursor = null;
      _hasMoreCategoryProducts = false;
    });

    try {
      final page = await _dataService.fetchCityProductsPage(
        cityId: cityId,
        category: category,
        limit: _categoryPageSize,
      );
      if (!mounted) return;
      setState(() {
        _categoryProducts = page.products;
        _categoryCursor = page.lastDocument;
        _hasMoreCategoryProducts = page.hasMore;
      });
    } finally {
      if (!mounted) return;
      setState(() {
        _loadingCategoryProducts = false;
      });
    }
  }

  Future<void> _loadMoreCategoryProducts() async {
    if (_loadingCategoryProducts || !_hasMoreCategoryProducts) {
      return;
    }

    final cityId = ref.read(cityProvider).cityId;
    final cursor = _categoryCursor;
    if (cityId == null || cityId.trim().isEmpty || cursor == null) {
      return;
    }

    setState(() => _loadingCategoryProducts = true);
    try {
      final page = await _dataService.fetchCityProductsPage(
        cityId: cityId,
        category: _selectedHomeCategory,
        limit: _categoryPageSize,
        startAfterDocument: cursor,
      );
      if (!mounted) return;

      final mergedById = <String, Product>{
        for (final product in _categoryProducts) product.id: product,
      };
      for (final product in page.products) {
        mergedById[product.id] = product;
      }

      setState(() {
        _categoryProducts = mergedById.values.toList();
        _categoryCursor = page.lastDocument ?? _categoryCursor;
        _hasMoreCategoryProducts = page.hasMore;
      });
    } finally {
      if (!mounted) return;
      setState(() => _loadingCategoryProducts = false);
    }
  }

  Future<void> _runSafeNavigation(Future<void> Function() action) async {
    if (!mounted || _navLock) return;
    setState(() => _navLock = true);
    try {
      await action();
    } finally {
      if (!mounted) return;
      Future<void>.delayed(const Duration(milliseconds: 220), () {
        if (mounted) {
          setState(() => _navLock = false);
        }
      });
    }
  }

  List<Product> _buildBalancedFeaturedProducts(
    List<Product> products, {
    required int limit,
  }) {
    if (products.isEmpty || limit <= 0) {
      return const [];
    }

    final byVendor = <String, List<Product>>{};
    final vendorOrder = <String>[];

    for (final product in products) {
      final vendorId = product.vendorId.trim();
      if (vendorId.isEmpty) {
        continue;
      }
      final bucket = byVendor.putIfAbsent(vendorId, () {
        vendorOrder.add(vendorId);
        return <Product>[];
      });
      bucket.add(product);
    }

    if (vendorOrder.isEmpty) {
      return const [];
    }

    final featured = <Product>[];
    while (featured.length < limit) {
      var addedInPass = false;
      for (final vendorId in vendorOrder) {
        final bucket = byVendor[vendorId];
        if (bucket == null || bucket.isEmpty) {
          continue;
        }
        featured.add(bucket.removeAt(0));
        addedInPass = true;
        if (featured.length >= limit) {
          break;
        }
      }
      if (!addedInPass) {
        break;
      }
    }

    return featured;
  }

  int _compareVendorsOpenFirst(Vendor a, Vendor b) {
    final statusCompare = (a.isOpen == b.isOpen) ? 0 : (a.isOpen ? -1 : 1);
    if (statusCompare != 0) return statusCompare;
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  }

  int _compareProductsByVendorAvailability(
    Product a,
    Product b,
    Map<String, bool> vendorOpenById,
  ) {
    final aClosed = vendorOpenById[a.vendorId] == false;
    final bClosed = vendorOpenById[b.vendorId] == false;
    if (aClosed != bClosed) {
      return aClosed ? 1 : -1;
    }
    return a.name.toLowerCase().compareTo(b.name.toLowerCase());
  }

  _GridSpec _gridSpecForWidth(double width, {required bool compact}) {
    if (width >= 1500) {
      return compact
          ? const _GridSpec(crossAxisCount: 6, childAspectRatio: 0.82)
          : const _GridSpec(crossAxisCount: 5, childAspectRatio: 0.80);
    }
    if (width >= 1200) {
      return compact
          ? const _GridSpec(crossAxisCount: 5, childAspectRatio: 0.80)
          : const _GridSpec(crossAxisCount: 4, childAspectRatio: 0.78);
    }
    if (width >= 900) {
      return compact
          ? const _GridSpec(crossAxisCount: 4, childAspectRatio: 0.76)
          : const _GridSpec(crossAxisCount: 3, childAspectRatio: 0.74);
    }
    if (width >= 700) {
      return compact
          ? const _GridSpec(crossAxisCount: 3, childAspectRatio: 0.72)
          : const _GridSpec(crossAxisCount: 3, childAspectRatio: 0.70);
    }
    return const _GridSpec(crossAxisCount: 2, childAspectRatio: 0.69);
  }

  @override
  Widget build(BuildContext context) {
    final cityState = ref.watch(cityProvider);
    final activeCityId = cityState.cityId;
    final hasCity = activeCityId != null && activeCityId.isNotEmpty;
    final visibleVendors = _vendors.where((vendor) {
      if (activeCityId == null || activeCityId.isEmpty) {
        return true;
      }
      return vendor.cityId == activeCityId;
    }).toList()
      ..sort(_compareVendorsOpenFirst);

    final vendorOpenById = {for (final vendor in visibleVendors) vendor.id: vendor.isOpen};
    final vendorIds = visibleVendors.map((v) => v.id).toSet();
    final visibleProducts = _products.where((product) => vendorIds.contains(product.vendorId)).toList()
      ..sort((a, b) => _compareProductsByVendorAvailability(a, b, vendorOpenById));
    final featuredProducts = _buildBalancedFeaturedProducts(visibleProducts, limit: 6);
    // Category products come directly from city_products feed which already
    // enforces visibility via the isVisible flag — no secondary vendor gate needed.
    final visibleCategoryProducts = [..._categoryProducts]
      ..sort((a, b) => _compareProductsByVendorAvailability(a, b, vendorOpenById));
    final vendorNameById = {
      for (final vendor in visibleVendors) vendor.id: vendor.name,
    };
    final cartItems = ref.watch(cartProvider);
    final cartSummary = ref.watch(cartSummaryProvider);
    final totalItems = cartItems.fold<int>(0, (sum, item) => sum + item.quantity);
    final qtyByProductId = {
      for (final item in cartItems) item.product.id: item.quantity,
    };

    final currentLocation = ref.watch(swiggyStyleLocationProvider);
    final screenWidth = MediaQuery.of(context).size.width;
    final contentMaxWidth = screenWidth >= 1600
      ? 1360.0
      : screenWidth >= 1280
        ? 1200.0
        : screenWidth;
    final horizontalPagePadding = screenWidth > contentMaxWidth
      ? ((screenWidth - contentMaxWidth) / 2) + 16
      : 16.0;
    final topStoresHeight = screenWidth >= 1100 ? 286.0 : 268.0;
    final topStoreCardWidth = screenWidth >= 1400
      ? 300.0
      : screenWidth >= 1100
        ? 270.0
        : 220.0;
    final featuredGridSpec = _gridSpecForWidth(screenWidth, compact: true);
    final allProductsGridSpec = _gridSpecForWidth(screenWidth, compact: false);
    final bool showAllProductsLoadingSkeleton =
      (_loading || _loadingCategoryProducts) && visibleCategoryProducts.isEmpty;
    final Widget topStoresContent = !hasCity
        ? const _EmptyState(message: 'Select your city to see nearby stores.')
        : _loading
        ? const _HomeStoresSkeleton()
            : visibleVendors.isEmpty
                ? const _EmptyState(message: 'No live stores available for your city yet.')
                : SizedBox(
                    height: topStoresHeight,
                    child: ListView.separated(
                      scrollDirection: Axis.horizontal,
                      itemCount: visibleVendors.length,
                      separatorBuilder: (_, __) => const SizedBox(width: 12),
                      itemBuilder: (context, index) {
                        final vendor = visibleVendors[index];
                        return SizedBox(
                          width: topStoreCardWidth,
                          child: StoreCard(
                            vendor: vendor,
                            onTap: () => unawaited(_runSafeNavigation(() async {
                              if (!mounted) return;
                              await context.push('/home/store/${vendor.id}', extra: vendor);
                            })),
                          ),
                        );
                      },
                    ),
                  );

    return Scaffold(
      body: Stack(
        children: [
          SafeArea(
            child: RefreshIndicator(
              onRefresh: _loadHomeData,
              child: CustomScrollView(
                controller: _scrollController,
                physics: const BouncingScrollPhysics(parent: AlwaysScrollableScrollPhysics()),
                slivers: [
                  SliverToBoxAdapter(
                    child: Container(
                    width: double.infinity,
                    decoration: BoxDecoration(
                      gradient: LinearGradient(
                        begin: Alignment.topCenter,
                        end: Alignment.bottomCenter,
                        colors: [
                          AppColors.primaryDark,
                          AppColors.primary,
                          AppColors.primary.withAlpha((0.10 * 255).round()),
                          AppColors.background,
                        ],
                      ),
                    ),
                    child: Padding(
                      padding: EdgeInsets.fromLTRB(horizontalPagePadding, 14, horizontalPagePadding, 0),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      'Zudex',
                                      style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w900,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Delivery in 20 minutes',
                                      style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                            color: Colors.white,
                                            fontWeight: FontWeight.w700,
                                          ),
                                    ),
                                    const SizedBox(height: 2),
                                    InkWell(
                                      onTap: _openCityPicker,
                                      borderRadius: BorderRadius.circular(6),
                                      child: Row(
                                        children: [
                                          const Icon(Icons.location_on_rounded, size: 15, color: Colors.white),
                                          const SizedBox(width: 4),
                                          Flexible(
                                            child: currentLocation.when(
                                              data: (address) => Text(
                                                address,
                                                maxLines: 1,
                                                overflow: TextOverflow.ellipsis,
                                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                                      color: Colors.white,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                              ),
                                              loading: () => Text(
                                                'Fetching location...',
                                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                                      color: Colors.white,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                              ),
                                              error: (_, __) => Text(
                                                cityState.cityName ?? 'Select city',
                                                style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                                      color: Colors.white,
                                                      fontWeight: FontWeight.w600,
                                                    ),
                                              ),
                                            ),
                                          ),
                                          const SizedBox(width: 2),
                                          const Icon(Icons.keyboard_arrow_down_rounded, size: 16, color: Colors.white),
                                          // Refresh location button
                                          if (currentLocation.isLoading)
                                            const SizedBox(
                                              width: 14,
                                              height: 14,
                                              child: CircularProgressIndicator(strokeWidth: 1.5, color: Colors.white),
                                            )
                                          else
                                            GestureDetector(
                                              onTap: _refreshLocation,
                                              child: const Padding(
                                                padding: EdgeInsets.only(left: 4),
                                                child: Icon(Icons.refresh_rounded, size: 14, color: Colors.white),
                                              ),
                                            ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                              const SizedBox(width: 8),
                              InkWell(
                                onTap: () => context.go('/profile'),
                                borderRadius: BorderRadius.circular(999),
                                child: CircleAvatar(
                                  radius: 20,
                                  backgroundColor: Colors.white.withAlpha((0.92 * 255).round()),
                                  child: const Icon(Icons.person_rounded, color: AppColors.primaryDark),
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 10),
                          Container(
                            height: 44,
                            decoration: BoxDecoration(
                              color: Colors.white.withAlpha((0.95 * 255).round()),
                              borderRadius: BorderRadius.circular(12),
                              border: Border.all(color: Colors.white.withAlpha((0.28 * 255).round())),
                            ),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: () => context.push('/home/search'),
                              child: Row(
                                children: [
                                  const SizedBox(width: 12),
                                  Icon(Icons.search_rounded, color: AppColors.textSecondary.withAlpha((0.8 * 255).round())),
                                  const SizedBox(width: 8),
                                  Text(
                                    'Search stores and products',
                                    style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                          color: AppColors.textPrimary,
                                          fontWeight: FontWeight.w600,
                                        ),
                                  ),
                                ],
                              ),
                            ),
                          ),
                          if (_error != null) ...[
                            const SizedBox(height: 10),
                            Container(
                              width: double.infinity,
                              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                              decoration: BoxDecoration(
                                color: Colors.orange.withAlpha(28),
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: Text(_error!, style: Theme.of(context).textTheme.bodyMedium),
                            ),
                          ],
                          _SectionHeader(
                            title: 'Top Stores',
                            subtitle: 'Fresh picks curated for your city',
                            actionLabel: 'See all',
                              onTap: () => context.push('/home/stores'),
                          ),
                          const SizedBox(height: 8),
                          topStoresContent,
                          const SizedBox(height: 20),
                          const _SectionHeader(
                            title: 'Popular Products',
                            subtitle: 'Fast-moving picks from nearby stores',
                          ),
                          const SizedBox(height: 10),
                          !hasCity
                              ? const _EmptyState(message: 'Products appear after city is selected.')
                              : _loading
                                ? const _HomeProductsSkeleton()
                                  : featuredProducts.isEmpty
                                      ? const _EmptyState(message: 'No approved products available right now.')
                                      : GridView.builder(
                                          itemCount: featuredProducts.length,
                                          shrinkWrap: true,
                                          physics: const NeverScrollableScrollPhysics(),
                                          gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                                            crossAxisCount: featuredGridSpec.crossAxisCount,
                                            mainAxisSpacing: 12,
                                            crossAxisSpacing: 12,
                                            childAspectRatio: featuredGridSpec.childAspectRatio,
                                          ),
                                          itemBuilder: (context, index) {
                                            final product = featuredProducts[index];
                                            final vendorName = vendorNameById[product.vendorId] ??
                                                (product.vendorName.isNotEmpty ? product.vendorName : 'Store');
                                            final qty = qtyByProductId[product.id] ?? 0;
                                            return ProductGridItem(
                                              product: product,
                                              storeName: vendorName,
                                              dimmed: vendorOpenById[product.vendorId] == false,
                                              quantity: qty,
                                              onTap: () => unawaited(_runSafeNavigation(() async {
                                                if (!mounted) return;
                                                await context.push('/home/product/${product.id}', extra: product);
                                              })),
                                              onAdd: () => unawaited(handleAddToCart(context: context, ref: ref, product: product)),
                                              onIncrement: () => unawaited(handleAddToCart(context: context, ref: ref, product: product)),
                                              onDecrement: () => ref.read(cartProvider.notifier).updateQuantity(product, qty - 1),
                                            );
                                          },
                                        ),
                          const SizedBox(height: 20),
                          _SectionHeader(
                            title: 'All Products',
                            subtitle: 'Browse complete city catalog by category',
                            actionLabel: _selectedHomeCategory,
                          ),
                          const SizedBox(height: 10),
                          if (hasCity)
                            SizedBox(
                              height: 44,
                              child: ListView.builder(
                                scrollDirection: Axis.horizontal,
                                itemCount: _homeCategories.length,
                                itemBuilder: (context, index) {
                                  final category = _homeCategories[index];
                                  return CategoryChip(
                                    label: category,
                                    isSelected: category == _selectedHomeCategory,
                                    onSelected: (selected) {
                                      if (!selected) return;
                                      unawaited(_onHomeCategorySelected(category));
                                    },
                                  );
                                },
                              ),
                            ),
                          const SizedBox(height: 10),
                        ],
                      ),
                    ),
                  ),
                ),
                  if (!hasCity)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: horizontalPagePadding),
                        child: const _EmptyState(message: 'Select your city to load full product catalog.'),
                      ),
                    )
                  else if (showAllProductsLoadingSkeleton)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: horizontalPagePadding),
                        child: const _HomeProductsSkeleton(),
                      ),
                    )
                  else if (visibleCategoryProducts.isEmpty)
                    SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.symmetric(horizontal: horizontalPagePadding),
                        child: const _EmptyState(message: 'No products in this category yet.'),
                      ),
                    )
                  else
                    SliverPadding(
                      padding: EdgeInsets.symmetric(horizontal: horizontalPagePadding),
                      sliver: SliverGrid(
                        gridDelegate: SliverGridDelegateWithFixedCrossAxisCount(
                          crossAxisCount: allProductsGridSpec.crossAxisCount,
                          mainAxisSpacing: 12,
                          crossAxisSpacing: 12,
                          childAspectRatio: allProductsGridSpec.childAspectRatio,
                        ),
                        delegate: SliverChildBuilderDelegate(
                          (context, index) {
                            final product = visibleCategoryProducts[index];
                            final vendorName = vendorNameById[product.vendorId] ??
                                (product.vendorName.isNotEmpty ? product.vendorName : 'Store');
                            final qty = qtyByProductId[product.id] ?? 0;
                            return ProductGridItem(
                              product: product,
                              storeName: vendorName,
                              dimmed: vendorOpenById[product.vendorId] == false,
                              quantity: qty,
                              onTap: () => unawaited(_runSafeNavigation(() async {
                                if (!mounted) return;
                                await context.push('/home/product/${product.id}', extra: product);
                              })),
                              onAdd: () => unawaited(handleAddToCart(context: context, ref: ref, product: product)),
                              onIncrement: () => unawaited(handleAddToCart(context: context, ref: ref, product: product)),
                              onDecrement: () => ref.read(cartProvider.notifier).updateQuantity(product, qty - 1),
                            );
                          },
                          childCount: visibleCategoryProducts.length,
                        ),
                      ),
                    ),
                  if (hasCity && _loadingCategoryProducts && visibleCategoryProducts.isNotEmpty)
                    const SliverToBoxAdapter(
                      child: Padding(
                        padding: EdgeInsets.only(top: 12),
                        child: Center(child: CircularProgressIndicator()),
                      ),
                    ),
                  const SliverToBoxAdapter(child: SizedBox(height: 120)),
                ],
              ),
            ),
          ),
        ],
      ),
      floatingActionButton: totalItems > 0
          ? FloatingActionButton.extended(
              onPressed: () => context.go('/cart'),
              elevation: 2,
              backgroundColor: AppColors.primaryDark,
              foregroundColor: Colors.white,
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(999)),
              icon: const Icon(Icons.shopping_bag_outlined),
              label: Text('$totalItems • ${formatCurrency(cartSummary.subtotal)}'),
            )
          : null,
    );
  }
}

class _SectionHeader extends StatelessWidget {
  const _SectionHeader({
    required this.title,
    this.subtitle,
    this.actionLabel,
    this.onTap,
  });

  final String title;
  final String? subtitle;
  final String? actionLabel;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          children: [
            Expanded(child: Text(title, style: Theme.of(context).textTheme.titleLarge)),
            if (actionLabel != null && onTap != null)
              TextButton(onPressed: onTap, child: Text(actionLabel!)),
          ],
        ),
        if (subtitle != null)
          Padding(
            padding: const EdgeInsets.only(top: 2),
            child: Text(
              subtitle!,
              style: Theme.of(context).textTheme.bodySmall,
            ),
          ),
      ],
    );
  }
}

class _EmptyState extends StatelessWidget {
  const _EmptyState({required this.message});

  final String message;

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        border: Border.all(color: AppColors.border),
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(message, style: Theme.of(context).textTheme.bodyMedium),
    );
  }
}

class _HomeStoresSkeleton extends StatelessWidget {
  const _HomeStoresSkeleton();

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      height: 268,
      child: ListView.separated(
        scrollDirection: Axis.horizontal,
        itemCount: 3,
        separatorBuilder: (_, __) => const SizedBox(width: 12),
        itemBuilder: (_, __) => const SizedBox(
          width: 220,
          child: _SkeletonBox(borderRadius: 16),
        ),
      ),
    );
  }
}

class _HomeProductsSkeleton extends StatelessWidget {
  const _HomeProductsSkeleton();

  @override
  Widget build(BuildContext context) {
    return GridView.builder(
      itemCount: 4,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
        crossAxisCount: 2,
        mainAxisSpacing: 12,
        crossAxisSpacing: 12,
        childAspectRatio: 0.69,
      ),
      itemBuilder: (_, __) => const _SkeletonBox(borderRadius: 18),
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

class _CityOption {
  const _CityOption({
    required this.id,
    required this.name,
    required this.state,
  });

  final String id;
  final String name;
  final String state;
}

class _GridSpec {
  const _GridSpec({
    required this.crossAxisCount,
    required this.childAspectRatio,
  });

  final int crossAxisCount;
  final double childAspectRatio;
}
