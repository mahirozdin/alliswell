import Foundation

// Which day a widget timeline entry draws (OPH-451, #50, snapshot v6).
//
// The app writes today and the next days as full views (`days`), so an entry
// past midnight draws the new day's list without Dart running. Native code only
// PICKS a day — it never re-buckets (DESIGN §8 W1/W9): the rows, the count and
// its words, the next task and every project view are the app's.
//
// Pure and Foundation-only: compiled into the widget extension, the macOS
// widget and Runner, so RunnerTests (WidgetDayPickTests) can drive it.

/// What one entry draws.
enum AWDayPick {
  /// The snapshot holds the entry's own local day.
  case day(AWDayView)
  /// It holds days, but not this one — past the last (the app has not run for
  /// days) or, after a clock or zone change, before the first. The widget says
  /// the list is out of date; it never draws another day's list under this date.
  case stale
  /// A v5 snapshot (no `days`): the top level, as before v6.
  case topLevel
}

/// The entry's local day as the app spells it (`yyyy-MM-dd`, Gregorian), in
/// `calendar`'s time zone — whatever calendar the person reads in.
func awDayKey(for date: Date, calendar: Calendar) -> String {
  var gregorian = Calendar(identifier: .gregorian)
  gregorian.timeZone = calendar.timeZone
  let parts = gregorian.dateComponents([.year, .month, .day], from: date)
  return String(format: "%04d-%02d-%02d", parts.year ?? 0, parts.month ?? 0, parts.day ?? 0)
}

/// The day view `date` draws from `snapshot`.
func awDayView(for date: Date, in snapshot: AWSnapshot, calendar: Calendar) -> AWDayPick {
  guard let days = snapshot.days, !days.isEmpty else { return .topLevel }
  let key = awDayKey(for: date, calendar: calendar)
  guard let view = days.first(where: { $0.date == key }) else { return .stale }
  return .day(view)
}

/// Everything one timeline entry renders: the snapshot it draws (one day,
/// already narrowed to the widget's list), the list it is set to, and how its
/// header is dated.
struct AWEntryContent {
  let snapshot: AWSnapshot
  let list: AWListInfo?
  /// The list is replaced by `strings.stale`; the counter and next are hidden.
  let stale: Bool
  /// The header is the day view's own (the app's words for that day). False
  /// means the header is derived from the entry's date, which is always true.
  let ownHeader: Bool
}

/// What a widget set to `listId` draws at `date`.
func awEntryContent(
  _ snapshot: AWSnapshot, listId: String?, at date: Date, calendar: Calendar
) -> AWEntryContent {
  switch awDayView(for: date, in: snapshot, calendar: calendar) {
  case .topLevel:
    let picked = snapshot.selecting(listId)
    return AWEntryContent(
      snapshot: picked.snapshot, list: picked.list, stale: false, ownHeader: false)
  case .day(let view):
    let picked = snapshot.forDay(view).selecting(listId)
    return AWEntryContent(
      snapshot: picked.snapshot, list: picked.list, stale: false,
      ownHeader: view.header != nil)
  case .stale:
    return AWEntryContent(
      snapshot: snapshot.staleDay(), list: snapshot.selecting(listId).list, stale: true,
      ownHeader: false)
  }
}

extension AWSnapshot {
  /// The snapshot with its top level replaced by `view`: the shape every view
  /// already draws, so the views and `selecting` need no v6 branch. The other
  /// days are dropped — an entry carries its own day only, which is also what
  /// the archive budget counts (kAWArchiveBudgetBytes).
  func forDay(_ view: AWDayView) -> AWSnapshot {
    var words = strings ?? [:]
    // The top level spells day 0's count; another day speaks its own.
    words["openToday"] = view.openTodayLabel
    return AWSnapshot(
      v: v, generatedAt: generatedAt, locale: locale, date: view.header ?? date,
      strings: words, openToday: view.openToday, clockFormat: clockFormat,
      buckets: view.buckets ?? [], next: view.next, lists: lists, views: view.views,
      density: density, days: nil, marks: marks)
  }

  /// A day past the horizon: no rows, no count, no next — nothing the app did
  /// not compute for that day.
  func staleDay() -> AWSnapshot {
    AWSnapshot(
      v: v, generatedAt: generatedAt, locale: locale, date: date, strings: strings,
      openToday: nil, clockFormat: clockFormat, buckets: [], next: nil, lists: lists,
      views: nil, density: density, days: nil, marks: marks)
  }
}

// MARK: - Rows that fit (OPH-451, IOS-09)

/// The "+N" under a bucket's drawn rows (Z-02): its open rows that are not
/// drawn. `count` is the bucket's open rows (Home's header rule, OPH-394), so
/// this is `count` less the open rows in `drawn`; nil — no line — when every
/// open row is shown. Today's finished rows, drawn dimmed or trimmed, are in
/// neither number. Read from `count`, not the app's `more` plus the rows
/// trimmed here: `more` once counted trimmed finished rows too (the widget
/// drew "+13" for eight hidden tasks), and a circle tapped here lowers
/// `count` and marks its drawn row done in the same write
/// (awMarkSnapshotDone), so N keeps following the rule after it. The app's
/// `more` says the same of the rows it keeps (widget_core_test.dart pins it).
func awMoreCount(count: Int, drawn: [AWTaskRow]) -> Int? {
  let hidden = count - drawn.filter { !$0.done }.count
  return hidden > 0 ? hidden : nil
}

/// Greedily trims buckets so the drawn rows fit the size's row budget; each
/// bucket's "+N" is awMoreCount of the rows it draws.
func awDistribute(_ buckets: [AWBucket], budget: Int) -> [AWBucket] {
  var remaining = budget
  var out: [AWBucket] = []
  for b in buckets {
    if remaining <= 0 { break }
    let take = min(b.items.count, remaining)
    let trimmed = Array(b.items.prefix(take))
    out.append(
      AWBucket(
        key: b.key, label: b.label, count: b.count, items: trimmed,
        more: awMoreCount(count: b.count, drawn: trimmed)))
    remaining -= take
  }
  return out
}

/// The heights the list is laid out with, in points — what
/// `AllisWellWidgetEntryView` draws: a 28 pt row (the circle's frame), a
/// bucket label or "+N" line, the gap between a bucket's lines and the gap
/// between the list's parts (the list title, each bucket).
struct AWListMetrics {
  var row: Double = 28
  var line: Double = 14
  var title: Double = 16
  var rowGap: Double = 4
  var partGap: Double = 8

  static func standard(compact: Bool) -> AWListMetrics {
    AWListMetrics(rowGap: compact ? 1 : 4, partGap: compact ? 4 : 8)
  }
}

/// How tall `buckets` draw, with the list's title line when `titled`.
func awListHeight(_ buckets: [AWBucket], titled: Bool, metrics m: AWListMetrics) -> Double {
  var parts: [Double] = titled ? [m.title] : []
  for b in buckets {
    var lines = [m.line] + Array(repeating: m.row, count: b.items.count)
    if let more = b.more, more > 0 { lines.append(m.line) }
    parts.append(lines.reduce(0, +) + m.rowGap * Double(lines.count - 1))
  }
  guard !parts.isEmpty else { return 0 }
  return parts.reduce(0, +) + m.partGap * Double(parts.count - 1)
}

/// The rows a list of `height` points draws: at most `budget`, and only as
/// many as fit WHOLE — a row cut by the widget's edge reads as a glitch, and
/// the "+N" says what was left out. Nil `height` is the budget alone.
func awFitBuckets(
  _ buckets: [AWBucket], budget: Int, height: Double?, titled: Bool, metrics: AWListMetrics
) -> [AWBucket] {
  guard let height else { return awDistribute(buckets, budget: budget) }
  var rows = max(budget, 0)
  while rows > 1 {
    let fitted = awDistribute(buckets, budget: rows)
    if awListHeight(fitted, titled: titled, metrics: metrics) <= height { return fitted }
    rows -= 1
  }
  // One row is the floor: a list that says nothing is worse than a tight one.
  return awDistribute(buckets, budget: min(rows, budget))
}

// MARK: - The calendar widget (OPH-496)
//
// The month grid is drawn from the entry's date; which days carry a mark is
// the app's (`marks`, OPH-495). Nothing here decides what counts as a busy
// day — it only lays out the month and looks a key up (DESIGN §8 W9).

/// The calendar widget's kind — `kWidgetIosCalendarName` in widget_host.dart.
let kAWCalendarWidgetKind = "AllisWellCalendarWidget"

/// One cell of the month grid.
struct AWCalendarDay: Equatable {
  /// The day of the month, 1–31.
  let day: Int
  /// `yyyy-MM-dd`, as the app spells a day (awDayKey).
  let key: String
  /// False for the leading and trailing days of the months around it.
  let inMonth: Bool
  let isToday: Bool
  /// Saturday or Sunday.
  let isWeekend: Bool
  /// A day of this month, not today, that the app marked.
  let marked: Bool
}

/// Whether the app marked `key`. A key outside the snapshot's own window is
/// never marked: a snapshot written two months ago says nothing about today's
/// month, so it draws no marks rather than old ones. Keys are `yyyy-MM-dd`,
/// so the string order is the date order.
func awIsMarked(_ key: String, in marks: AWMarks?) -> Bool {
  guard let marks else { return false }
  guard marks.from <= key, key <= marks.to else { return false }
  return marks.days.contains(key)
}

/// The month `date` falls in, as 6 weeks of 7 days, Monday first — always six
/// rows, so the widget's height never changes from month to month. The days
/// are counted in `calendar`'s time zone on the Gregorian calendar, whatever
/// calendar the person reads in (the app's keys are Gregorian).
func awCalendarGrid(for date: Date, calendar: Calendar, marks: AWMarks?) -> [[AWCalendarDay]] {
  var gregorian = Calendar(identifier: .gregorian)
  gregorian.timeZone = calendar.timeZone
  gregorian.firstWeekday = 2
  let todayKey = awDayKey(for: date, calendar: gregorian)
  let month = gregorian.dateComponents([.year, .month], from: date)
  // Noon, not midnight: in a zone whose clocks jump at midnight the day still
  // has a noon, and adding whole days to it never lands on the wrong date.
  let first =
    gregorian.date(
      from: DateComponents(year: month.year, month: month.month, day: 1, hour: 12)) ?? date
  // Sunday is 1 and Monday 2 in Foundation: days before the 1st, Monday first.
  let lead = (gregorian.component(.weekday, from: first) + 5) % 7
  var rows: [[AWCalendarDay]] = []
  for week in 0..<6 {
    var row: [AWCalendarDay] = []
    for column in 0..<7 {
      let offset = week * 7 + column - lead
      let day = gregorian.date(byAdding: .day, value: offset, to: first) ?? first
      let parts = gregorian.dateComponents([.year, .month, .day, .weekday], from: day)
      let key = awDayKey(for: day, calendar: gregorian)
      let inMonth = parts.year == month.year && parts.month == month.month
      let isToday = key == todayKey
      row.append(
        AWCalendarDay(
          day: parts.day ?? 0, key: key, inMonth: inMonth, isToday: isToday,
          isWeekend: parts.weekday == 7 || parts.weekday == 1,
          marked: inMonth && !isToday && awIsMarked(key, in: marks)))
    }
    rows.append(row)
  }
  return rows
}

/// The ISO-8601 week `date` falls in, in `timeZone` (2027-01-01 is week 53).
func awISOWeek(of date: Date, timeZone: TimeZone) -> Int {
  var iso = Calendar(identifier: .iso8601)
  iso.timeZone = timeZone
  return iso.component(.weekOfYear, from: date)
}

/// The weekday row's seven labels, Monday first: the app's own words
/// (`strings.calendarWeekdays`, seven labels split on one space — CLDR's
/// Turkish short Sunday is "Pa", the owner's is "Pz"), or, for a snapshot
/// without them, the OS's shortest names for `locale` turned to Monday first.
func awCalendarWeekdayLabels(strings: [String: String]?, locale: Locale) -> [String] {
  if let raw = strings?["calendarWeekdays"] {
    let parts = raw.components(separatedBy: " ")
    if parts.count == 7, !parts.contains(where: { $0.isEmpty }) { return parts }
  }
  var gregorian = Calendar(identifier: .gregorian)
  gregorian.locale = locale
  let symbols = gregorian.veryShortStandaloneWeekdaySymbols
  guard symbols.count == 7 else { return ["M", "T", "W", "T", "F", "S", "S"] }
  // Foundation lists Sunday first.
  return Array(symbols[1...]) + [symbols[0]]
}

/// "Hafta 48" from the app's pattern (`strings.calendarWeek`); nil — no label —
/// for a snapshot without it, since native code carries no words (W9).
func awCalendarWeekLabel(_ week: Int, strings: [String: String]?) -> String? {
  guard let pattern = strings?["calendarWeek"], !pattern.isEmpty else { return nil }
  return pattern.replacingOccurrences(of: "{week}", with: String(week))
}

/// The header's month name ("Kasım", stand-alone) and year ("2026") of `date`
/// in `timeZone`. OS date names, as the list widget's header uses (WIDGETS
/// §3.1): not product strings.
func awCalendarTitle(for date: Date, locale: Locale, timeZone: TimeZone) -> (
  month: String, year: String
) {
  let formatter = DateFormatter()
  formatter.calendar = Calendar(identifier: .gregorian)
  formatter.locale = locale
  formatter.timeZone = timeZone
  formatter.dateFormat = "LLLL"
  let month = formatter.string(from: date)
  formatter.dateFormat = "y"
  return (month, formatter.string(from: date))
}

/// The calendar widget's entries: now, then 00:01 on each of the next two
/// local days, so the grid turns to the new day (and the new month) even when
/// the reload is late.
func awCalendarEntryDates(now: Date, calendar: Calendar) -> [Date] {
  var dates = [now]
  var cursor = now
  for _ in 0..<2 {
    guard
      let next = calendar.nextDate(
        after: cursor, matching: DateComponents(hour: 0, minute: 1), matchingPolicy: .nextTime)
    else { break }
    dates.append(next)
    cursor = next
  }
  return dates
}

// MARK: - The calendar's cells (OPH-496, review fixes)

/// The disc behind today's and a marked day's number: as wide as the column
/// allows (4 pt apart), at most 22 pt (the mockup), and allowed 2 pt past the
/// row's height — on the smallest cards the rows are 14–15 pt and a disc
/// capped at the row left two bold digits poking out of it. Two discs one row
/// apart then just touch, as in the mockup (B2).
func awCalendarDiscDiameter(rowHeight: Double, columnWidth: Double) -> Double {
  max(0, min(columnWidth - 4, rowHeight + 2, 22))
}

/// The day number's point size, from the disc it sits in: 0.6 of the
/// diameter, between 10 and 12 pt, so two tabular bold digits always stay
/// inside the circle (a 16 pt disc's chord at the digits' cap height is about
/// 14 pt, two 10 pt digits about 12 pt).
func awCalendarNumberSize(diameter: Double) -> Double {
  min(12, max(10, diameter * 0.6))
}

/// The marked day's disc: `awPrimary` at this opacity. Dark is 0.18, not the
/// mockup's 0.22: at 0.22 the weekend red #FF6961 on the disc over #1C1C1E is
/// 4.25:1, under I-11's 4.5:1 text floor (0.18 gives 4.57:1). Light #D70015 on
/// 12% #0A5CFF over white is 4.51:1.
func awCalendarMarkAlpha(dark: Bool) -> Double { dark ? 0.18 : 0.12 }

/// `fg` laid over `bg` at `alpha` (straight alpha, sRGB channels in 0…1).
func awBlend(
  _ fg: (Double, Double, Double), over bg: (Double, Double, Double), alpha: Double
) -> (Double, Double, Double) {
  (
    alpha * fg.0 + (1 - alpha) * bg.0, alpha * fg.1 + (1 - alpha) * bg.1,
    alpha * fg.2 + (1 - alpha) * bg.2
  )
}

/// How today is drawn. On a tinted or clear home screen (iOS 18, the
/// `.accented` rendering mode) every view is drawn in one tint with its
/// alpha kept: a filled circle and the number on it become the same color and
/// the number vanishes. There today is a ring around a primary number.
enum AWCalendarTodayMark: Equatable { case filled, ring }

func awCalendarTodayMark(accented: Bool) -> AWCalendarTodayMark { accented ? .ring : .filled }

// MARK: - The completion circle's ring (OPH-497)
//
// A row's circle is stroked in its project's color. A boundary needs 3:1
// against what is behind it (WCAG 1.4.11, DESIGN I-11); a person's color can
// be anything, so a ring that fails gets a thin neutral ring inside it.

/// The 3:1 non-text contrast floor a ring must clear.
let kAWRingMinContrast = 3.0

/// `#RRGGBB` (the `#` optional) as 0…1 channels; nil for anything else.
func awHexRGB(_ hex: String?) -> (Double, Double, Double)? {
  guard var s = hex else { return nil }
  if s.hasPrefix("#") { s.removeFirst() }
  guard s.count == 6, s.allSatisfy({ $0.isHexDigit }), let value = UInt32(s, radix: 16)
  else { return nil }
  return (
    Double((value >> 16) & 0xFF) / 255, Double((value >> 8) & 0xFF) / 255,
    Double(value & 0xFF) / 255
  )
}

/// WCAG 2 relative luminance of sRGB channels in 0…1.
func awRelativeLuminance(_ rgb: (Double, Double, Double)) -> Double {
  func linear(_ c: Double) -> Double {
    c <= 0.03928 ? c / 12.92 : pow((c + 0.055) / 1.055, 2.4)
  }
  return 0.2126 * linear(rgb.0) + 0.7152 * linear(rgb.1) + 0.0722 * linear(rgb.2)
}

/// WCAG 2 contrast ratio, 1…21, whichever is lighter.
func awContrastRatio(_ a: (Double, Double, Double), _ b: (Double, Double, Double)) -> Double {
  let la = awRelativeLuminance(a)
  let lb = awRelativeLuminance(b)
  return (max(la, lb) + 0.05) / (min(la, lb) + 0.05)
}

/// Whether a ring in `hex` falls under 3:1 on the widget's surface and needs
/// the neutral inner ring. The surface is #FFFFFF in light and #1C1C1E in dark
/// (the lighter of the dark widget backgrounds, so the conservative one). A
/// row without a usable color draws the grey ring, which needs no help.
func awRingNeedsNeutralInner(hex: String?, dark: Bool) -> Bool {
  guard let rgb = awHexRGB(hex) else { return false }
  let surface: (Double, Double, Double) =
    dark ? (0x1C / 255.0, 0x1C / 255.0, 0x1E / 255.0) : (1, 1, 1)
  return awContrastRatio(rgb, surface) < kAWRingMinContrast
}
