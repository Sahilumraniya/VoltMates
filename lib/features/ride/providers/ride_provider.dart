import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

import '../../../services/ble_service.dart';
import '../../../services/location_service.dart';
import '../../dashboard/providers/stats_provider.dart';
import '../../dashboard/providers/battery_provider.dart';

final rideProvider = NotifierProvider<RideNotifier, RideState>(() {
  return RideNotifier();
});

class RideState {
  final bool isRiding;
  final double distanceKm;
  final Duration duration;
  final double currentSpeedKmh;
  final double? destLat;
  final double? destLng;
  final String evRawData;
  final bool isNavigating;
  final List<double> speedHistory;

  RideState({
    required this.isRiding,
    required this.distanceKm,
    required this.duration,
    required this.currentSpeedKmh,
    required this.evRawData,
    this.isNavigating = false,
    this.destLat,
    this.destLng,
    this.speedHistory = const [],
  });

  factory RideState.initial() => RideState(
    isRiding: false,
    distanceKm: 0.0,
    duration: Duration.zero,
    currentSpeedKmh: 0.0,
    evRawData: "[]",
    isNavigating: false,
  );

  RideState copyWith({
    bool? isRiding,
    double? distanceKm,
    Duration? duration,
    double? currentSpeedKmh,
    String? evRawData,
    bool? isNavigating,
    double? destLat,
    double? destLng,
    List<double>? speedHistory,
  }) {
    return RideState(
      isRiding: isRiding ?? this.isRiding,
      distanceKm: distanceKm ?? this.distanceKm,
      duration: duration ?? this.duration,
      currentSpeedKmh: currentSpeedKmh ?? this.currentSpeedKmh,
      evRawData: evRawData ?? this.evRawData,
      isNavigating: isNavigating ?? this.isNavigating,
      destLat: destLat ?? this.destLat,
      destLng: destLng ?? this.destLng,
      speedHistory: speedHistory ?? this.speedHistory,
    );
  }
}

class RideNotifier extends Notifier<RideState> {
  StreamSubscription<bool>? _bleSubscription;
  StreamSubscription<EvTelemetry>? _telemetrySubscription;
  StreamSubscription<Position>? _locationSubscription;
  Timer? _durationTimer;
  Position? _lastPosition;

  @override
  RideState build() {
    final bleService = ref.watch(bleServiceProvider);
    
    ref.onDispose(() {
      _bleSubscription?.cancel();
      _telemetrySubscription?.cancel();
      _locationSubscription?.cancel();
      _durationTimer?.cancel();
    });

    _bleSubscription = bleService.connectionStream.listen((isConnected) {
      if (isConnected) {
        _startRide();
      } else {
        _stopRide();
      }
    });

    _telemetrySubscription = bleService.telemetryStream.listen((telemetry) {
      if (!state.isRiding) return;
      
      final newSpeed = telemetry.speed > 0 ? telemetry.speed.toDouble() : state.currentSpeedKmh;
      final newHistory = List<double>.from(state.speedHistory);
      if (newHistory.length > 50) newHistory.removeAt(0);
      newHistory.add(newSpeed);

      state = state.copyWith(
        evRawData: telemetry.rawHex,
        currentSpeedKmh: newSpeed,
        speedHistory: newHistory,
      );
      
      // Update battery SOC if provided by EV
      if (telemetry.soc > 0) {
        ref.read(batteryProvider.notifier).setBattery(telemetry.soc.toDouble());
      }
    });
    
    return RideState.initial();
  }

  void _startRide() {
    if (state.isRiding) return;
    
    state = RideState.initial().copyWith(isRiding: true);
    _lastPosition = null;

    final locationService = ref.read(locationServiceProvider);
    locationService.startTracking();
    
    _locationSubscription = locationService.locationStream.listen((pos) {
      if (!state.isRiding) return;
      
      double speedKmh = pos.speed * 3.6; // m/s to km/h
      double addedDistanceKmM = 0;

      if (_lastPosition != null) {
        final distMeters = Geolocator.distanceBetween(
          _lastPosition!.latitude, _lastPosition!.longitude,
          pos.latitude, pos.longitude,
        );
        addedDistanceKmM = distMeters / 1000.0;
        
        ref.read(statsProvider.notifier).addKm(addedDistanceKmM);
        ref.read(batteryProvider.notifier).applyDistanceDrain(addedDistanceKmM);
      }

      _lastPosition = pos;
      state = state.copyWith(
        distanceKm: state.distanceKm + addedDistanceKmM,
        currentSpeedKmh: speedKmh,
      );
    });

    _durationTimer = Timer.periodic(const Duration(seconds: 1), (timer) {
      state = state.copyWith(duration: state.duration + const Duration(seconds: 1));
    });
  }

  void _stopRide() {
    if (!state.isRiding) return;
    
    _locationSubscription?.cancel();
    _durationTimer?.cancel();
    state = state.copyWith(isRiding: false, currentSpeedKmh: 0, isNavigating: false);
  }

  void toggleNavigation(double lat, double lng) {
    final bleService = ref.read(bleServiceProvider);
    final locationService = ref.read(locationServiceProvider);

    if (state.isNavigating) {
      bleService.stopRealWorldNavigation();
      state = state.copyWith(isNavigating: false);
    } else {
      state = state.copyWith(isNavigating: true, destLat: lat, destLng: lng);
      bleService.startRealWorldNavigation(locationService.locationStream, lat, lng);
    }
  }
}
