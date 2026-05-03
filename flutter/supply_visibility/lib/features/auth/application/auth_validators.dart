import 'package:firebase_auth/firebase_auth.dart';

String? validateEmail(String v) {
  final t = v.trim();
  if (t.isEmpty) return 'Enter your email';
  if (!t.contains('@') || !t.contains('.')) return 'Enter a valid email';
  return null;
}

String? validatePassword(String v) {
  if (v.length < 6) return 'At least 6 characters';
  return null;
}

String mapFirebaseAuthMessage(FirebaseAuthException e) {
  switch (e.code) {
    case 'user-not-found':
    case 'wrong-password':
    case 'invalid-credential':
      return 'Incorrect email or password';
    case 'email-already-in-use':
      return 'This email is already registered — sign in instead';
    case 'invalid-email':
      return 'That email address looks invalid';
    case 'weak-password':
      return 'Choose a stronger password';
    case 'user-disabled':
      return 'This account has been disabled';
    case 'too-many-requests':
      return 'Too many attempts. Try again shortly.';
    default:
      return e.message ?? e.code;
  }
}
