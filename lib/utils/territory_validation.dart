class TerritoryValidationResult {
  const TerritoryValidationResult({
    required this.serviceable,
    this.reason,
    this.cityId,
    this.cityName,
    this.managedByType,
    this.franchiseId,
    this.polygonId,
    this.polygonName,
  });

  final bool serviceable;
  final String? reason;
  final String? cityId;
  final String? cityName;
  final String? managedByType;
  final String? franchiseId;
  final String? polygonId;
  final String? polygonName;
}

TerritoryValidationResult validateTerritoryInCityDoc({
  required String cityId,
  required Map<String, dynamic>? cityData,
  required double lat,
  required double lng,
}) {
  if (cityData == null || cityData.isEmpty) {
    return const TerritoryValidationResult(
      serviceable: false,
      reason: 'city_not_found',
    );
  }

  final isCityActive = cityData['isActive'] == true;
  if (!isCityActive) {
    return TerritoryValidationResult(
      serviceable: false,
      reason: 'city_inactive',
      cityId: cityId,
      cityName: (cityData['cityName'] ?? '').toString(),
    );
  }

  final polygonsRaw = cityData['polygons'];
  if (polygonsRaw is! List || polygonsRaw.isEmpty) {
    return TerritoryValidationResult(
      serviceable: false,
      reason: 'outside_service_area',
      cityId: cityId,
      cityName: (cityData['cityName'] ?? '').toString(),
      managedByType: (cityData['managedByType'] ?? '').toString(),
      franchiseId: (cityData['franchiseId'] ?? '').toString(),
    );
  }

  for (final polygonAny in polygonsRaw) {
    if (polygonAny is! Map) continue;

    final polygon = Map<String, dynamic>.from(polygonAny);
    final isPolygonActive = polygon['isActive'] == true;
    if (!isPolygonActive) continue;

    final pathRaw = polygon['path'];
    if (pathRaw is! List || pathRaw.length < 3) continue;

    final points = <_LatLngPoint>[];
    for (final pointAny in pathRaw) {
      if (pointAny is! Map) continue;
      final p = Map<String, dynamic>.from(pointAny);
      final pLat = _toDouble(p['lat']);
      final pLng = _toDouble(p['lng']);
      if (pLat == null || pLng == null) continue;
      points.add(_LatLngPoint(lat: pLat, lng: pLng));
    }

    if (points.length < 3) continue;
    if (_isPointInsidePolygon(lat: lat, lng: lng, polygon: points)) {
      return TerritoryValidationResult(
        serviceable: true,
        cityId: cityId,
        cityName: (cityData['cityName'] ?? '').toString(),
        managedByType: (cityData['managedByType'] ?? '').toString(),
        franchiseId: (cityData['franchiseId'] ?? '').toString(),
        polygonId: (polygon['id'] ?? '').toString(),
        polygonName: (polygon['name'] ?? '').toString(),
      );
    }
  }

  return TerritoryValidationResult(
    serviceable: false,
    reason: 'outside_service_area',
    cityId: cityId,
    cityName: (cityData['cityName'] ?? '').toString(),
    managedByType: (cityData['managedByType'] ?? '').toString(),
    franchiseId: (cityData['franchiseId'] ?? '').toString(),
  );
}

class _LatLngPoint {
  const _LatLngPoint({required this.lat, required this.lng});

  final double lat;
  final double lng;
}

bool _isPointInsidePolygon({
  required double lat,
  required double lng,
  required List<_LatLngPoint> polygon,
}) {
  var inside = false;
  var j = polygon.length - 1;

  for (var i = 0; i < polygon.length; i++) {
    final pi = polygon[i];
    final pj = polygon[j];

    final intersect = ((pi.lng > lng) != (pj.lng > lng)) &&
      (lat < (pj.lat - pi.lat) * (lng - pi.lng) /
      ((pj.lng - pi.lng) == 0 ? 1e-12 : (pj.lng - pi.lng)) + pi.lat);

    if (intersect) {
      inside = !inside;
    }
    j = i;
  }

  return inside;
}

double? _toDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}
