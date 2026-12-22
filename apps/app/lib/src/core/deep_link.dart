/// The `alliswell://` URL contract (OPH-189, ADR-0016).
///
/// The scheme has existed since ADR-0003, but only as a MARKER — the string we
/// write into a calendar event so the backend can map it back to a task.
/// Nothing consumed it, while three surfaces produced it: the home-screen
/// widgets (`alliswell://open`), note embeds (`alliswell://file/{id}`) and
/// calendar events (`alliswell://task/{id}`). Round 10 hit the consequence:
/// tapping the widget produced **"No route for alliswell://open/"**.
///
/// The rule that shapes everything here: **a URL is untrusted input.** It can
/// arrive from a calendar event synced out of somebody else's invite, from a
/// note another device wrote, from a link in an email. So this table only ever
/// NAVIGATES. Writes travel over signed App Intents into the App Group queue
/// (OPH-188) and never over a URL — `alliswell://complete?id=…` is deliberately
/// absent and must stay absent.
library;

/// The scheme this app answers to. Registered with both operating systems
/// (`CFBundleURLTypes`, the Android `intent-filter`); without that the OS never
/// launches us and the failure is silent.
const String kAwScheme = 'alliswell';

/// The query parameter that asks Home to open its "new task" sheet (OPH-333).
const String kAwAddParam = 'add';

/// Where the widget's "+" (`alliswell://add`) lands: Home, with the SAME sheet
/// the Home FAB opens. The parameter is a one-shot REQUEST, not a state: the
/// router turns it into a flag Home consumes, and the location into plain
/// Home (see the router's redirect and `homeCreateRequestProvider`).
const String kAwQuickAddLocation = '/home?$kAwAddParam=1';

/// The query parameter that asks Home to select a calendar day (v5 widget
/// event rows): `/home?day=2026-10-20`.
const String kAwDayParam = 'day';

/// The query parameter that asks Home to show its month grid on today's
/// month (OPH-495, the calendar widget's tap): `/home?calendar=1`.
const String kAwCalendarParam = 'calendar';

/// Where `alliswell://calendar` lands. Like `?add=1` a one-shot REQUEST: the
/// router clears the day selection, shows the month grid and leaves plain
/// Home.
const String kAwCalendarLocation = '/home?$kAwCalendarParam=1';

/// `yyyy-MM-dd` of a local calendar day — the one spelling a widget event
/// row's `day` field and `alliswell://day/<day>` share.
String awDayParam(DateTime day) =>
    '${day.year.toString().padLeft(4, '0')}-'
    '${day.month.toString().padLeft(2, '0')}-'
    '${day.day.toString().padLeft(2, '0')}';

final RegExp _dayParam = RegExp(r'^(\d{4})-(\d{2})-(\d{2})$');

/// The local day [raw] names, or null unless it is a REAL `yyyy-MM-dd` date.
/// A URL is untrusted input: `2026-02-31` is not "March 3rd", it is nothing.
DateTime? awParseDayParam(String? raw) {
  if (raw == null) return null;
  final match = _dayParam.firstMatch(raw);
  if (match == null) return null;
  final year = int.parse(match.group(1)!);
  final month = int.parse(match.group(2)!);
  final dayOfMonth = int.parse(match.group(3)!);
  final day = DateTime(year, month, dayOfMonth);
  if (day.year != year || day.month != month || day.day != dayOfMonth) {
    return null;
  }
  return day;
}

/// Crockford base32 (ULID) — no I, L, O or U, so a typo cannot masquerade as a
/// valid id. Anything that fails this is not routed.
final RegExp _ulid = RegExp(r'^[0-9ABCDEFGHJKMNPQRSTVWXYZ]{26}$');

/// Whether [raw] may stand in a route: the rule every link here obeys.
bool awIsUlid(String raw) => _ulid.hasMatch(raw);

/// Resolves an incoming URL to an in-app location, or null when there is
/// nothing sensible to do with it.
///
/// Null is NOT an error state: the sender may be a newer version of the app, or
/// a stale link from an older one. The caller opens normally instead of showing
/// a failure the user cannot act on.
String? awRouteForUri(Uri uri) {
  if (uri.scheme != kAwScheme) return null;
  // `alliswell://open` parses with host 'open' and no path; `alliswell:///x`
  // parses with an empty host. Treat the first segment as the verb either way.
  final segments = [
    if (uri.host.isNotEmpty) uri.host,
    ...uri.pathSegments.where((s) => s.isNotEmpty),
  ];
  if (segments.isEmpty) return null;

  switch (segments.first) {
    case 'open':
      // Extra segments mean a URL we do not understand — open Home rather than
      // guess, but only for the bare form.
      return segments.length == 1 ? '/home' : null;
    case 'add':
      // OPH-333: the widget's "+". A NAVIGATION, not a write — it opens the
      // create sheet and nothing exists until the person saves. It takes NO
      // parameters on purpose: a link must not be able to put words into the
      // title field (a URL is untrusted input — see the top of this file).
      return segments.length == 1 && uri.query.isEmpty
          ? kAwQuickAddLocation
          : null;
    case 'day':
      // v5 widget event rows: Home with that day selected. A NAVIGATION only —
      // the date is validated and re-spelled, never passed through.
      if (segments.length != 2 || uri.query.isNotEmpty) return null;
      final day = awParseDayParam(segments[1]);
      if (day == null) return null;
      return '/home?$kAwDayParam=${awDayParam(day)}';
    case 'calendar':
      // OPH-495: the calendar widget's tap; a navigation, no parameters. No
      // month either: the widget always shows the current month, and the
      // grid opens on it once no day is selected.
      return segments.length == 1 && uri.query.isEmpty
          ? kAwCalendarLocation
          : null;
    case 'task':
      if (segments.length != 2 || !_ulid.hasMatch(segments[1])) return null;
      return '/tasks/${segments[1]}';
    case 'asset':
      // EE-194. What a printed QR label carries. The app's own scheme rather
      // than https: a phone with the app opens the card directly, and one
      // without it does nothing at all rather than landing on a page that
      // asks somebody in a machine hall to log in.
      if (segments.length != 2 || !_ulid.hasMatch(segments[1])) return null;
      return '/assets/${segments[1]}';
    case 'ticket':
      // EE-251: one request. Same guard as `asset` — a URL is untrusted input,
      // and only a ULID becomes a route.
      if (segments.length != 2 || !_ulid.hasMatch(segments[1])) return null;
      return '/tickets/${segments[1]}';
    case 'file':
      if (segments.length != 2 || !_ulid.hasMatch(segments[1])) return null;
      // Files has no per-file route BY DECISION (OPH-199/203): a file's
      // "page" in this app is its action sheet, not a screen, so the section
      // is the honest destination for a link that arrives from outside.
      return '/files';
    default:
      return null;
  }
}

/// The periodic alarm refresh (OPH-321): the background dispatcher's third
/// caller, after the widget's two buttons.
///
/// A host on the SAME scheme rather than a second entry point, because the
/// app already has a background dispatcher registered and a second one would
/// mean a second plugin, a second Kotlin worker and a second thing to forget
/// to tree-shake-proof.
const kAwAlarmRefreshHost = 'refresh-alarms';

/// The URL that asks for one background refresh turn.
Uri awAlarmRefreshUri() => Uri(scheme: kAwScheme, host: kAwAlarmRefreshHost);

bool awIsAlarmRefresh(Uri uri) =>
    uri.scheme == kAwScheme && uri.host == kAwAlarmRefreshHost;

/// True for URLs this app owns but does not route — the widget's background
/// action, which is handled by the App Intent queue long before anything
/// reaches the router, and the alarm refresh. Kept explicit so a future reader
/// sees that the omission is a decision, not an oversight (ADR-0016).
///
/// `add` USED to be listed here and never had a caller: a background "add"
/// needs a title, which a widget button cannot supply. OPH-333 made it what it
/// always had to be — a navigation into the create sheet, routed above.
bool awIsBackgroundAction(Uri uri) =>
    uri.scheme == kAwScheme &&
    (uri.host == 'complete' || uri.host == kAwAlarmRefreshHost);

/// The iOS share extension's callback scheme: `ShareMedia-<host bundle id>`
/// (OPH-298, amends ADR-0029).
///
/// `RSIShareViewController.redirectToHostApp()` opens
/// `ShareMedia-<bundle id>:share` AFTER it has written the App Group.
/// ADR-0029 measured that open as a no-op on iOS 18 and built the App Group
/// drain because of it — but on iOS 26 it ARRIVES, and under the UIScene
/// lifecycle no plugin claims it, so Flutter hands the URL to the router as a
/// plain LOCATION. It matched no route, so the share ended on the error screen
/// ("Bu bağlantı … bir yere gitmiyor") — worse than the silence it replaced,
/// because that screen lives OUTSIDE the shell and the shell is what drains
/// the payload.
///
/// So this is not a destination, it is a NUDGE: the shared text never travels
/// in the URL (it is in the App Group), and the only thing the app owes this
/// URL is to come forward without an error.
///
/// Matched on the prefix alone, deliberately. The suffix is the host bundle id,
/// which differs per flavor, and the worst a forged `sharemedia-…:` link can
/// achieve is Home — this table only ever navigates.
const String kAwShareCallbackPrefix = 'sharemedia-';

/// True for the share extension's callback URL. `Uri` lowercases the scheme
/// and so does iOS on delivery; the extra `toLowerCase()` costs nothing and
/// makes the match independent of both.
bool awIsShareCallback(Uri uri) =>
    uri.scheme.toLowerCase().startsWith(kAwShareCallbackPrefix);
