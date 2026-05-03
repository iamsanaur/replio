import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_secure_storage/flutter_secure_storage.dart';

const _kJwt = 'replio_jwt';
const _kRole = 'replio_role';

class TokenStorage {
  TokenStorage({FlutterSecureStorage? storage})
      : _storage = storage ??
            const FlutterSecureStorage(
              aOptions: AndroidOptions(encryptedSharedPreferences: true),
            );

  final FlutterSecureStorage _storage;

  Future<String?> readToken() => _storage.read(key: _kJwt);

  Future<void> writeToken(String token) => _storage.write(key: _kJwt, value: token);

  Future<void> clearToken() => _storage.delete(key: _kJwt);

  /// Preferred app role before OTP (retailer vs distributor).
  Future<String?> readPreferredRole() => _storage.read(key: _kRole);

  Future<void> writePreferredRole(String role) =>
      _storage.write(key: _kRole, value: role);

  Future<void> clearAll() async {
    await _storage.deleteAll();
  }
}

final tokenStorageProvider = Provider<TokenStorage>((ref) => TokenStorage());
