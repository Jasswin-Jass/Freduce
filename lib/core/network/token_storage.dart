import 'dart:convert';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

class StoredSession {
  final String accessToken;
  final String refreshToken;
  final Map<String, dynamic> userJson;

  const StoredSession({
    required this.accessToken,
    required this.refreshToken,
    required this.userJson,
  });
}

class TokenStorage {
  static const _accessKey = 'freduce_access_token';
  static const _refreshKey = 'freduce_refresh_token';
  static const _userKey = 'freduce_user_json';

  final FlutterSecureStorage _storage = const FlutterSecureStorage(
    aOptions: AndroidOptions(encryptedSharedPreferences: true),
  );

  // In-memory cache avoids repeated disk reads & keeps tests easy
  String? _cachedAccess;
  String? _cachedRefresh;
  Map<String, dynamic>? _cachedUser;

  String? get accessToken => _cachedAccess;
  String? get refreshToken => _cachedRefresh;
  Map<String, dynamic>? get userJson => _cachedUser;

  Future<StoredSession?> loadSession() async {
    try {
      final access = await _storage.read(key: _accessKey);
      final refresh = await _storage.read(key: _refreshKey);
      final userRaw = await _storage.read(key: _userKey);
      if (access == null || refresh == null || userRaw == null) {
        return null;
      }
      final userMap = jsonDecode(userRaw) as Map<String, dynamic>;
      _cachedAccess = access;
      _cachedRefresh = refresh;
      _cachedUser = userMap;
      return StoredSession(
        accessToken: access,
        refreshToken: refresh,
        userJson: userMap,
      );
    } catch (_) {
      return null;
    }
  }

  Future<void> saveSession({
    required String accessToken,
    required String refreshToken,
    required Map<String, dynamic> userJson,
  }) async {
    _cachedAccess = accessToken;
    _cachedRefresh = refreshToken;
    _cachedUser = userJson;
    await _storage.write(key: _accessKey, value: accessToken);
    await _storage.write(key: _refreshKey, value: refreshToken);
    await _storage.write(key: _userKey, value: jsonEncode(userJson));
  }

  Future<void> clear() async {
    _cachedAccess = null;
    _cachedRefresh = null;
    _cachedUser = null;
    await _storage.delete(key: _accessKey);
    await _storage.delete(key: _refreshKey);
    await _storage.delete(key: _userKey);
  }
}
