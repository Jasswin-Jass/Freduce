class ApiConfig {
  /// Configure at runtime with:
  ///   flutter run --dart-define=API_BASE_URL=http://10.0.2.2:8000/api
  /// Use `http://localhost:8000/api` for Web/Windows/macOS desktop,
  /// `http://10.0.2.2:8000/api` for Android emulator,
  /// or your PC's LAN IP (e.g. `http://192.168.1.50:8000/api`) on a real phone.
  static const String baseUrl = String.fromEnvironment(
    'API_BASE_URL',
    defaultValue: 'http://localhost:8000/api',
  );

  static const Duration requestTimeout = Duration(seconds: 20);
}
