import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:google_fonts/google_fonts.dart';

import '../../core/theme/app_colors.dart';
import '../dashboard/providers/stats_provider.dart';
import '../settings/providers/settings_provider.dart';
import '../settings/providers/security_provider.dart';

class ProfileScreen extends ConsumerStatefulWidget {
  const ProfileScreen({super.key});

  @override
  ConsumerState<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends ConsumerState<ProfileScreen> {
  @override
  Widget build(BuildContext context) {
    final stats = ref.watch(statsProvider);
    final settings = ref.watch(settingsProvider);
    final security = ref.watch(securityProvider);

    return Scaffold(
      backgroundColor: AppColors.background,
      appBar: AppBar(
        backgroundColor: Colors.transparent,
        elevation: 0,
        title: Text('Account Settings', style: GoogleFonts.inter(color: AppColors.textPrimary, fontWeight: FontWeight.w700, fontSize: 18)),
        leading: const BackButton(color: AppColors.textPrimary),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.all(24.0),
        physics: const BouncingScrollPhysics(),
        child: Column(
          children: [
            _buildProfileCard(),
            const SizedBox(height: 32),
            _buildStatsRow(stats),
            const SizedBox(height: 40),
            _buildSettingsGroup('Appearance', [
              _buildThemeToggle(context, ref),
            ]),
            const SizedBox(height: 24),
            _buildSettingsGroup('Privacy & Security', [
              _buildSecurityToggle(
                Icons.fingerprint_rounded, 
                'Biometrics', 
                security.isBiometricEnabled, 
                security.isBiometricAvailable,
                (v) => ref.read(securityProvider.notifier).toggleBiometric(v)
              ),
              _buildFeatureToggle(
                Icons.lock_outline_rounded, 
                'App Lock on Start', 
                security.isLockOnStartEnabled, 
                (v) => ref.read(securityProvider.notifier).toggleLockOnStart(v)
              ),
            ]),
            const SizedBox(height: 24),
            _buildSettingsGroup('Vehicle Configuration', [
              _buildSettingTile(Icons.pedal_bike_rounded, 'My Chetak Premium', 'Linked'),
              _buildFeatureToggle(
                Icons.notifications_active_outlined, 
                'Call Notifications', 
                settings.isCallEnabled, 
                (v) => ref.read(settingsProvider.notifier).toggleCall(v)
              ),
              _buildFeatureToggle(
                Icons.near_me_outlined, 
                'Navigation Sync', 
                settings.isNavigationEnabled, 
                (v) => ref.read(settingsProvider.notifier).toggleNavigation(v)
              ),
            ]),
            const SizedBox(height: 24),
            _buildSettingsGroup('Service', [
              _buildSettingTile(Icons.history_rounded, 'Ride History', 'View All'),
              _buildFeatureToggle(
                Icons.bug_report_outlined, 
                'Developer Mock', 
                settings.isMockEnabled, 
                (v) => ref.read(settingsProvider.notifier).toggleMock(v)
              ),
            ]),
          ],
        ),
      ),
    );
  }

  Widget _buildThemeToggle(BuildContext context, WidgetRef ref) {
    final theme = ref.watch(settingsProvider).themeMode;
    return SwitchListTile(
      secondary: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
        child: Icon(theme == ThemeMode.dark ? Icons.dark_mode_rounded : Icons.light_mode_rounded, color: AppColors.primary, size: 20),
      ),
      title: Text('Dark Mode', style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 15)),
      value: theme == ThemeMode.dark,
      onChanged: (v) {
        ref.read(settingsProvider.notifier).setThemeMode(v ? ThemeMode.dark : ThemeMode.light);
      },
      activeThumbColor: AppColors.primary,
    );
  }

  Widget _buildSecurityToggle(IconData icon, String title, bool value, bool available, ValueChanged<bool> onChanged) {
    return SwitchListTile(
      secondary: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, color: AppColors.primary, size: 20),
      ),
      title: Text(title, style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 15)),
      subtitle: !available ? Text('Not supported on this device', style: GoogleFonts.inter(fontSize: 10, color: Colors.orange)) : null,
      value: value && available,
      onChanged: available ? onChanged : null,
      activeThumbColor: AppColors.primary,
    );
  }

  Widget _buildFeatureToggle(IconData icon, String title, bool value, ValueChanged<bool> onChanged) {
    return SwitchListTile(
      secondary: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: AppColors.primary.withValues(alpha: 0.1), borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, color: AppColors.primary, size: 20),
      ),
      title: Text(title, style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 15)),
      value: value,
      onChanged: onChanged,
      activeThumbColor: AppColors.primary,
    );
  }

  Widget _buildProfileCard() {
    return Container(
      padding: const EdgeInsets.all(24),
      decoration: BoxDecoration(
        color: AppColors.surface,
        borderRadius: BorderRadius.circular(32),
        boxShadow: [BoxShadow(color: AppColors.shadow, blurRadius: 30, offset: const Offset(0, 10))],
      ),
      child: Row(
        children: [
          Container(
            width: 80,
            height: 80,
            decoration: BoxDecoration(
              shape: BoxShape.circle,
              color: AppColors.primary.withValues(alpha: 0.1),
              image: const DecorationImage(
                image: NetworkImage('https://api.dicebear.com/7.x/bottts/png?seed=VoltMateUser'),
              ),
            ),
          ),
          const SizedBox(width: 20),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('VoltMate Pilot', style: GoogleFonts.inter(fontSize: 20, fontWeight: FontWeight.w800, color: AppColors.textPrimary)),
                const SizedBox(height: 4),
                Text('Premium Member', style: GoogleFonts.inter(fontSize: 14, fontWeight: FontWeight.w500, color: AppColors.textSecondary)),
              ],
            ),
          ),
          IconButton(icon: const Icon(Icons.edit_outlined, color: AppColors.primary), onPressed: () {}),
        ],
      ),
    );
  }

  Widget _buildStatsRow(StatsState stats) {
    return Row(
      children: [
        Expanded(child: _buildSimpleStat('Total Dist.', '${stats.totalKm.toStringAsFixed(1)} KM', AppColors.primary)),
        const SizedBox(width: 16),
        Expanded(child: _buildSimpleStat('Savings', '₹ ${stats.totalSavings.toStringAsFixed(0)}', AppColors.accent)),
      ],
    );
  }

  Widget _buildSimpleStat(String label, String value, Color color) {
    return Container(
      padding: const EdgeInsets.all(20),
      decoration: BoxDecoration(
        color: color.withValues(alpha: 0.05),
        borderRadius: BorderRadius.circular(24),
        border: Border.all(color: color.withValues(alpha: 0.2), width: 1.5),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(label, style: GoogleFonts.inter(color: color, fontSize: 12, fontWeight: FontWeight.w700)),
          const SizedBox(height: 8),
          Text(value, style: GoogleFonts.inter(color: AppColors.textPrimary, fontSize: 20, fontWeight: FontWeight.w800)),
        ],
      ),
    );
  }

  Widget _buildSettingsGroup(String title, List<Widget> children) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Padding(
          padding: const EdgeInsets.only(left: 4, bottom: 12),
          child: Text(title, style: GoogleFonts.inter(color: AppColors.textSecondary, fontWeight: FontWeight.w700, fontSize: 13, letterSpacing: 0.5)),
        ),
        Container(
          decoration: BoxDecoration(
            color: AppColors.surface,
            borderRadius: BorderRadius.circular(24),
            border: Border.all(color: AppColors.border),
          ),
          child: Column(children: children),
        ),
      ],
    );
  }

  Widget _buildSettingTile(IconData icon, String title, String trailing) {
    return ListTile(
      leading: Container(
        padding: const EdgeInsets.all(8),
        decoration: BoxDecoration(color: AppColors.background, borderRadius: BorderRadius.circular(10)),
        child: Icon(icon, color: AppColors.primary, size: 20),
      ),
      title: Text(title, style: GoogleFonts.inter(fontWeight: FontWeight.w600, fontSize: 15, color: AppColors.textPrimary)),
      trailing: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Text(trailing, style: GoogleFonts.inter(color: AppColors.textSecondary, fontWeight: FontWeight.w500)),
          const SizedBox(width: 8),
          const Icon(Icons.chevron_right, color: AppColors.border, size: 20),
        ],
      ),
      onTap: () {},
    );
  }
}
