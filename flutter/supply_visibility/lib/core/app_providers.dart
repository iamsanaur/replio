import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../features/auth/application/auth_notifier.dart';
import 'api/replio_api.dart';
import 'auth_session.dart';

export 'auth/auth_exchange_error.dart';
export 'auth_session.dart';
export 'storage/token_storage.dart' show tokenStorageProvider;

final authNotifierProvider =
    NotifierProvider<AuthNotifier, AsyncValue<AuthSession?>>(AuthNotifier.new);

final replioApiProvider = Provider<ReplioApi>((ref) {
  final token = ref.watch(
    authNotifierProvider.select((a) => a.valueOrNull?.accessToken),
  );
  return ReplioApi(ReplioApi.createDio(getToken: () => token));
});
