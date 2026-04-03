import 'dart:async';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../services/storage_service.dart';

final batteryProvider = NotifierProvider<BatteryNotifier, BatteryState>(() {
  return BatteryNotifier();
});

class BatteryState {
  final double level; // 0.0 to 100.0
  final bool isCharging;

  BatteryState({required this.level, required this.isCharging});

  BatteryState copyWith({double? level, bool? isCharging}) {
    return BatteryState(
      level: level ?? this.level,
      isCharging: isCharging ?? this.isCharging,
    );
  }
}

class BatteryNotifier extends Notifier<BatteryState> {
  Timer? _chargeTimer;

  static const double chargeRatePerHour = 20.0;
  static const double drainRatePerKm = 1.2;

  @override
  BatteryState build() {
    final storage = ref.watch(storageServiceProvider);
    final savedLevel = storage.getDouble(StorageService.keyEstimatedBattery) ?? 100.0;
    
    ref.onDispose(() {
      _chargeTimer?.cancel();
    });
    
    return BatteryState(level: savedLevel, isCharging: false);
  }

  void setBattery(double level) {
    var clamped = level.clamp(0.0, 100.0);
    state = state.copyWith(level: clamped);
    ref.read(storageServiceProvider).setDouble(StorageService.keyEstimatedBattery, clamped);
  }

  void toggleCharging() {
    final newIsCharging = !state.isCharging;
    state = state.copyWith(isCharging: newIsCharging);
    
    if (newIsCharging) {
      _startChargingTimer();
    } else {
      _stopChargingTimer();
    }
  }

  void _startChargingTimer() {
    _chargeTimer?.cancel();
    _chargeTimer = Timer.periodic(const Duration(seconds: 5), (timer) {
      if (state.level >= 100) {
        state = state.copyWith(isCharging: false);
        _stopChargingTimer();
        return;
      }
      final chargeIncrement = (chargeRatePerHour / 3600) * 5; 
      setBattery(state.level + chargeIncrement);
    });
  }

  void _stopChargingTimer() {
    _chargeTimer?.cancel();
  }

  void applyDistanceDrain(double kmTraveled) {
    if (state.isCharging) return;
    final drain = kmTraveled * drainRatePerKm;
    setBattery(state.level - drain);
  }
}
