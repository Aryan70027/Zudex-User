import 'dart:async';

import 'package:firebase_core/firebase_core.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import 'core/services/notification_service.dart';
import 'core/theme/app_theme.dart';
import 'firebase_options.dart';
import 'routes/app_router.dart';

@pragma('vm:entry-point')
Future<void> _firebaseMessagingBackgroundHandler(RemoteMessage message) async {
	if (Firebase.apps.isEmpty) {
		final options = await loadFirebaseOptions();
		if (options != null) {
			await Firebase.initializeApp(options: options);
		}
	}
}

Future<void> main() async {
	runZonedGuarded(
		() {
			// Keep binding initialization and runApp in the same zone.
			WidgetsFlutterBinding.ensureInitialized();
			FlutterError.onError = (FlutterErrorDetails details) {
				debugPrint('ZUDEX_DEBUG FlutterError: ${details.exceptionAsString()}');
				if (details.stack != null) {
					debugPrint('ZUDEX_DEBUG FlutterError stack: ${details.stack}');
				}
				FlutterError.presentError(details);
			};
			ErrorWidget.builder = (FlutterErrorDetails details) {
				debugPrint('ZUDEX_DEBUG ErrorWidget.builder: ${details.exceptionAsString()}');
				return Material(
					color: Colors.white,
					child: Center(
						child: Padding(
							padding: const EdgeInsets.all(16),
							child: const Text(
								'Something went wrong. Please restart the app.',
								textAlign: TextAlign.center,
								style: TextStyle(color: Colors.red),
							),
						),
					),
				);
			};
			runApp(
				const ProviderScope(
					child: _BootstrapGate(),
				),
			);
		},
		(error, stackTrace) {
			debugPrint('ZUDEX_DEBUG runZonedGuarded error: $error');
			debugPrint('ZUDEX_DEBUG runZonedGuarded stack: $stackTrace');
			FlutterError.reportError(FlutterErrorDetails(exception: error, stack: stackTrace));
		},
	);
}

class _BootstrapGate extends StatefulWidget {
	const _BootstrapGate();

	@override
	State<_BootstrapGate> createState() => _BootstrapGateState();
}

class _BootstrapGateState extends State<_BootstrapGate> {
	late Future<void> _initFuture;
	static Future<void>? _firebaseInitInFlight;

	@override
	void initState() {
		super.initState();
		_initFuture = _bootstrap();
	}

	Future<void> _bootstrap() async {
		const int maxWebAttempts = 8;
		final int maxAttempts = kIsWeb ? maxWebAttempts : 3;

		Object? lastError;
		StackTrace? lastStack;

		for (var attempt = 1; attempt <= maxAttempts; attempt++) {
			try {
				final firebaseOptions = await loadFirebaseOptions();
				if (!firebaseConfigured || firebaseOptions == null) {
					throw StateError('Firebase is not configured. Add valid options in firebase_options.dart.');
				}

				await _ensureFirebaseInitialized(firebaseOptions);
				FirebaseMessaging.onBackgroundMessage(_firebaseMessagingBackgroundHandler);
				try {
					await NotificationService().initialise();
				} catch (error, stackTrace) {
					debugPrint('ZUDEX_DEBUG notification init skipped: $error');
					debugPrint('ZUDEX_DEBUG notification init stack: $stackTrace');
				}
				return;
			} catch (error, stackTrace) {
				lastError = error;
				lastStack = stackTrace;
				debugPrint('ZUDEX_DEBUG bootstrap error (attempt $attempt/$maxAttempts): $error');
				debugPrint('ZUDEX_DEBUG bootstrap stack: $stackTrace');
				if (attempt < maxAttempts) {
					await Future<void>.delayed(Duration(seconds: kIsWeb ? 2 : 1));
				}
			}
		}

		if (lastError != null && lastStack != null) {
			Error.throwWithStackTrace(lastError, lastStack);
		}
		throw StateError('Unknown startup failure');
	}

	Future<void> _ensureFirebaseInitialized(FirebaseOptions firebaseOptions) async {
		if (Firebase.apps.isNotEmpty) {
			return;
		}

		final inFlight = _firebaseInitInFlight;
		if (inFlight != null) {
			await inFlight;
			return;
		}

		final initFuture = _initializeFirebase(firebaseOptions);
		_firebaseInitInFlight = initFuture;
		try {
			await initFuture;
		} finally {
			if (identical(_firebaseInitInFlight, initFuture)) {
				_firebaseInitInFlight = null;
			}
		}
	}

	Future<void> _initializeFirebase(FirebaseOptions firebaseOptions) async {
		const maxAttempts = 3;
		for (var attempt = 1; attempt <= maxAttempts; attempt++) {
			try {
				// iPhone web can be slower to complete Firebase bootstrap on first load.
				await Firebase.initializeApp(options: firebaseOptions).timeout(const Duration(seconds: 35));
				return;
			} on TimeoutException {
				if (Firebase.apps.isNotEmpty) {
					return;
				}
				if (attempt == maxAttempts) {
					rethrow;
				}
				await Future<void>.delayed(Duration(milliseconds: 600 * attempt));
			} on FirebaseException catch (error) {
				if (error.code == 'duplicate-app') {
					Firebase.app();
					return;
				}
				if (attempt == maxAttempts) {
					rethrow;
				}
				await Future<void>.delayed(Duration(milliseconds: 600 * attempt));
			} catch (_) {
				if (Firebase.apps.isNotEmpty) {
					return;
				}
				if (attempt == maxAttempts) {
					rethrow;
				}
				await Future<void>.delayed(Duration(milliseconds: 600 * attempt));
			}
		}
	}

	@override
	Widget build(BuildContext context) {
		return FutureBuilder<void>(
			future: _initFuture,
			builder: (context, snapshot) {
				if (snapshot.connectionState == ConnectionState.done && !snapshot.hasError) {
					return const ZudexApp();
				}

				if (snapshot.hasError) {
					return MaterialApp(
						debugShowCheckedModeBanner: false,
						home: Scaffold(
							backgroundColor: Colors.white,
							body: Center(
								child: Padding(
									padding: const EdgeInsets.all(24),
									child: Column(
										mainAxisSize: MainAxisSize.min,
										children: [
											Image.asset('assets/logo.png', width: 96, height: 96),
											const SizedBox(height: 16),
											const Text('App startup failed. Please retry.'),
											const SizedBox(height: 8),
											Text(
												snapshot.error.toString(),
												textAlign: TextAlign.center,
												style: const TextStyle(fontSize: 12, color: Colors.black54),
											),
											const SizedBox(height: 16),
											ElevatedButton(
												onPressed: () {
													setState(() {
														_initFuture = _bootstrap();
													});
												},
												child: const Text('Retry'),
											),
										],
									),
								),
							),
						),
					);
				}

				return const MaterialApp(
					debugShowCheckedModeBanner: false,
					home: Scaffold(
						backgroundColor: Colors.white,
						body: Center(
							child: Column(
								mainAxisSize: MainAxisSize.min,
								children: [
									SizedBox(
										width: 110,
										height: 110,
										child: Image(image: AssetImage('assets/logo.png')),
									),
									SizedBox(height: 16),
									CircularProgressIndicator(),
								],
							),
						),
					),
				);
			},
		);
	}
}

class ZudexApp extends ConsumerWidget {
	const ZudexApp({super.key});

	@override
	Widget build(BuildContext context, WidgetRef ref) {
		final router = ref.watch(appRouterProvider);
		if (kDebugMode) {
			debugPrint('ZUDEX_DEBUG ZudexApp build router=${router.hashCode}');
		}
		return MaterialApp.router(
			title: 'Zudex',
			theme: AppTheme.lightTheme,
			routerConfig: router,
			debugShowCheckedModeBanner: false,
			localizationsDelegates: const [
				GlobalMaterialLocalizations.delegate,
				GlobalWidgetsLocalizations.delegate,
				GlobalCupertinoLocalizations.delegate,
			],
			supportedLocales: const [Locale('en')],
		);
	}
}
