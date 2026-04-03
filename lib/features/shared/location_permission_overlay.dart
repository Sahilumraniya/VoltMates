import 'package:flutter/material.dart';
import 'package:google_fonts/google_fonts.dart';
import '../../core/theme/app_colors.dart';
import '../../services/location_service.dart';

class LocationPermissionOverlay extends StatelessWidget {
  final LocationStatus status;
  final VoidCallback onRetry;
  final VoidCallback onOpenSettings;

  const LocationPermissionOverlay({
    super.key,
    required this.status,
    required this.onRetry,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    if (status == LocationStatus.granted) return const SizedBox.shrink();

    String title;
    String subtitle;
    String buttonText;
    IconData icon;

    switch (status) {
      case LocationStatus.disabled:
        title = 'Location Disabled';
        subtitle = 'Please enable GPS / Location services to use navigation features.';
        buttonText = 'Turn On Location';
        icon = Icons.location_off_rounded;
        break;
      case LocationStatus.deniedForever:
        title = 'Permission Required';
        subtitle = 'Location permission is permanently denied. Please enable it in app settings.';
        buttonText = 'Open App Settings';
        icon = Icons.security_rounded;
        break;
      default:
        title = 'Location Access';
        subtitle = 'VoltMate needs your location to show your position on the map and calculate routes.';
        buttonText = 'Allow Access';
        icon = Icons.location_searching_rounded;
    }

    return Container(
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 30, vertical: 40),
      decoration: BoxDecoration(
        color: Theme.of(context).colorScheme.surface.withValues(alpha: 0.95),
        borderRadius: BorderRadius.circular(30),
      ),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          Container(
            padding: const EdgeInsets.all(20),
            decoration: BoxDecoration(
              color: AppColors.primary.withValues(alpha: 0.1),
              shape: BoxShape.circle,
            ),
            child: Icon(icon, color: AppColors.primary, size: 40),
          ),
          const SizedBox(height: 24),
          Text(
            title,
            style: GoogleFonts.inter(
              fontSize: 22,
              fontWeight: FontWeight.w800,
            ),
          ),
          const SizedBox(height: 12),
          Text(
            subtitle,
            textAlign: TextAlign.center,
            style: GoogleFonts.inter(
              fontSize: 14,
              color: AppColors.textSecondary,
              height: 1.5,
            ),
          ),
          const SizedBox(height: 32),
          SizedBox(
            width: double.infinity,
            height: 56,
            child: ElevatedButton(
              onPressed: status == LocationStatus.disabled || status == LocationStatus.deniedForever 
                ? onOpenSettings 
                : onRetry,
              style: ElevatedButton.styleFrom(
                backgroundColor: AppColors.primary,
                foregroundColor: Colors.white,
                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
                elevation: 0,
              ),
              child: Text(
                buttonText,
                style: GoogleFonts.inter(fontWeight: FontWeight.w700, fontSize: 16),
              ),
            ),
          ),
          if (status == LocationStatus.denied)
            TextButton(
              onPressed: onOpenSettings,
              child: Text(
                'Open Settings',
                style: GoogleFonts.inter(color: AppColors.textSecondary),
              ),
            ),
        ],
      ),
    );
  }
}
