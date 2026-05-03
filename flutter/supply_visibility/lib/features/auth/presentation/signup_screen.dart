import 'package:firebase_auth/firebase_auth.dart';
import 'package:flutter/material.dart';
import 'package:flutter_animate/flutter_animate.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../core/app_providers.dart';
import '../../../core/theme/replio_theme.dart';
import '../../../core/widgets/replio_logo.dart';
import '../../../core/widgets/replio_shimmer.dart';
import '../application/auth_validators.dart';
import 'widgets/auth_canvas.dart';
import 'widgets/auth_form_card.dart';
import 'widgets/auth_inline_error.dart';
import 'widgets/role_selector.dart';

class SignUpScreen extends ConsumerStatefulWidget {
  const SignUpScreen({super.key, this.initialRole});

  final String? initialRole;

  @override
  ConsumerState<SignUpScreen> createState() => _SignUpScreenState();
}

class _SignUpScreenState extends ConsumerState<SignUpScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _confirm = TextEditingController();
  late String _role;
  bool _obscure = true;
  bool _busy = false;
  String? _error;

  @override
  void initState() {
    super.initState();
    final r = widget.initialRole?.toUpperCase();
    _role = (r == 'DISTRIBUTOR' || r == 'RETAILER') ? r! : 'RETAILER';
    WidgetsBinding.instance.addPostFrameCallback((_) {
      ref.read(authNotifierProvider.notifier).clearAuthError();
    });
  }

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _confirm.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    setState(() {
      _busy = true;
      _error = null;
    });

    final emailErr = validateEmail(_email.text);
    final passErr = validatePassword(_password.text);
    if (emailErr != null || passErr != null) {
      setState(() {
        _busy = false;
        _error = emailErr ?? passErr;
      });
      return;
    }
    if (_password.text != _confirm.text) {
      setState(() {
        _busy = false;
        _error = 'Passwords do not match';
      });
      return;
    }

    try {
      await FirebaseAuth.instance.createUserWithEmailAndPassword(
        email: _email.text.trim(),
        password: _password.text,
      );
      final token = await FirebaseAuth.instance.currentUser?.getIdToken();
      if (token == null) throw Exception('No Firebase session');
      await ref.read(authNotifierProvider.notifier).signInWithFirebaseIdToken(
            token,
            role: _role,
          );
    } on FirebaseAuthException catch (e) {
      setState(() => _error = mapFirebaseAuthMessage(e));
    } catch (e) {
      setState(() => _error = e.toString());
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _goLogin() {
    context.go('/login?role=${Uri.encodeComponent(_role)}');
  }

  @override
  Widget build(BuildContext context) {
    final exchangeError = ref.watch(authExchangeErrorProvider);
    final cs = Theme.of(context).colorScheme;

    return Scaffold(
      body: AuthCanvas(
        child: SafeArea(
          child: CustomScrollView(
            physics: const BouncingScrollPhysics(),
            slivers: [
              SliverToBoxAdapter(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(22, 12, 22, 0),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      Align(
                        alignment: Alignment.centerLeft,
                        child: IconButton.filledTonal(
                          style: IconButton.styleFrom(
                            backgroundColor: ReplioColors.white,
                            foregroundColor: ReplioColors.navy,
                          ),
                          onPressed: () => context.go(
                            '/login?role=${Uri.encodeComponent(_role)}',
                          ),
                          icon: const Icon(Icons.arrow_back_rounded),
                        ),
                      ).animate().fadeIn(duration: 300.ms),
                      const SizedBox(height: 8),
                      Center(
                        child: Hero(
                          tag: 'auth-logo',
                          child: ReplioLogo.hero(context),
                        ),
                      )
                          .animate()
                          .fadeIn(duration: 450.ms)
                          .scale(
                            begin: const Offset(0.92, 0.92),
                            curve: Curves.easeOutBack,
                          ),
                      const SizedBox(height: 20),
                      Text(
                        'Create your workspace',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.headlineSmall?.copyWith(
                              fontWeight: FontWeight.w800,
                              letterSpacing: -0.6,
                              color: ReplioColors.ink,
                            ),
                      ).animate().fadeIn(delay: 80.ms).slideY(begin: 0.06),
                      const SizedBox(height: 8),
                      Text(
                        'Choose how you will use Replio, then set a secure password.',
                        textAlign: TextAlign.center,
                        style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                              color: cs.onSurfaceVariant,
                              height: 1.4,
                            ),
                      ).animate().fadeIn(delay: 120.ms),
                      const SizedBox(height: 28),
                      ReplioRoleSelector(
                        promptTitle: 'You are joining as',
                        role: _role,
                        onRoleChanged: (v) {
                          ref.read(authExchangeErrorProvider.notifier).state = null;
                          setState(() {
                            _role = v;
                            _error = null;
                          });
                        },
                        staggerMs: 100,
                      ),
                      const SizedBox(height: 22),
                      AuthFormCard(
                        accentBorder: true,
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            Text(
                              'Your details',
                              style: Theme.of(context).textTheme.titleMedium?.copyWith(
                                    fontWeight: FontWeight.w800,
                                  ),
                            ),
                            const SizedBox(height: 6),
                            Text(
                              'We will use your email for sign-in and order updates.',
                              style: Theme.of(context).textTheme.bodySmall?.copyWith(
                                    color: cs.onSurfaceVariant,
                                    height: 1.35,
                                  ),
                            ),
                            const SizedBox(height: 16),
                            TextField(
                              controller: _email,
                              keyboardType: TextInputType.emailAddress,
                              autofillHints: const [AutofillHints.email],
                              textInputAction: TextInputAction.next,
                              decoration: const InputDecoration(
                                labelText: 'Work email',
                                hintText: 'you@company.com',
                                prefixIcon: Icon(Icons.mail_outline_rounded),
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextField(
                              controller: _password,
                              obscureText: _obscure,
                              autofillHints: const [AutofillHints.newPassword],
                              textInputAction: TextInputAction.next,
                              decoration: InputDecoration(
                                labelText: 'Password',
                                prefixIcon: const Icon(Icons.lock_outline_rounded),
                                suffixIcon: IconButton(
                                  tooltip: _obscure ? 'Show' : 'Hide',
                                  onPressed: () =>
                                      setState(() => _obscure = !_obscure),
                                  icon: Icon(
                                    _obscure
                                        ? Icons.visibility_outlined
                                        : Icons.visibility_off_outlined,
                                  ),
                                ),
                              ),
                            ),
                            const SizedBox(height: 14),
                            TextField(
                              controller: _confirm,
                              obscureText: _obscure,
                              textInputAction: TextInputAction.done,
                              onSubmitted: (_) {
                                if (!_busy) _submit();
                              },
                              decoration: const InputDecoration(
                                labelText: 'Confirm password',
                                prefixIcon: Icon(Icons.verified_user_outlined),
                              ),
                            ),
                            const SizedBox(height: 22),
                            FilledButton(
                              style: FilledButton.styleFrom(
                                backgroundColor: ReplioColors.green,
                                foregroundColor: ReplioColors.white,
                              ),
                              onPressed: _busy ? null : _submit,
                              child: _busy
                                  ? const ReplioShimmerInline(
                                      size: 22,
                                      onPrimary: true,
                                    )
                                  : const Text('Create account'),
                            ),
                          ],
                        ),
                      ).animate().fadeIn(delay: 200.ms).slideY(begin: 0.05),
                      const SizedBox(height: 20),
                      Row(
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Text(
                            'Already have an account?',
                            style: Theme.of(context).textTheme.bodyMedium?.copyWith(
                                  color: cs.onSurfaceVariant,
                                ),
                          ),
                          TextButton(
                            onPressed: _busy ? null : _goLogin,
                            child: const Text('Sign in'),
                          ),
                        ],
                      ),
                      if (_error != null) ...[
                        const SizedBox(height: 8),
                        AuthInlineError(message: _error!),
                      ] else if (exchangeError != null) ...[
                        const SizedBox(height: 8),
                        AuthInlineError(message: exchangeError),
                      ],
                      const SizedBox(height: 24),
                    ],
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
