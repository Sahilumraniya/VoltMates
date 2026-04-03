import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:geolocator/geolocator.dart';

final locationServiceProvider = Provider<LocationService>((ref) {
  return LocationService();
});

final locationStreamProvider = StreamProvider<Position>((ref) async* {
  final service = ref.watch(locationServiceProvider);
  final current = await service.getCurrentLocation();
  if (current != null) {
    yield current;
  }
  yield* service.locationStream;
});

enum LocationStatus { granted, denied, deniedForever, disabled }

class LocationStatusNotifier extends Notifier<LocationStatus> {
  @override
  LocationStatus build() => LocationStatus.denied;
  void setStatus(LocationStatus status) => state = status;
}

final locationStatusProvider = NotifierProvider<LocationStatusNotifier, LocationStatus>(LocationStatusNotifier.new);

class LocationService {
  StreamSubscription<Position>? _positionStreamSubscription;
  final StreamController<Position> _locationController = StreamController<Position>.broadcast();

  Stream<Position> get locationStream => _locationController.stream;

  Future<LocationStatus> handlePermission() async {
    bool serviceEnabled;
    LocationPermission permission;

    serviceEnabled = await Geolocator.isLocationServiceEnabled();
    if (!serviceEnabled) {
      return LocationStatus.disabled;
    }

    permission = await Geolocator.checkPermission();
    if (permission == LocationPermission.denied) {
      permission = await Geolocator.requestPermission();
      if (permission == LocationPermission.denied) {
        return LocationStatus.denied;
      }
    }
    
    if (permission == LocationPermission.deniedForever) {
      return LocationStatus.deniedForever;
    }
    return LocationStatus.granted;
  }

  Future<void> openLocationSettings() async {
    await Geolocator.openLocationSettings();
  }

  Future<void> openAppSettings() async {
    await Geolocator.openAppSettings();
  }

  Future<void> startTracking() async {
    final status = await handlePermission();
    if (status != LocationStatus.granted) return;

    final locationSettings = const LocationSettings(
      accuracy: LocationAccuracy.high,
      distanceFilter: 0,
    );

    _positionStreamSubscription = Geolocator.getPositionStream(locationSettings: locationSettings)
        .listen((Position position) {
      _locationController.add(position);
    });
  }

  void stopTracking() {
    _positionStreamSubscription?.cancel();
  }

  Future<Position?> getCurrentLocation() async {
    final status = await handlePermission();
    if (status != LocationStatus.granted) return null;
    return await Geolocator.getCurrentPosition(locationSettings: const LocationSettings(accuracy: LocationAccuracy.high));
  }
}
