import 'package:shared_preferences/shared_preferences.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

final storageServiceProvider = Provider<StorageService>((ref) {
  throw UnimplementedError('StorageService is not initialized');
});

class StorageService {
  final SharedPreferences _prefs;

  StorageService(this._prefs);

  Future<void> setString(String key, String value) async => await _prefs.setString(key, value);
  String? getString(String key) => _prefs.getString(key);

  Future<void> setDouble(String key, double value) async => await _prefs.setDouble(key, value);
  double? getDouble(String key) => _prefs.getDouble(key);

  Future<void> setBool(String key, bool value) async => await _prefs.setBool(key, value);
  bool? getBool(String key) => _prefs.getBool(key);

  Future<void> remove(String key) async => await _prefs.remove(key);

  // Keys
  static const String keyLastParkedLat = 'last_parked_lat';
  static const String keyLastParkedLng = 'last_parked_lng';
  static const String keyTotalKm = 'total_km';
  static const String keyEstimatedBattery = 'estimated_battery';
}
