// Captures a product selection alongside quantity and optional notes.
import 'product.dart';

class CartItem {
  const CartItem({
    required this.product,
    required this.quantity,
    this.note,
  });

  final Product product;
  final int quantity;
  final String? note;

  CartItem copyWith({
    int? quantity,
    String? note,
  }) {
    return CartItem(
      product: product,
      quantity: quantity ?? this.quantity,
      note: note ?? this.note,
    );
  }

  double get totalPrice => product.price * quantity;
}
