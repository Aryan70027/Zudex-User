// Supplies Firestore-backed vendor and product data with in-memory caching.
import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import '../models/product.dart';
import '../models/vendor.dart';

class CityProductPage {
  const CityProductPage({
    required this.products,
    required this.hasMore,
    this.lastDocument,
  });

  final List<Product> products;
  final bool hasMore;
  final QueryDocumentSnapshot<Map<String, dynamic>>? lastDocument;
}

class DataService {
  DataService({FirebaseFirestore? firestore}) : _firestore = firestore ?? FirebaseFirestore.instance;

  final FirebaseFirestore _firestore;
  List<Vendor> _cachedVendors = const [];
  List<Product> _cachedProducts = const [];

  Future<List<Vendor>> fetchLiveVendors({String? cityId, int limit = 50}) async {
    try {
      final normalizedCityId = cityId?.trim();
      Query<Map<String, dynamic>> query = _firestore.collection('vendors').limit(limit);
      if (normalizedCityId != null && normalizedCityId.isNotEmpty) {
        query = query.where('cityId', isEqualTo: normalizedCityId);
      }

      final snapshot = await query.get();
      final vendors = snapshot.docs.where((doc) => _isVendorVisibleToUser(doc.data())).map(_mapVendorDoc).toList();
      _cachedVendors = vendors;
      return vendors;
    } catch (_) {
      return _cachedVendors;
    }
  }

  Future<List<Product>> fetchFeaturedProductsForVendors(
    List<String> vendorIds, {
    int perVendorLimit = 8,
    int totalLimit = 120,
  }) async {
    if (vendorIds.isEmpty) return const [];

    try {
      final futures = vendorIds.map((vendorId) => fetchProductsByVendor(vendorId, limit: perVendorLimit));
      final result = await Future.wait(futures);
      final merged = <String, Product>{};

      for (final products in result) {
        for (final product in products) {
          merged[product.id] = product;
          if (merged.length >= totalLimit) {
            final output = merged.values.take(totalLimit).toList();
            _mergeProducts(output);
            return output;
          }
        }
      }

      final output = merged.values.take(totalLimit).toList();
      _mergeProducts(output);
      return output;
    } catch (_) {
      return _cachedProducts.where((product) => vendorIds.contains(product.vendorId)).take(totalLimit).toList();
    }
  }

  Future<List<Product>> fetchActiveProducts({int limit = 30}) async {
    try {
      final snapshot = await _firestore
          .collectionGroup('products')
          .where('status', isEqualTo: 'active')
          .limit(limit)
          .get();
      final products = snapshot.docs
          .where((doc) => _isProductVisibleToUser(doc.data()))
          .map(_mapProductDoc)
          .toList();
      _cachedProducts = products;
      return products;
    } catch (_) {
      return _cachedProducts;
    }
  }

  Future<List<String>> fetchHomeCategoriesForCity({
    required String cityId,
    int scanLimit = 300,
  }) async {
    final normalizedCityId = cityId.trim();
    if (normalizedCityId.isEmpty) {
      return const ['All'];
    }

    try {
      final snapshot = await _firestore
          .collection('city_products')
          .where('cityId', isEqualTo: normalizedCityId)
          .limit(scanLimit)
          .get();

      final categories = <String>[];
      final seen = <String>{};
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final category = (data['category'] as String?)?.trim() ?? '';
        if (category.isEmpty) {
          continue;
        }
        final key = _normalizeCategoryKey(category);
        if (key.isEmpty || seen.contains(key)) {
          continue;
        }
        seen.add(key);
        categories.add(category);
      }

      categories.sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      return ['All', ...categories];
    } catch (e) {
      debugPrint('[DataService] fetchHomeCategoriesForCity failed: $e');
      final fallback = _cachedProducts
          .map((product) => product.category.trim())
          .where((category) => category.isNotEmpty)
          .toSet()
          .toList()
        ..sort((a, b) => a.toLowerCase().compareTo(b.toLowerCase()));
      return ['All', ...fallback];
    }
  }

  Future<CityProductPage> fetchCityProductsPage({
    required String cityId,
    String? category,
    int limit = 24,
    QueryDocumentSnapshot<Map<String, dynamic>>? startAfterDocument,
  }) async {
    final normalizedCityId = cityId.trim();
    if (normalizedCityId.isEmpty) {
      return const CityProductPage(products: [], hasMore: false);
    }

    final normalizedCategory = category?.trim() ?? '';
    final categoryKey = _normalizeCategoryKey(normalizedCategory);
    final shouldFilterCategory = categoryKey.isNotEmpty && categoryKey != 'all';

    try {
      const int maxScanPasses = 4;
      final int scanBatchSize = shouldFilterCategory ? (limit * 3).clamp(30, 120) : limit;

      QueryDocumentSnapshot<Map<String, dynamic>>? cursor = startAfterDocument;
      final collected = <Product>[];
      var hasMore = false;

      for (var pass = 0; pass < maxScanPasses && collected.length < limit; pass++) {
        Query<Map<String, dynamic>> query = _firestore
            .collection('city_products')
            .where('cityId', isEqualTo: normalizedCityId)
            .orderBy('updatedAt', descending: true)
            .limit(scanBatchSize);

        if (cursor != null) {
          query = query.startAfterDocument(cursor);
        }

        final snapshot = await query.get();
        if (snapshot.docs.isEmpty) {
          hasMore = false;
          break;
        }

        cursor = snapshot.docs.last;
        hasMore = snapshot.docs.length >= scanBatchSize;

        for (final doc in snapshot.docs) {
          if (!shouldFilterCategory) {
            collected.add(_mapCityProductDoc(doc));
          } else {
            final data = doc.data();
            final docCategoryKey = ((data['categoryKey'] as String?)?.trim().toLowerCase() ?? '');
            final docCategoryFallback = _normalizeCategoryKey((data['category'] as String?) ?? '');
            if (docCategoryKey == categoryKey || docCategoryFallback == categoryKey) {
              collected.add(_mapCityProductDoc(doc));
            }
          }

          if (collected.length >= limit) {
            break;
          }
        }

        if (!hasMore) {
          break;
        }
      }

      _mergeProducts(collected);

      return CityProductPage(
        products: collected.take(limit).toList(),
        hasMore: hasMore,
        lastDocument: cursor,
      );
    } catch (e) {
      debugPrint('[DataService] fetchCityProductsPage failed: $e');
      final fallback = _cachedProducts
          .where((product) {
            if (!shouldFilterCategory) {
              return true;
            }
            return _normalizeCategoryKey(product.category) == categoryKey;
          })
          .take(limit)
          .toList();
      return CityProductPage(
        products: fallback,
        hasMore: false,
        lastDocument: null,
      );
    }
  }

  List<Vendor> getVendors() {
    return _cachedVendors;
  }

  Future<List<Product>> searchCityProducts({
    required String cityId,
    required String query,
    int limit = 30,
  }) async {
    final normalizedCityId = cityId.trim();
    final normalizedQuery = query.trim().toLowerCase();
    if (normalizedCityId.isEmpty || normalizedQuery.isEmpty) return const [];

    try {
      final snapshot = await _firestore
          .collection('city_products')
          .where('cityId', isEqualTo: normalizedCityId)
          .orderBy('updatedAt', descending: true)
          .limit(200)
          .get();

      final results = <Product>[];
      for (final doc in snapshot.docs) {
        final data = doc.data();
        final name = ((data['name'] as String?) ?? '').toLowerCase();
        if (name.contains(normalizedQuery)) {
          results.add(_mapCityProductDoc(doc));
          if (results.length >= limit) break;
        }
      }
      return results;
    } catch (e) {
      debugPrint('[DataService] searchCityProducts failed: $e');
      return _cachedProducts
          .where((p) => p.name.toLowerCase().contains(normalizedQuery))
          .take(limit)
          .toList();
    }
  }

  List<Product> getProducts({String? category}) {
    if (category == null || category == 'All' || category.trim().isEmpty) {
      return _cachedProducts;
    }
    return _cachedProducts.where((p) => p.category.toLowerCase() == category.toLowerCase()).toList();
  }

  Future<Vendor?> fetchVendorById(String vendorId) async {
    if (vendorId.trim().isEmpty) return null;
    final cached = _cachedVendors.where((vendor) => vendor.id == vendorId).cast<Vendor?>().firstWhere(
          (vendor) => vendor != null,
          orElse: () => null,
        );
    if (cached != null) {
      return cached;
    }
    try {
      final snapshot = await _firestore.collection('vendors').doc(vendorId).get();
      if (!snapshot.exists || snapshot.data() == null) {
        return null;
      }
      final vendor = _mapVendorSnapshot(snapshot);
      _cachedVendors = [..._cachedVendors.where((v) => v.id != vendor.id), vendor];
      return vendor;
    } catch (_) {
      return null;
    }
  }

  Future<List<Product>> fetchProductsByVendor(String vendorId, {int limit = 60}) async {
    if (vendorId.trim().isEmpty) return const [];
    try {
      final productsRef = _firestore.collection('vendors').doc(vendorId).collection('products');
      final activeSnap = await productsRef.where('status', isEqualTo: 'active').limit(limit).get();
      final products = activeSnap.docs
          .where((doc) => _isProductVisibleToUser(doc.data()))
          .map((doc) => _mapVendorProductDoc(vendorId, doc))
          .toList();
      _mergeProducts(products);
      return products;
    } catch (_) {
      return _cachedProducts.where((product) => product.vendorId == vendorId).toList();
    }
  }

  Future<Product?> fetchProductById(String productId) async {
    if (productId.trim().isEmpty) return null;
    final cached = _cachedProducts.where((product) => product.id == productId).cast<Product?>().firstWhere(
          (product) => product != null,
          orElse: () => null,
        );
    if (cached != null) {
      return cached;
    }
    final products = await fetchActiveProducts(limit: 200);
    try {
      return products.firstWhere((product) => product.id == productId);
    } catch (_) {
      return null;
    }
  }

  void _mergeProducts(List<Product> incoming) {
    final existing = {for (final product in _cachedProducts) product.id: product};
    for (final product in incoming) {
      existing[product.id] = product;
    }
    _cachedProducts = existing.values.toList();
  }

  Vendor _mapVendorDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    return _mapVendorData(doc.id, doc.data());
  }

  Vendor _mapVendorSnapshot(DocumentSnapshot<Map<String, dynamic>> snapshot) {
    return _mapVendorData(snapshot.id, snapshot.data() ?? const {});
  }

  Vendor _mapVendorData(String id, Map<String, dynamic> data) {
    final location = Map<String, dynamic>.from(data['location'] as Map? ?? const {});

    final bannerUrl = (data['bannerUrl'] as String?)?.trim() ?? '';
    final coverImage = (data['coverImage'] as String?)?.trim() ?? '';
    final logoUrl = (data['logoUrl'] as String?)?.trim() ?? '';
    final storeLogo = (data['storeLogo'] as String?)?.trim() ?? '';
    final image = [bannerUrl, coverImage, logoUrl, storeLogo].firstWhere(
      (value) => value.isNotEmpty,
      orElse: () => 'https://images.unsplash.com/photo-1542838132-92c53300491e?w=800',
    );

    final ratingValue = data['rating'];
    final rating = ratingValue is num ? ratingValue.toDouble() : 4.2;

    final isOnline = data['isOnline'] == true;
    final status = (data['status'] as String?)?.toLowerCase() ?? '';
    final kycStatus = (data['kycStatus'] as String?)?.trim().toLowerCase() ?? '';
    final acceptingOrders = data['acceptingOrders'];
    final acceptsOrders = acceptingOrders == null ? isOnline : acceptingOrders == true;

    return Vendor(
        id: id,
        name: (data['shopName'] as String?)?.trim().isNotEmpty == true
          ? (data['shopName'] as String).trim()
          : 'Zudex Store',
        description: ((data['tagline'] as String?)?.trim().isNotEmpty == true
            ? (data['tagline'] as String).trim()
            : 'Fresh essentials delivered fast'),
        imageUrl: _normalizeImageUrl(image),
        latitude: (location['lat'] as num?)?.toDouble() ?? 12.9716,
        longitude: (location['lng'] as num?)?.toDouble() ?? 77.5946,
        rating: rating,
        deliveryTime: _estimateDeliveryTime(data['deliveryRadius']?.toString()),
        isOpen: status == 'approved' && kycStatus == 'approved' && isOnline && acceptsOrders,
        address: (location['formattedAddress'] as String?)?.trim().isNotEmpty == true
          ? (location['formattedAddress'] as String).trim()
          : ((data['address'] as String?)?.trim().isNotEmpty == true
              ? (data['address'] as String).trim()
              : 'Address unavailable'),
        cityId: data['cityId'] ?? '',
      tags: const ['Quick delivery', 'Trusted'],
    );
  }

  Product _mapProductDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final vendorId = doc.reference.parent.parent?.id ?? '';
    return _mapProductData(doc.id, vendorId, data);
  }

  Product _mapVendorProductDoc(String vendorId, QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    return _mapProductData(doc.id, vendorId, doc.data());
  }

  Product _mapCityProductDoc(QueryDocumentSnapshot<Map<String, dynamic>> doc) {
    final data = doc.data();
    final vendorId = (data['vendorId'] as String?)?.trim() ?? '';
    final productId = (data['productId'] as String?)?.trim() ?? doc.id;
    final vendorName = (data['vendorName'] as String?)?.trim() ?? '';
    final product = _mapProductData(productId, vendorId, data);
    if (vendorName.isEmpty) return product;
    return Product(
      id: product.id,
      vendorId: product.vendorId,
      name: product.name,
      category: product.category,
      subcategory: product.subcategory,
      imageUrl: product.imageUrl,
      price: product.price,
      rating: product.rating,
      stock: product.stock,
      description: product.description,
      stockUnit: product.stockUnit,
      status: product.status,
      approvalStatus: product.approvalStatus,
      hasMrp: product.hasMrp,
      mrp: product.mrp,
      hasSellerDiscount: product.hasSellerDiscount,
      sellerDiscountPercent: product.sellerDiscountPercent,
      listPrice: product.listPrice,
      isPopular: product.isPopular,
      vendorName: vendorName,
    );
  }

  Product _mapProductData(String id, String vendorId, Map<String, dynamic> data) {
    final priceValue = data['price'];
    final stockValue = data['stock'];
    final mrpValue = data['mrp'];
    final listPriceValue = data['listPrice'];
    final sellerDiscountValue = data['sellerDiscountPercent'];
    final stockUnitRaw = (data['stockUnit'] ?? data['unitType'] ?? 'unit').toString().trim();
    final approvalStatus = (data['approvalStatus'] as String?)?.trim().toLowerCase() ?? '';
    final status = (data['status'] as String?)?.trim().toLowerCase() ?? '';

    return Product(
      id: id,
      vendorId: vendorId,
      name: ((data['name'] as String?)?.trim().isNotEmpty == true) ? (data['name'] as String).trim() : 'Unnamed product',
      category: ((data['category'] as String?)?.trim().isNotEmpty == true) ? (data['category'] as String).trim() : 'Groceries',
        subcategory: ((data['subcategory'] as String?)?.trim().isNotEmpty == true)
          ? (data['subcategory'] as String).trim()
          : '',
      imageUrl: ((data['imageUrl'] as String?)?.trim().isNotEmpty == true)
          ? _normalizeImageUrl((data['imageUrl'] as String).trim())
          : 'https://images.unsplash.com/photo-1505253716362-afaea1d3d1af?w=800',
      price: priceValue is num ? priceValue.toDouble() : 0,
      rating: 4.2,
      stock: stockValue is num ? stockValue.toInt() : 0,
      description: ((data['description'] as String?)?.trim().isNotEmpty == true)
          ? (data['description'] as String).trim()
          : 'Fresh quality product from local stores.',
        stockUnit: stockUnitRaw.isEmpty ? 'unit' : stockUnitRaw,
      status: status,
      approvalStatus: approvalStatus,
      hasMrp: data['hasMrp'] == true,
      mrp: mrpValue is num ? mrpValue.toDouble() : null,
      hasSellerDiscount: data['hasSellerDiscount'] == true,
      sellerDiscountPercent: sellerDiscountValue is num ? sellerDiscountValue.toDouble() : null,
      listPrice: listPriceValue is num ? listPriceValue.toDouble() : null,
      isPopular: true,
    );
  }

  bool _isVendorVisibleToUser(Map<String, dynamic> data) {
    final status = (data['status'] as String?)?.trim().toLowerCase() ?? '';
    final kycStatus = (data['kycStatus'] as String?)?.trim().toLowerCase() ?? '';
    return status == 'approved' && kycStatus == 'approved';
  }

  bool _isProductVisibleToUser(Map<String, dynamic> data) {
    final status = (data['status'] as String?)?.trim().toLowerCase() ?? '';
    final approvalStatus = (data['approvalStatus'] as String?)?.trim().toLowerCase() ?? '';
    return status == 'active' && approvalStatus == 'approved';
  }

  String _estimateDeliveryTime(String? rawRadius) {
    if (rawRadius == null || rawRadius.trim().isEmpty) {
      return '20-30 min';
    }
    final parsed = double.tryParse(rawRadius.replaceAll(RegExp(r'[^0-9.]'), ''));
    if (parsed == null) {
      return '20-30 min';
    }
    if (parsed <= 2) return '10-20 min';
    if (parsed <= 5) return '20-30 min';
    return '30-45 min';
  }

  String _normalizeImageUrl(String raw) {
    final value = raw.trim();
    if (value.isEmpty) return value;

    if (value.startsWith('gs://')) {
      final withoutScheme = value.substring(5);
      final slashIndex = withoutScheme.indexOf('/');
      if (slashIndex <= 0 || slashIndex == withoutScheme.length - 1) {
        return value;
      }
      final bucket = withoutScheme.substring(0, slashIndex);
      final objectPath = withoutScheme.substring(slashIndex + 1);
      final encodedObject = Uri.encodeComponent(objectPath);
      return 'https://firebasestorage.googleapis.com/v0/b/$bucket/o/$encodedObject?alt=media';
    }

    if (value.startsWith('http://')) {
      return value.replaceFirst('http://', 'https://');
    }

    return value;
  }

  String _normalizeCategoryKey(String value) {
    final normalized = value.trim().toLowerCase();
    if (normalized.isEmpty) {
      return '';
    }
    return normalized
        .replaceAll(RegExp(r'[^a-z0-9]+'), '_')
        .replaceAll(RegExp(r'^_+|_+$'), '');
  }

}
