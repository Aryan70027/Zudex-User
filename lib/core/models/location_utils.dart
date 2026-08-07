// Utility for standardized pickup/drop location validation across all ZUDEX apps

class LocationUtils {
  static bool hasValidLatLng(Map<String, dynamic> location) {
    double? lat = _toDouble(location['lat'] ?? location['latitude']);
    double? lng = _toDouble(location['lng'] ?? location['longitude'] ?? location['lon']);
    if (lat != null && lng != null) return true;

    for (final nestedKey in const ['location', 'latLng', 'coordinates']) {
      final nested = location[nestedKey];
      if (nested is Map<String, dynamic>) {
        lat = _toDouble(nested['lat'] ?? nested['latitude']);
        lng = _toDouble(nested['lng'] ?? nested['longitude'] ?? nested['lon']);
        if (lat != null && lng != null) return true;
      }
    }
    return false;
  }

  static double? _toDouble(dynamic v) {
    if (v is num) return v.toDouble();
    if (v is String) return double.tryParse(v);
    return null;
  }

  static bool hasValidPickup(Map<String, dynamic> order) {
    for (final key in const [
      'pickupLocation',
      'pickup',
      'restaurantLocation',
      'storeLocation',
    ]) {
      final loc = order[key];
      if (loc is Map<String, dynamic> && hasValidLatLng(loc)) return true;
    }
    return false;
  }

  static bool hasValidDrop(Map<String, dynamic> order) {
    for (final key in const [
      'deliveryLocation',
      'dropLocation',
      'drop',
      'customerLocation',
      'addressLocation',
    ]) {
      final loc = order[key];
      if (loc is Map<String, dynamic> && hasValidLatLng(loc)) return true;
    }
    return false;
  }
}
