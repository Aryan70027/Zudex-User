// Renders a single product tile used across home and store grids.
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../core/models/product.dart';
import '../core/theme/app_theme.dart';
import '../core/utils/formatters.dart';


class ProductGridItem extends StatelessWidget {
  const ProductGridItem({
    super.key,
    required this.product,
    required this.storeName,
    this.quantity = 0,
    this.onTap,
    this.onAdd,
    this.onIncrement,
    this.onDecrement,
    this.dimmed = false,
  });

  final Product product;
  final String storeName;
  final int quantity;
  final VoidCallback? onTap;
  final VoidCallback? onAdd;
  final VoidCallback? onIncrement;
  final VoidCallback? onDecrement;
  final bool dimmed;

  static const int _memCacheImageWidth = 360;
  static const int _diskCacheImageWidth = 720;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final inStock = product.stock > 0;
    final showDiscount = product.hasSellerDiscount && (product.listPrice ?? 0) > product.price;
    final productName = _limitText(product.name, 40);
    final shopName = _limitText(storeName, 26);
    final content = Container(
      decoration: BoxDecoration(
        color: dimmed ? Colors.grey.shade100 : Colors.white,
        borderRadius: BorderRadius.circular(18),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withAlpha(12),
            blurRadius: 8,
            offset: const Offset(0, 3),
          ),
        ],
        border: Border.all(
          color: dimmed
              ? Colors.black.withAlpha((0.14 * 255).round())
              : AppColors.border.withAlpha(160),
        ),
      ),
      padding: const EdgeInsets.all(10),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Expanded(
            child: Stack(
              children: [
                Positioned.fill(
                  child: ClipRRect(
                    borderRadius: BorderRadius.circular(14),
                    child: DecoratedBox(
                      decoration: BoxDecoration(
                        color: AppColors.background,
                        border: Border.all(color: AppColors.border.withAlpha(100)),
                      ),
                      child: dimmed
                          ? ColorFiltered(
                              colorFilter: const ColorFilter.matrix(<double>[
                                0.2126, 0.7152, 0.0722, 0, 0,
                                0.2126, 0.7152, 0.0722, 0, 0,
                                0.2126, 0.7152, 0.0722, 0, 0,
                                0, 0, 0, 1, 0,
                              ]),
                              child: CachedNetworkImage(
                                imageUrl: product.imageUrl,
                                fit: BoxFit.contain,
                                width: double.infinity,
                                height: double.infinity,
                                memCacheWidth: _memCacheImageWidth,
                                maxWidthDiskCache: _diskCacheImageWidth,
                                fadeInDuration: const Duration(milliseconds: 90),
                                fadeOutDuration: Duration.zero,
                                filterQuality: FilterQuality.low,
                                placeholderFadeInDuration: Duration.zero,
                                placeholder: (context, url) => const ColoredBox(
                                  color: Color(0xFFF3F5F8),
                                  child: SizedBox.expand(),
                                ),
                                errorWidget: (context, url, error) => const Icon(Icons.storefront),
                              ),
                            )
                          : CachedNetworkImage(
                              imageUrl: product.imageUrl,
                              fit: BoxFit.contain,
                              width: double.infinity,
                              height: double.infinity,
                              memCacheWidth: _memCacheImageWidth,
                              maxWidthDiskCache: _diskCacheImageWidth,
                              fadeInDuration: const Duration(milliseconds: 90),
                              fadeOutDuration: Duration.zero,
                              filterQuality: FilterQuality.low,
                              placeholderFadeInDuration: Duration.zero,
                              placeholder: (context, url) => const ColoredBox(
                                color: Color(0xFFF3F5F8),
                                child: SizedBox.expand(),
                              ),
                              errorWidget: (context, url, error) => const Icon(Icons.storefront),
                            ),
                    ),
                  ),
                ),
                if (showDiscount)
                  Positioned(
                    top: 8,
                    right: 8,
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: dimmed ? Colors.black54 : const Color(0xFF15803D),
                        borderRadius: BorderRadius.circular(8),
                      ),
                      child: Text(
                        '${product.sellerDiscountPercent?.toStringAsFixed(0) ?? ''}% OFF',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w700,
                          fontSize: 10,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 8),
          Text(
            productName,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.titleSmall?.copyWith(
              fontWeight: FontWeight.w800,
              color: dimmed ? Colors.black87 : AppColors.textPrimary,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            shopName,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: theme.textTheme.bodySmall?.copyWith(
              color: dimmed ? Colors.black54 : AppColors.textSecondary,
              fontWeight: FontWeight.w600,
            ),
          ),
          const SizedBox(height: 6),
          Row(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      formatCurrency(product.price),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.titleSmall?.copyWith(
                        color: dimmed ? Colors.black87 : AppColors.primaryDark,
                        fontWeight: FontWeight.w800,
                      ),
                    ),
                    if (showDiscount)
                      Text(
                        formatCurrency(product.listPrice!),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: dimmed ? Colors.black54 : AppColors.textSecondary,
                          decoration: TextDecoration.lineThrough,
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              if (inStock)
                quantity == 0
                    ? GestureDetector(
                        onTap: onAdd,
                        child: Container(
                          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                          decoration: BoxDecoration(
                            color: dimmed ? Colors.black54 : AppColors.primary,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'ADD',
                            style: theme.textTheme.labelMedium?.copyWith(
                              color: Colors.white,
                              fontWeight: FontWeight.w800,
                              letterSpacing: 0.7,
                            ),
                          ),
                        ),
                      )
                    : Container(
                        padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
                        decoration: BoxDecoration(
                          color: AppColors.background,
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: AppColors.border),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            GestureDetector(
                              onTap: onDecrement,
                              child: SizedBox(
                                width: 24,
                                height: 24,
                                child: Icon(
                                  Icons.remove_circle_outline,
                                  color: dimmed ? Colors.black54 : AppColors.primary,
                                  size: 20,
                                ),
                              ),
                            ),
                            const SizedBox(width: 3),
                            Text(
                              '$quantity',
                              style: theme.textTheme.bodyMedium?.copyWith(fontWeight: FontWeight.w700),
                            ),
                            const SizedBox(width: 3),
                            GestureDetector(
                              onTap: onIncrement,
                              child: SizedBox(
                                width: 24,
                                height: 24,
                                child: Icon(
                                  Icons.add_circle_outline,
                                  color: dimmed ? Colors.black54 : AppColors.primary,
                                  size: 20,
                                ),
                              ),
                            ),
                          ],
                        ),
                      )
            ],
          ),
        ],
      ),
    );

    return InkWell(
      onTap: onTap,
      borderRadius: BorderRadius.circular(18),
      child: Opacity(
        opacity: dimmed ? 0.9 : 1,
        child: content,
      ),
    );
  }

  String _limitText(String raw, int maxLength) {
    final text = raw.trim();
    if (text.length <= maxLength) return text;
    return '${text.substring(0, maxLength - 1)}...';
  }
}
