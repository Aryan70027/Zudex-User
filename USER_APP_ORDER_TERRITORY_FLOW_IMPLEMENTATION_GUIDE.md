# User App Order + Territory Flow Implementation Guide

This guide defines the full user-app flow so ordering works correctly with city/territory rules.

## 1) Goals

- On app open, detect user location and validate territory from backend.
- If user is inside a supported territory, show stores for that territory.
- If user is outside all territories, show unavailable state + CTA to browse active cities.
- Allow city browsing for discovery, but enforce serviceability again at checkout.
- Before placing order, validate selected address pin is inside selected city territory.

---

## 2) Source of Truth

Use backend territory validation (server-authoritative), not client-only polygon checks.

Primary endpoint:
- `POST /api/public/territories/validate`

Request:
```json
{
  "cityId": "string",
  "lat": 26.9124,
  "lng": 75.7873
}
```

Response (serviceable):
```json
{
  "serviceable": true,
  "cityId": "city_jaipur",
  "cityName": "Jaipur",
  "managedByType": "franchise",
  "franchiseId": "fr_001",
  "polygonId": "poly_12",
  "polygonName": "Malviya Nagar"
}
```

Response (not serviceable):
```json
{
  "serviceable": false,
  "reason": "outside_service_area"
}
```

---

## 3) App Open Flow (Territory First)

## 3.1 Bootstrap sequence

1. Get current GPS location.
2. Resolve nearest city candidate list (active cities only).
3. Validate location against backend territories.
4. Branch:
- If serviceable: set active city context and load stores for that city.
- If not serviceable: show unavailable screen with CTA `View Available Cities`.

## 3.2 Required local state

- `activeCityId`
- `activeCityName`
- `activeFranchiseId` (optional)
- `activePolygonId` (optional)
- `isServiceable`
- `serviceabilityReason`

---

## 4) Unavailable City UX

When user is outside all supported territories:

Show screen:
- Title: `We are not available in your city yet`
- Subtitle: explain serviceability is location based
- CTA button: `View Available Cities`

On CTA click:
1. Fetch active cities from `cities` where `isActive == true`.
2. Show city list.
3. On city select, show stores of that city in browse mode.

Important:
- Browsing is allowed.
- Checkout is blocked until a delivery address is validated inside that city.

---

## 5) City Browse Mode

When user manually selects an active city:

- Set `browseCityId` (separate from validated delivery city).
- Query stores by city:
  - `vendors where cityId == browseCityId`
  - and `kycStatus == approved`
  - and `status != suspended`
  - optionally `isOnline == true` for instant-delivery tab

Display banner:
- `Browsing stores in <CityName>. Add a serviceable address to place order.`

---

## 6) Address + Map Pin Rules (Before Order)

## 6.1 Address add/edit

User can add address via map pin.

On save address:
1. Validate `cityId + pin(lat,lng)` using backend endpoint.
2. Save derived scope in address doc:
- `cityId`, `cityName`
- `franchiseId`
- `polygonId`
- `serviceable` (bool)
- `validatedAt`

Address document shape:
```json
{
  "label": "Home",
  "formattedAddress": "...",
  "location": {"lat": 26.91, "lng": 75.78},
  "cityId": "city_jaipur",
  "cityName": "Jaipur",
  "franchiseId": "fr_001",
  "polygonId": "poly_12",
  "serviceable": true,
  "validatedAt": "timestamp"
}
```

## 6.2 Checkout guard

Before placing order, always revalidate selected address.

Block order if:
- `serviceable == false`
- city inactive
- pin moved outside territory

Show clear message:
- `Selected address is outside serviceable area. Please change map pin.`

---

## 7) Order Create Contract (Must Include Territory)

When user places order, order payload must include:

- `vendorId`
- `cityId`
- `cityName`
- `managedByType`
- `franchiseId` (if available)
- `deliveryLocation {lat,lng}`
- `deliveryAddress`
- `status: placed`

Optional but recommended:
- `deliveryPolygonId`
- `territoryValidatedAt`

Reason:
- Vendor/rider dispatch depends on city scope.
- Missing city fields causes assignment failures.

---

## 8) Backend Enforcement (Do Not Trust Client)

At order-create endpoint/function:

1. Read selected address.
2. Re-run territory validate with latest pin.
3. Derive city/franchise fields from validation result.
4. Write final order with server-derived scope.

Never trust user-provided `franchiseId` directly.

---

## 9) Store Listing Queries

Serviceable mode:
- show stores where `cityId == activeCityId`
- optionally filter by `franchiseId` if needed

Unavailable/browse mode:
- show stores where `cityId == browseCityId`
- mark checkout disabled until serviceable address set

---

## 10) Firestore Index Suggestions

Create indexes for:
- `vendors(cityId, kycStatus, status, isOnline)`
- `orders(vendorId, createdAt desc)`
- `orders(cityId, status, createdAt desc)`
- `addresses(uid, validatedAt desc)`

---

## 11) Suggested UI States

- `Checking serviceability...`
- `Available in <CityName>`
- `Not available at your current location`
- `Browsing stores in <CityName>`
- `Checkout blocked: choose serviceable address`

---

## 12) QA Checklist

1. User inside active polygon sees local stores immediately.
2. User outside all polygons sees unavailable screen + active cities CTA.
3. City browse works and stores load.
4. Checkout blocked in browse mode without validated address.
5. Map pin validation rejects outside-city address.
6. Order payload contains `vendorId + cityId + cityName`.
7. Vendor app receives order and dispatch can assign same-city rider.

---

## 13) Order Flow Setup (End-to-End)

Use this exact order lifecycle setup so User -> Vendor -> Rider remains consistent.

## 13.1 Order creation (user app/backend)

At place-order time, backend writes `orders/{orderId}` with:
- `status: placed`
- `vendorId`
- `cityId`, `cityName`, `managedByType`, `franchiseId`
- `deliveryLocation`, `deliveryAddress`
- `pickupLocation` (from vendor/store location)
- `assignedRiderId: ''`
- `dispatchState: open`
- `createdAt`, `updatedAt`

Also write:
- `vendor_inbox/{vendorId}/orders/{orderId}` summary for fast vendor stream

## 13.2 Vendor status progression

Vendor app flow:
1. `placed` -> `vendor_accepted`
2. `vendor_accepted` -> `preparing`
3. `preparing` -> `ready_for_pickup`

When moving to `preparing` or `ready_for_pickup`, vendor app should set:
- `dispatchState = open`
- `dispatchUpdatedAt`
- `dispatchReason` (for diagnostics)

## 13.3 Dispatch trigger (backend)

`onOrderDispatchTrigger` runs on order update and attempts assignment when status is:
- `preparing`
- `ready_for_pickup` (retry chance if still unassigned)

Assignment rules:
- same city only (`rider.cityId == order.cityId`)
- rider online + KYC approved + not suspended
- franchise match when required
- capacity check (`currentActiveOrders < maxConcurrentOrders`)

On success:
- set `assignedRiderId`
- set `assignedRiderName`
- set `dispatchState = locked`

On failure:
- keep `dispatchState = open`
- set `dispatchReason` (example: `no_eligible_rider`, `missing_city_scope`)

## 13.4 Rider visibility contract

Rider app should list orders where:
- `assignedRiderId == currentRiderUid`
- status in active rider lifecycle

Minimum fields rider app needs on order:
- `pickupLocation`
- `deliveryLocation`
- `cityId`
- `status`
- `assignedRiderId`

## 13.5 Operational checks before go-live

1. New order appears in vendor app.
2. On `preparing`, dispatch starts.
3. If eligible rider exists in same city, assignment happens.
4. Vendor UI shows dispatch badge + rider name.
5. Rider app receives assigned order.

---

## 14) Rollout Plan

Phase 1:
- Add app-open territory check + unavailable screen + city CTA.

Phase 2:
- Add city browse mode + store listing by selected city.

Phase 3:
- Enforce checkout revalidation with map-pin guard.

Phase 4:
- Move final order scope derivation fully to backend order-create function.

This ensures user discovery is flexible while order placement remains strictly serviceable and dispatch-safe.
