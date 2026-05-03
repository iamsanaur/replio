import 'package:dio/dio.dart';

import 'replio_api.dart';

/// Turns [DioException] and API errors into short, user-facing copy (no stack traces).
String userFacingApiError(Object error) {
  if (error is ReplioApiException) return error.message;

  if (error is DioException) {
    final msg = _extractServerMessage(error.response?.data);
    if (msg != null && msg.isNotEmpty) {
      return _shortenMessage(msg);
    }

    final code = error.response?.statusCode;
    switch (code) {
      case 400:
        return 'Invalid request. Check your details and try again.';
      case 401:
        return 'Sign-in could not be completed. Check Firebase setup and that the API accepts your account.';
      case 403:
        return 'Access denied.';
      case 404:
        return 'API not found. Check the server URL and that the backend is running.';
      case 408:
      case 504:
        return 'Request timed out. Try again.';
      case 500:
      case 502:
        return 'Server error. Try again in a moment.';
      case 503:
        return 'The API is not ready (often missing Firebase Admin on the server). Check backend logs.';
    }

    switch (error.type) {
      case DioExceptionType.connectionTimeout:
      case DioExceptionType.receiveTimeout:
      case DioExceptionType.sendTimeout:
        return 'Connection timed out. Check your network.';
      case DioExceptionType.connectionError:
        return 'Cannot reach the server. On Android emulator use 10.0.2.2 to reach your PC.';
      case DioExceptionType.badCertificate:
        return 'Secure connection failed.';
      default:
        break;
    }
  }

  return 'Something went wrong. Please try again.';
}

String? _extractServerMessage(dynamic data) {
  if (data is Map<String, dynamic>) {
    final m = data['message'];
    if (m is String) return _mapKnownServerMessage(m);
    if (m is List && m.isNotEmpty) return _mapKnownServerMessage(m.first.toString());
  }
  return null;
}

String _mapKnownServerMessage(String s) {
  if (s.contains('Firebase Admin is not configured')) {
    return s;
  }
  if (s.contains('Invalid Firebase ID token')) {
    return 'The server could not verify your Firebase login. '
        'Confirm Firebase Admin is configured on the API and Email/Password is enabled.';
  }
  if (s.contains('Phone number not present') || s.contains('phone')) {
    return 'Account setup needs a phone or email on the token. '
        'Use email/password sign-in with the latest app and API.';
  }
  return s;
}

/// Keep messages readable on small screens.
String _shortenMessage(String s) {
  const maxLen = 220;
  if (s.length <= maxLen) return s;
  return '${s.substring(0, maxLen)}…';
}
