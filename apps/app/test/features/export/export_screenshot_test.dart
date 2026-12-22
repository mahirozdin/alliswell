// The export screen in both themes (OPH-506, DESIGN §32 S8).
//
//   cd apps/app
//   flutter test --update-goldens --dart-define=screenshots=true \
//       --dart-define=shotLocale=en test/features/export/export_screenshot_test.dart
//
// Inert without the dart-define: goldens are generated output.
import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:shared_preferences/shared_preferences.dart';

import 'package:alliswell/src/features/export/ui/export_screen.dart';
import 'package:alliswell/src/i18n/i18n.dart';

import '../../design_screenshots_test.dart' show screenshotLocale;
import '../ee/support/shot.dart';

void main() {
  if (!const bool.fromEnvironment('screenshots')) return;

  setUp(() async {
    SharedPreferences.setMockInitialValues({});
    await AwI18n.instance.setLocale(screenshotLocale('en'));
  });

  for (final brightness in Brightness.values) {
    testWidgets('export — ${brightness.name}', (tester) async {
      await eeShoot(
        tester,
        brightness: brightness,
        name: 'export',
        size: const Size(780, 1100),
        screen: const ExportScreen(),
        overrides: const [],
      );
    });
  }
}
