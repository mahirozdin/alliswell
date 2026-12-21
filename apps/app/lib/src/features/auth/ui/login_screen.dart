import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:go_router/go_router.dart';

import '../../../i18n/i18n.dart';
import '../../../widgets/status_views.dart';
import '../providers.dart';
import 'auth_messages.dart';
import 'auth_scaffold.dart';
import 'forgot_password_screen.dart';
import 'second_factor_prompt.dart';
import 'social_sign_in_buttons.dart';

class LoginScreen extends ConsumerStatefulWidget {
  const LoginScreen({super.key});

  @override
  ConsumerState<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends ConsumerState<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _submitting = false;
  bool _socialBusy = false;
  bool _showPassword = false;
  String? _error;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    // The keyboard's "done" gets here whatever the button says.
    if (_submitting || _socialBusy) return;
    if (!_formKey.currentState!.validate()) return;
    setState(() {
      _submitting = true;
      _error = null;
    });
    try {
      final email = _email.text.trim();
      final password = _password.text;
      // An account with an authenticator answers AUTH_MFA_REQUIRED; the
      // prompt then re-sends this same request with the code (OPH-381).
      await signInWithSecondFactor(
        context,
        (totpCode) => ref
            .read(authControllerProvider.notifier)
            .login(email: email, password: password, totpCode: totpCode),
        onPrompt: () => setState(() => _submitting = false),
      );
      // Success: the router redirect leaves this screen. Cancel: stay here.
    } on Object catch (e) {
      if (mounted) setState(() => _error = friendlyAuthMessage(e));
    } finally {
      if (mounted) setState(() => _submitting = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return AuthScaffold(
      title: 'auth.signInTitle'.tr(),
      children: [
        Form(
          key: _formKey,
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              TextFormField(
                controller: _email,
                autofillHints: const [AutofillHints.email],
                keyboardType: TextInputType.emailAddress,
                textInputAction: TextInputAction.next,
                decoration: InputDecoration(
                  labelText: 'auth.email'.tr(),
                  prefixIcon: const Icon(Icons.alternate_email),
                ),
                validator: (v) {
                  final value = v?.trim() ?? '';
                  if (value.isEmpty || !value.contains('@')) {
                    return 'auth.invalidEmail'.tr();
                  }
                  return null;
                },
              ),
              const SizedBox(height: 12),
              TextFormField(
                controller: _password,
                autofillHints: const [AutofillHints.password],
                obscureText: !_showPassword,
                textInputAction: TextInputAction.done,
                onFieldSubmitted: (_) => _submit(),
                decoration: InputDecoration(
                  labelText: 'auth.password'.tr(),
                  prefixIcon: const Icon(Icons.lock_outline),
                  suffixIcon: IconButton(
                    tooltip: _showPassword
                        ? 'auth.hidePassword'.tr()
                        : 'auth.showPassword'.tr(),
                    icon: Icon(
                      _showPassword
                          ? Icons.visibility_off_outlined
                          : Icons.visibility_outlined,
                    ),
                    onPressed: () =>
                        setState(() => _showPassword = !_showPassword),
                  ),
                ),
                validator: (v) =>
                    (v == null || v.isEmpty) ? 'auth.enterPassword'.tr() : null,
              ),
              // OPH-406: under the field it is about, the email carried along.
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton(
                  key: const Key('login-forgot'),
                  onPressed: _submitting
                      ? null
                      : () => context.go(
                          Uri(
                            path: kForgotPasswordPath,
                            queryParameters: {
                              if (_email.text.trim().isNotEmpty)
                                'email': _email.text.trim(),
                            },
                          ).toString(),
                        ),
                  child: Text('auth.forgotLink'.tr()),
                ),
              ),
            ],
          ),
        ),
        if (_error != null) ...[
          const SizedBox(height: 12),
          AwInlineError(message: _error!, textKey: const Key('login-error')),
        ],
        const SizedBox(height: 16),
        FilledButton(
          onPressed: _submitting || _socialBusy ? null : _submit,
          child: _submitting
              ? const SizedBox(
                  width: 20,
                  height: 20,
                  child: CircularProgressIndicator(strokeWidth: 2),
                )
              : Text('auth.signIn'.tr()),
        ),
        const SizedBox(height: 8),
        TextButton(
          onPressed: _submitting ? null : () => context.go('/register'),
          child: Text('auth.toRegister'.tr()),
        ),
        const SizedBox(height: 12),
        SocialSignInButtons(
          enabled: !_submitting,
          onBusy: (busy) => setState(() => _socialBusy = busy),
        ),
      ],
    );
  }
}
