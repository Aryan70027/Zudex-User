## Multi-App, Multi-Role Logic (Same Phone Number)

If a user uses the same phone number across user, vendor, and rider apps:

- The backend keeps a single profile document per phone/UID: `profiles/{uid}`.
- Each app sets its own role flag on login:
  - User app sets `roles.customer = true`.
  - Vendor app sets `roles.vendor = true`.
  - Rider app sets `roles.rider = true`.
- All role flags can coexist in the same profile.
- Each app maintains its own data collection:
  - User app: `users/{uid}`
  - Vendor app: `vendors/{uid}`
  - Rider app: `riders/{uid}`
- No data is overwritten or lost; each app only reads/writes its own data.
- On login, each app checks/creates its role flag and data doc if missing.
- Firestore rules and app logic ensure each app only accesses its own data.

**Result:** Using the same phone number in all apps works cleanly—roles are additive, and each app functions independently.
## 5) Product Image Guidelines for Best Display in User App

To ensure your product images look great in the user app grid:

- **Crop and adjust images to a 1:1 (square) aspect ratio** before uploading in the vendor app.
- The user app displays product images in a square grid card with `BoxFit.cover`, so images that are already square will fill the card perfectly with no letterboxing or awkward cropping.
- Recommended minimum size: **600x600px** (larger is fine, but keep file size reasonable).
- Center the product and leave minimal empty space around it for best results.
- The vendor app should provide a cropping tool or preview to help you adjust images before upload.

**Summary:** Crop to square, center the product, and preview before upload for a perfect fit in the user app.
# USER APP FETCH GUIDE (Vendors, Products, and Related Data)

This file is the single source for user-app data fetching from the current Zudex backend.

## 1) Firestore Collections You Can Read

- `vendors/{vendorId}`
- `vendors/{vendorId}/products/{productId}`
- `search_products/{searchKey}` (maintained by Cloud Functions)

## 2) Vendor Document Fields (from current app)

Common vendor fields available in `vendors/{vendorId}`:

- `uid` (string)
- `phone` (string)
- `shopName` (string)
- `tagline` (string)
- `address` (string)
- `location` (map)
  - `lat` (number)
  - `lng` (number)
  - `formattedAddress` (string)
- `deliveryRadius` (string currently; parse to number in app)
- `supportEmail` (string)
- `supportPhone` (string)
- `isOnline` (bool)
- `status` (string: `approved` / `offline` / `pending`)
- `kycStatus` (string)
- `bannerUrl` / `coverImage` (string URL)
- `logoUrl` / `storeLogo` (string URL)
- `rating` (number)
- `reviewCount` (number)
- `orderCount` (number)
- `updatedAt`, `createdAt`, `submittedAt` (timestamp)

## 3) Product Document Fields (from current app)

In `vendors/{vendorId}/products/{productId}`:

- `name` (string)
- `description` (string)
- `price` (number)
- `stock` (number)
- `sku` (string)
- `imageUrl` (string URL)
- `expiryDate` (timestamp or null)
- `status` (string, usually `active`)
- `createdAt` (timestamp)
- `updatedAt` (timestamp)

Optional fields also supported by search indexing logic (if you start writing them):

- `category` (string)
- `tags` (array<string>)
- `brand` (string)
- `attributes` (array<string|map>)

## 4) Ready-to-Use User App Fetch Patterns (Flutter)

### A) Fetch all live vendors (store listing page)

```dart
final vendorsQuery = FirebaseFirestore.instance
    .collection('vendors')
    .where('isOnline', isEqualTo: true)
    .where('status', isEqualTo: 'approved')
    .orderBy('updatedAt', descending: true)
    .limit(20);

final snapshot = await vendorsQuery.get();
final vendors = snapshot.docs.map((d) => {
  'vendorId': d.id,
  ...d.data(),
}).toList();
```

### B) Fetch vendor profile + that vendor's active products (store detail page)

**Important:** The store detail page should show only products from the selected vendor. Do not mix in products from similar categories or other vendors.

```dart
final vendorRef = FirebaseFirestore.instance.collection('vendors').doc(vendorId);

final vendorDoc = await vendorRef.get();
final productsSnap = await vendorRef
  .collection('products')
  .where('status', isEqualTo: 'active')
  .orderBy('updatedAt', descending: true)
  .limit(30)
  .get();
```

### C) Fetch all active products across all vendors (home feed)

Use collection-group query:

```dart
final allProductsSnap = await FirebaseFirestore.instance
    .collectionGroup('products')
    .where('status', isEqualTo: 'active')
    .orderBy('updatedAt', descending: true)
    .limit(30)
    .get();

final feedItems = allProductsSnap.docs.map((doc) {
  final product = doc.data();
  final vendorId = doc.reference.parent.parent!.id; // vendors/{vendorId}/products/{productId}
  return {
    'vendorId': vendorId,
    'productId': doc.id,
    ...product,
  };
}).toList();
```

### D) Search by product name using `search_products`

`search_products/{searchKey}` stores an aggregated map of vendors offering similar product titles.

```dart
final key = query
    .trim()
    .toLowerCase()
    .replaceAll(RegExp(r'[^a-z0-9\s-]'), '')
    .replaceAll(RegExp(r'\s+'), '-')k
    .replaceAll(RegExp(r'-+'), '-');

final doc = await FirebaseFirestore.instance
    .collection('search_products')
    .doc(key)
    .get();

if (doc.exists) {
  final data = doc.data()!;
  final vendorsMap = Map<String, dynamic>.from(data['vendors'] ?? {});
  // each item includes: productId, vendorId, title, price, stock, status, imageUrl, sku, keywords
}
```

## 5) Recommended User-App Response Model

For fast UI rendering, normalize into:

- `VendorSummary`
  - `vendorId`, `shopName`, `tagline`, `bannerUrl`, `logoUrl`, `rating`, `reviewCount`, `isOnline`, `address`, `location`
- `ProductSummary`
  - `productId`, `vendorId`, `name`, `price`, `imageUrl`, `stock`, `status`, `updatedAt`
- `StoreDetail`
  - `vendor` + `List<ProductSummary>` + support fields (`supportPhone`, `supportEmail`, `deliveryRadius`)

## 6) Pagination Pattern (must for production)

Use `startAfterDocument(lastDoc)`:

```dart
Query<Map<String, dynamic>> base = FirebaseFirestore.instance
    .collectionGroup('products')
    .where('status', isEqualTo: 'active')
    .orderBy('updatedAt', descending: true)
    .limit(30);

final first = await base.get();
final last = first.docs.isNotEmpty ? first.docs.last : null;

if (last != null) {
  final next = await base.startAfterDocument(last).get();
}
```

## 7) Firestore Index Notes

You may need composite indexes for:

- `vendors`: `isOnline` + `status` + `updatedAt desc`
- collection group `products`: `status` + `updatedAt desc`

If Firestore asks for an index, open the generated link and create it.

## 8) Rules + Safety Checklist (before exposing to user app)

- Allow read only for fields intended for customers.
- Keep vendor-private fields (KYC docs, internal flags) restricted.
- Consider a public projection (for example, `public_vendors`, `public_products`) if you need strict separation.
- Keep Firebase Storage rules read-only for approved images; block document uploads from public clients.

## 9) Current Backend Reality (important)

- Products are nested per vendor (`vendors/{vendorId}/products`), so user app should use:
  - collection-group query for global product feed, or
  - vendor-wise product fetching for store pages.
- `search_products` is maintained automatically by Cloud Functions on product create/update/delete.

## 10) Multi-Role Login Handling (User + Vendor + Rider with same number)

If one person logs in with the same phone number across apps, Firebase Auth returns the same `uid`.
This is expected and should be handled as a **single identity with multiple roles**.

### Recommended role model

Keep role flags in one profile doc:

- `profiles/{uid}`
  - `phone`
  - `roles.customer` (bool)
  - `roles.vendor` (bool)
  - `roles.rider` (bool)
  - `defaultRole` (`customer` | `vendor` | `rider`)
  - `updatedAt`

Keep app-specific data isolated in separate collections:

- Customer app data: `users/{uid}`
- Vendor app data: `vendors/{uid}`
- Rider app data: `riders/{uid}`

Never overwrite one collection with another app's payload.

### What should happen on login in user app / rider app

1. Sign in with phone OTP.
2. Read `profiles/{uid}`.
3. If missing, create with `roles.customer = true` for user app, or `roles.rider = true` for rider app.
4. Ensure role-specific doc exists (`users/{uid}` or `riders/{uid}`) using `set(..., merge: true)`.
5. Route UI by selected role (or `defaultRole`).

### Example profile bootstrap (safe upsert)

```dart
final uid = FirebaseAuth.instance.currentUser!.uid;
final db = FirebaseFirestore.instance;

await db.collection('profiles').doc(uid).set({
  'phone': FirebaseAuth.instance.currentUser!.phoneNumber,
  'roles': {
    'customer': true,
  },
  'defaultRole': 'customer',
  'updatedAt': FieldValue.serverTimestamp(),
}, SetOptions(merge: true));

await db.collection('users').doc(uid).set({
  'uid': uid,
  'updatedAt': FieldValue.serverTimestamp(),
}, SetOptions(merge: true));
```

For rider app, set `roles.rider = true` and write to `riders/{uid}` similarly.

### Firestore rules direction (high-level)

- `profiles/{uid}`: owner read/write only.
- `users/{uid}`, `vendors/{uid}`, `riders/{uid}`: owner read/write only.
- Public read collections for marketplace data only (vendor public profile and active products).
- Keep KYC/internal docs blocked from customer/rider app reads.

## 11) Location Management & Distance-Based Store Sorting (Production)

### Overview

For production-level user experience (like Swiggy/Blinkit):
- Fetch user's current location on app start
- Request confirmation with map pinning
- Save location to user profile
- Re-confirm if user location changes > 3km
- Sort stores by distance from user
- Show "X km away" on store cards

### User Location Document Schema

Add to `users/{uid}`:

```dart
primaryLocation: {
  address: String,           // "Sector 5, Gurugram, Haryana" (fetched via reverse geocoding)
  latitude: Double,
  longitude: Double,
  confirmedAt: Timestamp,    // Last time user confirmed this location
  updatedAt: Timestamp
}
```

### Location Confirmation Flow (First App Open)

```
App Launch
  ↓
Check location permission
  ├─ Granted → Fetch current GPS
  └─ Denied → Show "Tap to enable location" → Request permission
  ↓
Fetch current coordinates + reverse geocode to address
  ↓
Show Location Confirmation Modal:
  ├─ Address display (e.g., "Sector 5, Gurugram, Haryana")
  ├─ Map preview with pin
  ├─ "Confirm" button → Save to users/{uid}.primaryLocation
  ├─ "Change Location" → Open full map with drag-to-pin
  └─ "Edit Address" → Manual text input
  ↓
Save confirmed location → Close modal → Load home feed sorted by distance
```

### Location Re-confirmation (Large Movement)

```dart
// When user opens app or app comes to foreground:

final savedLocation = users[uid].primaryLocation;
final currentLocation = await LocationService.getCurrentPosition();
final distance = calculateDistance(savedLocation, currentLocation);

if (distance > 3000) {  // 3km threshold
  showLocationConfirmationSheet(
    isUpdate: true,
    currentAddress: newAddress,
    savedAddress: savedLocation.address,
  );
}
```

### Distance Calculation Service

```dart
class DistanceService {
  /// Calculate distance between two coordinates (Haversine formula)
  double calculateDistance(double lat1, double lng1, double lat2, double lng2) {
    const p = 0.017453292519943295; // Math.PI / 180
    final c = cos((lat2 - lat1) * p / 2);
    final a = sin((lat2 - lat1) * p / 2) * sin((lat2 - lat1) * p / 2) +
        cos(lat1 * p) * cos(lat2 * p) * sin((lng2 - lng1) * p / 2) * sin((lng2 - lng1) * p / 2);
    return 12742 * asin(sqrt(a)); // 2 * R; R = 6371 km
  }

  /// Get distance string for UI display
  String getDistanceDisplay(double meters) {
    if (meters < 1000) {
      return '${(meters / 100).round() * 100}m';
    }
    return '${(meters / 1000).toStringAsFixed(1)}km';
  }
}
```

### Store Sorting by Distance

```dart
class StoreDistanceService {
  /// Fetch stores and sort by distance from user location
  Future<List<Vendor>> getStoresByDistance({
    required double userLat,
    required double userLng,
    required int limit,
  }) async {
    // 1. Fetch all live vendors
    final vendorsSnap = await FirebaseFirestore.instance
        .collection('vendors')
        .where('isOnline', isEqualTo: true)
        .where('status', isEqualTo: 'approved')
        .get();

    final vendors = vendorsSnap.docs.map((doc) {
      final data = doc.data();
      final vendorLocation = data['location'] as Map;
      final distance = _calculateDistance(
        userLat, userLng,
        vendorLocation['lat'] as double,
        vendorLocation['lng'] as double,
      );
      return (vendor: Vendor.fromMap(data), distance: distance);
    }).toList();

    // 2. Sort by distance (closest first)
    vendors.sort((a, b) => a.distance.compareTo(b.distance));

    // 3. Return sorted vendors with distance info
    return vendors.take(limit).map((e) => e.vendor).toList();
  }
}
```

### Home Page Integration

Add to home page:

```dart
// Watch user's confirmed location
final userLocation = ref.watch(userPrimaryLocationProvider);

// Auto-sort stores by distance
final storesByDistance = ref.watch(
  storesByDistanceProvider(
    userLat: userLocation.data?.value?.latitude ?? 0,
    userLng: userLocation.data?.value?.longitude ?? 0,
  ),
);

// On first app open or location change
if (userLocation.data == null || userLocation.hasError) {
  showLocationConfirmationSheet(context);
}
```

### Store Card Enhancement

```dart
// Show distance on each store card
StoreCard(
  vendor: vendor,
  distanceKm: calculateDistance(userLat, userLng, vendor.lat, vendor.lng),
  badge: "${distance.toStringAsFixed(1)} km away",
)
```

### Firestore Rules for Location

```rules
match /users/{uid} {
  allow read, write: if isOwner(uid);
  // Can query stores by location range (handled in app)
}

match /vendors/{vendorId} {
  allow read: if isSignedIn();  // All signed-in users can read vendor locations
}
```

### Production Checklist

- ✅ Cache distance calculations for 30 mins (avoid recalculation)
- ✅ Show skeleton loader while fetching location
- ✅ Handle location permission denial gracefully
- ✅ Auto-detect GPS vs manual address
- ✅ Show last confirmed time ("Confirmed 2 hours ago")
- ✅ Implement background service to detect location changes
- ✅ Store confirmation history for analytics
- ✅ Show haptic feedback when pinning on map
- ✅ Auto-confirm if movement < 50m (minor variations)
- ✅ Rate-limit re-confirmation requests (max once every 5 mins)

### Firestore rules template (add in your rules file)

```rules
rules_version = '2';
service cloud.firestore {
  match /databases/{database}/documents {
    function isSignedIn() {
      return request.auth != null;
    }

    function isOwner(uid) {
      return isSignedIn() && request.auth.uid == uid;
    }

    // Shared identity profile (role flags)
    match /profiles/{uid} {
      allow read, create, update: if isOwner(uid);
      allow delete: if false;
    }

    // Customer private data
    match /users/{uid} {
      allow read, create, update: if isOwner(uid);
      allow delete: if false;
    }

    // Rider private data
    match /riders/{uid} {
      allow read, create, update: if isOwner(uid);
      allow delete: if false;
    }

    // Vendor private data
    match /vendors/{uid} {
      allow read, create, update: if isOwner(uid);
      allow delete: if false;

      // Vendor products are readable publicly only when active.
      // Vendor owner can always read/write their own products.
      match /products/{productId} {
        allow read: if resource.data.status == 'active' || isOwner(uid);
        allow create, update: if isOwner(uid);
        allow delete: if isOwner(uid);
      }

      // Notifications/orders are owner-only in vendor app.
      match /orders/{orderId} {
        allow read, write: if isOwner(uid);
      }

      match /notifications/{notificationId} {
        allow read, write: if isOwner(uid);
      }
    }

    // Search index can be read by signed-in clients.
    // Writes are reserved for backend Cloud Functions/admin SDK.
    match /search_products/{searchKey} {
      allow read: if isSignedIn();
      allow write: if false;
    }

    // Default deny
    match /{document=**} {
      allow read, write: if false;
    }
  }
}
```

Note:

- If you need guest browsing, change signed-in checks on public reads accordingly.
- If user app must read vendor profile fields publicly, consider creating `public_vendors/{vendorId}` projection instead of opening `vendors/{uid}` directly.
- Keep KYC document URLs and sensitive metadata outside publicly readable paths.

### Why this solves your case

- Same phone number across vendor/user/rider apps remains one auth identity.
- Role flags enable one account to act in multiple apps safely.
- Separate collections prevent cross-app data corruption.

## 12) Order Flow Architecture (User → Vendor → Rider)

This section defines the recommended production flow so orders created in user app are processed in vendor app and then completed by rider app.

### Core principles

- Keep one source of truth for each order at root path: `orders/{orderId}`.
- Keep app-specific inbox views denormalized for fast app reads:
  - `vendor_inbox/{vendorId}/orders/{orderId}`
  - `rider_inbox/{riderId}/orders/{orderId}`
- Keep business-critical transitions server-controlled (Cloud Functions / callable endpoints), not fully client-controlled.
- Keep immutable snapshots in order doc (items, prices, customer address) to avoid future catalog/profile changes affecting old orders.

### Recommended order schema (`orders/{orderId}`)

```dart
{
  orderId: String,
  customerId: String,
  vendorId: String,
  riderId: String?,

  // Snapshot blocks
  customerSnapshot: {
    name: String,
    phone: String,
  },
  vendorSnapshot: {
    shopName: String,
    phone: String,
    location: { lat: double, lng: double, formattedAddress: String },
  },
  deliveryAddressSnapshot: {
    label: String,
    formattedAddress: String,
    lat: double,
    lng: double,
  },

  items: [
    {
      productId: String,
      name: String,
      price: num,
      quantity: int,
      imageUrl: String?,
      sku: String?,
    }
  ],

  pricing: {
    itemTotal: num,
    deliveryFee: num,
    taxes: num,
    discount: num,
    grandTotal: num,
  },

  payment: {
    method: String,          // cod | online
    status: String,          // pending | paid | failed | refunded
    transactionId: String?,
  },

  status: String,            // placed | vendor_accepted | preparing | ready_for_pickup | rider_assigned | picked_up | delivered | cancelled
  cancelReason: String?,

  createdAt: Timestamp,
  acceptedAt: Timestamp?,
  readyAt: Timestamp?,
  riderAssignedAt: Timestamp?,
  pickedUpAt: Timestamp?,
  deliveredAt: Timestamp?,
  cancelledAt: Timestamp?,
  updatedAt: Timestamp,
}
```

### Event timeline (audit log)

Create event entries under: `orders/{orderId}/events/{eventId}`

```dart
{
  action: String,         // placed, accepted, ready_for_pickup, assigned, picked_up, delivered, cancelled
  actorType: String,      // customer | vendor | rider | system
  actorId: String,
  note: String?,
  timestamp: Timestamp,
}
```

This gives a reliable order timeline across all apps and helps with support/disputes.

### End-to-end flow

1. **User places order**
   - Create `orders/{orderId}` with status `placed`.
   - Cloud Function writes `vendor_inbox/{vendorId}/orders/{orderId}` summary.
   - Push notification sent to vendor app.

2. **Vendor decision**
   - Vendor app sees `placed` orders from vendor inbox.
   - Vendor accepts → status `vendor_accepted` then `preparing`.
   - Vendor rejects → status `cancelled` with reason.

3. **Ready for pickup**
   - Vendor marks order `ready_for_pickup`.
   - Dispatch service finds rider candidates and writes rider offers/inbox docs.

4. **Rider assignment & pickup**
   - Rider accepts job → set `riderId`, status `rider_assigned`.
   - Rider reaches store + picks order → status `picked_up`.

5. **Delivery completion**
   - Rider delivers → status `delivered`.
   - Final timeline event added, analytics/settlement jobs triggered.

### Vendor app read/write model (recommended)

- Vendor app reads from `vendor_inbox/{vendorId}/orders` for fast tabs:
  - `new` (`placed`)
  - `preparing` (`vendor_accepted`, `preparing`)
  - `ready` (`ready_for_pickup`, `rider_assigned`)
  - `history` (`delivered`, `cancelled`)
- Vendor app should not directly change unrelated fields; use callable endpoint or guarded transaction for status changes.

### Rider app read/write model (for later implementation)

- Rider app listens only to `rider_inbox/{riderId}/orders` (offers + active jobs + history).
- Rider actions:
  - Accept/decline offer
  - Mark picked up
  - Mark delivered
- Rider location sharing should update a lightweight location path (for example `live_tracking/{orderId}`) instead of rewriting whole order doc repeatedly.

### User app live tracking model

- User app watches `orders/{orderId}` for status and ETA labels.
- User app watches `orders/{orderId}/events` for timeline UI.
- Optional: watch `live_tracking/{orderId}` for rider map pin movement.

### Suggested status transition rules

Allowed path:

`placed → vendor_accepted → preparing → ready_for_pickup → rider_assigned → picked_up → delivered`

Cancellation rules:

- `placed` can be cancelled by customer/vendor.
- `vendor_accepted` / `preparing` can be cancelled by vendor/admin (policy-based).
- After `picked_up`, only admin/support cancellation should be allowed (normally avoid cancellation).

### Cloud Functions responsibilities

- `onOrderCreate`: create vendor inbox summary + notify vendor.
- `onVendorAccept`: update status + timeline event.
- `onReadyForPickup`: run rider dispatch logic + write rider inbox docs.
- `onRiderAccept`: lock assignment (`riderId`) atomically.
- `onDelivered`: finalization hooks (settlement, loyalty, analytics).

### Security rules direction (high level)

- Customer can read own orders where `customerId == request.auth.uid`.
- Vendor can read relevant orders where `vendorId == request.auth.uid`.
- Rider can read assigned/offered orders from `rider_inbox/{riderId}` only.
- Only trusted backend (Admin SDK / callable function) should perform sensitive transitions:
  - rider assignment
  - payment status updates
  - settlement-related writes

### Why this architecture is best for your plan

- Fits your existing multi-role single-identity model from section 10.
- Keeps user app simple while allowing vendor/rider apps to scale independently.
- Reduces heavy queries with inbox projections per role.
- Gives auditable timeline and safer status transitions for production.

## 13) User App Implementation Update (Done)

This section documents what is now implemented in the user app codebase for order flow.

### What user app now writes on place order

When checkout confirms order, user app now performs Firestore persistence (instead of local-only order state):

1. Creates root order doc:
  - `orders/{orderId}`
2. Creates first timeline event:
  - `orders/{orderId}/events/{eventId}` with `action = placed`
3. Creates vendor projection entry for vendor app inbox:
  - `vendor_inbox/{vendorId}/orders/{orderId}`

### Current payload highlights

Root order includes:

- `orderId`, `customerId`, `vendorId`, `riderId`
- `status = placed`
- `items[]` snapshot (productId, vendorId, name, imageUrl, price, quantity, note)
- `address`, `total`, `paymentMethod`, `paymentStatus`
- `createdAt`, `updatedAt`, `placedAt`
- `customerSnapshot` (displayName, phone)

Vendor inbox summary includes:

- `orderId`, `customerId`, `vendorId`
- `status = placed`
- `total`, `itemCount`, `address`, `paymentMethod`
- `createdAt`, `updatedAt`

### Vendor app support (ready now)

Vendor app can directly start with:

- Listen for new orders: `vendor_inbox/{vendorId}/orders`
- Open full order details from `orders/{orderId}`
- Show status tabs based on `status`

Minimum vendor app query pattern:

```dart
final inbox = FirebaseFirestore.instance
   .collection('vendor_inbox')
   .doc(vendorId)
   .collection('orders')
   .orderBy('createdAt', descending: true)
   .snapshots();
```

### User app read behavior

User app order list now merges:

- local optimistic orders (instant UX after checkout)
- persisted Firestore orders stream (`orders where customerId == uid`)

This gives immediate navigation after place-order and long-term persistence across app restarts.

### Important current constraint

User app currently enforces **single-vendor per order**. If cart has products from multiple vendors, checkout returns:

- `Please place separate orders for different stores.`

This keeps vendor processing clear and compatible with current vendor inbox model.

## 14) Vendor Status Update API Contract (Add Next)

Use backend-controlled callable APIs (or HTTPS endpoints) for vendor status transitions.
Do not allow direct arbitrary client-side writes to `orders/{orderId}.status`.

### Why backend-controlled transitions

- Prevent invalid jumps (`placed -> delivered`)
- Ensure atomic updates across:
  - `orders/{orderId}`
  - `orders/{orderId}/events/{eventId}`
  - `vendor_inbox/{vendorId}/orders/{orderId}`
- Enforce role checks (`vendorId == auth.uid`)
- Keep idempotent behavior and standard error responses

### Callable function names (recommended)

- `vendorAcceptOrder`
- `vendorStartPreparingOrder`
- `vendorMarkReadyForPickup`
- `vendorCancelOrder`

You can also implement one generic endpoint (`vendorUpdateOrderStatus`) with strict transition validation.

### Request contract (generic)

```json
{
  "orderId": "string",
  "targetStatus": "vendor_accepted | preparing | ready_for_pickup | cancelled",
  "reason": "string (required only for cancelled)",
  "clientRequestId": "string (uuid for idempotency)",
  "updatedAtClient": "ISO string optional"
}
```

### Response contract

```json
{
  "ok": true,
  "orderId": "string",
  "previousStatus": "string",
  "currentStatus": "string",
  "serverTime": "timestamp"
}
```

Error response shape:

```json
{
  "ok": false,
  "code": "forbidden | invalid-transition | not-found | already-final | validation-error | conflict",
  "message": "human readable"
}
```

### Allowed vendor transitions

| Current status      | Allowed next status                          |
|---------------------|----------------------------------------------|
| `placed`            | `vendor_accepted`, `cancelled`               |
| `vendor_accepted`   | `preparing`, `cancelled`                     |
| `preparing`         | `ready_for_pickup`, `cancelled`              |
| `ready_for_pickup`  | _(vendor no-op, rider dispatch takes over)_  |
| `rider_assigned+`   | _(vendor cannot modify final delivery flow)_ |

### Backend side-effects per transition

1. Validate auth user is vendor owner of this order.
2. Validate current status allows requested transition.
3. Transaction updates:
   - `orders/{orderId}.status`
   - transition timestamp fields (`acceptedAt`, `readyAt`, `cancelledAt` etc.)
   - `orders/{orderId}.updatedAt`
4. Append event in `orders/{orderId}/events`.
5. Mirror status in `vendor_inbox/{vendorId}/orders/{orderId}`.
6. Trigger downstream jobs if needed:
   - On `ready_for_pickup` -> dispatch riders
   - On `cancelled` -> payment/refund policy pipeline

### Idempotency rules

- Require `clientRequestId` for every mutation call.
- If same `clientRequestId` is replayed, return the same success result (no duplicate events).
- Store last processed IDs in a lightweight subcollection (for example `orders/{orderId}/request_locks/{clientRequestId}`).

### Vendor app UX mapping

- `placed` -> show buttons: **Accept**, **Reject**
- `vendor_accepted` -> show button: **Start Preparing**
- `preparing` -> show button: **Ready for Pickup**
- `ready_for_pickup` -> show label: **Waiting for Rider**
- `cancelled` / `delivered` -> read-only state

### Minimum logging fields for support

In each order event, include:

- `action`
- `actorType = vendor`
- `actorId = vendorId`
- `note/reason`
- `timestamp`
- `clientRequestId`

This makes disputes and operational debugging much easier.
