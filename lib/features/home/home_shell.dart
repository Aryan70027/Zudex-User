// Hosts the bottom navigation scaffold sharing state across core tabs.
import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../core/theme/app_theme.dart';
import '../cart/cart_page.dart';
import '../orders/orders_page.dart';
import '../profile/profile_page.dart';
import 'home_page.dart';
import 'package:go_router/go_router.dart';

class HomeShell extends ConsumerStatefulWidget {
  const HomeShell({super.key, this.initialIndex = 0});

  final int initialIndex;

  @override
  ConsumerState<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends ConsumerState<HomeShell> {
  late int _currentIndex;

  @override
  void initState() {
    super.initState();
    _currentIndex = widget.initialIndex;
    debugPrint('ZUDEX_DEBUG HomeShell init initialIndex=${widget.initialIndex} currentIndex=$_currentIndex');
  }

  @override
  void didUpdateWidget(covariant HomeShell oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.initialIndex != oldWidget.initialIndex && widget.initialIndex != _currentIndex) {
      debugPrint('ZUDEX_DEBUG HomeShell didUpdate old=${oldWidget.initialIndex} new=${widget.initialIndex}');
      setState(() => _currentIndex = widget.initialIndex);
    }
  }

  void _onItemTapped(int index) {
    debugPrint('ZUDEX_DEBUG HomeShell onItemTapped index=$index from=$_currentIndex');
    setState(() => _currentIndex = index);
    // Update the route to match the selected tab
    switch (index) {
      case 0:
        context.go('/home');
        break;
      case 1:
        context.go('/orders');
        break;
      case 2:
        context.go('/cart');
        break;
      case 3:
        context.go('/profile');
        break;
    }
  }

  @override
  Widget build(BuildContext context) {
    debugPrint('ZUDEX_DEBUG HomeShell build currentIndex=$_currentIndex route=${GoRouterState.of(context).uri}');
    return Scaffold(
      body: _buildCurrentTab(),
      bottomNavigationBar: DecoratedBox(
        decoration: BoxDecoration(
          gradient: LinearGradient(
            begin: Alignment.topCenter,
            end: Alignment.bottomCenter,
            colors: [
              AppColors.primary.withAlpha((0.12 * 255).round()),
              Colors.white,
            ],
          ),
          border: const Border(top: BorderSide(color: AppColors.border)),
          boxShadow: [
            BoxShadow(
              color: Colors.black.withAlpha((0.06 * 255).round()),
              blurRadius: 12,
              offset: const Offset(0, -3),
            ),
          ],
        ),
        child: SafeArea(
          top: false,
          child: NavigationBar(
            backgroundColor: Colors.transparent,
            indicatorColor: AppColors.primary.withAlpha((0.22 * 255).round()),
            selectedIndex: _currentIndex,
            onDestinationSelected: _onItemTapped,
            destinations: const [
              NavigationDestination(icon: Icon(Icons.home_outlined), selectedIcon: Icon(Icons.home_rounded), label: 'Home'),
              NavigationDestination(icon: Icon(Icons.receipt_long_outlined), selectedIcon: Icon(Icons.receipt_long), label: 'Orders'),
              NavigationDestination(icon: Icon(Icons.shopping_bag_outlined), selectedIcon: Icon(Icons.shopping_bag), label: 'Cart'),
              NavigationDestination(icon: Icon(Icons.person_outline), selectedIcon: Icon(Icons.person), label: 'Profile'),
            ],
          ),
        ),
      ),
    );
  }

  Widget _buildCurrentTab() {
    debugPrint('ZUDEX_DEBUG HomeShell _buildCurrentTab index=$_currentIndex');
    switch (_currentIndex) {
      case 0:
        return const HomePage();
      case 1:
        return const OrdersPage();
      case 2:
        return const CartPage();
      case 3:
        return const ProfilePage();
      default:
        return const HomePage();
    }
  }
}
