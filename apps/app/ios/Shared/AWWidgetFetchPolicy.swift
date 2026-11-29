import Foundation

// The widget self-fetch policy (#50, OPH-461): WIDGETS.md §3.2 "Widget
// self-fetch contract", "The extension's turn", and decision K-11 — when the
// widget extension may ask the server for its own view, how long it backs off,
// when it reloads, and which view it draws.
//
// Pure: no UserDefaults, no Keychain, no network and no clock. The caller reads
// those and passes them in, so RunnerTests can test every rule. Foundation
// only: Runner, the iOS widget and the macOS widget compile this file (the
// macOS widget never fetches; it compiles the shared set as one).
//
// The rule that matters most: a self-fetch never undoes a change made on the
// phone that has not synced yet. The server does not know an outbox entry the
// app has not sent, or a completion from the widget's circle the app has not
// pulled from the queue (AWAlarmActionQueue), so either one keeps the app's own
// snapshot on screen.

// MARK: - App Group keys (WIDGETS.md §3.2)

/// The fetch profile Dart writes; absent = never fetch.
let kAWFetchProfileKey = "aw_widget_fetch_profile"
/// `valid` · `invalid`. Swift writes `invalid` on a 401; Dart `valid` after a mint.
let kAWTokenStateKey = "aw_widget_token_state"
let kAWTokenStateInvalid = "invalid"
/// The last 200 answer, as an `AWServerEnvelope`; never written over Dart's snapshot.
let kAWServerSnapshotKey = "aw_widget_server_snapshot"
/// UTC ms of the last 200 or 304.
let kAWFetchedAtKey = "aw_widget_fetched_at_ms"
/// Failures in a row; 0 after a success.
let kAWFetchFailuresKey = "aw_widget_fetch_failures"
/// UTC ms; no fetch before it.
let kAWBackoffUntilKey = "aw_widget_backoff_until_ms"
/// UTC ms of the last completion from the widget's circle; the extension
/// stamps it in the intent. No fetch within 90 s of it (#50, PR2-03).
let kAWCompletedAtKey = "aw_widget_completed_at_ms"
/// UTC ms when a turn's request went out; removed when it ends. While it is
/// fresh no other turn makes a request (#50): one request per interval.
let kAWFetchClaimKey = "aw_widget_fetch_claim_ms"

/// A key's text, nil when it is missing or empty. The app removes a key by
/// writing the empty string — `home_widget` 0.9.3 aborts the iOS app on a
/// null (#50, PR2-01) — so an empty value is no value (WIDGETS.md §3.2).
/// The stamps are read with `as? Int`, which an empty string already fails.
func awStoredString(_ defaults: UserDefaults, _ key: String) -> String? {
  guard let text = defaults.string(forKey: key), !text.isEmpty else { return nil }
  return text
}

// MARK: - Timing

/// No new fetch within this long of the last success while a usable server
/// view is stored: the refresh interval (#50, PR2-09). Every other turn —
/// a second widget asking seconds later, a reload after the app wrote, a
/// reload after a tap — draws the stored view at once instead of waiting up
/// to 8 s for a request whose answer would move rows under the finger.
let kAWFetchMinInterval: TimeInterval = kAWReloadInterval
/// No fetch while a completion from the circle is queued, nor within this
/// long of the last one: the reload after a tap answers at once from the
/// App Group, and the rows stay where the finger saw them (#50, PR2-03/05).
let kAWCompletionQuietInterval: TimeInterval = 90
/// How long a turn's claim on the request holds: longer than any request may
/// take (8 s, `timeoutIntervalForResource`), so a claim a killed extension
/// left behind blocks the next turn no longer than this.
let kAWFetchClaimTTL: TimeInterval = 15
/// The first backoff; each failure in a row doubles it, up to the cap.
let kAWBackoffBase: TimeInterval = 300
let kAWBackoffCap: TimeInterval = 7200
/// The widget asks to reload at most this long from now (plus the jitter).
let kAWReloadInterval: TimeInterval = 1800
/// 0–5 minutes, so devices do not all ask the server in the same second.
let kAWReloadJitterMax: TimeInterval = 300
/// Days the widget asks for: today and the next two (the v6 snapshot's days).
let kAWFetchDays = 3

// MARK: - The fetch profile (Dart writes, Swift reads)

/// `aw_widget_fetch_profile`, v1. It decodes only with every field a fetch
/// needs — above all `private`, so "Private widget" not read yet means no
/// profile and no fetch (fail-closed, the OPH-337 rule).
struct AWWidgetFetchProfile: Codable, Equatable {
  struct Scope: Codable, Equatable {
    let workspaceIds: [String]
    /// The user id when the scope is "mine"; absent when solo.
    let mineFor: String?
  }

  struct Patterns: Codable, Equatable {
    let time: String?
    let day: String?
    let dayYear: String?
    let relativeDays: Bool?
  }

  let v: Int
  /// No trailing `/`; `/api/v1/…` is appended.
  let baseUrl: String
  let scope: Scope
  /// "Private widget" as the app read it.
  let isPrivate: Bool
  let locale: String?
  let patterns: Patterns?
  let strings: [String: String]?
  /// Outbox entries the app has not sent to the server yet.
  let pendingOutbox: Int?
  /// When the app last wrote `aw_widget_snapshot`, UTC ms.
  let localWrittenAtMs: Int?

  enum CodingKeys: String, CodingKey {
    case v, baseUrl, scope, locale, patterns, strings, pendingOutbox, localWrittenAtMs
    case isPrivate = "private"
  }

  /// The profile from its stored JSON; nil when absent or incomplete.
  static func decode(_ raw: String?) -> AWWidgetFetchProfile? {
    guard let raw, let data = raw.data(using: .utf8) else { return nil }
    return try? JSONDecoder().decode(AWWidgetFetchProfile.self, from: data)
  }
}

/// The query string a profile asks `GET /widget/snapshot` with, in the
/// contract's order. The envelope keeps it: a view fetched for another scope
/// or privacy setting is not this profile's view.
func awSnapshotQuery(profile: AWWidgetFetchProfile, timeZone: String) -> String {
  let ids = profile.scope.workspaceIds.map(awQueryEscape).joined(separator: ",")
  return [
    "tz=\(awQueryEscape(timeZone))",
    "workspaceIds=\(ids)",
    "mine=\(profile.scope.mineFor == nil ? 0 : 1)",
    "private=\(profile.isPrivate ? 1 : 0)",
    "days=\(kAWFetchDays)",
  ].joined(separator: "&")
}

/// RFC 3986 unreserved characters only, so `/` in a zone id is `%2F`.
private let kAWQueryUnreserved = CharacterSet(
  charactersIn: "ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789-._~")

private func awQueryEscape(_ value: String) -> String {
  value.addingPercentEncoding(withAllowedCharacters: kAWQueryUnreserved) ?? ""
}

// MARK: - The server's view (`GET /widget/snapshot` 200 body)

/// The 200 body: language-free day views. Words, the header and every label
/// come from Dart's snapshot and profile, never from the server.
struct AWServerSnapshot: Codable {
  let v: Int
  /// The server's clock; informative only (the choice compares device clocks).
  let generatedAt: String?
  let tz: String?
  /// `days[0]` is today in `tz`.
  let days: [AWServerDay]
  /// OPH-495: the server twin's month marks (ADR-0070), the same shape as the
  /// app's. Absent from an older server; the app's own marks are kept then.
  var marks: AWMarks? = nil
}

struct AWServerDay: Codable {
  /// The local day, `yyyy-MM-dd`.
  let date: String
  let openToday: Int?
  let next: AWServerNext?
  let buckets: [AWServerBucket]?
  let views: [String: AWServerView]?
}

/// One project's own view of a day.
struct AWServerView: Codable {
  let openToday: Int?
  let next: AWServerNext?
  let buckets: [AWServerBucket]?
}

struct AWServerBucket: Codable {
  let key: String
  /// Open rows only.
  let count: Int
  /// Open entries past the rows; absent at 0.
  let more: Int?
  let items: [AWServerItem]
}

struct AWServerItem: Codable {
  let id: String
  /// Absent when the profile is private.
  let title: String?
  let done: Bool
  let priority: String?
  let projectColor: String?
  /// `"event"` for a calendar event, absent for a task.
  let kind: String?
  let day: String?
  let dueAt: String?
  let endAt: String?
  let allDay: Bool?
  /// How the row's time is spelled; absent = no label.
  let timeStyle: String?
}

struct AWServerNext: Codable {
  let id: String
  let title: String?
  let bucket: String
  let dueAt: String?
  let timeStyle: String?
}

/// `aw_widget_server_snapshot`: the last 200 answer with what the next request
/// and the choice need. `body` stays a JSON tree, so a field this build does
/// not know survives a rewrite (the OPH-187 stance).
struct AWServerEnvelope {
  /// When the device received it, UTC ms on the device's clock.
  let fetchedAtMs: Int
  let etag: String
  /// The exact query string it was fetched with.
  let query: String
  let body: [String: Any]

  init(fetchedAtMs: Int, etag: String, query: String, body: [String: Any]) {
    self.fetchedAtMs = fetchedAtMs
    self.etag = etag
    self.query = query
    self.body = body
  }

  /// The envelope from its stored JSON; nil when absent or malformed.
  init?(json raw: String?) {
    guard
      let raw, let data = raw.data(using: .utf8),
      let tree = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any],
      let fetchedAtMs = tree["fetchedAtMs"] as? Int,
      let etag = tree["etag"] as? String,
      let query = tree["query"] as? String,
      let body = tree["body"] as? [String: Any]
    else { return nil }
    self.init(fetchedAtMs: fetchedAtMs, etag: etag, query: query, body: body)
  }

  /// The JSON to store; nil when the body cannot be serialised.
  var json: String? {
    let tree: [String: Any] = [
      "fetchedAtMs": fetchedAtMs, "etag": etag, "query": query, "body": body,
    ]
    guard
      JSONSerialization.isValidJSONObject(tree),
      let data = try? JSONSerialization.data(withJSONObject: tree)
    else { return nil }
    return String(data: data, encoding: .utf8)
  }
}

/// The server's view with every completion still queued for the app laid over
/// it as done, by `awMarkSnapshotDone`'s rules (done in today's view, gone from
/// a later day's, one fewer in its bucket and the open count, `next` moved on).
/// Nil when the body does not decode or carries no day.
func awServerView(
  _ envelope: AWServerEnvelope, pendingCompletionTaskIds: [String], today: String?
) -> AWServerSnapshot? {
  var body = envelope.body
  if awApplyPendingCompletions(&body, taskIds: pendingCompletionTaskIds, today: today) {
    awRestoreMovedNext(&body)
  }
  guard
    JSONSerialization.isValidJSONObject(body),
    let data = try? JSONSerialization.data(withJSONObject: body),
    let view = try? JSONDecoder().decode(AWServerSnapshot.self, from: data),
    !view.days.isEmpty
  else { return nil }
  return view
}

/// `awMarkSnapshotDone` moves `next` to the following open row in the shape
/// Dart's snapshot uses (a drawn `time`, a `title` of "" when the row had
/// none). The server's `next` carries the row's own `dueAt` and `timeStyle`,
/// and no `title` when private: copy them from the row it names.
private func awRestoreMovedNext(_ body: inout [String: Any]) {
  guard var days = body["days"] as? [[String: Any]] else { return }
  for d in days.indices {
    awRestoreNext(in: &days[d])
    if var views = days[d]["views"] as? [String: Any] {
      for (key, value) in views {
        guard var view = value as? [String: Any] else { continue }
        awRestoreNext(in: &view)
        views[key] = view
      }
      days[d]["views"] = views
    }
  }
  body["days"] = days
}

private func awRestoreNext(in view: inout [String: Any]) {
  guard var next = view["next"] as? [String: Any], let id = next["id"] as? String else { return }
  let rows = (view["buckets"] as? [[String: Any]] ?? []).flatMap {
    $0["items"] as? [[String: Any]] ?? []
  }
  guard let row = rows.first(where: { $0["id"] as? String == id }) else { return }
  for key in ["title", "dueAt", "timeStyle"] { next[key] = row[key] }
  next.removeValue(forKey: "label")
  next.removeValue(forKey: "time")
  view["next"] = next
}

// MARK: - The choice (K-11)

/// Why the app's own snapshot is drawn.
enum AWLocalReason: Equatable {
  /// The app has written no snapshot: today's behaviour.
  case noLocalSnapshot
  /// No envelope, one fetched for another query, or a body this build cannot read.
  case noServerView
  /// The outbox holds a change the server has not seen.
  case pendingOutbox
  /// The app wrote its snapshot at or after the fetch (or its time is unknown).
  case localNewer
}

enum AWSnapshotChoice {
  /// Draw `aw_widget_snapshot`, the app's own view.
  case local(AWLocalReason)
  /// Draw the server's days, queued completions laid over them.
  case server(AWServerSnapshot)

  var localReason: AWLocalReason? {
    if case .local(let reason) = self { return reason }
    return nil
  }

  var serverView: AWServerSnapshot? {
    if case .server(let view) = self { return view }
    return nil
  }
}

/// Which view the widget draws (WIDGETS.md §3.2 step 5, decision K-11).
///
/// The app's snapshot unless every one of these holds: it exists; the envelope
/// was fetched with the current profile's `query` and decodes; the outbox is
/// empty; and the fetch is strictly newer than the app's last write. Both
/// stamps are the device's own clock — the server's `generatedAt` is never
/// compared. A self-fetch never undoes a local change.
///
/// A completion from the circle still queued does not pick the view (#50,
/// PR2-03): it is laid over whichever view wins as done, and no fetch runs
/// while it is queued (`awShouldFetch`), so the view drawn before the tap is
/// the view drawn after it — the tapped row keeps its slot, and no row moves
/// under the finger. Switching to the app's view on a tap dropped the rows
/// only the server holds, and the next tap landed on another task.
func awPickSnapshot(
  local: AWSnapshot?, localWrittenAtMs: Int?, server: AWServerEnvelope?, query: String?,
  pendingCompletionTaskIds: [String], pendingOutbox: Int, today: String?
) -> AWSnapshotChoice {
  guard local != nil else { return .local(.noLocalSnapshot) }
  guard
    let server, let query, server.query == query,
    let view = awServerView(
      server, pendingCompletionTaskIds: pendingCompletionTaskIds, today: today)
  else { return .local(.noServerView) }
  if pendingOutbox > 0 { return .local(.pendingOutbox) }
  guard let localWrittenAtMs, localWrittenAtMs < server.fetchedAtMs else {
    return .local(.localNewer)
  }
  return .server(view)
}

// MARK: - When to fetch

/// UTC ms, as the App Group stamps are written.
func awMs(_ date: Date) -> Int {
  Int((date.timeIntervalSince1970 * 1000).rounded(.down))
}

/// Whether this timeline turn may make its one request (WIDGETS.md §3.2 step 2).
///
/// Never without a snapshot from the app, a profile that decoded (with its
/// `private` flag) and a workspace to ask for, a token the Keychain gave and
/// the server has not refused. Not inside the backoff. Not while a completion
/// from the circle is queued or within 90 s of the last one (#50, PR2-03):
/// the reload after a tap answers at once, from what the App Group holds.
/// And, while a server view for this query is stored, not within the refresh
/// interval of the last success: one request per interval, however many
/// widgets ask (#50, PR2-09). Without a usable view (none yet, or one the
/// profile no longer asks for) the turn fetches. Not while another turn's
/// request is out (`fetchClaimMs`, younger than `kAWFetchClaimTTL`): two
/// widgets building their timelines at once read the same stale stamp, and
/// only the claim keeps them to one request (#50). A stamp later than any
/// honest one could be — the device clock was set back — is ignored rather
/// than blocking for as long as the clock was moved.
func awShouldFetch(
  now: Date, hasLocalSnapshot: Bool, profile: AWWidgetFetchProfile?, tokenState: String?,
  tokenReadable: Bool, lastSuccessAtMs: Int?, backoffUntilMs: Int?,
  hasServerView: Bool = true, pendingCompletion: Bool = false, completedAtMs: Int? = nil,
  fetchClaimMs: Int? = nil
) -> Bool {
  guard
    hasLocalSnapshot, let profile, !profile.scope.workspaceIds.isEmpty,
    tokenState != kAWTokenStateInvalid, tokenReadable, !pendingCompletion
  else { return false }
  let nowMs = awMs(now)
  if let until = backoffUntilMs, until > nowMs, until <= nowMs + Int(kAWBackoffCap * 1000) {
    return false
  }
  if awCompletionHoldsTheView(now: now, pendingCompletion: false, completedAtMs: completedAtMs) {
    return false
  }
  let claimMs = Int(kAWFetchClaimTTL * 1000)
  if let claim = fetchClaimMs, claim <= nowMs + claimMs, nowMs - claim < claimMs {
    return false
  }
  if hasServerView, let last = lastSuccessAtMs, last <= nowMs,
    nowMs - last < Int(kAWFetchMinInterval * 1000)
  {
    return false
  }
  return true
}

/// Whether a completion from the circle holds the drawn view where it is: one
/// is queued for the app, or the circle was pressed within the last 90 s
/// (#50, PR2-03). No turn fetches then, and an answer to a request that was
/// already out when the circle was pressed is not stored either — it would
/// move the rows under the finger (the tap moved C down a slot and put B
/// where C was). A stamp later than any honest one could be is ignored.
func awCompletionHoldsTheView(now: Date, pendingCompletion: Bool, completedAtMs: Int?) -> Bool {
  if pendingCompletion { return true }
  let nowMs = awMs(now)
  let quietMs = Int(kAWCompletionQuietInterval * 1000)
  guard let completed = completedAtMs, completed <= nowMs + quietMs else { return false }
  return nowMs - completed < quietMs
}

/// Whether a turn's fetch changed the stored server view, so the other
/// widgets on the screen reload and draw it too (#50, PR2-09): a 200 whose
/// envelope differs from the one stored before — another query, another
/// ETag, or none before. A 304, a skip or a failure changes nothing. The
/// reload cannot loop: the turns it starts fall inside the refresh interval
/// and do not fetch.
func awFetchChangedTheView(
  _ outcome: AWWidgetFetchOutcome, before: AWServerEnvelope?, after: AWServerEnvelope?
) -> Bool {
  guard outcome == .stored, let after else { return false }
  guard let before, !before.etag.isEmpty, !after.etag.isEmpty else { return true }
  return before.query != after.query || before.etag != after.etag
}

/// The backoff after a failure: min(5 min · 2ⁿ, 2 h), n = the failures in a
/// row before this one.
func awNextBackoff(_ failuresBefore: Int) -> TimeInterval {
  // 2⁵ · 5 min is already past the cap; stop doubling there.
  let steps = min(max(failuresBefore, 0), 5)
  return min(kAWBackoffBase * Double(1 << steps), kAWBackoffCap)
}

// MARK: - When to reload

/// A reload jitter, 0–5 minutes.
func awReloadJitter() -> TimeInterval {
  TimeInterval.random(in: 0...kAWReloadJitterMax)
}

private func awClampJitter(_ jitter: TimeInterval) -> TimeInterval {
  guard jitter.isFinite else { return 0 }
  return min(max(jitter, 0), kAWReloadJitterMax)
}

/// `.after` for a home-screen timeline: when the minute entries run out, but
/// no later than 30 minutes plus the jitter from now.
func awReloadDate(now: Date, clockHorizon: Date, jitter: TimeInterval) -> Date {
  min(clockHorizon, now.addingTimeInterval(kAWReloadInterval + awClampJitter(jitter)))
}

/// The midnight reload: the next 00:01 after `date`, plus the jitter, so every
/// device does not ask the server in the same minute.
func awMidnightReloadDate(after date: Date, calendar: Calendar, jitter: TimeInterval) -> Date? {
  calendar.nextDate(
    after: date, matching: DateComponents(hour: 0, minute: 1), matchingPolicy: .nextTime
  )?.addingTimeInterval(awClampJitter(jitter))
}
