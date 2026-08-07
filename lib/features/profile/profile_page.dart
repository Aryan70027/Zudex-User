// Shows user metadata, quick actions, and entry to profile management.
import 'dart:convert';
import 'dart:typed_data';

import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../core/theme/app_theme.dart';
import '../../providers/providers.dart';

ImageProvider _profileImageProvider(String? url) {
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

class ProfilePage extends ConsumerWidget {
  const ProfilePage({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final authState = ref.watch(authStateProvider);
    final authService = ref.watch(authServiceProvider);
    final user = authState.valueOrNull ?? authService.currentUser;

    debugPrint(
      'ZUDEX_DEBUG Profile build isLoading=${authState.isLoading} hasStreamUser=${authState.valueOrNull != null} hasCurrentUser=${authService.currentUser != null}',
    );

    if (authState.isLoading && user == null) {
      debugPrint('ZUDEX_DEBUG Profile -> loading view');
      return const _ProfileLoadingView();
    }

    if (user == null) {
      debugPrint('ZUDEX_DEBUG Profile -> missing view');
      return _ProfileMissingView(
        onRetry: () => ref.invalidate(authStateProvider),
        onLogin: () => context.go('/auth/phone'),
      );
    }

    debugPrint('ZUDEX_DEBUG Profile -> main view user=${user.id} addresses=${user.addresses.length}');

    final parsedAddresses = user.addresses.map(_readableAddress).where((e) => e.isNotEmpty).toList();
    final addressCount = parsedAddresses.length;
    final addressText = parsedAddresses.isNotEmpty ? parsedAddresses.join('\n') : 'No address added yet';

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Profile'),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                gradient: const LinearGradient(
                  begin: Alignment.topLeft,
                  end: Alignment.bottomRight,
                  colors: [AppColors.primaryDark, AppColors.primary],
                ),
                borderRadius: BorderRadius.circular(20),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 30,
                    backgroundColor: Colors.white,
                    backgroundImage: _profileImageProvider(user.photoUrl),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          user.displayName.isNotEmpty ? user.displayName : 'Zudex Member',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: Theme.of(context).textTheme.titleLarge?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w800,
                              ),
                        ),
                        const SizedBox(height: 4),
                        Text(
                          user.phoneNumber.isNotEmpty ? user.phoneNumber : 'No phone number',
                          style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w600,
                              ),
                        ),
                        const SizedBox(height: 8),
                        Text(
                          '$addressCount saved addresses',
                          style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                color: Colors.white,
                                fontWeight: FontWeight.w700,
                              ),
                        ),
                      ],
                    ),
                  ),
                  Material(
                    color: Colors.transparent,
                    child: InkWell(
                      borderRadius: BorderRadius.circular(10),
                      onTap: () {
                        debugPrint('ZUDEX_DEBUG Profile edit tapped');
                        context.push('/profile/edit');
                      },
                      child: Ink(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        decoration: BoxDecoration(
                          borderRadius: BorderRadius.circular(10),
                          border: Border.all(color: Colors.white70),
                        ),
                        child: const Text(
                          'Edit',
                          style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700),
                        ),
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 14),
            _ProfileSection(
              title: 'Quick Actions',
              children: [
                _ActionTile(
                  icon: Icons.location_on_rounded,
                  title: 'Manage addresses',
                  subtitle: '$addressCount saved',
                  onTap: () {
                    debugPrint('ZUDEX_DEBUG Profile manage addresses tapped');
                    context.push('/profile/edit');
                  },
                ),
                _ActionTile(
                  icon: Icons.receipt_long_rounded,
                  title: 'Order history',
                  subtitle: 'Track current and past orders',
                  onTap: () {
                    debugPrint('ZUDEX_DEBUG Profile order history tapped');
                    context.go('/orders');
                  },
                ),
                _ActionTile(
                  icon: Icons.local_offer_rounded,
                  title: 'Promo notification test',
                  subtitle: 'Preview promotional notification',
                  onTap: () {
                    debugPrint('ZUDEX_DEBUG Profile promo test tapped');
                    ref.read(notificationServiceProvider).simulateIncomingNotification(
                          'Fresh promo',
                          'Enjoy 15% off on gourmet essentials today!',
                        );
                  },
                ),
              ],
            ),
            const SizedBox(height: 14),
            _ProfileSection(
              title: 'Account Details',
              children: [
                _DetailTile(
                  title: 'Full Name',
                  value: user.displayName.trim().isNotEmpty ? user.displayName : 'Not set yet',
                ),
                _DetailTile(
                  title: 'Phone Number',
                  value: user.phoneNumber.trim().isNotEmpty ? user.phoneNumber : 'Not available',
                ),
                _DetailTile(
                  title: 'Saved Addresses',
                  value: addressText,
                ),
              ],
            ),
            const SizedBox(height: 20),
            Material(
              color: Colors.transparent,
              child: InkWell(
                borderRadius: BorderRadius.circular(14),
                onTap: () async {
                  debugPrint('ZUDEX_DEBUG Profile sign out tapped');
                  await ref.read(authServiceProvider).signOut();
                  if (!context.mounted) return;
                  context.go('/auth/phone');
                },
                child: Ink(
                  padding: const EdgeInsets.symmetric(vertical: 14),
                  decoration: BoxDecoration(
                    color: AppColors.primaryDark,
                    borderRadius: BorderRadius.circular(14),
                  ),
                  child: const Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      Icon(Icons.logout, color: Colors.white),
                      SizedBox(width: 8),
                      Text('Sign out', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                    ],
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

class _ProfileLoadingView extends StatelessWidget {
  const _ProfileLoadingView();

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Profile'),
      ),
      body: const Center(child: CircularProgressIndicator()),
    );
  }
}

class _ProfileMissingView extends StatelessWidget {
  const _ProfileMissingView({
    required this.onRetry,
    required this.onLogin,
  });

  final VoidCallback onRetry;
  final VoidCallback onLogin;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        automaticallyImplyLeading: false,
        title: const Text('Profile'),
      ),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 24),
          child: Column(
            mainAxisAlignment: MainAxisAlignment.center,
            children: [
              Container(
                width: 70,
                height: 70,
                decoration: BoxDecoration(
                  color: AppColors.primary.withAlpha((0.12 * 255).round()),
                  shape: BoxShape.circle,
                ),
                child: const Icon(
                  Icons.person_outline_rounded,
                  color: AppColors.primaryDark,
                  size: 34,
                ),
              ),
              const SizedBox(height: 14),
              Text(
                'Profile data is unavailable',
                style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 8),
              Text(
                'Please retry once or login again.',
                style: Theme.of(context).textTheme.bodyMedium,
                textAlign: TextAlign.center,
              ),
              const SizedBox(height: 16),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onRetry,
                  child: Ink(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    decoration: BoxDecoration(
                      color: AppColors.primaryDark,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text('Retry', style: TextStyle(color: Colors.white, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
              const SizedBox(height: 8),
              Material(
                color: Colors.transparent,
                child: InkWell(
                  borderRadius: BorderRadius.circular(12),
                  onTap: onLogin,
                  child: Ink(
                    padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 10),
                    decoration: BoxDecoration(
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(color: AppColors.border),
                    ),
                    child: const Text('Go to login', style: TextStyle(color: AppColors.textPrimary, fontWeight: FontWeight.w700)),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ProfileSection extends StatelessWidget {
  const _ProfileSection({required this.title, required this.children});

  final String title;
  final List<Widget> children;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.titleLarge?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 8),
          ...children,
        ],
      ),
    );
  }
}

class _ActionTile extends StatelessWidget {
  const _ActionTile({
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
    return Container(
      margin: const EdgeInsets.only(top: 8),
      decoration: BoxDecoration(
        color: AppColors.primary.withAlpha((0.06 * 255).round()),
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.primary.withAlpha((0.18 * 255).round())),
      ),
      child: ListTile(
        onTap: onTap,
        contentPadding: const EdgeInsets.symmetric(horizontal: 12, vertical: 2),
        leading: Icon(icon, color: AppColors.primaryDark),
        title: Text(title, style: Theme.of(context).textTheme.titleMedium),
        subtitle: Text(subtitle, style: Theme.of(context).textTheme.bodySmall),
        trailing: const Icon(Icons.chevron_right_rounded),
      ),
    );
  }
}

class _DetailTile extends StatelessWidget {
  const _DetailTile({required this.title, required this.value});

  final String title;
  final String value;

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(top: 8),
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(color: AppColors.border),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            title,
            style: Theme.of(context).textTheme.bodySmall?.copyWith(fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            maxLines: 4,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.bodyMedium,
          ),
        ],
      ),
    );
  }
}

String _readableAddress(String raw) {
  try {
    final decoded = jsonDecode(raw);
    if (decoded is Map<String, dynamic>) {
      final type = (decoded['type'] ?? '').toString().trim();
      final line = (decoded['addressLine'] ?? '').toString().trim();
      final details = (decoded['details'] ?? '').toString().trim();
      final typeLabel = type.isEmpty ? '' : '${type[0].toUpperCase()}${type.substring(1)}';

      if (line.isEmpty) return raw;
      if (details.isNotEmpty && typeLabel.isNotEmpty) return '$typeLabel: $line ($details)';
      if (typeLabel.isNotEmpty) return '$typeLabel: $line';
      return line;
    }
  } catch (_) {
    return raw;
  }
  return raw;
}
