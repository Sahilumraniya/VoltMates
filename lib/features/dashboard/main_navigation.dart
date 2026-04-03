import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../settings/providers/security_provider.dart';

import 'dashboard_screen.dart';
import '../ride/ride_screen.dart';
import '../navigation/navigation_screen.dart';
import 'profile_screen.dart';
import '../../services/location_service.dart';

class BottomNavIndex extends Notifier<int> {
  @override
  int build() => 0;
  void setIndex(int index) => state = index;
}

final bottomNavIndexProvider = NotifierProvider<BottomNavIndex, int>(BottomNavIndex.new);

class MainNavigation extends ConsumerStatefulWidget {
  const MainNavigation({super.key});

  @override
  ConsumerState<MainNavigation> createState() => _MainNavigationState();
}

class _MainNavigationState extends ConsumerState<MainNavigation> {
  bool _isAuthenticated = false;

  @override
  void initState() {
    super.initState();
    _checkSecurity();
  }

  Future<void> _checkSecurity() async {
    final security = ref.read(securityProvider);
    if (security.isBiometricEnabled && security.isLockOnStartEnabled) {
      final success = await ref.read(securityServiceProvider).authenticate(
        localizedReason: 'Please authenticate to unlock VoltMate',
      );
      if (success) {
        setState(() => _isAuthenticated = true);
        // Proactively ask for location permission after unlocking
        LocationService().handlePermission();
      } else {
        debugPrint("🔐 Auth failed");
      }
    } else {
      setState(() => _isAuthenticated = true);
      // Proactively ask for location permission if lock is disabled
      LocationService().handlePermission();
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_isAuthenticated) {
      return Scaffold(
        backgroundColor: Theme.of(context).scaffoldBackgroundColor,
        body: Center(
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Icon(Icons.lock_outline_rounded, size: 64, color: AppColors.primary),
              const SizedBox(height: 16),
              Text('VoltMate is Locked', style: GoogleFonts.inter(fontSize: 18, fontWeight: FontWeight.w700)),
              const SizedBox(height: 24),
              ElevatedButton(onPressed: _checkSecurity, child: const Text('Unlock Now')),
            ],
          ),
        ),
      );
    }

    final currentIndex = ref.watch(bottomNavIndexProvider);

    final screens = [
      const DashboardScreen(),
      const NavigationScreen(),
      const RideScreen(),
      const ProfileScreen(),
    ];

    return Scaffold(
      body: IndexedStack(
        index: currentIndex,
        children: screens,
      ),
      bottomNavigationBar: BottomNavigationBar(
        type: BottomNavigationBarType.fixed,
        backgroundColor: Theme.of(context).colorScheme.surface,
        selectedItemColor: AppColors.primary,
        unselectedItemColor: Theme.of(context).colorScheme.onSurface.withValues(alpha: 0.4),
        selectedLabelStyle: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 11),
        unselectedLabelStyle: GoogleFonts.inter(fontWeight: FontWeight.w500, fontSize: 11),
        currentIndex: currentIndex,
        onTap: (index) => ref.read(bottomNavIndexProvider.notifier).setIndex(index),
        items: const [
          BottomNavigationBarItem(icon: Icon(Icons.dashboard_rounded), label: 'Dashboard'),
          BottomNavigationBarItem(icon: Icon(Icons.near_me_rounded), label: 'Navigate'),
          BottomNavigationBarItem(icon: Icon(Icons.electric_scooter_rounded), label: 'Ride'),
          BottomNavigationBarItem(icon: Icon(Icons.person_rounded), label: 'Profile'),
        ],
      ),
    );
  }
}
