// Handles multi-store cart conflicts with a Swiggy-style "Replace cart?" dialog.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../core/models/product.dart';
import '../core/theme/app_theme.dart';
import '../providers/providers.dart';

/// Call this instead of `cartProvider.notifier.addProduct(product)`.
///
/// If the cart already has items from a different store:
///   - Shows a dialog telling the user they must clear the cart first.
///   - Clears + adds if user confirms; does nothing if user cancels.
///
/// If the cart is empty or the product is from the same store, adds directly.
Future<void> handleAddToCart({
  required BuildContext context,
  required WidgetRef ref,
  required Product product,
}) async {
  final cart = ref.read(cartProvider);

  // No conflict — empty cart or same store.
  if (cart.isEmpty || cart.first.product.vendorId == product.vendorId) {
    ref.read(cartProvider.notifier).addProduct(product);
    return;
  }

  // Conflict — different store already in cart.
  final existingVendorId = cart.first.product.vendorId;
  final cachedVendors = ref.read(dataServiceProvider).getVendors();
  final existingStoreName = cachedVendors
      .where((v) => v.id == existingVendorId)
      .map((v) => v.name)
      .cast<String?>()
      .firstWhere((_) => true, orElse: () => null) ??
      'the current store';

  if (!context.mounted) return;

  final shouldClear = await showDialog<bool>(
    context: context,
    barrierDismissible: true,
    builder: (ctx) => AlertDialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(20)),
      title: const Text('Start new cart?'),
      content: Text(
        'Your cart has items from $existingStoreName.\n\n'
        'Adding from a different store will clear your current cart.',
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(false),
          child: Text(
            'Keep $existingStoreName',
            style: const TextStyle(color: AppColors.textSecondary),
          ),
        ),
        FilledButton(
          style: FilledButton.styleFrom(backgroundColor: AppColors.primaryDark),
          onPressed: () => Navigator.of(ctx).pop(true),
          child: const Text('Clear & add'),
        ),
      ],
    ),
  );

  if (shouldClear != true || !context.mounted) return;
  ref.read(cartProvider.notifier).clear();
  ref.read(cartProvider.notifier).addProduct(product);
}
