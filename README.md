# Zudex User App

Zudex is a pastel-green premium grocery experience built with Flutter, Riverpod, and go_router. The project uses Firebase Phone Authentication for sign-in and ships with realistic mock data services so you can plug in a backend later.

## Requirements

- Flutter Stable (3.24 or newer recommended)
- Dart SDK aligned with Flutter toolchain
- Firebase project (android `com.zudex.app.user`, iOS bundle `com.zudex.app.user`) if you plan to use live OTP

## Project Highlights

- ✅ Clean architecture with Riverpod providers and modular feature folders
- ✅ go_router navigation with auth guard and splash redirection
- ✅ Pastel green design system with reusable premium components
- ✅ Firebase Phone Auth integration with automatic demo mode fallback
- ✅ Rich mock data for vendors, products, cart, orders, and timeline tracking
- ✅ Notification and location services stubbed for easy replacement

## Folder Tour

- `lib/core` — theme, models, utility formatters, data and platform services
- `lib/features` — UI flows (auth, onboarding, home, cart, checkout, orders, profile)
- `lib/routes/app_router.dart` — go_router configuration & guards
- `lib/providers/providers.dart` — Riverpod service and state registrations
- `assets/logo.png` — shared logo (place your file here) and placeholder images in `assets/images`
- `l10n/intl_en.arb` — base localization file

## Running in Demo Mode (no Firebase)

1. Ensure `firebase_options.dart` has `firebaseConfigured = false` (default).
2. Place your `assets/logo.png` file.
3. Install dependencies and run:

	```bash
	flutter pub get
	flutter pub run flutter_launcher_icons:main
	flutter run
	```

Demo mode activates automatically and offers a “Use Demo Account” shortcut along with mocked notifications, locations, and rider tracking.

## Enabling Real Firebase Phone Auth

1. Generate configuration with `flutterfire configure` or download from Firebase console.
2. Replace the placeholder values in `lib/firebase_options.dart` and set `firebaseConfigured = true`.
3. Place the platform files:
	- `android/app/google-services.json`
	- `ios/Runner/GoogleService-Info.plist`
4. Add SHA-1 and SHA-256 fingerprints for `com.zudex.app.user` in Firebase console.
5. Enable **Phone Authentication** in Firebase → Authentication → Sign-in method.
6. Rerun:

	```bash
	flutter pub get
	flutter pub run flutter_launcher_icons:main
	flutter run
	```

If OTP fails, double-check:

- App ID / package name matches Firebase clients (Android `com.zudex.app.user`)
- SHA keys are registered and verified
- Firebase project billing & quota permit Phone Auth usage

## Testing & Lints

Run static analysis and unit tests:

```bash
flutter analyze
flutter test
```

Sample unit tests live under `test/`. Add more to cover business logic as you extend the features.

## Assets & Icons

- App logo: `assets/logo.png` (required)
- Placeholder imagery: `assets/images/`
- Launcher icons: `flutter pub run flutter_launcher_icons:main`

## Feature Roadmap Notes

- Replace mocks in `core/services` with live APIs as they become available.
- Connect `storage_service.dart` to real storage when ready.
- Hook `notification_service.dart` to a backend for production FCM messages.

Happy shipping ✨
