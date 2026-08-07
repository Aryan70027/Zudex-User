// Defines the product entity displayed in listings and detail pages.
class Product {
  const Product({
    required this.id,
    required this.vendorId,
    required this.name,
    required this.category,
    this.subcategory = '',
    required this.imageUrl,
    required this.price,
    required this.rating,
    required this.stock,
    required this.description,
    this.stockUnit = 'unit',
    this.status = '',
    this.approvalStatus = '',
    this.hasMrp = false,
    this.mrp,
    this.hasSellerDiscount = false,
    this.sellerDiscountPercent,
    this.listPrice,
    this.isPopular = false,
    this.vendorName = '',
  });

  final String id;
  final String vendorId;
  final String name;
  final String category;
  final String subcategory;
  final String imageUrl;
  final double price;
  final double rating;
  final int stock;
  final String description;
  final String stockUnit;
  final String status;
  final String approvalStatus;
  final bool hasMrp;
  final double? mrp;
  final bool hasSellerDiscount;
  final double? sellerDiscountPercent;
  final double? listPrice;
  final bool isPopular;
  final String vendorName;

  Product copyWith({
    int? stock,
  }) {
    return Product(
      id: id,
      vendorId: vendorId,
      name: name,
      category: category,
      subcategory: subcategory,
      imageUrl: imageUrl,
      price: price,
      rating: rating,
      stock: stock ?? this.stock,
      description: description,
      stockUnit: stockUnit,
      status: status,
      approvalStatus: approvalStatus,
      hasMrp: hasMrp,
      mrp: mrp,
      hasSellerDiscount: hasSellerDiscount,
      sellerDiscountPercent: sellerDiscountPercent,
      listPrice: listPrice,
      isPopular: isPopular,
      vendorName: vendorName,
    );
  }
}
