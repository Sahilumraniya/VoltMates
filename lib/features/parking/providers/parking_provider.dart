import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../services/ble_service.dart';
import '../../../services/location_service.dart';
import '../../../services/notification_service.dart';
import '../../../services/storage_service.dart';

final parkingProvider = Provider<ParkingManager>((ref) {
  final manager = ParkingManager(
    ref.watch(bleServiceProvider),
    ref.watch(locationServiceProvider),
    ref.watch(notificationServiceProvider),
    ref.watch(storageServiceProvider),
  );
  manager.init();
  ref.onDispose(() => manager.dispose());
  return manager;
});

class ParkingManager {
  final BleService _bleService;
  final LocationService _locationService;
  final NotificationService _notificationService;
  final StorageService _storageService;

  StreamSubscription<bool>? _bleSubscription;
  StreamSubscription<Position>? _locationSubscription;
  
  Position? _parkedLocation;
  bool _isParked = false;

  ParkingManager(this._bleService, this._locationService, this._notificationService, this._storageService);

  void init() {
    // Load previously saved parked location
    final lat = _storageService.getDouble(StorageService.keyLastParkedLat);
    final lng = _storageService.getDouble(StorageService.keyLastParkedLng);
    if (lat != null && lng != null) {
      _parkedLocation = Position(
        latitude: lat,
        longitude: lng,
        timestamp: DateTime.now(),
        accuracy: 0,
        altitude: 0,
        heading: 0,
        speed: 0,
        speedAccuracy: 0,
        altitudeAccuracy: 0,
        headingAccuracy: 0,
      );
      _isParked = true;
      _startMonitoringDrift();
    }

    // Listen to BLE connection state
    _bleSubscription = _bleService.connectionStream.listen((isConnected) async {
      if (!isConnected) {
        // Disconnected -> Scooter Parked
        await _handleParked();
      } else {
        // Connected -> Ride Started
        _isParked = false;
        _stopMonitoringDrift();
      }
    });
  }

  Future<void> _handleParked() async {
    final pos = await _locationService.getCurrentLocation();
    if (pos == null) return;
    
    _parkedLocation = pos;
    _isParked = true;
    
    await _storageService.setDouble(StorageService.keyLastParkedLat, pos.latitude);
    await _storageService.setDouble(StorageService.keyLastParkedLng, pos.longitude);

    _notificationService.showNotification(
      id: 1,
      title: 'Scooter Parked',
      body: 'Location saved successfully.',
    );

    _startMonitoringDrift();
  }

  void _startMonitoringDrift() {
    _locationSubscription?.cancel();
    _locationService.startTracking();
    
    _locationSubscription = _locationService.locationStream.listen((currentLocation) {
      if (!_isParked || _parkedLocation == null) return;
      
      final distance = Geolocator.distanceBetween(
        _parkedLocation!.latitude,
        _parkedLocation!.longitude,
        currentLocation.latitude,
        currentLocation.longitude,
      );

      // If distance > 50 meters
      if (distance > 50) {
        _triggerAntiTheftAlert();
      }
    });
  }

  void _stopMonitoringDrift() {
    _locationSubscription?.cancel();
    _locationService.stopTracking();
  }

  void _triggerAntiTheftAlert() {
    _notificationService.showNotification(
      id: 2,
      title: '⚠️ Alert: Scooter Moved!',
      body: 'Your scooter may have moved from its parked location.',
    );
    // Disable to prevent spamming notification. User must re-connect via BLE to reset state.
    _isParked = false; 
  }

  Position? get parkedLocation => _parkedLocation;

  void dispose() {
    _bleSubscription?.cancel();
    _locationSubscription?.cancel();
  }
}
