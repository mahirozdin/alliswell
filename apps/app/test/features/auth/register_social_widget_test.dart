import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:alliswell/src/app.dart';
import 'package:alliswell/src/core/retry.dart';
import 'package:alliswell/src/features/auth/data/auth_api.dart';
import 'package:alliswell/src/features/auth/data/secret_store.dart';
import 'package:alliswell/src/features/auth/data/social_sign_in.dart';
import 'package:alliswell/src/features/auth/providers.dart';

import '../../support/sync_overrides.dart';
import '../projects/fake_api.dart';
import 'auth_flow_widget_test.dart' show wideSurface;
import 'test_support.dart';

class _FakeSocialSignIn extends SocialSignIn {
  _FakeSocialSignIn({this.cancel = false});

  final bool cancel;

  @override
  Future<String> googleIdToken() async {
    if (cancel) throw const SocialSignInCancelled();
    return 'google-id-token-1';
  }
}

/// OPH-502 — the sign-up screen offers the same Google / Apple buttons as
/// sign-in, under the same rules.
void main() {
  Future<void> openRegister(
    WidgetTester tester, {
    required Map<String, bool> providers,
    FakeHandler? oauth,
    SocialSignIn? social,
  }) async {
    await wideSurface(tester);
    SharedPreferences.setMockInitialValues({});
    await tester.pumpWidget(
      ProviderScope(
        retry: awRetry,
        overrides: [
          ...syncTestOverrides(),
          secretStoreProvider.overrideWithValue(InMemorySecretStore()),
          authApiProvider.overrideWithValue(
            AuthApi(
              fakeDio(
                FakeHttpClientAdapter((options, body) async {
                  if (options.path == '/api/v1/auth/providers') {
                    return jsonBody(200, providers);
                  }
                  return oauth?.call(options, body) ??
                      fail('no request expected: ${options.path}');
                }),
              ),
            ),
          ),
          apiClientProvider.overrideWithValue(
            fakeDio(FakeHttpClientAdapter(FakeApi().handle)),
          ),
          socialSignInProvider.overrideWithValue(social ?? _FakeSocialSignIn()),
        ],
        child: const AllisWellApp(),
      ),
    );
    await tester.pumpAndSettle();
    await tester.tap(find.text('New here? Create an account'));
    await tester.pumpAndSettle();
    expect(find.text('Create your account'), findsOneWidget);
  }

  final google = find.byKey(const Key('sign-in-google'));

  Future<void> tapGoogle(WidgetTester tester) async {
    await tester.ensureVisible(google);
    await tester.tap(google);
    await tester.pumpAndSettle();
  }

  testWidgets('a server with Google configured offers it', (tester) async {
    await openRegister(tester, providers: {'google': true, 'apple': true});
    expect(google, findsOneWidget);
    // Apple's button belongs to Apple platforms only, as on sign-in.
    expect(find.byKey(const Key('sign-in-apple')), findsNothing);
  });

  testWidgets('a server that offers neither — nothing configured, or sign-ups '
      'closed — shows no button and no orphan "or"', (tester) async {
    await openRegister(tester, providers: {'google': false, 'apple': false});
    expect(google, findsNothing);
    expect(find.text('or'), findsNothing);
    expect(find.text('Create account'), findsOneWidget);
  });

  testWidgets('a new account made with Google lands on Home', (tester) async {
    await openRegister(
      tester,
      providers: {'google': true, 'apple': false},
      oauth: (options, body) async {
        expect(options.path, '/api/v1/auth/oauth');
        expect(body?['provider'], 'google');
        expect(body?['idToken'], 'google-id-token-1');
        return jsonBody(201, {...sessionJson(), 'created': true});
      },
    );
    await tapGoogle(tester);
    expect(find.text('No tasks yet'), findsOneWidget);
  });

  testWidgets('a server that refuses the sign-up says so and stays', (
    tester,
  ) async {
    await openRegister(
      tester,
      providers: {'google': true, 'apple': false},
      oauth: (options, body) async => jsonBody(403, {
        'statusCode': 403,
        'code': 'AUTH_SIGN_IN_REFUSED',
        'message': 'refused',
      }),
    );
    await tapGoogle(tester);
    expect(find.byKey(const Key('social-sign-in-error')), findsOneWidget);
    expect(find.text('Create your account'), findsOneWidget);
  });

  testWidgets('backing out of the provider sheet is not an error', (
    tester,
  ) async {
    await openRegister(
      tester,
      providers: {'google': true, 'apple': false},
      social: _FakeSocialSignIn(cancel: true),
    );
    await tapGoogle(tester);
    expect(find.byKey(const Key('social-sign-in-error')), findsNothing);
    expect(find.text('Create your account'), findsOneWidget);
  });
}
