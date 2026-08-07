// Offers an immersive product overview with cart and recommendation actions.
import 'dart:async';
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/models/product.dart';
import '../../core/services/data_service.dart';
import '../../core/models/vendor.dart';
import '../../core/theme/app_theme.dart';
import '../../core/utils/formatters.dart';
import '../../providers/providers.dart';
import '../../utils/cart_conflict_handler.dart';
import '../../widgets/product_grid_item.dart';

class ProductDetailPage extends ConsumerWidget {
  const ProductDetailPage({super.key, required this.productId, this.product});

  final String productId;
  final Product? product;

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final DataService dataService = ref.watch(dataServiceProvider);
    return FutureBuilder<Product?>(
      future: product != null ? Future.value(product) : dataService.fetchProductById(productId),
      builder: (context, snapshot) {
        if (snapshot.connectionState != ConnectionState.done) {
          return const Scaffold(body: Center(child: CircularProgressIndicator()));
        }
        final productData = snapshot.data;
        if (productData == null) {
          return Scaffold(
            appBar: AppBar(title: const Text('Product')),
            body: const Center(child: Text('Product not found.')),
          );
        }
        final suggestions = dataService
            .getProducts(category: productData.category)
            .where((element) => element.id != productData.id)
            .take(4)
            .toList();
        final cartItems = ref.watch(cartProvider);
        final cartQtyByProductId = <String, int>{
          for (final item in cartItems) item.product.id: item.quantity,
        };
        final currentQty = cartQtyByProductId[productData.id] ?? 0;
        return Scaffold(
          appBar: AppBar(
            title: Text(
              productData.name,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
            ),
          ),
          body: ListView(
            padding: const EdgeInsets.all(20),
            children: [
              Container(
                height: 280,
                decoration: BoxDecoration(
                  color: AppColors.background,
                  borderRadius: BorderRadius.circular(20),
                  border: Border.all(color: AppColors.border),
                ),
                child: ClipRRect(
                  borderRadius: BorderRadius.circular(20),
                  child: CachedNetworkImage(
                    imageUrl: productData.imageUrl,
                    fit: BoxFit.contain,
                    placeholder: (context, url) => const SizedBox(
                      height: 280,
                      child: Center(child: CircularProgressIndicator()),
                    ),
                    errorWidget: (context, url, error) => const SizedBox(
                      height: 280,
                      child: Icon(Icons.inventory_rounded, size: 48),
                    ),
                  ),
                ),
              ),
              const SizedBox(height: 20),
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(formatCurrency(productData.price), style: Theme.of(context).textTheme.headlineMedium),
                      if (productData.hasSellerDiscount && (productData.listPrice ?? 0) > productData.price)
                        Text(
                          'MRP ${formatCurrency(productData.listPrice!)} • ${productData.sellerDiscountPercent?.toStringAsFixed(0) ?? ''}% OFF',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: const Color(0xFF15803D),
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                    ],
                  ),
                  Row(
                    children: [
                      const Icon(Icons.star, color: Colors.amber),
                      const SizedBox(width: 4),
                      Text(productData.rating.toStringAsFixed(1)),
                    ],
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  _buildInfoChip(context, Icons.category_rounded, productData.category),
                ],
              ),
              const SizedBox(height: 12),
              Text(productData.description, style: Theme.of(context).textTheme.bodyLarge),
              const SizedBox(height: 24),
              if (currentQty <= 0)
                ElevatedButton.icon(
                  onPressed: () => unawaited(handleAddToCart(context: context, ref: ref, product: productData)),
                  icon: const Icon(Icons.add_shopping_cart_rounded),
                  label: const Text('Add to cart'),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                  decoration: BoxDecoration(
                    color: AppColors.surface,
                    borderRadius: BorderRadius.circular(14),
                    border: Border.all(color: AppColors.border),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text('In cart', style: Theme.of(context).textTheme.titleMedium),
                      Container(
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(999),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => ref.read(cartProvider.notifier).updateQuantity(productData, currentQty - 1),
                              icon: const Icon(Icons.remove, size: 18),
                            ),
                            Text('$currentQty', style: Theme.of(context).textTheme.titleMedium),
                            IconButton(
                              visualDensity: VisualDensity.compact,
                              onPressed: () => unawaited(handleAddToCart(context: context, ref: ref, product: productData)),
                              icon: const Icon(Icons.add, size: 18),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 24),
              Text('Similar from this category', style: Theme.of(context).textTheme.titleLarge),
              const SizedBox(height: 12),
              GridView.builder(
                itemCount: suggestions.length,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  mainAxisSpacing: 16,
                  crossAxisSpacing: 16,
                  childAspectRatio: 0.72,
                ),
                itemBuilder: (context, index) {
                  final suggestion = suggestions[index];
                  final quantity = cartQtyByProductId[suggestion.id] ?? 0;
                  // Find vendor name for this suggestion
                  final vendors = dataService.getVendors();
                  final vendor = vendors.firstWhere(
                    (v) => v.id == suggestion.vendorId,
                    orElse: () => Vendor(
                      id: '',
                      name: 'Unknown Store',
                      description: '',
                      imageUrl: '',
                      latitude: 0,
                      longitude: 0,
                      rating: 0,
                      deliveryTime: '',
                      isOpen: false,
                      address: '',
                      cityId: '',
                    ),
                  );
                  return ProductGridItem(
                    product: suggestion,
                    storeName: vendor.name,
                    quantity: quantity,
                    onAdd: () => unawaited(handleAddToCart(context: context, ref: ref, product: suggestion)),
                    onIncrement: () => unawaited(handleAddToCart(context: context, ref: ref, product: suggestion)),
                    onDecrement: () => ref.read(cartProvider.notifier).updateQuantity(suggestion, quantity - 1),
                  );
                },
              ),
            ],
          ),
        );
      },
    );
  }

  Widget _buildInfoChip(BuildContext context, IconData icon, String text) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(999),
        border: Border.all(color: AppColors.border),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: AppColors.primaryDark),
          const SizedBox(width: 5),
          Text(
            text,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(
                  color: AppColors.textPrimary,
                  fontWeight: FontWeight.w600,
                ),
          ),
        ],
      ),
    );
  }
}
