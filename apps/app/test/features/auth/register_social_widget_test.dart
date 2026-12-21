import 'dart:async';

import 'package:dio/dio.dart';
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
import 'package:alliswell/src/widgets/status_views.dart';

import '../../support/sync_overrides.dart';
import '../projects/fake_api.dart';
import 'auth_flow_widget_test.dart' show wideSurface;
import 'test_support.dart';

class _FakeSocialSignIn extends SocialSignIn {
  _FakeSocialSignIn({this.cancel = false, this.sheet});

  final bool cancel;

  /// Keeps the provider's sheet open until it completes.
  final Completer<void>? sheet;

  @override
  Future<String> googleIdToken() async {
    if (cancel) throw const SocialSignInCancelled();
    await sheet?.future;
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
    bool login = false,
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
    if (login) return;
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

  // One submission at a time: the slower of two would fail on a screen the
  // faster one already closed, or sign the person in twice.
  for (final login in [false, true]) {
    final screen = login ? 'sign-in' : 'sign-up';
    final path = '/api/v1/auth/${login ? 'login' : 'register'}';
    final submit = find.byType(FilledButton);

    Future<void> fill(WidgetTester tester) async {
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Email'),
        'mahir@example.com',
      );
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Password'),
        'correct-horse-battery',
      );
    }

    testWidgets('a password $screen on a slow line holds the Google button, '
        'and gives it back when it fails', (tester) async {
      final slow = Completer<ResponseBody>();
      final sent = <String>[];
      await openRegister(
        tester,
        login: login,
        providers: {'google': true, 'apple': false},
        oauth: (options, body) async {
          sent.add(options.path);
          return options.path == path
              ? slow.future
              : jsonBody(201, {...sessionJson(), 'created': true});
        },
      );
      await fill(tester);
      await tester.tap(submit);
      await tester.pump();
      await tester.ensureVisible(google);
      await tester.tap(google, warnIfMissed: false);
      // The keyboard's own "done" is a second way to submit.
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(seconds: 1));
      expect(sent, [path]);

      slow.complete(jsonBody(500, {'statusCode': 500, 'message': 'late'}));
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
      expect(find.byType(AwInlineError), findsOneWidget);
      final button = find.descendant(
        of: google,
        matching: find.byType(OutlinedButton),
      );
      expect(tester.widget<OutlinedButton>(button).onPressed, isNotNull);
    });

    testWidgets('an open Google sheet holds the password $screen, and gives '
        'it back when it closes', (tester) async {
      final sheet = Completer<void>();
      final sent = <String>[];
      await openRegister(
        tester,
        login: login,
        providers: {'google': true, 'apple': false},
        social: _FakeSocialSignIn(sheet: sheet),
        oauth: (options, body) async {
          sent.add(options.path);
          return jsonBody(403, {
            'statusCode': 403,
            'code': 'AUTH_SIGN_IN_REFUSED',
            'message': 'refused',
          });
        },
      );
      await fill(tester);
      await tester.ensureVisible(google);
      await tester.tap(google);
      await tester.pump();
      expect(tester.widget<FilledButton>(submit).onPressed, isNull);
      await tester.testTextInput.receiveAction(TextInputAction.done);
      await tester.pump(const Duration(seconds: 1));
      expect(sent, isEmpty);

      sheet.complete();
      await tester.pumpAndSettle();
      expect(sent, ['/api/v1/auth/oauth']);
      expect(tester.widget<FilledButton>(submit).onPressed, isNotNull);
    });

    testWidgets('a password $screen that fails after the screen is gone is '
        'nobody\'s error', (tester) async {
      final slow = Completer<ResponseBody>();
      await openRegister(
        tester,
        login: login,
        providers: {'google': true, 'apple': false},
        oauth: (options, body) => slow.future,
      );
      await fill(tester);
      await tester.tap(submit);
      await tester.pump();
      await tester.pumpWidget(const SizedBox());
      slow.complete(jsonBody(500, {'statusCode': 500, 'message': 'late'}));
      await tester.pump(const Duration(seconds: 1));
      expect(tester.takeException(), isNull);
    });
  }
}
