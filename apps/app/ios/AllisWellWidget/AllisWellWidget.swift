// AllisWell home-screen widget (Epic 12, OPH-131). Renders the JSON snapshot the
// Flutter app writes to the App Group via `home_widget` (see
// apps/app/lib/src/features/widgets/). The widget does NO i18n and NO DB access —
// it draws this pre-localized snapshot. @main lives in AllisWellWidgetBundle.swift.
//
// The snapshot schema mirrors WidgetSnapshot.toJson() in widget_snapshot.dart.

import AppIntents
import SwiftUI
import WidgetKit

// MARK: - Shared identifiers (MUST match widget_host.dart)

private let kAppGroupId = "group.com.alliswell.alliswell"
private let kSnapshotKey = "aw_widget_snapshot"
private let kWidgetKind = "AllisWellWidget"

// MARK: - The header clock (OPH-253, DESIGN §31 C1–C5)
//
// MIRRORS widget_clock.dart. Both constants are pinned there by
// widget_clock_native_test.dart — change one, change both.

/// How old the entry being rendered may be before the clock is dropped (C3).
/// Its granularity is 60 s, so past 90 s at least one minute entry was never
/// drawn: the timeline is not being honoured and the number is no longer a time.
private let kAWClockStaleSeconds: TimeInterval = 90

/// How far ahead minute-granular entries are baked.
///
/// A widget cannot tick. `Text(date, style: .time)` prints the value from its
/// timeline entry and holds it; only `.relative`, `.offset` and `.timer` update
/// themselves, and none of those draws a wall clock — there is no live-clock API
/// on iOS, not even in 26. So a clock widget bakes an entry per minute, which is
/// cheap for a reason worth stating: **entries are free**. The ~40–70 reloads a
/// day are spent by ASKING for a new timeline, not by rendering one that already
/// exists. 240 minutes therefore costs 6 reloads a day, under 15% of the floor.
/// The real ceiling is not the budget but the ARCHIVE, and it bit us — see
/// `kAWArchiveBudgetBytes`.
private let kAWClockHorizonMinutes = 240

/// How many bytes of rendered timeline we allow ourselves.
///
/// MEASURED (iPhone 17 Pro Max simulator, iOS 26, OPH-253), and it is the whole
/// reason this file counts bytes instead of entries. A 241-entry systemLarge
/// timeline carrying a ten-row list archived to **16,665,560 bytes** and chronod
/// threw it away outright:
///
///     on local reload: failed with too large timeline archive 16665560
///     Error Domain=CHSErrorDomain Code=1050 "timelineReloadFailed"
///
/// The widget then never left its placeholder — two grey bars on the Home
/// Screen, no error anywhere the user could see. That is ~69 KB per entry, and
/// the number scales with the ROWS drawn, not with the entry count. So a fixed
/// horizon is a trap: the 240 entries that fit an empty widget blow the cap on a
/// full one, and the failure lands on exactly the users with the most tasks.
///
/// Half the observed cap, so a list that grows between two reloads still fits.
private let kAWArchiveBudgetBytes = 8_000_000

/// Archive cost of one entry, per visible task row, from the measurement above
/// (16,665,560 / 241 ≈ 69 KB for ten rows, plus the header and chrome).
private let kAWEntryBytesBase = 8_000
private let kAWEntryBytesPerRow = 6_100

// MARK: - Snapshot model
//
// AWSnapshot and its parts live in ios/Shared/AWSnapshotModel.swift (OPH-451),
// the day choice in ios/Shared/AWWidgetDayPick.swift: both are compiled into
// Runner too, so RunnerTests can test them.

/// Reads the latest snapshot from the shared App Group container, with every
/// completion from the circle the app has not pulled yet applied to it
/// (awLoadLocalSnapshot, ios/Shared/AWWidgetFetcher.swift).
func loadAWSnapshot() -> AWSnapshot {
  guard let defaults = UserDefaults(suiteName: kAppGroupId) else { return .empty }
  return awLoadLocalSnapshot(in: defaults, today: awToday())
}

/// What a timeline turn draws (#50, OPH-462; WIDGETS.md §3.2 "The
/// extension's turn"): the app's snapshot, or — with the app swiped away and
/// nothing changed on the phone that has not synced — the server's newer days
/// in the app's words. With `fetch`, the turn first makes its one request when
/// the contract allows it (8 s at most; any failure keeps the App Group
/// snapshot). The app's snapshot is read after the request, never before it:
/// the app may complete a task and write both while the request is out.
/// A turn whose fetch stored a new server view reloads the other widgets,
/// so two widgets on one screen draw the same view (#50, PR2-09); their
/// turns fall inside the refresh interval and do not fetch again.
/// iOS only: the macOS widget's self-fetch is a later candidate.
func loadAWDrawnSnapshot(fetch: Bool) async -> AWSnapshot {
  #if os(iOS)
    guard let fetcher = AWWidgetFetcher.live() else { return loadAWSnapshot() }
    let turn = await fetcher.turn(fetch: fetch, today: awToday)
    fetcher.session.finishTasksAndInvalidate()
    if turn.changed {
      // OPH-496: the calendar draws the same snapshot's marks.
      WidgetCenter.shared.reloadTimelines(ofKind: kWidgetKind)
      WidgetCenter.shared.reloadTimelines(ofKind: kAWCalendarWidgetKind)
    }
    return turn.snapshot
  #else
    return loadAWSnapshot()
  #endif
}

/// Today's local day as the snapshot spells it: a completion leaves the
/// later days' views and stays a done row in today's.
private func awToday() -> String {
  awDayKey(for: Date(), calendar: .current)
}

/// Round 15 (OPH-233): records the completion INSIDE the stored snapshot so
/// the tapped circle fills on the very next timeline render — the honest
/// optimistic echo of the queued completion. `awMarkSnapshotDone` mutates the
/// JSONSerialization tree, not the Codable model, so fields this widget build
/// does not know yet survive (the OPH-187 versioning stance); since OPH-451 it
/// writes every day view, the counts and the lock screen's next too.
func markAWSnapshotDone(taskId: String) {
  guard
    let defaults = UserDefaults(suiteName: kAppGroupId),
    let raw = defaults.string(forKey: kSnapshotKey),
    let data = raw.data(using: .utf8),
    var json = (try? JSONSerialization.jsonObject(with: data)) as? [String: Any]
  else { return }
  guard awMarkSnapshotDone(&json, taskId: taskId, today: awToday()) else { return }
  if let out = try? JSONSerialization.data(withJSONObject: json),
    let text = String(data: out, encoding: .utf8)
  {
    defaults.set(text, forKey: kSnapshotKey)
  }
}

// MARK: - The widget's own complete intent (round 15, OPH-233)

/// The old circle reused `AWCompleteTaskIntent` — a **LiveActivityIntent**,
/// which iOS runs IN THE MAIN APP: every tap cold-started a headless Flutter
/// process in the background. Nothing visible happened on the widget, the
/// half-born process crashed when the user then opened the app, and the
/// completion only surfaced after a force-kill relaunch (the owner's exact
/// device report). A plain `AppIntent` runs HERE in the widget extension:
/// stamp the shared snapshot, queue the real completion for the app to pull
/// (AlarmKitBridge → Dart), redraw. No app launch at all.
@available(iOS 17.0, macOS 14.0, *)
struct AWWidgetCompleteIntent: AppIntent {
  static var title: LocalizedStringResource = "Complete task"
  static var description = IntentDescription("Marks an AllisWell task done.")
  static var isDiscoverable: Bool = false

  @Parameter(title: "Task") var taskId: String

  init() {}

  init(taskId: String) {
    self.taskId = taskId
  }

  func perform() async throws -> some IntentResult {
    // Queue entry v2 (NOTIFICATIONS.md §2b.3): kept until Dart acks it.
    AWAlarmActionQueue.enqueue(action: "complete", taskIds: [taskId], origin: "widget")
    markAWSnapshotDone(taskId: taskId)
    // #50, PR2-03/05: the reload below, and every turn for 90 s, answers at
    // once from the App Group — no request, no swap of views under the finger.
    awStampWidgetCompletion(in: UserDefaults(suiteName: kAppGroupId))
    WidgetCenter.shared.reloadTimelines(ofKind: kWidgetKind)
    return .result()
  }
}

// MARK: - Timeline

struct AWEntry: TimelineEntry {
  let date: Date
  /// What this entry draws: its own day (v6, OPH-451), already narrowed to the
  /// widget's list — or, for a v5 snapshot, the top level.
  let snapshot: AWSnapshot

  /// Whether this entry is one of the minute-granular ones that may draw a
  /// clock (C3). The midnight entries beyond the horizon are not: by then the
  /// clock would be a stale number pretending to be live, and the header has to
  /// degrade to something TRUE — the date block alone.
  let showsClock: Bool

  /// The project this widget is set to (OPH-336); nil for the whole list.
  var list: AWListInfo? = nil

  /// OPH-451: the entry's day is past the last one the snapshot holds. The
  /// list is replaced by `strings.stale`, the counter and next are hidden.
  var stale = false

  /// OPH-451: `snapshot.date` is the app's header for this entry's own day;
  /// otherwise the header is derived from the entry's date (awDate(for:)).
  var ownHeader = false

  init(
    date: Date, snapshot: AWSnapshot, showsClock: Bool, list: AWListInfo? = nil,
    stale: Bool = false, ownHeader: Bool = false
  ) {
    self.date = date
    self.snapshot = snapshot
    self.showsClock = showsClock
    self.list = list
    self.stale = stale
    self.ownHeader = ownHeader
  }

  /// The entry for `date` of a widget set to `listId`: the day it draws is
  /// the one the date falls on (awEntryContent).
  init(
    date: Date, from snapshot: AWSnapshot, listId: String?, showsClock: Bool,
    calendar: Calendar = .current
  ) {
    let content = awEntryContent(snapshot, listId: listId, at: date, calendar: calendar)
    self.init(
      date: date, snapshot: content.snapshot, showsClock: showsClock, list: content.list,
      stale: content.stale, ownHeader: content.ownHeader)
  }
}

/// iOS 16's provider: the whole list, nothing to configure. iOS 17 and macOS
/// 14 use `AWIntentProvider`; both hand WidgetKit the same `awTimeline`.
struct AWProvider: TimelineProvider {
  func placeholder(in context: Context) -> AWEntry {
    AWEntry(date: Date(), snapshot: .empty, showsClock: true)
  }

  func getSnapshot(in context: Context, completion: @escaping (AWEntry) -> Void) {
    completion(AWEntry(date: Date(), from: loadAWSnapshot(), listId: nil, showsClock: true))
  }

  func getTimeline(in context: Context, completion: @escaping (Timeline<AWEntry>) -> Void) {
    #if os(iOS)
      // OPH-462: the completion-based provider wraps the one async fetch.
      let family = context.family
      Task {
        let snapshot = await loadAWDrawnSnapshot(fetch: true)
        completion(awTimeline(snapshot: snapshot, listId: nil, family: family))
      }
    #else
      completion(awTimeline(snapshot: loadAWSnapshot(), listId: nil, family: context.family))
    #endif
  }
}

/// The timeline every provider builds. OPH-336 lifted it out of `AWProvider`:
/// two providers must not grow two clocks.
///
/// OPH-451 (#50): every entry — the minute entries and the midnight ones —
/// draws its OWN day from the v6 snapshot: header, counter, lock-screen next
/// and the selected project's view. So after midnight the widget shows the new
/// day's Today list without the app running, and once the entries pass the
/// last day the app wrote, the stale line — never yesterday's list under
/// today's date. A v5 snapshot (no days) draws its top level, as before.
func awTimeline(snapshot: AWSnapshot, listId: String?, family: WidgetFamily)
  -> Timeline<AWEntry>
{
  let calendar = Calendar.current
  let start = Date()

  // Up to 240 minute entries fall on at most two days: resolve each day once.
  var byDay: [String: AWEntryContent] = [:]
  func content(at date: Date) -> AWEntryContent {
    let key = awDayKey(for: date, calendar: calendar)
    if let hit = byDay[key] { return hit }
    let made = awEntryContent(snapshot, listId: listId, at: date, calendar: calendar)
    byDay[key] = made
    return made
  }
  func entry(at date: Date, clock: Bool) -> AWEntry {
    let c = content(at: date)
    return AWEntry(
      date: date, snapshot: c.snapshot, showsClock: clock, list: c.list, stale: c.stale,
      ownHeader: c.ownHeader)
  }

  // The next few 00:01s. Round 15 (OPH-232): a single entry + one midnight
  // reload left the widget frozen for DAYS when the app was not opened. The
  // timeline carries the next four midnights, and the trailing `.after` keeps
  // the chain alive beyond them. Since v6 each draws its own day; the fourth
  // (and the third, for a snapshot written before today) is past the days the
  // app wrote and draws the stale line. The rows are still the app's honest
  // snapshot — recomputing them here would move product rules into native code
  // (DESIGN §8 W1/W9).
  var midnights: [Date] = []
  var cursor = start
  for _ in 0..<4 {
    guard
      let midnight = calendar.nextDate(
        after: cursor,
        matching: DateComponents(hour: 0, minute: 1),
        matchingPolicy: .nextTime)
    else { break }
    cursor = midnight
    midnights.append(midnight)
  }

  // OPH-336: the lock screen draws no clock and no date, so it needs none of
  // the minute entries below — one entry, the midnights (so `next` turns to
  // the new day even if the reload is deferred, OPH-451), and a reload a
  // minute past midnight to pick up whatever the app wrote last.
  if awIsAccessory(family) {
    #if os(iOS)
      // OPH-462 (#50): the self-fetch needs turns while the app is swiped
      // away — every 30 min plus a jitter, or 00:01 plus a jitter, whichever
      // comes first, so devices do not all ask the server at once.
      let midnightReload =
        awMidnightReloadDate(after: start, calendar: calendar, jitter: awReloadJitter())
        ?? start.addingTimeInterval(3600)
      let reload = awReloadDate(
        now: start, clockHorizon: midnightReload, jitter: awReloadJitter())
    #else
      let reload = midnights.first ?? start.addingTimeInterval(3600)
    #endif
    return Timeline(
      entries: [entry(at: start, clock: false)] + midnights.map { entry(at: $0, clock: false) },
      policy: .after(reload))
  }

  var entries = [entry(at: start, clock: true)]

  // How many minutes of clock this widget can afford to draw. Bytes, not
  // entries — see kAWArchiveBudgetBytes for the measurement that forced this.
  // OPH-451: an entry carries its own day only, so the cost is that day's rows;
  // the minute entries can cross one midnight, so the larger of the two days
  // the full horizon could touch is the one that has to fit.
  func rows(_ c: AWEntryContent) -> Int {
    guard !c.stale else { return 0 }
    return awDistribute(
      c.snapshot.buckets,
      budget: awRowBudget(family, titled: c.list != nil, compact: c.snapshot.isCompact))
      .reduce(0) { $0 + $1.items.count }
  }
  let horizonEnd = start.addingTimeInterval(TimeInterval(kAWClockHorizonMinutes * 60))
  let maxRows = max(rows(content(at: start)), rows(content(at: horizonEnd)))
  let bytesPerEntry = kAWEntryBytesBase + maxRows * kAWEntryBytesPerRow
  let affordable = kAWArchiveBudgetBytes / max(bytesPerEntry, 1)
  let horizon = max(15, min(kAWClockHorizonMinutes, affordable))

  // OPH-253: one entry per minute so the clock changes when the minute does.
  // Anchored to the next :00 rather than to `start` — entries built by adding
  // 60 s to "now" land 22 seconds into every minute, and a clock that flips a
  // third of a minute late is a clock that is wrong a third of the time.
  if let firstTick = calendar.nextDate(
    after: start, matching: DateComponents(second: 0), matchingPolicy: .nextTime)
  {
    for minute in 0..<horizon {
      guard
        let tick = calendar.date(byAdding: .minute, value: minute, to: firstTick)
      else { break }
      entries.append(entry(at: tick, clock: true))
    }
  }
  let clockHorizon = entries.last?.date ?? start

  // These entries carry NO clock: they are the fallback for when the reload
  // never comes, and that is precisely when a clock would be lying (C3).
  // Skip the ones the minute entries already cover, in order and in full.
  for midnight in midnights where midnight > clockHorizon {
    entries.append(entry(at: midnight, clock: false))
  }

  // Reload when the minute entries run out: 1440 / horizon times a day. An
  // empty widget affords the full 240 (6 a day); a ten-row one settles around
  // 115 (13 a day), still under a fifth of the 40–70 floor.
  #if os(iOS)
    // OPH-462 (#50): no later than 30 min plus a jitter, so the self-fetch
    // gets a turn while the app is swiped away. `.after` is the earliest
    // date, not a promise: WidgetKit's budget decides (15–60 min typically).
    return Timeline(
      entries: entries,
      policy: .after(awReloadDate(now: start, clockHorizon: clockHorizon, jitter: awReloadJitter())))
  #else
    return Timeline(entries: entries, policy: .after(clockHorizon))
  #endif
}

// MARK: - Per-widget list (OPH-336)

/// A list a widget can be set to: the whole list or one project. The names
/// are the app's (`lists` in the snapshot); this only carries them to the
/// system's configuration sheet.
@available(iOS 17.0, macOS 14.0, *)
struct AWListEntity: AppEntity {
  static var typeDisplayRepresentation: TypeDisplayRepresentation = "List"
  static var defaultQuery = AWListQuery()

  let id: String
  let name: String

  var displayRepresentation: DisplayRepresentation {
    DisplayRepresentation(title: "\(name)")
  }
}

/// What the configuration sheet offers: the lists the app wrote in its last
/// snapshot, in the app's order.
@available(iOS 17.0, macOS 14.0, *)
struct AWListQuery: EntityStringQuery {
  func entities(for identifiers: [AWListEntity.ID]) async throws -> [AWListEntity] {
    let lists = awListEntities()
    return identifiers.compactMap { id in lists.first { $0.id == id } }
  }

  func suggestedEntities() async throws -> [AWListEntity] {
    awListEntities()
  }

  /// The sheet's search field — a team workspace can have more projects than
  /// a sheet can show.
  func entities(matching string: String) async throws -> [AWListEntity] {
    awListEntities().filter { $0.name.localizedCaseInsensitiveContains(string) }
  }

  func defaultResult() async -> AWListEntity? {
    awListEntities().first
  }
}

/// Before the app has written a v4 snapshot there is one list to offer: the
/// whole one, under the only name native code may carry — a fallback, as
/// `allCaughtUp` has one.
@available(iOS 17.0, macOS 14.0, *)
private func awListEntities() -> [AWListEntity] {
  let lists = loadAWSnapshot().lists ?? []
  guard !lists.isEmpty else { return [AWListEntity(id: kAWListAll, name: "All tasks")] }
  return lists.map { AWListEntity(id: $0.id, name: $0.name) }
}

/// The widget's one setting (OPH-336). Nil — never chosen, or a project that
/// has since gone — is the whole list, which is what every widget showed
/// before there was a setting.
@available(iOS 17.0, macOS 14.0, *)
struct AWWidgetConfigIntent: WidgetConfigurationIntent {
  static var title: LocalizedStringResource = "List"
  static var description = IntentDescription("Choose which list this widget shows.")

  @Parameter(title: "List") var list: AWListEntity?

  init() {}
}

@available(iOS 17.0, macOS 14.0, *)
struct AWIntentProvider: AppIntentTimelineProvider {
  func placeholder(in context: Context) -> AWEntry {
    AWEntry(date: Date(), snapshot: .empty, showsClock: true)
  }

  func snapshot(for configuration: AWWidgetConfigIntent, in context: Context) async -> AWEntry {
    AWEntry(
      date: Date(), from: await loadAWDrawnSnapshot(fetch: false),
      listId: configuration.list?.id, showsClock: true)
  }

  func timeline(for configuration: AWWidgetConfigIntent, in context: Context) async
    -> Timeline<AWEntry>
  {
    awTimeline(
      snapshot: await loadAWDrawnSnapshot(fetch: true), listId: configuration.list?.id,
      family: context.family)
  }
}

// MARK: - Colors (mirror docs/DESIGN.md)

private func awColor(hex: String?) -> Color? {
  guard var s = hex else { return nil }
  s = s.hasPrefix("#") ? String(s.dropFirst()) : s
  guard s.count == 6, let value = UInt64(s, radix: 16) else { return nil }
  return Color(
    red: Double((value >> 16) & 0xFF) / 255,
    green: Double((value >> 8) & 0xFF) / 255,
    blue: Double(value & 0xFF) / 255)
}

/// Round 15 (OPH-232): the date header derives from the ENTRY's date so every
/// midnight timeline entry shows its own day even when the snapshot is old.
/// Weekday/month localization comes from the OS via the snapshot's locale —
/// OS date names are not product strings, so W9 stays intact. An empty
/// snapshot (no locale yet) falls back to the snapshot's own strings.
func awDate(for date: Date, locale: String) -> AWDate {
  let formatter = DateFormatter()
  formatter.locale = Locale(identifier: locale)
  formatter.dateFormat = "EEE"
  let weekday = formatter.string(from: date)
  formatter.dateFormat = "d"
  let day = formatter.string(from: date)
  formatter.dateFormat = "MMMM"
  let month = formatter.string(from: date)
  return AWDate(weekday: weekday, day: day, month: month)
}

/// The header clock's text, or nil when it must not be drawn (OPH-253, C2+C3).
///
/// Two gates, and they guard different failures. `showsClock` is the one we
/// planned for — an entry from beyond the minute horizon, where a clock was
/// never promised. The age check is the one we did not: WidgetKit can defer a
/// reload when the budget runs dry, and then it keeps re-rendering the last
/// entry it has. Without the second gate that entry's minute would sit there
/// looking authoritative for hours.
///
/// The PATTERN comes from the snapshot, not from this process. Which clock the
/// user reads — 24-hour, or 12-hour with an AM/PM marker — is a product rule
/// (W9) that the app already settled for the task rows below (OPH-174); a
/// header disagreeing with its own rows is the thing that rule exists to stop.
func awClockLabel(for entry: AWEntry, now: Date = Date()) -> String? {
  guard entry.showsClock else { return nil }
  guard now.timeIntervalSince(entry.date) <= kAWClockStaleSeconds else { return nil }
  let formatter = DateFormatter()
  formatter.locale = Locale(identifier: entry.snapshot.locale)
  if let pattern = entry.snapshot.clockFormat, !pattern.isEmpty {
    formatter.dateFormat = pattern
  } else {
    // A v2 snapshot from an older app carries no pattern. Ask the locale rather
    // than hardcoding one — guessing "HH:mm" would hand a 24-hour clock to
    // someone who set 12-hour, which is C2's exact prohibition.
    formatter.dateStyle = .none
    formatter.timeStyle = .short
  }
  return formatter.string(from: entry.date)
}

/// The date an entry's header shows. Round 15 (OPH-232): never the snapshot's
/// own date, which ages — the ENTRY's. Since v6 (OPH-451) that is the app's
/// header for the entry's own day when the snapshot holds it; otherwise the
/// OS's words for the entry's date (a v5 snapshot, or a stale day). An empty
/// snapshot (no locale yet) falls back to the snapshot's own strings.
func awHeaderDate(for entry: AWEntry) -> AWDate {
  let snap = entry.snapshot
  if entry.ownHeader || snap.generatedAt.isEmpty { return snap.date }
  return awDate(for: entry.date, locale: snap.locale)
}

/// OPH-451: what a stale entry says in place of the list — the app's words
/// (`widget.stale`); the English line is only for a snapshot without them.
func awStaleText(_ snap: AWSnapshot) -> String {
  if let text = snap.strings?["stale"], !text.isEmpty { return text }
  return "List is out of date · Open AllisWell to refresh"
}

/// The header badge's text, or nil when there is nothing to say. The COUNT and
/// its wording both come from the app (W9): native code carries no product rule
/// and no translations.
func awOpenTodayLabel(_ snap: AWSnapshot) -> String? {
  guard let count = snap.openToday, count > 0 else { return nil }
  if let label = snap.strings?["openToday"], !label.isEmpty { return label }
  // A v1 snapshot from an older app has the string table but not the phrase —
  // show the bare number rather than nothing.
  return "\(count)"
}

// MARK: - Views

struct AWDateHeader: View {
  let date: AWDate
  let clock: String?

  var body: some View {
    // OPH-187 (round 10 #4A): `.firstTextBaseline` aligned a 34 pt number's
    // baseline to a 14 pt label's, which left the month line hanging below and
    // read as a typo. Optically centred instead — and Android draws the same
    // header the same way (DESIGN §8 W6 applies W1's parity rule to LAYOUT).
    //
    // OPH-497 (owner revision): the day number and the clock share one size,
    // 40 pt bold rounded with tabular digits; the weekday and the month stack
    // beside the number in two 18 pt lines whose height together matches it.
    // The "+" and the open count left the header — the rows took the room.
    HStack(alignment: .center, spacing: 8) {
      // The date block is measured first (layoutPriority 1) and the clock
      // takes what is left, scaling down to 0.6 — a 12-hour "11:59 PM" at
      // 40 pt next to "Wednesday" on a 292 pt large card must shrink the
      // clock, not truncate the weekday (review fix).
      Text(date.day)
        .font(.system(size: 40, weight: .bold, design: .rounded))
        .monospacedDigit()
        .lineLimit(1)
        .layoutPriority(1)
      VStack(alignment: .leading, spacing: 0) {
        Text(date.weekday)
          .font(.system(size: 18, weight: .semibold))
          .lineLimit(1)
          .minimumScaleFactor(0.8)
        Text(date.month)
          .font(.system(size: 18))
          .foregroundStyle(.secondary)
          .lineLimit(1)
          .minimumScaleFactor(0.8)
      }
      .layoutPriority(1)
      Spacer(minLength: 4)
      // OPH-253: hard against the trailing edge, tabular so the minutes do
      // not jitter (C1, C2). Nil past the horizon or when stale (C3): the
      // date block alone stays true.
      if let clock {
        Text(clock)
          .font(.system(size: 40, weight: .bold, design: .rounded))
          .monospacedDigit()
          .lineLimit(1)
          .minimumScaleFactor(0.6)
      }
    }
  }
}

/// DESIGN §3.1 `primary`, mirrored natively (W1 — token parity): light
/// #0A5CFF, dark #3E9BFF — the same pair Android carries as `aw_widget_accent`.
/// Both clear the 3:1 icon floor on the widget's background (W2). One source
/// file serves iOS and macOS (OPH-335), so the dynamic color is built from
/// whichever toolkit the platform has. Internal since OPH-496: the calendar
/// widget (AWCalendarWidget.swift) draws today's circle in it.
#if canImport(UIKit)
  let awPrimary = Color(UIColor { traits in
    traits.userInterfaceStyle == .dark
      ? UIColor(red: 0x3E / 255.0, green: 0x9B / 255.0, blue: 0xFF / 255.0, alpha: 1)
      : UIColor(red: 0x0A / 255.0, green: 0x5C / 255.0, blue: 0xFF / 255.0, alpha: 1)
  })
#else
  let awPrimary = Color(NSColor(name: nil) { appearance in
    appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
      ? NSColor(red: 0x3E / 255.0, green: 0x9B / 255.0, blue: 0xFF / 255.0, alpha: 1)
      : NSColor(red: 0x0A / 255.0, green: 0x5C / 255.0, blue: 0xFF / 255.0, alpha: 1)
  })
#endif

/// The card behind the rows: the system's own background on each platform, so
/// the OS themes it (DESIGN W3 — no fake glass).
#if canImport(UIKit)
  let awWidgetBackground = Color(.systemBackground)
#else
  let awWidgetBackground = Color(nsColor: .windowBackgroundColor)
#endif

/// A color with one value per theme, from `0xRRGGBB`, built from whichever
/// toolkit the platform has (the awPrimary pattern).
private func awThemed(light: UInt32, dark: UInt32) -> Color {
  #if canImport(UIKit)
    func ui(_ hex: UInt32) -> UIColor {
      UIColor(
        red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
    return Color(UIColor { traits in traits.userInterfaceStyle == .dark ? ui(dark) : ui(light) })
  #else
    func ns(_ hex: UInt32) -> NSColor {
      NSColor(
        red: CGFloat((hex >> 16) & 0xFF) / 255, green: CGFloat((hex >> 8) & 0xFF) / 255,
        blue: CGFloat(hex & 0xFF) / 255, alpha: 1)
    }
    return Color(NSColor(name: nil) { appearance in
      appearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua ? ns(dark) : ns(light)
    })
  #endif
}

/// DESIGN `AwTokens.success` (OPH-497): a finished row's filled circle.
/// #0D7A33 on white is 5.46:1, #30D158 on the dark surface 8.42:1.
let awSuccess = awThemed(light: 0x0D7A33, dark: 0x30D158)

/// The theme's `onPrimary` (OPH-496): today's number on the calendar's
/// primary circle. Dark is NOT white — white on #3E9BFF is 2.86:1 and fails
/// I-11; #04234E on it is 5.41:1 (a deliberate deviation from the mockup).
let awOnPrimary = awThemed(light: 0xFFFFFF, dark: 0x04234E)

/// The calendar's weekend red (OPH-496, owner-approved): #D70015 on white is
/// 5.38:1, #FF6961 on the dark surface 6.03:1 — both clear 4.5:1 for text.
let awWeekendRed = awThemed(light: 0xD70015, dark: 0xFF6961)

struct AWTaskRowView: View {
  let row: AWTaskRow
  /// OPH-337: a smaller type size. The circle's frame does NOT shrink with it —
  /// its hit target is W4's, and density is not a reason to miss it.
  var compact = false
  /// OPH-451 (IOS-11): the snapshot's words, for the circle's spoken label.
  var strings: [String: String]? = nil
  var body: some View {
    if row.isEvent {
      AWEventRowView(row: row, compact: compact)
    } else {
      taskRow
    }
  }

  @ViewBuilder private var taskRow: some View {
    if #available(iOS 17.0, macOS 14.0, *), row.canCompleteInPlace {
      rowContent
        // OPH-188/189: the row opens ITS task, not just the app. Needs the
        // routing OPH-189 added — before that this URL produced "No route for …".
        .widgetURL(URL(string: "alliswell://task/\(row.id)"))
    } else {
      // #50, PR2-03: a row with no complete button — a task only the server's
      // view holds, a done one, iOS 16's — opens its task through a Link.
      // A `widgetURL` here was one of many in the widget, which WidgetKit
      // leaves undefined: the server-only row's tap opened nothing.
      Link(destination: row.taskURL) { rowContent }
    }
  }

  private var rowContent: some View {
    HStack(spacing: 8) {
      // OPH-188: the circle is a BUTTON on iOS 17+. WidgetKit performs the
      // intent in the background — no app launch — and the press lands in the
      // app-group queue OPH-182 already built. iOS 16 keeps the deep-link floor
      // (the row opens the task), which is why this is gated rather than
      // replaced. Generous hit target: the stock Reminders widget's loudest
      // complaint is completing the wrong thing by accident (DESIGN W4).
      // OPH-462: a task only the server's view holds draws the plain circle —
      // the app has no copy to complete — and its tap opens the app.
      // OPH-497: the circle's ring is the project's color (the trailing
      // project dot and the leading priority dot are gone).
      if #available(iOS 17.0, macOS 14.0, *), row.canCompleteInPlace {
        Button(intent: AWWidgetCompleteIntent(taskId: row.id)) {
          AWCheckCircle(done: row.done, ringHex: row.projectColor)
            .frame(width: 28, height: 28)
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
        // OPH-451 (IOS-11): VoiceOver read the symbol's name ("Circle").
        .accessibilityLabel(awCompleteLabel(title: row.title, strings: strings))
      } else {
        // #50, PR2-08: the same 28 pt frame as the button's, so every row's
        // circle and title start at the same inset.
        AWCheckCircle(done: row.done, ringHex: row.projectColor)
          .frame(width: 28, height: 28)
      }
      Text(row.title)
        .font(compact ? .subheadline : .callout)
        .lineLimit(1)
        .strikethrough(row.done)
      Spacer(minLength: 4)
      if let time = row.time {
        Text(time).font(.caption).foregroundStyle(.secondary).monospacedDigit()
      }
    }
  }
}

/// OPH-497: a row's completion circle, 20 pt inside its 28 pt hit frame. The
/// ring is the task's project color, or grey without one (green once done);
/// a finished task keeps its ring and fills green. A project color under 3:1
/// on the widget's surface (awRingNeedsNeutralInner) gets a thin neutral ring
/// just inside it, so the circle's boundary never disappears (I-11, W2).
struct AWCheckCircle: View {
  let done: Bool
  let ringHex: String?
  @Environment(\.colorScheme) var scheme

  var body: some View {
    let project = awColor(hex: ringHex)
    let ring = project ?? (done ? awSuccess : Color.secondary)
    ZStack {
      if done {
        Circle().fill(awSuccess).padding(3)
      }
      Circle().strokeBorder(ring, lineWidth: 2)
      if project != nil && awRingNeedsNeutralInner(hex: ringHex, dark: scheme == .dark) {
        Circle().strokeBorder(Color.secondary, lineWidth: 1).padding(2)
      }
    }
    .frame(width: 20, height: 20)
  }
}

/// v5: one calendar event. No complete button — `AWWidgetCompleteIntent` is
/// never attached here, because an event is not a task — but a calendar glyph
/// where the circle would be, and a Link that opens Home on the event's day.
struct AWEventRowView: View {
  let row: AWTaskRow
  var compact = false

  private var content: some View {
    HStack(spacing: 8) {
      Image(systemName: "calendar")
        .foregroundStyle(Color.secondary)
        .imageScale(.medium)
        .frame(width: 28, height: 28)
      // OPH-497: the task rows' type sizes, so a list reads as one.
      Text(row.title)
        .font(compact ? .subheadline : .callout)
        .lineLimit(1)
      Spacer(minLength: 4)
      if let time = row.time {
        Text(time).font(.caption).foregroundStyle(.secondary).monospacedDigit()
      }
    }
  }

  var body: some View {
    if let url = row.dayURL {
      Link(destination: url) { content }
    } else {
      content
    }
  }
}

struct AWBucketView: View {
  let bucket: AWBucket
  var compact = false
  var strings: [String: String]? = nil
  var body: some View {
    // OPH-337: compact takes its rows from the gap between them.
    VStack(alignment: .leading, spacing: compact ? 1 : 4) {
      HStack {
        Text(bucket.label.uppercased())
          .font(.caption2.weight(.bold))
          .foregroundStyle(bucket.key == "overdue" ? Color.red : Color.secondary)
        Text("\(bucket.count)")
          .font(.caption2).foregroundStyle(.secondary)
        Spacer()
      }
      ForEach(bucket.items) { AWTaskRowView(row: $0, compact: compact, strings: strings) }
      if let more = bucket.more, more > 0 {
        Text("+\(more)").font(.caption2).foregroundStyle(.secondary)
      }
    }
  }
}

struct AllisWellWidgetEntryView: View {
  @Environment(\.widgetFamily) var family
  var entry: AWEntry
  /// OPH-451 (IOS-09): the heights the medium list is fitted with, scaled
  /// with the reader's text size — a bucket label or "+N" line, and a row's
  /// text (a row is never shorter than its 28 pt circle). OPH-497: the title
  /// is `.callout` now, a 21 pt line at the default size.
  @ScaledMetric(relativeTo: .caption2) private var lineHeight: CGFloat = 14
  @ScaledMetric(relativeTo: .callout) private var rowTextHeight: CGFloat = 21

  /// OPH-497: the widget draws its own inset (the configurable widget turns
  /// the system's content margins off), tighter than the system's so the
  /// rows get the width: medium 12 sideways, 10 on top, 8 below; the larger
  /// sizes 14 / 12 / 12. Medium's height is still fitted to whole rows below.
  private var topPadding: CGFloat { family == .systemMedium ? 10 : 12 }
  private var bottomPadding: CGFloat { family == .systemMedium ? 8 : 12 }
  private var horizontalPadding: CGFloat { family == .systemMedium ? 12 : 14 }

  /// The buckets this entry draws. Medium has no header to give way, so its
  /// rows are fitted to the height it has (only whole rows, IOS-09); the
  /// larger sizes keep their measured budgets.
  private func shownBuckets(_ snap: AWSnapshot, height: CGFloat) -> [AWBucket] {
    let budget = awRowBudget(family, titled: entry.list != nil, compact: snap.isCompact)
    guard family == .systemMedium else { return awDistribute(snap.buckets, budget: budget) }
    var metrics = AWListMetrics.standard(compact: snap.isCompact)
    metrics.line = Double(lineHeight)
    metrics.row = max(28, Double(rowTextHeight))
    return awFitBuckets(
      snap.buckets, budget: budget, height: Double(height - topPadding - bottomPadding),
      titled: entry.list != nil, metrics: metrics)
  }

  var body: some View {
    let snap = entry.snapshot
    // OPH-253, measured on device: a full list is TALLER than a systemLarge
    // card, and an oversized child centres itself — so the widget was losing
    // pixels at BOTH ends, and the top end is where the header lives. The day
    // number came out sliced in half and the new clock was cut off the card
    // entirely: shipped, rendered, and invisible.
    //
    // `.frame(maxHeight: .infinity, alignment: .top)` does NOT fix this — a max
    // frame only ever GROWS to the proposal; when the child is bigger the frame
    // reports the child's size and there is nothing left for the alignment to
    // do. Clamping to the geometry's exact height is what makes `.top` bite,
    // and it decides WHICH end loses when something has to. It must be the
    // bottom: the list already has a vocabulary for being cut short ("+N"), and
    // the header does not.
    GeometryReader { geo in
      // OPH-497: no "+" column on medium any more — the list takes the width.
      VStack(alignment: .leading, spacing: snap.isCompact ? 4 : 8) {
        if family != .systemMedium {
          AWDateHeader(date: awHeaderDate(for: entry), clock: awClockLabel(for: entry))
        }
        // OPH-336: a widget set to one project names it — two widgets set
        // to two projects have to be told apart at a glance. The whole
        // list draws no title, exactly as before there was a choice.
        if let list = entry.list {
          AWListTitle(list: list)
        }
        if entry.stale {
          // OPH-451: past the last day the app wrote. The old list is not
          // drawn under this date; the header above stays true.
          Spacer()
          Text(awStaleText(snap))
            .font(.subheadline).foregroundStyle(.secondary)
            .multilineTextAlignment(.center)
            .frame(maxWidth: .infinity, alignment: .center)
          Spacer()
        } else if snap.buckets.isEmpty {
          Spacer()
          Text(snap.strings?["allCaughtUp"] ?? "All caught up")
            .font(.subheadline).foregroundStyle(.secondary)
            .frame(maxWidth: .infinity, alignment: .center)
          Spacer()
        } else {
          ForEach(shownBuckets(snap, height: geo.size.height)) {
            AWBucketView(bucket: $0, compact: snap.isCompact, strings: snap.strings)
          }
        }
        // OPH-451: no trailing Spacer — the frame below already pins the
        // list to the top, and the spacer's gap cost medium a whole row.
      }
      .frame(maxWidth: .infinity, alignment: .leading)
      .padding(.horizontal, horizontalPadding)
      .padding(.top, topPadding)
      .padding(.bottom, bottomPadding)
      .frame(width: geo.size.width, height: geo.size.height, alignment: .top)
    }
    .widgetURL(URL(string: "alliswell://open"))
  }
}

/// How many task rows a size draws. A free function rather than a view property
/// because `awTimeline` needs it too: the number of rows is what decides how
/// many minute entries fit in the archive (kAWArchiveBudgetBytes).
///
/// OPH-336: a widget set to one project pays for its title line with a row —
/// otherwise the geometry clamp above cuts the last row in half.
///
/// OPH-337: compact rows are 29 pt apart instead of 32 (the 28 pt circle stays,
/// the 4 pt gap becomes 1), so the SAME height holds `normal × 32 / 29` rows,
/// rounded down: 4 → 4, 10 → 11, 18 → 19. Derived from the measured normal
/// budgets rather than guessed — a row too many is cut in half at the bottom.
func awRowBudget(_ family: WidgetFamily, titled: Bool = false, compact: Bool = false) -> Int {
  let rows: Int
  switch family {
  case .systemMedium: rows = 4
  case .systemLarge: rows = compact ? 11 : 10
  default: rows = compact ? 19 : 18
  }
  return titled ? rows - 1 : rows
}

/// The lock screen's families (OPH-336). They exist on iOS only — macOS marks
/// them unavailable, so every mention sits behind `os(iOS)`.
func awIsAccessory(_ family: WidgetFamily) -> Bool {
  #if os(iOS)
    switch family {
    case .accessoryCircular, .accessoryRectangular, .accessoryInline: return true
    default: return false
    }
  #else
    return false
  #endif
}

// `awDistribute` and the medium fit live in ios/Shared/AWWidgetDayPick.swift
// (OPH-451), compiled into Runner too so RunnerTests can drive them.

/// OPH-336: the name of the project a widget is set to, above its rows, in
/// the project's own color.
struct AWListTitle: View {
  let list: AWListInfo
  var body: some View {
    HStack(spacing: 6) {
      if let color = awColor(hex: list.color) {
        Circle().fill(color).frame(width: 8, height: 8)
      }
      Text(list.name)
        .font(.caption.weight(.semibold))
        .lineLimit(1)
    }
  }
}

// MARK: - Lock screen (OPH-336, iOS 16+)

#if os(iOS)
  /// The rectangle: the next task, in the app's words. The heading is the
  /// list's name when the widget is set to one, "Up next" otherwise; under the
  /// title, its bucket and time ("Overdue · 10 Jul", "Today · 14:30") — on a
  /// lock screen drawn in one tint, the WORD is what says it is late.
  struct AWAccessoryRectangularView: View {
    let entry: AWEntry

    var body: some View {
      let snap = entry.snapshot
      VStack(alignment: .leading, spacing: 0) {
        Text(entry.list?.name ?? snap.strings?["upNext"] ?? "Up next")
          .font(.caption.weight(.semibold))
          .lineLimit(1)
          .widgetAccentable()
        if entry.stale {
          // OPH-451: no next task from another day under today.
          Text(awStaleText(snap))
            .font(.headline)
            .lineLimit(2)
        } else if let next = snap.next {
          Text(next.title)
            .font(.headline)
            .lineLimit(1)
          Text([next.label, next.time].compactMap { $0 }.joined(separator: " · "))
            .font(.caption)
            .monospacedDigit()
            .lineLimit(1)
        } else {
          Text(snap.strings?["allCaughtUp"] ?? "All caught up")
            .font(.headline)
            .lineLimit(2)
        }
      }
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
      // The rectangle IS the next task: tapping it opens that task.
      .widgetURL(URL(string: snap.next.map { "alliswell://task/\($0.id)" } ?? "alliswell://open"))
    }
  }

  /// The circle: how much is on the person today — the header badge's number
  /// (overdue + due today, open only), counted by the app. A tick at zero: a
  /// circle reading "0" is noise, the badge's own rule (W9).
  struct AWAccessoryCircularView: View {
    let entry: AWEntry

    var body: some View {
      let count = entry.snapshot.openToday ?? 0
      ZStack {
        AccessoryWidgetBackground()
        if entry.stale {
          // OPH-451: no count from another day; a tick would claim "done".
          Image(systemName: "arrow.clockwise").font(.title3.weight(.semibold))
        } else if count > 0 {
          VStack(spacing: 0) {
            Image(systemName: "checklist").font(.caption)
            Text("\(count)")
              .font(.title3.weight(.semibold))
              .monospacedDigit()
              .minimumScaleFactor(0.5)
              .lineLimit(1)
          }
        } else {
          Image(systemName: "checkmark").font(.title3.weight(.semibold))
        }
      }
      .widgetAccentable()
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(
        entry.stale
          ? awStaleText(entry.snapshot)
          : awOpenTodayLabel(entry.snapshot) ?? entry.snapshot.strings?["allCaughtUp"] ?? "")
      .widgetURL(URL(string: "alliswell://open"))
    }
  }
#endif

/// OPH-497: the configurable widget turns the system's content margins off so
/// the list can draw its own, tighter inset. The lock screen's families keep
/// exactly the margins the system gives them — this puts them back.
@available(iOS 17.0, macOS 14.0, *)
private struct AWAccessoryMargins: ViewModifier {
  @Environment(\.widgetFamily) private var family
  @Environment(\.widgetContentMargins) private var margins

  @ViewBuilder func body(content: Content) -> some View {
    if awIsAccessory(family) {
      content.padding(margins)
    } else {
      content
    }
  }
}

/// One root for every family and both providers (OPH-336): the lock screen's
/// views on iOS, the list everywhere else, and the system background only
/// where a card belongs.
struct AWWidgetRootView: View {
  @Environment(\.widgetFamily) private var family
  let entry: AWEntry

  var body: some View {
    if #available(iOS 17.0, macOS 14.0, *) {
      content
        .modifier(AWAccessoryMargins())
        .containerBackground(for: .widget) {
          awIsAccessory(family) ? Color.clear : awWidgetBackground
        }
    } else if awIsAccessory(family) {
      // iOS 16's lock screen: no card behind a glyph the system tints.
      content
    } else {
      // OPH-497: iOS 16 has no system content margins; the list's own inset
      // (AllisWellWidgetEntryView) is the whole inset, as on iOS 17+.
      content
        .background(awWidgetBackground)
    }
  }

  @ViewBuilder private var content: some View {
    #if os(iOS)
      switch family {
      case .accessoryCircular: AWAccessoryCircularView(entry: entry)
      case .accessoryRectangular: AWAccessoryRectangularView(entry: entry)
      default: AllisWellWidgetEntryView(entry: entry)
      }
    #else
      AllisWellWidgetEntryView(entry: entry)
    #endif
  }
}

// MARK: - Widgets (no @main — that's in AllisWellWidgetBundle.swift)

/// The families the widget offers. OPH-336 adds the lock screen's two, which
/// are iOS-only.
private var awFamilies: [WidgetFamily] {
  #if os(iOS)
    return [
      .systemMedium, .systemLarge, .systemExtraLarge,
      .accessoryRectangular, .accessoryCircular,
    ]
  #else
    return [.systemMedium, .systemLarge, .systemExtraLarge]
  #endif
}

/// iOS 16's widget: the whole list, nothing to configure —
/// AppIntentConfiguration begins at iOS 17.
///
/// On iOS 17 and later it has to STEP ASIDE, and at runtime, because the
/// bundle cannot drop it there. MEASURED (OPH-336, iOS 26.2 SDK): a
/// WidgetBundle takes `if #available` and nothing else — WidgetBundleBuilder
/// has no `buildEither`, so `else` is a compile error, and `if #unavailable`
/// crashes the compiler outright. So this struct is in every bundle, and on
/// iOS 17+ it gives its kind away — to `AllisWellConfigurableWidget`, which
/// takes it over, so a widget placed under iOS 16 wakes up on 17 as the
/// configurable one, set to the whole list — and it offers no family, so the
/// gallery shows one AllisWell, not two.
struct AllisWellWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: awStaticKind, provider: AWProvider()) { entry in
      AWWidgetRootView(entry: entry)
    }
    .configurationDisplayName("AllisWell")
    .description("Your tasks at a glance — overdue, today and beyond.")
    .supportedFamilies(awStaticFamilies)
  }
}

private var awStaticKind: String {
  if #available(iOS 17.0, macOS 14.0, *) { return kWidgetKind + ".ios16" }
  return kWidgetKind
}

private var awStaticFamilies: [WidgetFamily] {
  if #available(iOS 17.0, macOS 14.0, *) { return [] }
  return awFamilies
}

/// The widget on iOS 17+ and macOS 14+ (OPH-336): the same views, plus one
/// setting per placed widget — the whole list (the default, and what every
/// widget showed before) or one project. The kind is the one the widget has
/// always had, so placed widgets keep their place.
@available(iOS 17.0, macOS 14.0, *)
struct AllisWellConfigurableWidget: Widget {
  var body: some WidgetConfiguration {
    AppIntentConfiguration(
      kind: kWidgetKind, intent: AWWidgetConfigIntent.self, provider: AWIntentProvider()
    ) { entry in
      AWWidgetRootView(entry: entry)
    }
    .configurationDisplayName("AllisWell")
    .description("Your tasks at a glance — overdue, today and beyond.")
    .supportedFamilies(awFamilies)
    // OPH-497: the list draws its own inset; AWAccessoryMargins gives the
    // lock screen's families the system's back.
    .contentMarginsDisabled()
  }
}
