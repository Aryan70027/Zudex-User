# User App Available City + Serviceability Check Guide

This guide explains two things for user app:
- how to fetch available cities,
- how to check whether user location is inside serviceable territory.

## 1) Objective

- Show users only active cities.
- Detect if current user location is inside any supported territory.
- If not serviceable, show unavailable message and allow browsing active cities.

---

## 2) Fetch Available Cities

## 2.1 Firestore source

Use collection:
- `cities/{cityId}`

Required fields in each city doc:
- `cityId` (string)
- `cityName` (string)
- `isActive` (bool)
- `managedByType` (`zudex` or `franchise`)
- `franchiseId` (optional)

## 2.2 Query

Fetch only active cities:

```dart
final snapshot = await FirebaseFirestore.instance
  .collection('cities')
  .where('isActive', isEqualTo: true)
  .get();

final cities = snapshot.docs
  .map((d) => {
    'cityId': d.id,
    'cityName': (d.data()['cityName'] ?? '').toString(),
  })
  .where((c) => (c['cityName'] as String).trim().isNotEmpty)
  .toList();
```

Sort alphabetically in app UI before rendering.

---

## 3) Check User Location Serviceability

Do not rely only on client polygon logic. Use backend validation endpoint.

Endpoint:
- `POST /api/public/territories/validate`

Request:

```json
{
  "cityId": "city_doc_id",
  "lat": 26.9124,
  "lng": 75.7873
}
```

Response success:

```json
{
  "serviceable": true,
  "cityId": "city_doc_id",
  "cityName": "Jaipur",
  "managedByType": "franchise",
  "franchiseId": "fr_001",
  "polygonId": "poly_12"
}
```

Response fail:

```json
{
  "serviceable": false,
  "reason": "outside_service_area"
}
```

---

## 4) App Open Flow

1. Get user GPS location.
2. Load active city list.
3. Try validation for likely city first (from user profile/address/cached city).
4. If validation fails, user is currently not serviceable.
5. Show unavailable screen with CTA: `View Available Cities`.

---

## 5) Unavailable Screen Behavior

When user is outside service area:

- Show message: `We are not available at your current location.`
- Show CTA button: `View Available Cities`.
- On click, open active city list.
- On city click, allow store browsing for that city.

Important:
- Browsing city stores is allowed.
- Ordering must be blocked until address pin validates inside selected city.

---

## 6) Address Validation Before Order

Before placing order, re-check selected address with map pin.

Steps:
1. User selects address pin (lat/lng).
2. Call territory validate API with selected city and pin coordinates.
3. If `serviceable == false`, block checkout.
4. If `serviceable == true`, proceed and save derived city/franchise fields in order payload.

---

## 7) Minimal Local State in User App

Maintain these keys:
- `activeCityId`
- `activeCityName`
- `isServiceable`
- `serviceabilityReason`
- `browseMode` (true/false)
- `browseCityId`

---

## 8) Store Listing Rules

Serviceable mode:
- Show stores for `activeCityId`.

Browse mode:
- Show stores for selected active city.
- Show top banner: `Browsing only. Add a serviceable address to place order.`

---

## 9) Fail-Safe Checks

Always block order when:
- no validated address,
- city inactive,
- pin outside territory,
- validation API failed.

---

## 10) QA Checklist

1. Active city list shows only `isActive=true` cities.
2. User in serviceable zone sees city stores directly.
3. User outside territory sees unavailable screen.
4. CTA opens active cities list.
5. Browse city works.
6. Checkout blocked without valid serviceable pin.
7. Checkout succeeds only after positive territory validation.

This ensures user app discovery is flexible while order placement remains strictly territory-safe.

---

## 11) Vendor App Parity Check (Already Correct)

Vendor app already follows the same territory validation contract using shared utility:
- Shared validator: `lib/utils/territory_validation.dart`
- KYC submit validation: `lib/screens/kyc/vendor_kyc_screen.dart`
- Current-location city verification: `lib/screens/kyc/vendor_kyc_screen.dart`
- Store settings revalidation: `lib/screens/store_settings_screen.dart`

This means user app should reuse the same model and reasons (`city_not_found`,
`city_inactive`, `outside_service_area`) for consistent behavior across apps.

---

## 12) How Polygon Validation Works (Deep Explanation)

The shared validator uses a standard **point-in-polygon ray casting** method.

## 12.1 Inputs

- `cityId`
- `cityData` document from Firestore
- user point: `lat`, `lng`

City document must contain:
- `isActive`
- `polygons[]`
- each polygon has `isActive` and `path[]` of `{lat,lng}` points

## 12.2 Decision order

Validation runs in this strict order:

1. If city doc missing -> `serviceable=false`, `reason=city_not_found`
2. If city inactive -> `serviceable=false`, `reason=city_inactive`
3. If no active polygons -> `serviceable=false`, `reason=outside_service_area`
4. For each active polygon:
  - parse all points
  - ignore invalid points
  - if valid points < 3, skip polygon
  - run point-in-polygon check
5. If any polygon contains point -> `serviceable=true` with city/franchise/polygon
6. Else -> `serviceable=false`, `reason=outside_service_area`

## 12.3 Ray casting idea

Concept:
- Draw a horizontal ray from the user point.
- Count how many polygon edges this ray crosses.
- Odd crossings => point is inside.
- Even crossings => point is outside.

Current utility implementation:
- toggles `inside` boolean on each edge intersection
- handles division safety with epsilon when edge denominator is near zero

## 12.4 Why this is scalable

- User app sends one point at a time.
- Backend/utility checks only selected city polygons, not all city polygons globally.
- For 100 cities, performance remains practical because each check is city-scoped.

## 12.5 Edge cases to handle in user app

- GPS unavailable: block with clear message
- permission denied: ask once, then show fallback guidance
- stale location: force refresh before checkout
- city selected but pin outside polygon: block checkout and show map CTA
- city deactivated after browse: revalidate at checkout and fail safely

## 12.6 Copy-Ready Validator Code (From Vendor)

Use this same validator in user app (or shared package) to keep behavior identical.

```dart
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
```

---

## 13) User App Integration Pattern (Recommended)

Implement validation in two moments:

1. **Soft check on app open**
- decide if user can see serviceable mode vs unavailable mode

2. **Hard check before order placement**
- revalidate selected address pin
- write only server-derived territory fields into order

Never trust cached app state alone for final checkout.

---

## 14) Response Handling Contract

Map backend reasons to UI:

- `city_not_found` -> `City not configured yet`
- `city_inactive` -> `Service is currently paused in this city`
- `outside_service_area` -> `Selected location is outside serviceable zone`

Keep reason mapping identical across User/Vendor/Rider for operational clarity.
