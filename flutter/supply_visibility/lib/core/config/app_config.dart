import 'dart:io' show Platform;

import 'package:flutter/foundation.dart' show kIsWeb;
import 'package:flutter/services.dart';

/// API base URL. Override at build time:
/// `flutter run --dart-define=API_BASE=https://api.example.com/api/v1`
class AppConfig {
  AppConfig._();

  static const MethodChannel _configChannel =
      MethodChannel('com.e404.replio/config');

  static String? _resolvedMapsKey;

  /// Same key the native Maps SDK uses (Android manifest / iOS Info.plist).
  /// Optional compile-time override: `--dart-define=GOOGLE_MAPS_API_KEY=...`
  static Future<String> resolveGoogleMapsApiKey() async {
    const fromEnv = String.fromEnvironment('GOOGLE_MAPS_API_KEY');
    if (fromEnv.isNotEmpty) return fromEnv;
    if (kIsWeb) return '';
    if (_resolvedMapsKey != null) return _resolvedMapsKey!;
    for (var attempt = 0; attempt < 8; attempt++) {
      try {
        final k = await _configChannel.invokeMethod<String>('getGoogleMapsApiKey');
        final s = k ?? '';
        _resolvedMapsKey = s;
        return s;
      } on MissingPluginException {
        if (attempt < 7) {
          await Future<void>.delayed(const Duration(milliseconds: 40));
        }
      } catch (_) {
        _resolvedMapsKey = '';
        return '';
      }
    }
    _resolvedMapsKey = '';
    return '';
  }

  static String get apiBaseUrl {
    const fromEnv = String.fromEnvironment('API_BASE');
    if (fromEnv.isNotEmpty) return fromEnv;
    if (kIsWeb) return 'http://localhost:3000/api/v1';
    if (Platform.isAndroid) {
      // Android emulator → host machine
      return 'http://10.0.2.2:3000/api/v1';
    }
    return 'http://localhost:3000/api/v1';
  }

  /// Origin for static files (e.g. `/uploads/...`), without `/api/v1`.
  static String get publicOrigin {
    const override = String.fromEnvironment('PUBLIC_ORIGIN');
    if (override.isNotEmpty) return override.replaceAll(RegExp(r'/$'), '');
    final u = apiBaseUrl;
    if (u.endsWith('/api/v1')) {
      return u.substring(0, u.length - '/api/v1'.length);
    }
    return u.replaceFirst(RegExp(r'/api/v1/?$'), '');
  }

  /// Full URL for uploaded images when the API returns a path or host-relative URL.
  static String? resolveMediaUrl(String? url) {
    if (url == null || url.isEmpty) return null;
    if (url.startsWith('http://') || url.startsWith('https://')) return url;
    if (url.startsWith('/')) return '$publicOrigin$url';
    return '$publicOrigin/$url';
  }
}
