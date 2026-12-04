import 'package:flutter/material.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

abstract class ThemeModeStore {
  Future<ThemeMode> load();
  Future<void> save(ThemeMode themeMode);
}

class SecureThemeModeStore implements ThemeModeStore {
  SecureThemeModeStore({FlutterSecureStorage? storage})
    : _storage = storage ?? const FlutterSecureStorage();

  static const _key = 'devalias.theme_mode.v1';
  final FlutterSecureStorage _storage;

  @override
  Future<ThemeMode> load() async {
    return switch (await _storage.read(key: _key)) {
      'light' => ThemeMode.light,
      'dark' => ThemeMode.dark,
      _ => ThemeMode.system,
    };
  }

  @override
  Future<void> save(ThemeMode themeMode) {
    return _storage.write(
      key: _key,
      value: switch (themeMode) {
        ThemeMode.system => 'system',
        ThemeMode.light => 'light',
        ThemeMode.dark => 'dark',
      },
    );
  }
}

class MemoryThemeModeStore implements ThemeModeStore {
  MemoryThemeModeStore([this.themeMode = ThemeMode.system]);

  ThemeMode themeMode;

  @override
  Future<ThemeMode> load() async => themeMode;

  @override
  Future<void> save(ThemeMode value) async {
    themeMode = value;
  }
}
