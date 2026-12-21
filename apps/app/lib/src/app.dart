import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_slidable/flutter_slidable.dart';

import 'core/app_liveness.dart';
import 'features/ee/new_ticket_providers.dart';
import 'features/ee/ticket_drafts_providers.dart';
import 'features/quick_access/ui/quick_access_bubble_host.dart';
import 'i18n/i18n.dart';
import 'notifications/providers.dart' show pushTapsProvider;
import 'router.dart';
import 'search/ui/global_search_entry.dart';
import 'features/notes/markdown/markdown_forge_adapters.dart';
import 'theme/theme.dart';
import 'theme/tokens.dart';

export 'theme/theme.dart' show kSeedColor;

/// The app root. A [ListenableBuilder] on [AwI18n.instance] rebuilds the
/// `MaterialApp` when the language changes (Epic 11, ADR-0009) so every `.tr()`
/// re-resolves and Material/Cupertino re-localize. The `MaterialApp` is built
/// INSIDE the builder (not handed in as a const child, which Flutter would skip
/// rebuilding). Translations load synchronously before `runApp` (`AwI18n.boot()`
/// in `main()`; `test/flutter_test_config.dart` for tests), so there is no
/// first-frame flicker and widget tests need no async gymnastics.
class AllisWellApp extends ConsumerWidget {
  const AllisWellApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final router = ref.watch(routerProvider);
    // OPH-318: a background refresh must not sync the same replica the running
    // app is already syncing. Watched here, not under a sign-in gate: whether
    // the app is running is not a question about a session.
    ref.watch(appLivenessTrackerProvider);
    // OPH-503: a tap on a server push, heard from the first frame on.
    ref.watch(pushTapsProvider);
    // EE-225 / N2 (UI-AUDIT retest): the draft courier carries a request
    // written offline in this person's own workspace while another is on
    // screen, and `sentDraftsProvider` notices when one becomes a request.
    // They hung off the home shell, which is not built under a page opened
    // by its address — "my requests" after a reload — so a draft waited there
    // until somebody pressed "try again". Listened, not watched: nothing here
    // redraws when they change. Both are inert while signed out.
    ref.listen(draftCourierProvider, (_, _) {});
    ref.listen(sentDraftsProvider, (_, _) {});
    return ListenableBuilder(
      listenable: AwI18n.instance,
      builder: (context, _) => MaterialApp.router(
        onGenerateTitle: (context) => 'app.title'.tr(),
        debugShowCheckedModeBanner: false,
        theme: buildAwTheme(Brightness.light),
        darkTheme: buildAwTheme(Brightness.dark),
        themeMode: ThemeMode.system,
        // App strings come from AwI18n (`.tr()`); these delegates localize the
        // built-in Material/Cupertino widgets and the Flutter Quill editor
        // (OPH-044) for the active locale.
        locale: AwI18n.instance.locale,
        supportedLocales: awSupportedLocales,
        localizationsDelegates: const [
          GlobalMaterialLocalizations.delegate,
          GlobalWidgetsLocalizations.delegate,
          GlobalCupertinoLocalizations.delegate,
        ],
        // OPH-194: the aurora is NO LONGER painted here. A single wash below the
        // Navigator plus ~50 %-opaque scaffolds meant every route was
        // see-through to the route beneath it, which is what made transitions
        // look stuck. Each route paints its own now (`AwPageBackground` in
        // router.dart); what stays here is a solid floor so a transition can
        // never flash black, and `SlidableAutoCloseBehavior` — a group
        // notification ancestor, so ONE above the router makes every
        // swipe-to-delete row in the app close when another opens (OPH-184).
        // OPH-200: the quick-access bubble hangs HERE, the one layer above
        // every route — the shell's own Stack sits inside a route, so a button
        // there would disappear on task detail and settings, which is exactly
        // where a navigation shortcut is worth having. The host gates itself
        // (phone width, setting on, list non-empty, no modal) and otherwise
        // returns the child untouched.
        // `AwMarkdownScope` supplies markdown_forge's three seams — tokens,
        // strings and the image resolver (OPH-274). Mounted at the root rather
        // than per-screen because six surfaces render markdown and a missing
        // scope degrades SILENTLY to the package's defaults: English labels
        // and an unresolvable `alliswell://file/{id}`, which looks like a
        // broken image rather than a missing provider.
        // OPH-391 (U-43): the status bar follows the theme (`AwSystemOverlay`).
        builder: (context, child) => AwSystemOverlay(
          child: SlidableAutoCloseBehavior(
            child: ColoredBox(
              color: context.awTokens.auroraTop,
              child: AwMarkdownScope(
                // OPH-374: ⌘K/Ctrl+K and the recents tracker, above every
                // route — and above the bubble, so the palette's shortcut
                // works wherever the person is (ADR-0055).
                child: AwGlobalSearchHost(
                  child: QuickAccessBubbleHost(
                    child: child ?? const SizedBox.shrink(),
                  ),
                ),
              ),
            ),
          ),
        ),
        routerConfig: router,
      ),
    );
  }
}
