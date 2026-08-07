// Enables editing of profile basics and saved addresses.
import 'dart:async';
import 'dart:convert';

import 'package:cloud_firestore/cloud_firestore.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';
import 'package:google_maps_flutter/google_maps_flutter.dart';
import 'package:image_picker/image_picker.dart';
import '../../core/models/user.dart';
import '../../core/services/location_service.dart';
import '../../core/services/places_service.dart';
import '../../core/theme/app_theme.dart';
import '../../providers/city_provider.dart';
import '../../providers/providers.dart';
import '../../utils/territory_validation.dart';

ImageProvider _editProfileImageProvider(String? url) {
  if (url == null || url.trim().isEmpty) {
    return const AssetImage('assets/logo.png');
  }
  if (url.startsWith('data:image/')) {
    try {
      final base64Part = url.split(',').last;
      final bytes = base64Decode(base64Part);
      return MemoryImage(Uint8List.fromList(bytes));
    } catch (_) {
      return const AssetImage('assets/logo.png');
    }
  }
  return NetworkImage(_normalizeImageUrl(url));
}

String _normalizeImageUrl(String raw) {
  final value = raw.trim();
  if (value.startsWith('gs://')) {
    final withoutScheme = value.substring(5);
    final slashIndex = withoutScheme.indexOf('/');
    if (slashIndex > 0 && slashIndex < withoutScheme.length - 1) {
      final bucket = withoutScheme.substring(0, slashIndex);
      final objectPath = withoutScheme.substring(slashIndex + 1);
      return 'https://firebasestorage.googleapis.com/v0/b/$bucket/o/${Uri.encodeComponent(objectPath)}?alt=media';
    }
  }
  if (value.startsWith('http://')) {
    return value.replaceFirst('http://', 'https://');
  }
  return value;
}

class EditProfilePage extends ConsumerStatefulWidget {
  const EditProfilePage({super.key});

  @override
  ConsumerState<EditProfilePage> createState() => _EditProfilePageState();
}

class _EditProfilePageState extends ConsumerState<EditProfilePage> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  final List<_EditableAddress> _addresses = [];
  String _initialName = '';
  String? _initialAvatarUrl;
  List<String> _initialAddresses = const <String>[];
  String? _avatarUrl;
  Uint8List? _avatarBytes;
  bool _saving = false;
  bool _resolvingAddress = false;
  bool _initialized = false;
  bool _allowPopWithoutPrompt = false;

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController();
  }

  void _initializeFromUser(AppUser? user) {
    if (_initialized || user == null) return;
    _initialized = true;

    _nameController.text = user.displayName;
    _avatarUrl = user.photoUrl;
    _initialName = user.displayName.trim();
    _initialAvatarUrl = user.photoUrl;

    _addresses.clear();
    final addresses = user.addresses;
    for (final raw in addresses) {
      _addresses.add(_EditableAddress.fromStorage(raw));
    }
    _initialAddresses = _addresses.map((e) => e.toStorage()).toList();

    if (mounted) {
      setState(() {});
    }
  }

  @override
  void dispose() {
    _nameController.dispose();
    super.dispose();
  }

  Future<void> _pickImage() async {
    final picker = ImagePicker();
    final file = await picker.pickImage(source: ImageSource.gallery, maxWidth: 600);
    if (file != null) {
      _avatarBytes = await file.readAsBytes();
      setState(() {
        _avatarUrl = null;
      });
    }
  }

  Future<void> _saveProfile() async {
    if (!_formKey.currentState!.validate()) {
      return;
    }
    setState(() => _saving = true);
    final auth = ref.read(authServiceProvider);
    final storage = ref.read(storageServiceProvider);
    String? uploadedUrl = _avatarUrl;
    if (_avatarBytes != null) {
      uploadedUrl = await storage.uploadProfileImage(_avatarBytes!);
    }
    final addresses = _addresses.map((e) => e.toStorage()).toList();
    await auth.updateProfile(
      displayName: _nameController.text.trim(),
      addresses: addresses,
      photoUrl: uploadedUrl,
    );
    _allowPopWithoutPrompt = true;
    if (!mounted) return;
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(content: Text('Profile updated successfully.')),
    );
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      router.go('/profile');
    }
  }

  bool get _hasUnsavedChanges {
    if (!_initialized) return false;
    final currentName = _nameController.text.trim();
    final currentAddresses = _addresses.map((e) => e.toStorage()).toList();
    final avatarChanged = _avatarBytes != null || (_avatarUrl ?? '') != (_initialAvatarUrl ?? '');

    if (currentName != _initialName) return true;
    if (avatarChanged) return true;
    if (!_sameStringList(currentAddresses, _initialAddresses)) return true;
    return false;
  }

  bool _sameStringList(List<String> a, List<String> b) {
    if (a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  Future<bool> _confirmDiscardIfNeeded() async {
    if (_allowPopWithoutPrompt || !_hasUnsavedChanges) {
      return true;
    }

    final discard = await showDialog<bool>(
      context: context,
      builder: (dialogContext) {
        return AlertDialog(
          title: const Text('Unsaved changes'),
          content: const Text('Make sure you saved your changes. Do you want to discard them?'),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(dialogContext).pop(false),
              child: const Text('Keep editing'),
            ),
            FilledButton(
              onPressed: () => Navigator.of(dialogContext).pop(true),
              child: const Text('Discard'),
            ),
          ],
        );
      },
    );

    return discard == true;
  }

  Future<void> _onBackPressed() async {
    final shouldPop = await _confirmDiscardIfNeeded();
    if (!mounted || !shouldPop) return;
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
    } else {
      router.go('/profile');
    }
  }

  Future<void> _handleSystemBack() async {
    final shouldPop = await _confirmDiscardIfNeeded();
    if (!mounted || !shouldPop) {
      return;
    }
    final router = GoRouter.of(context);
    if (router.canPop()) {
      router.pop();
      return;
    }
    router.go('/profile');
  }

  bool _hasMapsApiKey() => LocationService.googleMapsApiKey.trim().isNotEmpty;

  Future<void> _openAddAddressOptions() async {
    if (!_hasMapsApiKey()) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Google Maps API key is missing.')),
      );
      return;
    }

    final selectedOption = await showModalBottomSheet<String>(
      context: context,
      backgroundColor: Colors.transparent,
      builder: (context) => Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 16),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Container(
                  width: 40,
                  height: 4,
                  decoration: BoxDecoration(
                    color: AppColors.border,
                    borderRadius: BorderRadius.circular(100),
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Add address',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 12),
                _OptionTile(
                  icon: Icons.my_location_rounded,
                  title: 'Use my current location',
                  subtitle: 'Auto-detect and validate under selected city',
                  onTap: () => Navigator.of(context).pop('current'),
                ),
                const SizedBox(height: 8),
                _OptionTile(
                  icon: Icons.map_rounded,
                  title: 'Pin on map',
                  subtitle: 'Choose exact map point and validate serviceability',
                  onTap: () => Navigator.of(context).pop('map'),
                ),
                const SizedBox(height: 8),
                _OptionTile(
                  icon: Icons.search_rounded,
                  title: 'Search address',
                  subtitle: 'Type to search for an address or landmark',
                  onTap: () => Navigator.of(context).pop('search'),
                ),
              ],
            ),
          ),
        ),
      ),
    );

    if (!mounted || selectedOption == null) return;
    if (selectedOption == 'current') {
      await _addFromCurrentLocation();
      return;
    }
    if (selectedOption == 'search') {
      await _addFromSearch();
      return;
    }
    await _addFromMapPin();
  }

  Future<void> _addFromCurrentLocation() async {
    final locationService = ref.read(locationServiceProvider);
    try {
      setState(() => _resolvingAddress = true);
      final position = await locationService.getCurrentPosition();
      await _resolveAndCollectAddress(position, source: 'current_location');
    } catch (e) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('Unable to fetch current location: $e')),
      );
    } finally {
      if (mounted) {
        setState(() => _resolvingAddress = false);
      }
    }
  }

  Future<void> _addFromSearch() async {
    final placesService = PlacesService();
    final picked = await showModalBottomSheet<LatLng>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddressSearchSheet(placesService: placesService),
    );

    if (!mounted || picked == null) return;
    try {
      setState(() => _resolvingAddress = true);
      await _resolveAndCollectAddress(picked, source: 'search');
    } finally {
      if (mounted) {
        setState(() => _resolvingAddress = false);
      }
    }
  }

  Future<void> _addFromMapPin() async {
    final locationService = ref.read(locationServiceProvider);
    LatLng initial = const LatLng(12.9716, 77.5946);

    try {
      initial = await locationService.getCurrentPosition();
    } catch (_) {
      // Fallback to default center if live location is unavailable.
    }

    if (!mounted) return;

    final picked = await showModalBottomSheet<LatLng>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _MapPinPickerSheet(initialCenter: initial),
    );

    if (!mounted || picked == null) return;
    try {
      setState(() => _resolvingAddress = true);
      await _resolveAndCollectAddress(picked, source: 'map_pin');
    } finally {
      if (mounted) {
        setState(() => _resolvingAddress = false);
      }
    }
  }

  Future<void> _resolveAndCollectAddress(LatLng point, {required String source}) async {
    final cityState = ref.read(cityProvider);
    final selectedCityId = cityState.cityId;

    if (selectedCityId == null || selectedCityId.trim().isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(content: Text('Select a city on Home before adding an address.')),
      );
      return;
    }

    final cityDoc = await FirebaseFirestore.instance.collection('cities').doc(selectedCityId).get();
    final validation = validateTerritoryInCityDoc(
      cityId: selectedCityId,
      cityData: cityDoc.data(),
      lat: point.latitude,
      lng: point.longitude,
    );

    if (!validation.serviceable) {
      if (!mounted) return;
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            'This location is outside serviceable area for ${cityState.cityName ?? 'selected city'}.',
          ),
        ),
      );
      return;
    }

    final locationService = ref.read(locationServiceProvider);
    final detailedAddress = await locationService.getDetailedAddressFromCoordinates(point);

    if (!mounted) return;
    final result = await showModalBottomSheet<_EditableAddress>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.transparent,
      builder: (_) => _AddressDetailsSheet(
        initialAddress: detailedAddress,
        cityName: validation.cityName ?? cityState.cityName ?? 'Selected City',
        latitude: point.latitude,
        longitude: point.longitude,
        source: source,
      ),
    );

    if (result == null || !mounted) return;
    setState(() {
      _addresses.add(result.copyWith(
        cityId: validation.cityId,
        cityName: validation.cityName,
        polygonId: validation.polygonId,
        polygonName: validation.polygonName,
      ));
    });
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final user = ref.watch(currentUserProvider);
    
    // Initialize controllers when user data is available
    _initializeFromUser(user);

    return PopScope(
      canPop: false,
      onPopInvokedWithResult: (didPop, result) async {
        if (didPop) return;
        await _handleSystemBack();
      },
      child: Scaffold(
        appBar: AppBar(
          title: const Text('Edit profile'),
          leading: IconButton(
            icon: const Icon(Icons.arrow_back_ios_new_rounded),
            onPressed: _onBackPressed,
          ),
        ),
        body: Form(
          key: _formKey,
          child: ListView(
          padding: const EdgeInsets.all(20),
          children: [
            Container(
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(18),
                border: Border.all(color: AppColors.border),
              ),
              child: Center(
                child: Stack(
                  children: [
                    CircleAvatar(
                      radius: 50,
                      backgroundColor: AppColors.surface,
                      backgroundImage: _avatarBytes != null
                          ? MemoryImage(_avatarBytes!)
                          : _avatarUrl != null
                              ? _editProfileImageProvider(_avatarUrl)
                              : const AssetImage('assets/logo.png'),
                    ),
                    Positioned(
                      bottom: 0,
                      right: 0,
                      child: Material(
                        color: AppColors.primaryDark,
                        shape: const CircleBorder(),
                        child: InkWell(
                          customBorder: const CircleBorder(),
                          onTap: _pickImage,
                          child: const Padding(
                            padding: EdgeInsets.all(8),
                            child: Icon(Icons.camera_alt, color: Colors.white, size: 18),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Basic info', style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700)),
                  const SizedBox(height: 12),
                  TextFormField(
                    controller: _nameController,
                    decoration: const InputDecoration(labelText: 'Full name'),
                    validator: (value) => value == null || value.trim().length < 3 ? 'Please enter your name' : null,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 24),
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: Colors.white,
                borderRadius: BorderRadius.circular(16),
                border: Border.all(color: AppColors.border),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          'Addresses',
                          style: theme.textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                        ),
                      ),
                      TextButton.icon(
                        onPressed: _resolvingAddress ? null : _openAddAddressOptions,
                        icon: const Icon(Icons.add_location_alt_rounded),
                        label: const Text('Add'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  if (_resolvingAddress)
                    const Padding(
                      padding: EdgeInsets.only(bottom: 12),
                      child: LinearProgressIndicator(minHeight: 3),
                    ),
                  if (_addresses.isEmpty)
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: AppColors.primary.withAlpha((0.06 * 255).round()),
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.primary.withAlpha((0.18 * 255).round())),
                      ),
                      child: Text(
                        'No address added yet. Tap Add and choose current location or map pin.',
                        style: theme.textTheme.bodySmall,
                      ),
                    ),
                  ..._addresses.asMap().entries.map((entry) {
                    final index = entry.key;
                    final address = entry.value;
                    return Container(
                      margin: const EdgeInsets.only(bottom: 10),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                        border: Border.all(color: AppColors.border),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: AppColors.primary.withAlpha((0.14 * 255).round()),
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              address.typeLabel,
                              style: theme.textTheme.bodySmall?.copyWith(
                                color: AppColors.primaryDark,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  address.addressLine,
                                  style: theme.textTheme.bodyMedium?.copyWith(
                                    color: AppColors.textPrimary,
                                    fontWeight: FontWeight.w700,
                                  ),
                                ),
                                if (address.details.trim().isNotEmpty) ...[
                                  const SizedBox(height: 3),
                                  Text(
                                    address.details,
                                    style: theme.textTheme.bodySmall,
                                  ),
                                ],
                                const SizedBox(height: 4),
                                Text(
                                  'Validated in ${address.cityName ?? 'selected city'}',
                                  style: theme.textTheme.bodySmall?.copyWith(
                                    color: AppColors.primaryDark,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          IconButton(
                            onPressed: () {
                              setState(() {
                                _addresses.removeAt(index);
                              });
                            },
                            icon: const Icon(Icons.delete_outline_rounded),
                          ),
                        ],
                      ),
                    );
                  }),
                ],
              ),
            ),
          ],
          ),
        ),
        bottomNavigationBar: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
          child: FilledButton(
            style: FilledButton.styleFrom(
              backgroundColor: AppColors.primaryDark,
              padding: const EdgeInsets.symmetric(vertical: 14),
              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
            ),
            onPressed: _saving ? null : _saveProfile,
            child: _saving
                ? const SizedBox(
                    height: 20,
                    width: 20,
                    child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                  )
                : const Text('Save changes', style: TextStyle(color: Colors.white)),
          ),
        ),
      ),
    );
  }
}

class _OptionTile extends StatelessWidget {
  const _OptionTile({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.onTap,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    return Material(
      color: Colors.transparent,
      child: InkWell(
        borderRadius: BorderRadius.circular(14),
        onTap: onTap,
        child: Ink(
          padding: const EdgeInsets.all(12),
          decoration: BoxDecoration(
            borderRadius: BorderRadius.circular(14),
            border: Border.all(color: AppColors.border),
          ),
          child: Row(
            children: [
              Container(
                width: 40,
                height: 40,
                decoration: BoxDecoration(
                  color: AppColors.primary.withAlpha((0.14 * 255).round()),
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(icon, color: AppColors.primaryDark),
              ),
              const SizedBox(width: 10),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      title,
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                    ),
                    const SizedBox(height: 2),
                    Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
                  ],
                ),
              ),
              const Icon(Icons.chevron_right_rounded),
            ],
          ),
        ),
      ),
    );
  }
}

class _MapPinPickerSheet extends StatefulWidget {
  const _MapPinPickerSheet({required this.initialCenter});

  final LatLng initialCenter;

  @override
  State<_MapPinPickerSheet> createState() => _MapPinPickerSheetState();
}

class _MapPinPickerSheetState extends State<_MapPinPickerSheet> {
  LatLng? _selected;
  GoogleMapController? _mapController;
  final TextEditingController _searchController = TextEditingController();
  String? _searchFeedback;
  bool _searching = false;
  bool _mapReady = false;
  bool _pinSelectionAnimated = false;

  @override
  void initState() {
    super.initState();
  }

  @override
  void dispose() {
    _mapController?.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _searchAndMoveToLocation() async {
    final query = _searchController.text.trim();
    if (query.isEmpty) {
      setState(() {
        _searchFeedback = 'Type an address or landmark first.';
      });
      return;
    }

    setState(() {
      _searching = true;
      _searchFeedback = null;
    });

    try {
      final point = await LocationService().geocodeAddress(query);
      if (!mounted) return;
      if (point == null) {
        setState(() {
          _searchFeedback = 'No location found for this search.';
        });
        return;
      }

      setState(() {
        _selected = point;
        _pinSelectionAnimated = true;
        _searchFeedback = 'Location found. Pin updated.';
      });
      await _mapController?.animateCamera(CameraUpdate.newLatLngZoom(point, 17));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _searchFeedback = 'Unable to search now. Try a more specific address.';
      });
    } finally {
      if (mounted) {
        setState(() {
          _searching = false;
        });
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    return FractionallySizedBox(
      heightFactor: 0.86,
      child: Container(
        decoration: const BoxDecoration(
          color: Colors.white,
          borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
        ),
        child: Column(
          children: [
            const SizedBox(height: 10),
            Container(
              width: 40,
              height: 4,
              decoration: BoxDecoration(
                color: AppColors.border,
                borderRadius: BorderRadius.circular(100),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 10, 14, 8),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Pin your address',
                      style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w800),
                    ),
                  ),
                ],
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Align(
                alignment: Alignment.centerLeft,
                child: AnimatedSwitcher(
                  duration: const Duration(milliseconds: 220),
                  child: Row(
                    key: ValueKey(_selected != null),
                    children: [
                      Icon(
                        _selected == null ? Icons.touch_app_rounded : Icons.check_circle_rounded,
                        size: 16,
                        color: _selected == null ? AppColors.textSecondary : AppColors.primaryDark,
                      ),
                      const SizedBox(width: 6),
                      Expanded(
                        child: Text(
                          _selected == null
                              ? 'Tap anywhere on map to drop a pin.'
                              : 'Pin selected. Tap "Use this pin" to continue.',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: AppColors.textSecondary,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
              child: Row(
                children: [
                  Expanded(
                    child: TextField(
                      controller: _searchController,
                      textInputAction: TextInputAction.search,
                      onSubmitted: (_) => _searchAndMoveToLocation(),
                      decoration: InputDecoration(
                        hintText: 'Search location or landmark',
                        prefixIcon: const Icon(Icons.search_rounded),
                        isDense: true,
                        border: OutlineInputBorder(
                          borderRadius: BorderRadius.circular(12),
                        ),
                      ),
                    ),
                  ),
                  const SizedBox(width: 8),
                  FilledButton(
                    onPressed: _searching ? null : _searchAndMoveToLocation,
                    style: FilledButton.styleFrom(
                      backgroundColor: AppColors.primaryDark,
                      foregroundColor: Colors.white,
                      minimumSize: const Size(48, 46),
                      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
                    ),
                    child: _searching
                        ? const SizedBox(
                            width: 16,
                            height: 16,
                            child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                          )
                        : const Icon(Icons.search_rounded),
                  ),
                ],
              ),
            ),
            if (_searchFeedback != null)
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                child: Text(
                  _searchFeedback!,
                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                        color: _searchFeedback!.startsWith('Location found')
                            ? AppColors.primaryDark
                            : Colors.red.shade700,
                        fontWeight: FontWeight.w600,
                      ),
                ),
              ),
            Expanded(
              child: ClipRRect(
                borderRadius: BorderRadius.circular(16),
                child: Stack(
                  children: [
                    GoogleMap(
                      initialCameraPosition: CameraPosition(target: widget.initialCenter, zoom: 16),
                      myLocationButtonEnabled: true,
                      myLocationEnabled: true,
                      zoomGesturesEnabled: true,
                      scrollGesturesEnabled: true,
                      rotateGesturesEnabled: true,
                      tiltGesturesEnabled: true,
                      gestureRecognizers: {
                        Factory<OneSequenceGestureRecognizer>(() => EagerGestureRecognizer()),
                      },
                      onMapCreated: (controller) {
                        _mapController = controller;
                        if (mounted) {
                          setState(() => _mapReady = true);
                        }
                      },
                      onTap: (point) {
                        setState(() {
                          _selected = point;
                          _pinSelectionAnimated = true;
                        });
                      },
                      markers: _selected == null
                          ? const <Marker>{}
                          : {
                              Marker(
                                markerId: const MarkerId('selected_pin'),
                                position: _selected!,
                              ),
                            },
                    ),
                    if (!_mapReady)
                      Positioned.fill(
                        child: Container(
                          color: Colors.white.withAlpha((0.88 * 255).round()),
                          child: Center(
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const CircularProgressIndicator(),
                                const SizedBox(height: 10),
                                Text(
                                  'Loading map...',
                                  style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                        fontWeight: FontWeight.w600,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    if (_selected != null)
                      Positioned(
                        top: 10,
                        right: 10,
                        child: AnimatedScale(
                          duration: const Duration(milliseconds: 220),
                          scale: _pinSelectionAnimated ? 1 : 0.92,
                          child: Container(
                            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(999),
                              border: Border.all(color: AppColors.primary.withAlpha((0.35 * 255).round())),
                            ),
                            child: Row(
                              children: [
                                const Icon(Icons.check_circle_rounded, size: 14, color: AppColors.primaryDark),
                                const SizedBox(width: 4),
                                Text(
                                  'Pin selected',
                                  style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                        color: AppColors.primaryDark,
                                        fontWeight: FontWeight.w700,
                                      ),
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ),
            SafeArea(
              top: false,
              minimum: const EdgeInsets.fromLTRB(14, 10, 14, 12),
              child: Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: (_selected == null || !_mapReady)
                      ? null
                      : () => Navigator.of(context).pop(_selected),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 220),
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(vertical: 13),
                    decoration: BoxDecoration(
                      color: (_selected == null || !_mapReady)
                          ? AppColors.border
                          : AppColors.primaryDark,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 180),
                      child: Row(
                        key: ValueKey(_selected != null),
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(
                            _selected == null ? Icons.gps_not_fixed_rounded : Icons.check_rounded,
                            size: 16,
                            color: (_selected == null || !_mapReady)
                                ? AppColors.textSecondary
                                : Colors.white,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            _selected == null ? 'Tap map to select pin' : 'Use this pin',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              color: (_selected == null || !_mapReady)
                                  ? AppColors.textSecondary
                                  : Colors.white,
                              fontWeight: FontWeight.w700,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _AddressDetailsSheet extends StatefulWidget {
  const _AddressDetailsSheet({
    required this.initialAddress,
    required this.cityName,
    required this.latitude,
    required this.longitude,
    required this.source,
  });

  final String initialAddress;
  final String cityName;
  final double latitude;
  final double longitude;
  final String source;

  @override
  State<_AddressDetailsSheet> createState() => _AddressDetailsSheetState();
}

class _AddressDetailsSheetState extends State<_AddressDetailsSheet> {
  late final TextEditingController _addressController;
  final TextEditingController _detailsController = TextEditingController();
  String _type = 'home';

  @override
  void initState() {
    super.initState();
    _addressController = TextEditingController(text: widget.initialAddress);
  }

  @override
  void dispose() {
    _addressController.dispose();
    _detailsController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: FractionallySizedBox(
        heightFactor: 0.86,
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: SafeArea(
            top: false,
            child: ListView(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 16),
              children: [
                Center(
                  child: Container(
                    width: 40,
                    height: 4,
                    decoration: BoxDecoration(
                      color: AppColors.border,
                      borderRadius: BorderRadius.circular(100),
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Text(
                  'Address details',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
                const SizedBox(height: 8),
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                  decoration: BoxDecoration(
                    color: AppColors.primary.withAlpha((0.08 * 255).round()),
                    borderRadius: BorderRadius.circular(12),
                    border: Border.all(color: AppColors.primary.withAlpha((0.18 * 255).round())),
                  ),
                  child: Text(
                    'Validated in ${widget.cityName}',
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(
                          color: AppColors.primaryDark,
                          fontWeight: FontWeight.w700,
                        ),
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _addressController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Address line',
                    hintText: 'House/Flat, Street, Area',
                  ),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: _detailsController,
                  maxLines: 2,
                  decoration: const InputDecoration(
                    labelText: 'Landmark or instructions',
                    hintText: 'Near metro station, floor no., gate no., etc.',
                  ),
                ),
                const SizedBox(height: 14),
                Text(
                  'Address type',
                  style: Theme.of(context).textTheme.titleMedium?.copyWith(fontWeight: FontWeight.w700),
                ),
                const SizedBox(height: 8),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    for (final type in const ['home', 'work', 'college', 'other'])
                      ChoiceChip(
                        label: Text(type[0].toUpperCase() + type.substring(1)),
                        selected: _type == type,
                        onSelected: (_) => setState(() => _type = type),
                      ),
                  ],
                ),
                const SizedBox(height: 20),
                FilledButton(
                  onPressed: () {
                    final address = _addressController.text.trim();
                    if (address.isEmpty) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Address line is required.')),
                      );
                      return;
                    }
                    Navigator.of(context).pop(
                      _EditableAddress(
                        type: _type,
                        addressLine: address,
                        details: _detailsController.text.trim(),
                        latitude: widget.latitude,
                        longitude: widget.longitude,
                        source: widget.source,
                      ),
                    );
                  },
                  child: const Text('Save address'),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _EditableAddress {
  const _EditableAddress({
    required this.type,
    required this.addressLine,
    required this.details,
    required this.latitude,
    required this.longitude,
    required this.source,
    this.cityId,
    this.cityName,
    this.polygonId,
    this.polygonName,
  });

  final String type;
  final String addressLine;
  final String details;
  final double latitude;
  final double longitude;
  final String source;
  final String? cityId;
  final String? cityName;
  final String? polygonId;
  final String? polygonName;

  String get typeLabel => type.isEmpty ? 'Other' : '${type[0].toUpperCase()}${type.substring(1)}';

  _EditableAddress copyWith({
    String? cityId,
    String? cityName,
    String? polygonId,
    String? polygonName,
  }) {
    return _EditableAddress(
      type: type,
      addressLine: addressLine,
      details: details,
      latitude: latitude,
      longitude: longitude,
      source: source,
      cityId: cityId ?? this.cityId,
      cityName: cityName ?? this.cityName,
      polygonId: polygonId ?? this.polygonId,
      polygonName: polygonName ?? this.polygonName,
    );
  }

  String toStorage() {
    return jsonEncode({
      'v': 1,
      'type': type,
      'addressLine': addressLine,
      'details': details,
      'lat': latitude,
      'lng': longitude,
      'source': source,
      'cityId': cityId,
      'cityName': cityName,
      'polygonId': polygonId,
      'polygonName': polygonName,
    });
  }

  factory _EditableAddress.fromStorage(String raw) {
    try {
      final decoded = jsonDecode(raw);
      if (decoded is Map<String, dynamic>) {
        return _EditableAddress(
          type: (decoded['type'] ?? 'other').toString(),
          addressLine: (decoded['addressLine'] ?? raw).toString(),
          details: (decoded['details'] ?? '').toString(),
          latitude: _toDouble(decoded['lat']) ?? 0,
          longitude: _toDouble(decoded['lng']) ?? 0,
          source: (decoded['source'] ?? 'legacy').toString(),
          cityId: decoded['cityId']?.toString(),
          cityName: decoded['cityName']?.toString(),
          polygonId: decoded['polygonId']?.toString(),
          polygonName: decoded['polygonName']?.toString(),
        );
      }
    } catch (_) {
      // Legacy format support for plain string addresses.
    }

    return _EditableAddress(
      type: 'other',
      addressLine: raw,
      details: '',
      latitude: 0,
      longitude: 0,
      source: 'legacy',
    );
  }
}

double? _toDouble(dynamic value) {
  if (value == null) return null;
  if (value is num) return value.toDouble();
  return double.tryParse(value.toString());
}

// ──────────────────────────────────────────────────────────
// Address text-search sheet (Google Places Autocomplete)
// ──────────────────────────────────────────────────────────
class _AddressSearchSheet extends StatefulWidget {
  const _AddressSearchSheet({required this.placesService});
  final PlacesService placesService;

  @override
  State<_AddressSearchSheet> createState() => _AddressSearchSheetState();
}

class _AddressSearchSheetState extends State<_AddressSearchSheet> {
  final TextEditingController _controller = TextEditingController();
  List<PlacePrediction> _predictions = const [];
  bool _loading = false;
  String? _error;
  Timer? _debounce;

  @override
  void dispose() {
    _debounce?.cancel();
    _controller.dispose();
    super.dispose();
  }

  void _onChanged(String value) {
    _debounce?.cancel();
    if (value.trim().isEmpty) {
      setState(() {
        _predictions = const [];
        _error = null;
      });
      return;
    }
    _debounce = Timer(const Duration(milliseconds: 350), () => _search(value.trim()));
  }

  Future<void> _search(String query) async {
    setState(() {
      _loading = true;
      _error = null;
    });
    try {
      final results = await widget.placesService.autocomplete(query);
      if (!mounted) return;
      setState(() {
        _predictions = results;
        _error = results.isEmpty ? 'No results found. Try a more specific address.' : null;
      });
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Search failed. Check your connection and try again.';
      });
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  Future<void> _onPredictionTap(PlacePrediction prediction) async {
    setState(() => _loading = true);
    try {
      final latLng = await widget.placesService.getPlaceLatLng(prediction.placeId);
      if (!mounted) return;
      if (latLng == null) {
        setState(() {
          _error = 'Could not resolve location. Try another result.';
          _loading = false;
        });
        return;
      }
      Navigator.of(context).pop(LatLng(latLng.lat, latLng.lng));
    } catch (_) {
      if (!mounted) return;
      setState(() {
        _error = 'Could not resolve location. Try another result.';
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final bottomInset = MediaQuery.of(context).viewInsets.bottom;
    return Padding(
      padding: EdgeInsets.only(bottom: bottomInset),
      child: FractionallySizedBox(
        heightFactor: 0.88,
        child: Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            borderRadius: BorderRadius.vertical(top: Radius.circular(22)),
          ),
          child: Column(
            children: [
              const SizedBox(height: 10),
              Container(
                width: 40,
                height: 4,
                decoration: BoxDecoration(
                  color: AppColors.border,
                  borderRadius: BorderRadius.circular(100),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(16, 14, 16, 8),
                child: Text(
                  'Search address',
                  style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w800),
                ),
              ),
              Padding(
                padding: const EdgeInsets.fromLTRB(14, 0, 14, 10),
                child: TextField(
                  controller: _controller,
                  autofocus: true,
                  textInputAction: TextInputAction.search,
                  onChanged: _onChanged,
                  decoration: InputDecoration(
                    hintText: 'Type area, street or landmark...',
                    prefixIcon: const Icon(Icons.search_rounded),
                    suffixIcon: _loading
                        ? const Padding(
                            padding: EdgeInsets.all(12),
                            child: SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            ),
                          )
                        : _controller.text.isNotEmpty
                            ? IconButton(
                                icon: const Icon(Icons.clear_rounded),
                                onPressed: () {
                                  _controller.clear();
                                  _onChanged('');
                                },
                              )
                            : null,
                    border: OutlineInputBorder(borderRadius: BorderRadius.circular(12)),
                    isDense: true,
                  ),
                ),
              ),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(14, 0, 14, 8),
                  child: Text(
                    _error!,
                    style: Theme.of(context).textTheme.bodySmall?.copyWith(color: Colors.red.shade700),
                  ),
                ),
              const Divider(height: 1),
              Expanded(
                child: _predictions.isEmpty
                    ? Center(
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(Icons.location_on_outlined, size: 48,
                                color: AppColors.textSecondary.withAlpha((0.4 * 255).round())),
                            const SizedBox(height: 10),
                            Text(
                              'Start typing to search for addresses',
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    color: AppColors.textSecondary,
                                  ),
                            ),
                          ],
                        ),
                      )
                    : ListView.separated(
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        itemCount: _predictions.length,
                        separatorBuilder: (_, __) => const Divider(height: 1, indent: 54),
                        itemBuilder: (context, index) {
                          final p = _predictions[index];
                          return ListTile(
                            leading: Container(
                              width: 36,
                              height: 36,
                              decoration: BoxDecoration(
                                color: AppColors.primary.withAlpha((0.12 * 255).round()),
                                shape: BoxShape.circle,
                              ),
                              child: const Icon(Icons.location_on_rounded,
                                  color: AppColors.primaryDark, size: 20),
                            ),
                            title: Text(
                              p.description,
                              maxLines: 2,
                              overflow: TextOverflow.ellipsis,
                              style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                    fontWeight: FontWeight.w600,
                                  ),
                            ),
                            onTap: () => _onPredictionTap(p),
                          );
                        },
                      ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
