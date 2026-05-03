import 'package:firebase_auth/firebase_auth.dart';
import 'package:firebase_messaging/firebase_messaging.dart';
import 'package:flutter/foundation.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../core/api/api_error_mapper.dart';
import '../../../core/api/replio_api.dart';
import '../../../core/auth/auth_exchange_error.dart';
import '../../../core/auth_session.dart';
import '../../../core/models/user_model.dart';
import '../../../core/storage/token_storage.dart';

class AuthNotifier extends Notifier<AsyncValue<AuthSession?>> {
  @override
  AsyncValue<AuthSession?> build() {
    Future.microtask(_bootstrap);
    return const AsyncValue.loading();
  }

  Future<void> _bootstrap() async {
    final token = await ref.read(tokenStorageProvider).readToken();
    if (token == null) {
      state = const AsyncValue.data(null);
      return;
    }
    final api = ReplioApi(ReplioApi.createDio(getToken: () => token));
    try {
      final me = await api.getMe();
      state = AsyncValue.data(AuthSession(user: me, accessToken: token));
      await _syncFcm(me);
    } catch (e) {
      debugPrint('Session restore failed: $e');
      await ref.read(tokenStorageProvider).clearToken();
      state = const AsyncValue.data(null);
    }
  }

  Future<void> signInWithFirebaseIdToken(String idToken, {String? role}) async {
    state = const AsyncValue.loading();
    // Do not clear authExchangeError here — it must stay visible until success or a new error.
    final api = ReplioApi(ReplioApi.createDio(getToken: () => null));
    try {
      final r = await api.verifyOtp(idToken: idToken, role: role);
      await ref.read(tokenStorageProvider).writeToken(r.accessToken);
      ref.read(authExchangeErrorProvider.notifier).state = null;
      state = AsyncValue.data(AuthSession(user: r.user, accessToken: r.accessToken));
      await _syncFcm(r.user);
    } catch (e, st) {
      ref.read(authExchangeErrorProvider.notifier).state = userFacingApiError(e);
      state = AsyncValue.error(e, st);
    }
  }

  /// Clears a failed sign-in attempt so switching between Login/Sign up does not show stale errors.
  void clearAuthError() {
    ref.read(authExchangeErrorProvider.notifier).state = null;
    if (state.hasError) {
      state = AsyncValue.data(state.valueOrNull);
    }
  }

  Future<void> signOut() async {
    final uid = state.valueOrNull?.user.id;
    ref.read(authExchangeErrorProvider.notifier).state = null;
    await ref.read(tokenStorageProvider).clearToken();
    await FirebaseAuth.instance.signOut();
    if (uid != null) {
      try {
        await FirebaseMessaging.instance.unsubscribeFromTopic('replio_user_$uid');
      } catch (_) {}
    }
    state = const AsyncValue.data(null);
  }

  Future<void> refreshMe() async {
    final s = state.valueOrNull;
    if (s == null) return;
    final api = ReplioApi(ReplioApi.createDio(getToken: () => s.accessToken));
    try {
      final me = await api.getMe();
      state = AsyncValue.data(AuthSession(user: me, accessToken: s.accessToken));
      await _syncFcm(me);
    } catch (_) {}
  }

  /// Subscribes device to per-user topic so the API can target [NotificationsService.notifyUser].
  Future<void> _syncFcm(UserMe me) async {
    try {
      await FirebaseMessaging.instance.requestPermission();
      final t = await FirebaseMessaging.instance.getToken();
      debugPrint('FCM token: $t');
      final topic = 'replio_user_${me.id}';
      await FirebaseMessaging.instance.subscribeToTopic(topic);
      debugPrint('FCM subscribed: $topic');
    } catch (e) {
      debugPrint('FCM setup: $e');
    }
  }
}
