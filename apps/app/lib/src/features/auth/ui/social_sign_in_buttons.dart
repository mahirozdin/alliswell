import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';

import '../../../i18n/i18n.dart';
import '../data/social_sign_in.dart';
import '../providers.dart';
import 'second_factor_prompt.dart';

/// "Continue with Google / Apple", shared by the sign-in and register screens.
///
/// Apple's own rule shapes the layout: an app offering a third-party social
/// login on Apple platforms **must** also offer Sign in with Apple, and it must
/// not be visually subordinate. So on iOS/macOS both buttons render at the same
/// weight, with Apple first — and on Android the Apple button is absent, because
/// the web fallback there needs a Services ID this deployment may not have.
class SocialSignInButtons extends ConsumerStatefulWidget {
  const SocialSignInButtons({
    super.key,
    this.enabled = true,
    this.onBusy,
    this.onSignedIn,
  });

  /// False while the screen's own password request runs, and [onBusy] tells
  /// the screen when one of these does: one submission at a time.
  final bool enabled;
  final ValueChanged<bool>? onBusy;

  /// Called after the AllisWell session exists. The router usually reacts to the
  /// session itself, so this is for extras like the first-run tour.
  final void Function({required bool created})? onSignedIn;

  @override
  ConsumerState<SocialSignInButtons> createState() =>
      _SocialSignInButtonsState();
}

class _SocialSignInButtonsState extends ConsumerState<SocialSignInButtons> {
  SocialProvider? _busy;
  String? _error;

  void _setBusy(SocialProvider? provider) {
    if (!mounted || _busy == provider) return;
    setState(() => _busy = provider);
    widget.onBusy?.call(provider != null);
  }

  Future<void> _start(SocialProvider provider) async {
    setState(() => _error = null);
    _setBusy(provider);
    try {
      final social = ref.read(socialSignInProvider);
      final idToken = switch (provider) {
        SocialProvider.google => await social.googleIdToken(),
        SocialProvider.apple => await social.appleIdToken(),
      };
      if (!mounted) return;
      // The token is fetched ONCE. If the account has an authenticator the
      // server answers AUTH_MFA_REQUIRED and the prompt re-sends this same
      // token with the code — the provider's sheet is not shown again
      // (OPH-381).
      final session = await signInWithSecondFactor(
        context,
        (totpCode) => ref
            .read(authRepositoryProvider)
            .signInWithProvider(
              provider: provider.wire,
              idToken: idToken,
              totpCode: totpCode,
            ),
        onPrompt: () => _setBusy(null),
      );
      if (!mounted || session == null) return;
      widget.onSignedIn?.call(created: session.created);
    } on SocialSignInCancelled {
      // Backing out is not a failure; showing an error for it would be rude.
      return;
    } on SocialSignInFailed catch (error) {
      if (mounted) setState(() => _error = error.message);
    } on Object {
      // Anything from our own API — a refused token, an unconfigured provider,
      // an e-mail already taken. The message is deliberately generic here; the
      // server's own reason is surfaced by the shared error mapper.
      if (mounted) setState(() => _error = 'auth.socialFailed'.tr());
    } finally {
      _setBusy(null);
    }
  }

  @override
  Widget build(BuildContext context) {
    final busy = _busy != null || !widget.enabled;
    // OPH-392 (E-23): the server decides too. Nothing until it has answered —
    // a Google button that appears and then vanishes is worse than one that
    // arrives a moment late — and an answer it could not give keeps the
    // platform rule alone.
    final server = ref.watch(serverSignInProvidersProvider);
    if (!server.hasValue) return const SizedBox.shrink();
    final offered = server.value;
    final buttons = <Widget>[
      if (SocialSignIn.appleAvailable && (offered?.apple ?? true))
        _SocialButton(
          key: const Key('sign-in-apple'),
          label: 'auth.continueWithApple'.tr(),
          icon: Icons.apple,
          busy: _busy == SocialProvider.apple,
          onPressed: busy ? null : () => _start(SocialProvider.apple),
        ),
      if (SocialSignIn.googleAvailable && (offered?.google ?? true))
        _SocialButton(
          key: const Key('sign-in-google'),
          label: 'auth.continueWithGoogle'.tr(),
          icon: Icons.g_mobiledata,
          busy: _busy == SocialProvider.google,
          onPressed: busy ? null : () => _start(SocialProvider.google),
        ),
    ];
    // Windows and Linux have neither provider: no orphan "or" divider there.
    if (buttons.isEmpty) return const SizedBox.shrink();

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Row(
          children: [
            const Expanded(child: Divider()),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 12),
              child: Text(
                'auth.or'.tr(),
                style: Theme.of(context).textTheme.bodySmall,
              ),
            ),
            const Expanded(child: Divider()),
          ],
        ),
        const SizedBox(height: 16),
        for (final (i, button) in buttons.indexed) ...[
          if (i > 0) const SizedBox(height: 10),
          button,
        ],
        if (_error != null) ...[
          const SizedBox(height: 12),
          Text(
            _error!,
            key: const Key('social-sign-in-error'),
            textAlign: TextAlign.center,
            style: TextStyle(color: Theme.of(context).colorScheme.error),
          ),
        ],
      ],
    );
  }
}

class _SocialButton extends StatelessWidget {
  const _SocialButton({
    super.key,
    required this.label,
    required this.icon,
    required this.busy,
    required this.onPressed,
  });

  final String label;
  final IconData icon;
  final bool busy;
  final VoidCallback? onPressed;

  @override
  Widget build(BuildContext context) {
    return OutlinedButton.icon(
      onPressed: onPressed,
      // 48 high like every other control here (DESIGN G4).
      style: OutlinedButton.styleFrom(minimumSize: const Size.fromHeight(48)),
      icon: busy
          ? const SizedBox(
              width: 18,
              height: 18,
              child: CircularProgressIndicator(strokeWidth: 2),
            )
          : Icon(icon, size: 22),
      label: Text(label),
    );
  }
}
