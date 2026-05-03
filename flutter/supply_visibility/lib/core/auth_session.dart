import 'models/user_model.dart';

class AuthSession {
  AuthSession({required this.user, required this.accessToken});

  final UserMe user;
  final String accessToken;
}
