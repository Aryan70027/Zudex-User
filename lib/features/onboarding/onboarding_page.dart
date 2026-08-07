
import 'dart:math';
import 'dart:async';
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/providers.dart';
import '../../providers/city_provider.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import '../../utils/territory_validation.dart';
import 'package:cloud_firestore/cloud_firestore.dart';

// Minimal City model for onboarding
class City {
  final String id;
  final String name;
  final String? state;
  City({required this.id, required this.name, this.state});
}

class OnboardingPage extends ConsumerStatefulWidget {
  const OnboardingPage({super.key});

  @override
  ConsumerState<OnboardingPage> createState() => _OnboardingPageState();
}

class _OnboardingPageState extends ConsumerState<OnboardingPage> with TickerProviderStateMixin {
  late final AnimationController _bikeController;
  late final AnimationController _fadeController;
  late final Animation<double> _fadeAnimation;

  bool _serviceable = true;
  String? _serviceabilityReason;
  bool _showCityList = false;
  bool _isLoadingCityList = false;
  List<City> _activeCities = [];
  String? _cityListError;
  LatLng? _debugLocation;
  Map<String, dynamic>? _debugResponse;
  String? _debugError;
  Timer? _startupGuardTimer;
  bool _resolvedStartup = false;

  @override
  void initState() {
    super.initState();

    _bikeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1200),
    )..repeat(reverse: true);

    _fadeController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 800),
    );
    _fadeAnimation = CurvedAnimation(
      parent: _fadeController,
      curve: Curves.easeOut,
    );

    _fadeController.forward();

    // Never keep users in an infinite loader before home/onboarding decision.
    _startupGuardTimer = Timer(const Duration(seconds: 15), () {
      if (!mounted || _resolvedStartup) return;
      _resolvedStartup = true;
      _onViewAvailableCities();
    });

    _validateTerritory();
  }

  Future<void> _validateTerritory() async {
    // 1. Get current GPS location
    final locationService = ref.read(locationServiceProvider);
    LatLng? loc;
    try {
      loc = await locationService.getCurrentPosition().timeout(const Duration(seconds: 15));
      if (!mounted) return;
      setState(() {
        _debugLocation = loc;
      });
    } catch (e) {
      if (!mounted) return;
      _resolvedStartup = true;
      _startupGuardTimer?.cancel();
      setState(() {
        _debugError = e.toString();
        _serviceabilityReason = 'Location permission unavailable. Please choose city manually.';
      });
      _onViewAvailableCities();
      return;
    }
    // 2. Fetch likely city from Firestore
    final snapshot = await FirebaseFirestore.instance
      .collection('cities')
      .where('isActive', isEqualTo: true)
      .get()
      .timeout(const Duration(seconds: 15));
    if (!mounted) return;
    final cities = snapshot.docs
      .map((d) => {
        'cityId': d.id,
        'cityName': (d.data()['cityName'] ?? '').toString(),
        'cityData': d.data(),
      })
      .where((c) => (c['cityName'] as String).trim().isNotEmpty)
      .toList();
    if (cities.isEmpty) {
      setState(() {
        _serviceable = false;
        _serviceabilityReason = 'No active cities found right now.';
      });
      return;
    }
    // Try validation for each city
    TerritoryValidationResult? result;
    for (final city in cities) {
      result = validateTerritoryInCityDoc(
        cityId: city['cityId'] as String,
        cityData: city['cityData'] as Map<String, dynamic>?,
        lat: loc.latitude,
        lng: loc.longitude,
      );
      if (result.serviceable) {
        ref.read(cityProvider.notifier).set(
          result.cityId ?? '',
          result.cityName ?? '',
        );
        _resolvedStartup = true;
        _startupGuardTimer?.cancel();
        setState(() {
          _serviceable = true;
          _serviceabilityReason = null;
        });
        Future.delayed(const Duration(milliseconds: 1200), () {
          context.go('/home');
        });
        return;
      }
    }
    // If not serviceable, show unavailable
    if (!mounted) return;
    setState(() {
      _serviceable = false;
      _serviceabilityReason = result?.reason ?? 'Not serviceable.';
    });
  }

  void _onViewAvailableCities() async {
    setState(() {
      _showCityList = true;
      _isLoadingCityList = true;
      _cityListError = null;
    });
    // Fetch active cities from Firestore
    try {
      final snapshot = await FirebaseFirestore.instance
        .collection('cities')
        .where('isActive', isEqualTo: true)
        .get()
        .timeout(const Duration(seconds: 15));
      final cities = snapshot.docs
        .map((d) => City(
          id: d.id,
          name: (d.data()['cityName'] ?? '').toString(),
          state: d.data()['state'],
        ))
        .where((c) => (c.name).trim().isNotEmpty)
        .toList();
      cities.sort((a, b) => a.name.compareTo(b.name));
      if (!mounted) return;
      setState(() {
        _activeCities = cities;
        _isLoadingCityList = false;
      });
    } catch (e) {
      if (!mounted) return;
      setState(() {
        _activeCities = [];
        _isLoadingCityList = false;
        _cityListError = 'Unable to load cities. Please retry.';
      });
    }
  }

  Widget _buildCityList(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      backgroundColor: Colors.white,
      appBar: AppBar(
        title: const Text('Available Cities'),
        backgroundColor: AppColors.primaryDark,
        foregroundColor: Colors.white,
      ),
      body: ListView(
        padding: const EdgeInsets.all(24),
        children: [
          if (_isLoadingCityList)
            const Padding(
              padding: EdgeInsets.only(top: 40),
              child: Center(child: CircularProgressIndicator()),
            ),
          if (_cityListError != null && !_isLoadingCityList)
            Padding(
              padding: const EdgeInsets.only(top: 28),
              child: Column(
                children: [
                  Text(_cityListError!, style: const TextStyle(color: Colors.red)),
                  const SizedBox(height: 12),
                  ElevatedButton(
                    onPressed: _onViewAvailableCities,
                    child: const Text('Retry'),
                  ),
                ],
              ),
            ),
          if (!_isLoadingCityList && _cityListError == null && _activeCities.isEmpty)
            const Padding(
              padding: EdgeInsets.only(top: 28),
              child: Center(child: Text('No active cities available right now.')),
            ),
          if (!_isLoadingCityList && _activeCities.isNotEmpty)
            ..._activeCities.map((city) {
              return Card(
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                child: ListTile(
                  title: Text(city.name, style: theme.textTheme.titleMedium),
                  subtitle: Text(city.state ?? '', style: theme.textTheme.bodySmall),
                  trailing: Icon(Icons.arrow_forward_ios_rounded, color: AppColors.primaryDark),
                  onTap: () {
                    final currentCityId = ref.read(cityProvider).cityId;
                    final cityChanged = currentCityId != null && currentCityId.isNotEmpty && currentCityId != city.id;
                    if (cityChanged) {
                      ref.read(cartProvider.notifier).clear();
                    }
                    ref.read(cityProvider.notifier).set(city.id, city.name);
                    context.go('/home');
                  },
                ),
              );
            }),
        ],
      ),
    );
  }

  @override
  void dispose() {
    _startupGuardTimer?.cancel();
    _bikeController.dispose();
    _fadeController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    if (_showCityList) {
      return _buildCityList(context);
    }
    // Unavailable screen with debug info
    if (!_serviceable) {
      return Scaffold(
        backgroundColor: Colors.white,
        body: SafeArea(
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Icon(Icons.location_off_rounded, size: 64, color: AppColors.primaryDark),
                  const SizedBox(height: 24),
                  Text('We are not available in your city yet',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.headlineMedium?.copyWith(color: AppColors.primaryDark, fontWeight: FontWeight.bold)),
                  const SizedBox(height: 12),
                  Text('Service is location based. You can browse available cities.',
                      textAlign: TextAlign.center,
                      style: theme.textTheme.bodyMedium),
                  const SizedBox(height: 16),
                  if (_serviceabilityReason != null)
                    Text('Reason: $_serviceabilityReason', style: theme.textTheme.bodySmall),
                  if (_debugLocation != null)
                    Text('Location: ${_debugLocation!.latitude}, ${_debugLocation!.longitude}', style: theme.textTheme.bodySmall),
                  if (_debugResponse != null)
                    Text('Backend Response: ${_debugResponse}', style: theme.textTheme.bodySmall),
                  if (_debugError != null)
                    Text('Error: $_debugError', style: TextStyle(color: Colors.red)),
                  const SizedBox(height: 32),
                  ElevatedButton(
                    onPressed: _onViewAvailableCities,
                    style: ElevatedButton.styleFrom(
                      backgroundColor: AppColors.primaryDark,
                      foregroundColor: Colors.white,
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
                    ),
                    child: const Text('Choose City Manually'),
                  ),
                ],
              ),
            ),
          ),
        ),
      );
    }
    // Available screen
    return Scaffold(
      backgroundColor: Colors.white,
      body: SafeArea(
        child: FadeTransition(
          opacity: _fadeAnimation,
          child: Center(
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 32),
              child: Column(
                mainAxisAlignment: MainAxisAlignment.center,
                children: [
                  Stack(
                    alignment: Alignment.center,
                    children: [
                      SizedBox(
                        height: 160,
                        width: 160,
                        child: Stack(
                          children: [
                            _buildPositionedStoreIcon(0),
                            _buildPositionedStoreIcon(1),
                            _buildPositionedStoreIcon(2),
                            _buildPositionedStoreIcon(3),
                          ],
                        ),
                      ),
                      AnimatedBuilder(
                        animation: _bikeController,
                        builder: (context, child) {
                          return Transform.translate(
                            offset: Offset(0, -10 * _bikeController.value),
                            child: Container(
                              padding: const EdgeInsets.all(20),
                              decoration: BoxDecoration(
                                color: AppColors.primaryDark,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: AppColors.primary.withAlpha((0.4 * 255).round()),
                                    blurRadius: 20,
                                    offset: const Offset(0, 8),
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.pedal_bike_rounded,
                                color: Colors.white,
                                size: 48,
                              ),
                            ),
                          );
                        },
                      ),
                    ],
                  ),
                  const SizedBox(height: 48),
                  Text(
                    'Zudex',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.headlineLarge?.copyWith(
                      color: AppColors.primaryDark,
                      fontWeight: FontWeight.w900,
                      fontSize: 48,
                      letterSpacing: 1.2,
                    ),
                  ),
                  const SizedBox(height: 12),
                  Text(
                    'Built For your City',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.titleLarge?.copyWith(
                      fontSize: 20,
                      fontWeight: FontWeight.w600,
                      color: AppColors.textSecondary,
                    ),
                  ),
                  const SizedBox(height: 8),
                  Text(
                    'Finding nearby stores...',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(
                      color: AppColors.textSecondary.withAlpha((0.7 * 255).round()),
                    ),
                  ),
                  const SizedBox(height: 32),
                  SizedBox(
                    width: 200,
                    child: LinearProgressIndicator(
                      backgroundColor: AppColors.border,
                      valueColor: AlwaysStoppedAnimation<Color>(AppColors.primary),
                    ),
                  ),
                  const SizedBox(height: 18),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildPositionedStoreIcon(int index) {
    final angles = [0.0, 1.57, 3.14, 4.71];
    final angle = angles[index];
    final radius = 65.0;

    return AnimatedBuilder(
      animation: _bikeController,
      builder: (context, child) {
        final scale = 0.85 + (0.15 * _bikeController.value);
        final opacity = 0.5 + (0.5 * _bikeController.value);

        return Positioned(
          left: 80 + radius * cos(angle + _bikeController.value * 0.6) - 22,
          top: 80 + radius * sin(angle + _bikeController.value * 0.6) - 22,
          child: Opacity(
            opacity: opacity,
            child: Transform.scale(
              scale: scale,
              child: Container(
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: Colors.white,
                  shape: BoxShape.circle,
                  border: Border.all(color: AppColors.border, width: 2.5),
                  boxShadow: [
                    BoxShadow(
                      color: AppColors.primary.withAlpha((0.15 * 255).round()),
                      blurRadius: 8,
                      offset: const Offset(0, 2),
                    ),
                  ],
                ),
                child: const Icon(
                  Icons.storefront_rounded,
                  color: AppColors.primary,
                  size: 22,
                ),
              ),
            ),
          ),
        );
      },
    );
  }

  // Removed duplicate _onViewAvailableCities
// Ensure City type is imported
}
