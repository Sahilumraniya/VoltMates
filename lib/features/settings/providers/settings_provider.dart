import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

class SettingsState {
  final ThemeMode themeMode;
  final bool isCallEnabled;
  final bool isNavigationEnabled;
  final bool isMockEnabled;

  SettingsState({
    this.themeMode = ThemeMode.light,
    this.isCallEnabled = true,
    this.isNavigationEnabled = true,
    this.isMockEnabled = false,
  });

  SettingsState copyWith({
    ThemeMode? themeMode,
    bool? isCallEnabled,
    bool? isNavigationEnabled,
    bool? isMockEnabled,
  }) {
    return SettingsState(
      themeMode: themeMode ?? this.themeMode,
      isCallEnabled: isCallEnabled ?? this.isCallEnabled,
      isNavigationEnabled: isNavigationEnabled ?? this.isNavigationEnabled,
      isMockEnabled: isMockEnabled ?? this.isMockEnabled,
    );
  }
}

class SettingsNotifier extends Notifier<SettingsState> {
  @override
  SettingsState build() => SettingsState();

  void setThemeMode(ThemeMode mode) {
    state = state.copyWith(themeMode: mode);
  }

  void toggleCall(bool value) {
    state = state.copyWith(isCallEnabled: value);
  }

  void toggleNavigation(bool value) {
    state = state.copyWith(isNavigationEnabled: value);
  }

  void toggleMock(bool value) {
    state = state.copyWith(isMockEnabled: value);
  }
}

final settingsProvider = NotifierProvider<SettingsNotifier, SettingsState>(() {
  return SettingsNotifier();
});
