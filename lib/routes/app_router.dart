// Configures go_router navigation with authentication guards.
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../core/models/product.dart';
import '../core/models/vendor.dart';
import '../features/auth/login_phone_page.dart';
import '../features/auth/verify_otp_page.dart';
import '../features/checkout/checkout_page.dart';
import '../features/home/home_shell.dart';
import '../features/home/product_detail_page.dart';
import '../features/home/store_detail_page.dart';
import '../features/home/store_list_page.dart';
import '../features/home/search_page.dart';
import '../features/onboarding/onboarding_page.dart';
import '../features/orders/order_tracking_page.dart';
import '../features/profile/edit_profile_page.dart';
import '../providers/providers.dart';

final _rootNavigatorKey = GlobalKey<NavigatorState>(debugLabel: 'root');

// TEMP OTP COST CONTROL MODE
// Keep TRUE for temporary guest browsing (home/cart), login only near checkout.
// EASY REVERT: set to false to restore strict login-first behavior.
const bool kGuestBrowseModeEnabled = true;

final appRouterProvider = Provider<GoRouter>((ref) {
  final authService = ref.watch(authServiceProvider);
  final authStateStream = authService.authStateChanges;
  final router = GoRouter(
    navigatorKey: _rootNavigatorKey,
    debugLogDiagnostics: false,
    initialLocation: '/onboarding',
    refreshListenable: GoRouterRefreshStream(authStateStream),
    redirect: (context, state) {
      final authState = ref.read(authStateProvider);
      final currentUser = authState.valueOrNull ?? authService.currentUser;
      final isAuthLoading = authState.isLoading && currentUser == null;
      final isLoggedIn = currentUser != null;
      final loggingIn = state.matchedLocation.startsWith('/auth');
      final isOnboarding = state.matchedLocation == '/onboarding';
      final path = state.matchedLocation;

      if (isAuthLoading) {
        return null;
      }

      if (!isLoggedIn) {
        if (loggingIn || isOnboarding) {
          return null;
        }

        // STRICT LOGIN-FIRST (old behavior, kept here for quick rollback):
        // return '/auth/phone';

        if (kGuestBrowseModeEnabled) {
          final isCheckoutPath = path == '/checkout';
          final isOrderPath = path == '/orders' || path.startsWith('/orders/');
          final isProfilePath = path == '/profile' || path.startsWith('/profile/');
          final needsAuth = isCheckoutPath || isOrderPath || isProfilePath;

          if (!needsAuth) {
            return null;
          }

          // Preserve target route after OTP to make re-login flow seamless.
          final next = Uri.encodeComponent(state.uri.toString());
          return '/auth/phone?next=$next';
        }

        return '/auth/phone';
      }

      if (loggingIn) {
        return '/home';
      }
      return null;
    },
    routes: [
      GoRoute(
        path: '/onboarding',
        builder: (context, state) => const OnboardingPage(),
      ),
      GoRoute(
        path: '/auth/phone',
        builder: (context, state) => LoginPhonePage(
          redirectTo: state.uri.queryParameters['next'],
        ),
      ),
      GoRoute(
        path: '/auth/verify',
        builder: (context, state) {
          final verificationId = state.uri.queryParameters['vid'];
          final phoneNumber = state.uri.queryParameters['phone'];
          final redirectTo = state.uri.queryParameters['next'];
          return VerifyOtpPage(
            verificationId: verificationId ?? '',
            phoneNumber: phoneNumber ?? '',
            redirectTo: redirectTo,
          );
        },
      ),
      GoRoute(
        path: '/home',
        builder: (context, state) => const HomeShell(initialIndex: 0),
        routes: [
          GoRoute(
            path: 'stores',
            builder: (context, state) => const StoreListPage(),
          ),
          GoRoute(
            path: 'search',
            builder: (context, state) => const SearchPage(),
          ),
          GoRoute(
            path: 'store/:id',
            builder: (context, state) {
              final extra = state.extra;
              final vendor = extra is Vendor ? extra : null;
              return StoreDetailPage(vendorId: state.pathParameters['id']!, vendor: vendor);
            },
          ),
          GoRoute(
            path: 'product/:id',
            builder: (context, state) {
              final extra = state.extra;
              final product = extra is Product ? extra : null;
              return ProductDetailPage(productId: state.pathParameters['id']!, product: product);
            },
          ),
        ],
      ),
      GoRoute(
        path: '/cart',
        builder: (context, state) => const HomeShell(initialIndex: 2),
      ),
      GoRoute(
        path: '/checkout',
        builder: (context, state) => const CheckoutPage(),
      ),
      GoRoute(
        path: '/orders',
        builder: (context, state) => const HomeShell(initialIndex: 1),
      ),
      GoRoute(
        path: '/orders/:id',
        builder: (context, state) {
          final orderId = state.pathParameters['id']!;
          return OrderTrackingPage(orderId: orderId);
        },
      ),
      GoRoute(
        path: '/profile',
        builder: (context, state) => const HomeShell(initialIndex: 3),
      ),
      GoRoute(
        path: '/profile/edit',
        builder: (context, state) => const EditProfilePage(),
      ),
    ],
  );
  ref.onDispose(router.dispose);
  return router;
});

class GoRouterRefreshStream extends ChangeNotifier {
  GoRouterRefreshStream(Stream<dynamic> stream) {
    _subscription = stream.asBroadcastStream().listen((event) {
      notifyListeners();
    });
  }

  late final StreamSubscription<dynamic> _subscription;

  @override
  void dispose() {
    _subscription.cancel();
    super.dispose();
  }
}
