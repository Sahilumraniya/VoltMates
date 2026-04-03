import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'core/theme/app_theme.dart';
import 'features/dashboard/main_navigation.dart';
import 'services/notification_service.dart';
import 'services/storage_service.dart';
import 'features/parking/providers/parking_provider.dart';
import 'features/dashboard/providers/battery_provider.dart';
import 'features/ride/providers/ride_provider.dart';
import 'services/call_service.dart';
import 'services/ble_service.dart';
import 'features/settings/providers/settings_provider.dart';

void main() async {
  WidgetsFlutterBinding.ensureInitialized();
  
  final prefs = await SharedPreferences.getInstance();
  
  // Also initialize notifications (simplified)
  final notificationService = NotificationService();
  await notificationService.init();
  
  runApp(
    ProviderScope(
      overrides: [
        storageServiceProvider.overrideWithValue(StorageService(prefs)),
        notificationServiceProvider.overrideWithValue(notificationService),
      ],
      child: const VoltMateApp(),
    ),
  );
}

final callServiceProvider = Provider<CallService>((ref) {
  final bleService = ref.watch(bleServiceProvider);
  return CallService(bleService);
});

class VoltMateApp extends ConsumerWidget {
  const VoltMateApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    // Force initialize the parking provider so background listening is active
    ref.watch(parkingProvider);
    ref.watch(batteryProvider); 
    ref.watch(rideProvider);    
    
    final settings = ref.watch(settingsProvider);
    
    // Initialize call service
    final callService = ref.read(callServiceProvider);
    callService.isEnabled = settings.isCallEnabled;
    
    // Using a one-time callback to request permissions and start listener
    WidgetsBinding.instance.addPostFrameCallback((_) {
      callService.requestPermissions().then((granted) {
        if (granted) {
          callService.startListening();
        }
      });
    });
    
    return MaterialApp(
      title: 'VoltMate',
      theme: AppTheme.lightTheme,
      darkTheme: AppTheme.darkTheme,
      themeMode: settings.themeMode,
      debugShowCheckedModeBanner: false,
      home: const MainNavigation(),
    );
  }
}
