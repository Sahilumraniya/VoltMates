import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../../../services/security_service.dart';

class SecurityState {
  final bool isBiometricEnabled;
  final bool isLockOnStartEnabled;
  final bool isBiometricAvailable;

  SecurityState({
    this.isBiometricEnabled = false,
    this.isLockOnStartEnabled = false,
    this.isBiometricAvailable = false,
  });

  SecurityState copyWith({
    bool? isBiometricEnabled,
    bool? isLockOnStartEnabled,
    bool? isBiometricAvailable,
  }) {
    return SecurityState(
      isBiometricEnabled: isBiometricEnabled ?? this.isBiometricEnabled,
      isLockOnStartEnabled: isLockOnStartEnabled ?? this.isLockOnStartEnabled,
      isBiometricAvailable: isBiometricAvailable ?? this.isBiometricAvailable,
    );
  }
}

class SecurityNotifier extends Notifier<SecurityState> {
  late SecurityService _securityService;

  @override
  SecurityState build() {
    _securityService = ref.watch(securityServiceProvider);
    _init();
    return SecurityState();
  }

  Future<void> _init() async {
    final available = await _securityService.canCheckBiometrics();
    final supported = await _securityService.isDeviceSupported();
    state = state.copyWith(isBiometricAvailable: available && supported);
  }

  void toggleBiometric(bool value) async {
    if (value) {
      final success = await _securityService.authenticate(
        localizedReason: 'Please authenticate to enable biometric security',
      );
      if (success) {
        state = state.copyWith(isBiometricEnabled: true);
      }
    } else {
      state = state.copyWith(isBiometricEnabled: false);
    }
  }

  void toggleLockOnStart(bool value) {
    state = state.copyWith(isLockOnStartEnabled: value);
  }
}

final securityServiceProvider = Provider<SecurityService>((ref) => SecurityService());

final securityProvider = NotifierProvider<SecurityNotifier, SecurityState>(SecurityNotifier.new);
