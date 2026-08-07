// Provides the compact vendor tile used in carousels and lists.
import 'package:cached_network_image/cached_network_image.dart';
import 'package:flutter/material.dart';
import '../core/models/vendor.dart';
import '../core/theme/app_theme.dart';

class StoreCard extends StatelessWidget {
  const StoreCard({
    super.key,
    required this.vendor,
    this.onTap,
    this.showDistance,
  });

  final Vendor vendor;
  final VoidCallback? onTap;
  final double? showDistance;

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 244,
      child: PremiumStoreCard(vendor: vendor, onTap: onTap, distance: showDistance),
    );
  }
}

class PremiumStoreCard extends StatelessWidget {
  const PremiumStoreCard({
    super.key,
    required this.vendor,
    this.onTap,
    this.distance,
  });

  final Vendor vendor;
  final VoidCallback? onTap;
  final double? distance;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final isClosed = !vendor.isOpen;
    return Material(
      color: isClosed ? Colors.grey.shade100 : Colors.white,
      elevation: 0,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isClosed ? Colors.black.withAlpha((0.16 * 255).round()) : AppColors.border,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Stack(
              children: [
                ClipRRect(
                  borderRadius: const BorderRadius.only(
                    topLeft: Radius.circular(18),
                    topRight: Radius.circular(18),
                  ),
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
                      fit: BoxFit.cover,
                      height: 132,
                      width: double.infinity,
                      placeholder: (context, url) => const SizedBox(
                        height: 132,
                        child: Center(child: CircularProgressIndicator()),
                      ),
                      errorWidget: (context, url, error) => const SizedBox(
                        height: 132,
                        child: Icon(Icons.store_mall_directory, size: 36),
                      ),
                    ),
                  ),
                ),
                Positioned.fill(
                  child: DecoratedBox(
                    decoration: BoxDecoration(
                      borderRadius: const BorderRadius.only(
                        topLeft: Radius.circular(18),
                        topRight: Radius.circular(18),
                      ),
                      gradient: LinearGradient(
                        begin: Alignment.bottomCenter,
                        end: Alignment.topCenter,
                        colors: [
                          Colors.black.withAlpha(((isClosed ? 0.30 : 0.22) * 255).round()),
                          Colors.transparent,
                        ],
                      ),
                    ),
                  ),
                ),
              ],
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 12),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    vendor.name,
                    style: theme.textTheme.titleMedium,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      Icon(
                        Icons.star_rounded,
                        color: isClosed ? Colors.black54 : AppColors.primaryDark,
                        size: 17,
                      ),
                      const SizedBox(width: 4),
                      Text(
                        '${vendor.rating.toStringAsFixed(1)} • ${vendor.deliveryTime}',
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: isClosed ? Colors.black54 : AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Row(
                    children: [
                      const Icon(Icons.location_on_outlined, size: 14, color: Colors.black54),
                      const SizedBox(width: 4),
                      Expanded(
                        child: Text(
                          vendor.address,
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: isClosed ? Colors.black54 : AppColors.textSecondary,
                          ),
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 4),
                        decoration: BoxDecoration(
                          color: vendor.isOpen
                              ? AppColors.primary.withAlpha((0.14 * 255).round())
                              : Colors.black.withAlpha((0.10 * 255).round()),
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          vendor.isOpen ? 'Open' : 'Closed',
                          style: theme.textTheme.bodySmall?.copyWith(
                            color: vendor.isOpen ? AppColors.primaryDark : Colors.black87,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (distance != null) ...[
                        const SizedBox(width: 7),
                        Expanded(
                          child: Text(
                            '${distance!.toStringAsFixed(1)} km away',
                            style: theme.textTheme.bodySmall,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            textAlign: TextAlign.right,
                          ),
                        ),
                      ],
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
