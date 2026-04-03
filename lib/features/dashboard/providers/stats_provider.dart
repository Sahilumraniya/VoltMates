import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../services/storage_service.dart';

final statsProvider = NotifierProvider<StatsNotifier, StatsState>(() {
  return StatsNotifier();
});

class StatsState {
  final double totalKm;
  final double totalSavings;

  static const double petrolCostPerKm = 2.5; // Rs per Km
  static const double evCostPerKm = 0.3;     // Rs per Km

  StatsState({required this.totalKm}) : totalSavings = totalKm * (petrolCostPerKm - evCostPerKm);

  StatsState copyWith({double? totalKm}) {
    return StatsState(totalKm: totalKm ?? this.totalKm);
  }
}

class StatsNotifier extends Notifier<StatsState> {
  @override
  StatsState build() {
    final storage = ref.watch(storageServiceProvider);
    final savedKm = storage.getDouble(StorageService.keyTotalKm) ?? 0.0;
    return StatsState(totalKm: savedKm);
  }

  void addKm(double km) {
    if (km < 0) return;
    final newTotal = state.totalKm + km;
    state = state.copyWith(totalKm: newTotal);
    ref.read(storageServiceProvider).setDouble(StorageService.keyTotalKm, newTotal);
  }
}
