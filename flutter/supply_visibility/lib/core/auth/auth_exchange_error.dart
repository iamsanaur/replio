import 'package:flutter_riverpod/flutter_riverpod.dart';

/// Last error from `POST /auth/verify-otp` (or similar). Separate from [AsyncValue]
/// so it is not cleared when auth state becomes [AsyncLoading].
final authExchangeErrorProvider = StateProvider<String?>((ref) => null);
