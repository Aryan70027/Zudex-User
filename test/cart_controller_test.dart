// Validates cart controller calculations for totals and discounts.
import 'package:flutter_test/flutter_test.dart';
import 'package:zudex_user_app/core/models/product.dart';
import 'package:zudex_user_app/providers/providers.dart';

void main() {
  group('CartController', () {
    test('computes subtotal, discount, and total correctly', () {
      final controller = CartController();
      const product = Product(
        id: 'p1',
        vendorId: 'vendor_1',
        name: 'Test Product',
        category: 'Test',
        imageUrl: 'https://example.com/img.png',
        price: 1000.0,
        rating: 4.5,
        stock: 10,
        description: 'Sample',
      );

      controller.addProduct(product);
      controller.addProduct(product);

      expect(controller.subtotal, 2000.0);
      expect(controller.discount, 100.0); // 5% discount since subtotal > 1500
      expect(controller.deliveryFee, 19.0);
      expect(controller.total, 1919.0);
    });
  });
}
