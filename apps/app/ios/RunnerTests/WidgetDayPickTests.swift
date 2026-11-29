import Foundation
import XCTest

@testable import Runner

/// The widget timeline's day choice (#50, snapshot v6 — ADR-0010 revision
/// 2026-11-12). Every WidgetKit entry draws the `days[]` element whose date is
/// the entry's own local day; past the last one it draws the stale line, never
/// an older list under a newer date. A v5 snapshot (no `days`) keeps drawing
/// its top level, as it did before.
final class WidgetDayPickTests: XCTestCase {

  private let istanbul = TimeZone(identifier: "Europe/Istanbul")!

  private var calendar: Calendar {
    var calendar = Calendar(identifier: .gregorian)
    calendar.timeZone = istanbul
    return calendar
  }

  private func at(_ text: String) -> Date {
    let f = DateFormatter()
    f.calendar = Calendar(identifier: .gregorian)
    f.locale = Locale(identifier: "en_US_POSIX")
    f.timeZone = istanbul
    f.dateFormat = "yyyy-MM-dd HH:mm"
    return f.date(from: text)!
  }

  private func decode(_ json: String) throws -> AWSnapshot {
    try JSONDecoder().decode(AWSnapshot.self, from: Data(json.utf8))
  }

  // MARK: - Fixtures

  /// One task row titled after its day, so a test can see which day it drew.
  private func row(_ id: String, _ title: String) -> String {
    """
    {"id":"\(id)","title":"\(title)","done":false,"priority":"none","time":"09:00"}
    """
  }

  private func bucket(_ key: String, _ rows: [String]) -> String {
    """
    {"key":"\(key)","label":"\(key)","count":\(rows.count),"items":[\(rows.joined(separator: ","))]}
    """
  }

  private func day(_ date: String, dayNumber: String, open: Int) -> String {
    """
    {"date":"\(date)",
     "header":{"weekday":"W\(dayNumber)","day":"\(dayNumber)","month":"November"},
     "openToday":\(open),"openTodayLabel":"\(open) open on \(dayNumber)",
     "next":{"id":"n\(dayNumber)","title":"next \(dayNumber)","bucket":"today","label":"Today","time":"09:00"},
     "buckets":[\(bucket("today", [row("t\(dayNumber)", "task \(dayNumber)")]))],
     "views":{"p1":{"openToday":1,"openTodayLabel":"p1 on \(dayNumber)",
       "next":{"id":"p\(dayNumber)","title":"project next \(dayNumber)","bucket":"today","label":"Today"},
       "buckets":[\(bucket("today", [row("p\(dayNumber)", "project task \(dayNumber)")]))]}}}
    """
  }

  /// A v6 snapshot written on 12 November: today + 2 days, the top level
  /// equal to day 0, plus a key this build does not know yet.
  private var v6: String {
    """
    {"v":6,"generatedAt":"2026-11-12T22:30:00.000","locale":"en",
     "date":{"weekday":"W12","day":"12","month":"November"},
     "strings":{"allCaughtUp":"All caught up","openToday":"3 open on 12",
       "stale":"List is out of date · Open to refresh"},
     "openToday":3,"clockFormat":"HH:mm",
     "buckets":[\(bucket("today", [row("t12", "task 12")]))],
     "next":{"id":"n12","title":"next 12","bucket":"today","label":"Today"},
     "lists":[{"id":"all","name":"All tasks"},{"id":"p1","name":"Work","color":"#0A5CFF"}],
     "views":{"p1":{"openToday":1,"openTodayLabel":"p1 on 12",
       "buckets":[\(bucket("today", [row("p12", "project task 12")]))]}},
     "days":[\(day("2026-11-12", dayNumber: "12", open: 3)),
             \(day("2026-11-13", dayNumber: "13", open: 5)),
             \(day("2026-11-14", dayNumber: "14", open: 7))],
     "aFieldFromTheFuture":{"x":1}}
    """
  }

  /// What the app wrote before v6: no `days`, an event row, a project view.
  private let v5 = """
    {"v":5,"generatedAt":"2026-11-12T08:00:00.000","locale":"tr",
     "date":{"weekday":"Per","day":"12","month":"Kasım"},
     "strings":{"allCaughtUp":"Her şey tamam","openToday":"Bugün 2 açık","addTask":"Görev ekle"},
     "openToday":2,"clockFormat":"HH:mm","density":"compact",
     "buckets":[{"key":"today","label":"Bugün","count":3,"more":1,"items":[
       {"id":"t1","title":"Fatura","done":false,"priority":"high","time":"10:00","projectColor":"#FF0000"},
       {"id":"e1","title":"Toplantı","done":false,"priority":"none","time":"14:00","kind":"event","day":"2026-11-12"}]}],
     "next":{"id":"t1","title":"Fatura","bucket":"today","label":"Bugün","time":"10:00"},
     "lists":[{"id":"all","name":"Tüm görevler"},{"id":"p1","name":"İş","color":"#0A5CFF"}],
     "views":{"p1":{"openToday":1,"openTodayLabel":"1 açık",
       "buckets":[{"key":"today","label":"Bugün","count":1,"items":[
         {"id":"t1","title":"Fatura","done":false,"priority":"high"}]}]}}}
    """

  // MARK: - Tests

  func testEntryPicksItsOwnDay() throws {
    let snapshot = try decode(v6)

    // Before midnight: day 0.
    guard case .day(let today) = awDayView(for: at("2026-11-12 23:59"), in: snapshot, calendar: calendar)
    else { return XCTFail("23:59 on the 12th must pick a day view") }
    XCTAssertEqual(today.date, "2026-11-12")

    // A minute entry past midnight and the 00:01 midnight entry: day 1, without Dart.
    for time in ["2026-11-13 00:00", "2026-11-13 00:01", "2026-11-13 23:59"] {
      guard case .day(let view) = awDayView(for: at(time), in: snapshot, calendar: calendar)
      else { return XCTFail("\(time) must pick a day view") }
      XCTAssertEqual(view.date, "2026-11-13", time)
    }
    guard case .day(let last) = awDayView(for: at("2026-11-14 00:01"), in: snapshot, calendar: calendar)
    else { return XCTFail("the 14th is the last day the snapshot holds") }
    XCTAssertEqual(last.date, "2026-11-14")

    // The entry's whole content comes from that day: header, count and its
    // words, next, rows — never the top level (day 0).
    let whole = awEntryContent(snapshot, listId: nil, at: at("2026-11-13 00:01"), calendar: calendar)
    XCTAssertFalse(whole.stale)
    XCTAssertTrue(whole.ownHeader)
    XCTAssertNil(whole.list)
    XCTAssertEqual(whole.snapshot.date.day, "13")
    XCTAssertEqual(whole.snapshot.openToday, 5)
    XCTAssertEqual(whole.snapshot.strings?["openToday"], "5 open on 13")
    XCTAssertEqual(whole.snapshot.strings?["stale"], "List is out of date · Open to refresh")
    XCTAssertEqual(whole.snapshot.next?.id, "n13")
    XCTAssertEqual(whole.snapshot.buckets.first?.items.map(\.title), ["task 13"])
    XCTAssertNil(whole.snapshot.days, "an entry carries its own day only")

    // A widget set to a project reads that project's view of the SAME day.
    let project = awEntryContent(snapshot, listId: "p1", at: at("2026-11-13 00:01"), calendar: calendar)
    XCTAssertEqual(project.list?.name, "Work")
    XCTAssertEqual(project.snapshot.openToday, 1)
    XCTAssertEqual(project.snapshot.strings?["openToday"], "p1 on 13")
    XCTAssertEqual(project.snapshot.next?.id, "p13")
    XCTAssertEqual(project.snapshot.buckets.first?.items.map(\.title), ["project task 13"])
    XCTAssertEqual(project.snapshot.date.day, "13")

    // The day is the entry's LOCAL day: 22:30 UTC on the 12th is already the
    // 13th in Istanbul (UTC+3).
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    let lateUTC = at("2026-11-13 01:30")
    XCTAssertEqual(awDayKey(for: lateUTC, calendar: calendar), "2026-11-13")
    XCTAssertEqual(awDayKey(for: lateUTC, calendar: utc), "2026-11-12")
  }

  func testBeyondHorizonIsStale() throws {
    let snapshot = try decode(v6)

    // Three days later, the app never opened: no list under today's date.
    for time in ["2026-11-15 00:00", "2026-11-15 00:01", "2026-11-20 12:00"] {
      guard case .stale = awDayView(for: at(time), in: snapshot, calendar: calendar)
      else { return XCTFail("\(time) is past the last day and must be stale") }
    }
    // A day the snapshot does not hold on the other side too (the clock moved
    // back, or the person flew west): still never another day's list.
    guard case .stale = awDayView(for: at("2026-11-11 23:59"), in: snapshot, calendar: calendar)
    else { return XCTFail("a day before the first must be stale") }

    for listId in [nil, "p1"] as [String?] {
      let content = awEntryContent(snapshot, listId: listId, at: at("2026-11-15 00:01"), calendar: calendar)
      XCTAssertTrue(content.stale)
      XCTAssertFalse(content.ownHeader, "the header comes from the entry's date")
      XCTAssertTrue(content.snapshot.buckets.isEmpty, "the list is replaced by the stale line")
      XCTAssertNil(content.snapshot.openToday, "the counter is hidden")
      XCTAssertNil(content.snapshot.next, "the lock screen's next is hidden")
      XCTAssertNil(content.snapshot.views)
      XCTAssertEqual(content.snapshot.strings?["stale"], "List is out of date · Open to refresh")
    }
    // A widget set to a project still names it while stale.
    XCTAssertEqual(
      awEntryContent(snapshot, listId: "p1", at: at("2026-11-15 00:01"), calendar: calendar).list?.name,
      "Work")
  }

  func testV5SnapshotFallsBackToTopLevel() throws {
    let snapshot = try decode(v5)
    XCTAssertNil(snapshot.days)
    // Any date: a v5 app wrote no days, so the top level is all there is.
    for time in ["2026-11-12 10:00", "2026-11-13 00:01", "2026-11-20 00:01"] {
      guard case .topLevel = awDayView(for: at(time), in: snapshot, calendar: calendar)
      else { return XCTFail("a v5 snapshot has no days and must fall back to the top level") }
    }
    let whole = awEntryContent(snapshot, listId: nil, at: at("2026-11-13 00:01"), calendar: calendar)
    XCTAssertFalse(whole.stale)
    XCTAssertFalse(whole.ownHeader)
    XCTAssertEqual(whole.snapshot.openToday, 2)
    XCTAssertEqual(whole.snapshot.buckets.first?.items.count, 2)

    let project = awEntryContent(snapshot, listId: "p1", at: at("2026-11-13 00:01"), calendar: calendar)
    XCTAssertEqual(project.list?.name, "İş")
    XCTAssertEqual(project.snapshot.openToday, 1)
    XCTAssertEqual(project.snapshot.strings?["openToday"], "1 açık")

    // An empty `days` is treated as none, never as "everything is stale".
    guard case .topLevel = awDayView(for: at("2026-11-12 10:00"), in: try decode(
      v5.replacingOccurrences(of: "\"v\":5,", with: "\"v\":6,\"days\":[],")), calendar: calendar)
    else { return XCTFail("an empty days list falls back to the top level") }
  }

  func testV5SnapshotJsonStillDecodes() throws {
    // The model moved out of the widget file unchanged: today's v5 JSON decodes
    // field for field.
    let snapshot = try decode(v5)
    XCTAssertEqual(snapshot.v, 5)
    XCTAssertEqual(snapshot.locale, "tr")
    XCTAssertEqual(snapshot.date.month, "Kasım")
    XCTAssertEqual(snapshot.clockFormat, "HH:mm")
    XCTAssertTrue(snapshot.isCompact)
    XCTAssertEqual(snapshot.next?.time, "10:00")
    XCTAssertEqual(snapshot.lists?.map(\.id), ["all", "p1"])
    XCTAssertEqual(snapshot.views?["p1"]?.openTodayLabel, "1 açık")
    let bucket = try XCTUnwrap(snapshot.buckets.first)
    XCTAssertEqual(bucket.more, 1)
    XCTAssertEqual(bucket.items.map(\.isEvent), [false, true])
    XCTAssertEqual(bucket.items[1].dayURL?.absoluteString, "alliswell://day/2026-11-12")

    // A v1-shaped snapshot (only the required fields) still decodes, and a v6
    // one carrying a key this build does not know is not refused.
    let minimal = try decode("""
      {"v":1,"generatedAt":"","locale":"en","date":{"weekday":"","day":"","month":""},"buckets":[]}
      """)
    XCTAssertNil(minimal.days)
    XCTAssertNil(minimal.openToday)
    XCTAssertEqual(try decode(v6).days?.count, 3)

    // A day view missing its optional parts decodes too; without a header the
    // entry falls back to its own date.
    let sparse = try decode(v5.replacingOccurrences(
      of: "\"v\":5,", with: "\"v\":6,\"days\":[{\"date\":\"2026-11-12\"}],"))
    let content = awEntryContent(sparse, listId: nil, at: at("2026-11-12 10:00"), calendar: calendar)
    XCTAssertFalse(content.stale)
    XCTAssertFalse(content.ownHeader)
    XCTAssertTrue(content.snapshot.buckets.isEmpty)
    XCTAssertNil(content.snapshot.openToday)
  }

  func testDoneStampReachesEveryDay() throws {
    // The widget's complete button echoes the press in the stored JSON. With
    // v6 the entries draw from `days`, so the stamp must land there too, and
    // keys this build does not know must survive (JSONSerialization).
    var json = try XCTUnwrap(
      try JSONSerialization.jsonObject(with: Data(v6.utf8)) as? [String: Any])
    XCTAssertTrue(awMarkSnapshotDone(&json, taskId: "p13"))
    XCTAssertFalse(awMarkSnapshotDone(&json, taskId: "nope"))
    XCTAssertNotNil(json["aFieldFromTheFuture"])

    let data = try JSONSerialization.data(withJSONObject: json)
    let snapshot = try JSONDecoder().decode(AWSnapshot.self, from: data)
    let content = awEntryContent(snapshot, listId: "p1", at: at("2026-11-13 08:00"), calendar: calendar)
    XCTAssertEqual(content.snapshot.buckets.first?.items.first?.done, true)

    var json2 = try XCTUnwrap(
      try JSONSerialization.jsonObject(with: Data(v6.utf8)) as? [String: Any])
    XCTAssertTrue(awMarkSnapshotDone(&json2, taskId: "t14"))
    let stamped = try JSONDecoder().decode(
      AWSnapshot.self, from: JSONSerialization.data(withJSONObject: json2))
    XCTAssertEqual(stamped.days?[2].buckets?.first?.items.first?.done, true)
    XCTAssertEqual(stamped.days?[1].buckets?.first?.items.first?.done, false)
  }

  // MARK: - The calendar widget (OPH-496)

  private let marksNov = AWMarks(
    from: "2026-11-01", to: "2026-12-31",
    days: ["2026-10-30", "2026-11-03", "2026-11-29", "2026-11-30", "2026-12-01"])

  func testNovember2026GridIsSixMondayFirstWeeks() {
    let grid = awCalendarGrid(for: at("2026-11-29 10:00"), calendar: calendar, marks: marksNov)
    XCTAssertEqual(grid.count, 6)
    XCTAssertTrue(grid.allSatisfy { $0.count == 7 })
    // 1 November 2026 is a Sunday: the last column of a Monday-first week.
    XCTAssertEqual(grid[0].map(\.day), [26, 27, 28, 29, 30, 31, 1])
    XCTAssertEqual(grid[0].map(\.inMonth), [false, false, false, false, false, false, true])
    XCTAssertEqual(grid[0][0].key, "2026-10-26")
    XCTAssertEqual(grid[5].map(\.day), [30, 1, 2, 3, 4, 5, 6])
    XCTAssertEqual(grid[5].map(\.inMonth), [true, false, false, false, false, false, false])
    XCTAssertEqual(grid[5][6].key, "2026-12-06")
    // Saturday and Sunday are the last two columns, in every row.
    for row in grid {
      XCTAssertEqual(row.map(\.isWeekend), [false, false, false, false, false, true, true])
    }
  }

  func testShortAndLongMonthsStillDrawSixRows() {
    // February 2027 starts on a Monday and fills exactly four weeks: the two
    // spare rows are March's, so the height does not change.
    let feb = awCalendarGrid(for: at("2027-02-10 12:00"), calendar: calendar, marks: nil)
    XCTAssertEqual(feb.count, 6)
    XCTAssertEqual(feb[0].first?.key, "2027-02-01")
    XCTAssertEqual(feb[3].last?.key, "2027-02-28")
    XCTAssertEqual(feb[4].first?.key, "2027-03-01")
    XCTAssertEqual(feb[5].last?.key, "2027-03-14")
    XCTAssertFalse(feb[4].contains { $0.inMonth })
    // March 2026 starts on a Sunday and needs all six.
    let mar = awCalendarGrid(for: at("2026-03-15 12:00"), calendar: calendar, marks: nil)
    XCTAssertEqual(mar.count, 6)
    XCTAssertEqual(mar[0].last?.key, "2026-03-01")
    XCTAssertEqual(mar[5].first?.key, "2026-03-30")
    XCTAssertEqual(mar[5][1].key, "2026-03-31")
    XCTAssertTrue(mar[5][1].inMonth)
  }

  func testTodayAndMarks() {
    let cells = awCalendarGrid(for: at("2026-11-29 10:00"), calendar: calendar, marks: marksNov)
      .flatMap { $0 }
    let byKey = Dictionary(cells.map { ($0.key, $0) }, uniquingKeysWith: { a, _ in a })
    XCTAssertEqual(cells.filter(\.isToday).map(\.key), ["2026-11-29"])
    // Today has the solid circle; it is never also marked.
    XCTAssertEqual(byKey["2026-11-29"]?.marked, false)
    XCTAssertEqual(byKey["2026-11-03"]?.marked, true)
    XCTAssertEqual(byKey["2026-11-30"]?.marked, true)
    XCTAssertEqual(byKey["2026-11-04"]?.marked, false)
    // Another month's day is decoration: never marked, even when the app
    // marked it (12-01 is inside the window, 10-30 outside it).
    XCTAssertEqual(byKey["2026-12-01"]?.marked, false)
    XCTAssertEqual(byKey["2026-10-30"]?.marked, false)
    // No marks (an older app): the grid draws none.
    XCTAssertFalse(
      awCalendarGrid(for: at("2026-11-29 10:00"), calendar: calendar, marks: nil)
        .flatMap { $0 }.contains(where: \.marked))
    // The local day decides today: 22:30 UTC on the 28th is the 29th here.
    var utc = Calendar(identifier: .gregorian)
    utc.timeZone = TimeZone(identifier: "UTC")!
    let lateUTC = at("2026-11-29 01:30")
    XCTAssertEqual(
      awCalendarGrid(for: lateUTC, calendar: calendar, marks: nil).flatMap { $0 }
        .first(where: \.isToday)?.key, "2026-11-29")
    XCTAssertEqual(
      awCalendarGrid(for: lateUTC, calendar: utc, marks: nil).flatMap { $0 }
        .first(where: \.isToday)?.key, "2026-11-28")
  }

  func testAKeyOutsideTheWindowIsNeverMarked() {
    // A snapshot written in September marks nothing in November, even a key
    // its list holds: it does not know November.
    let old = AWMarks(from: "2026-09-01", to: "2026-10-31", days: ["2026-11-03"])
    XCTAssertFalse(awIsMarked("2026-11-03", in: old))
    XCTAssertFalse(
      awCalendarGrid(for: at("2026-11-29 10:00"), calendar: calendar, marks: old)
        .flatMap { $0 }.contains(where: \.marked))
    XCTAssertTrue(awIsMarked("2026-11-03", in: marksNov))
    XCTAssertFalse(awIsMarked("2026-11-04", in: marksNov))
    XCTAssertFalse(awIsMarked("2026-11-03", in: nil))
  }

  func testISOWeek() {
    XCTAssertEqual(awISOWeek(of: at("2026-11-29 10:00"), timeZone: istanbul), 48)
    XCTAssertEqual(awISOWeek(of: at("2026-11-30 00:30"), timeZone: istanbul), 49)
    XCTAssertEqual(awISOWeek(of: at("2027-01-01 12:00"), timeZone: istanbul), 53)
  }

  func testWeekdayLabels() {
    let tr = Locale(identifier: "tr")
    XCTAssertEqual(
      awCalendarWeekdayLabels(strings: ["calendarWeekdays": "Pt Sa Ça Pe Cu Ct Pz"], locale: tr),
      ["Pt", "Sa", "Ça", "Pe", "Cu", "Ct", "Pz"])
    // Anything but seven labels: the OS's names, Monday first.
    var gregorian = Calendar(identifier: .gregorian)
    gregorian.locale = Locale(identifier: "en_US")
    let os = gregorian.veryShortStandaloneWeekdaySymbols
    for strings in [
      ["calendarWeekdays": "Pt Sa Ça"], ["calendarWeekdays": ""],
      ["calendarWeekdays": "Pt  Sa Ça Pe Cu Ct Pz"], [:],
    ] as [[String: String]] {
      let labels = awCalendarWeekdayLabels(strings: strings, locale: Locale(identifier: "en_US"))
      XCTAssertEqual(labels.count, 7, "\(strings)")
      XCTAssertEqual(labels.first, os[1], "Monday first")
      XCTAssertEqual(labels.last, os[0], "Sunday last")
    }
    XCTAssertEqual(awCalendarWeekdayLabels(strings: nil, locale: tr).count, 7)
  }

  func testWeekLabel() {
    XCTAssertEqual(awCalendarWeekLabel(48, strings: ["calendarWeek": "Hafta {week}"]), "Hafta 48")
    XCTAssertEqual(awCalendarWeekLabel(53, strings: ["calendarWeek": "Week {week}"]), "Week 53")
    XCTAssertNil(awCalendarWeekLabel(48, strings: [:]))
    XCTAssertNil(awCalendarWeekLabel(48, strings: nil))
  }

  func testCalendarTitleAndEntries() {
    let title = awCalendarTitle(
      for: at("2026-11-29 10:00"), locale: Locale(identifier: "tr"), timeZone: istanbul)
    XCTAssertEqual(title.month, "Kasım")
    XCTAssertEqual(title.year, "2026")
    XCTAssertEqual(
      awCalendarTitle(for: at("2026-11-29 10:00"), locale: Locale(identifier: "en"), timeZone: istanbul)
        .month, "November")

    // Now, then a minute past each of the next two midnights: the 1st of
    // December draws December without the app running.
    let dates = awCalendarEntryDates(now: at("2026-11-29 10:00"), calendar: calendar)
    XCTAssertEqual(dates, [at("2026-11-29 10:00"), at("2026-11-30 00:01"), at("2026-12-01 00:01")])
    let december = awCalendarGrid(for: dates[2], calendar: calendar, marks: marksNov)
    XCTAssertEqual(december.flatMap { $0 }.first(where: \.isToday)?.key, "2026-12-01")
  }

  func testRingContrast() throws {
    // Light surface #FFFFFF, dark #1C1C1E: under 3:1 gets the inner ring.
    XCTAssertTrue(awRingNeedsNeutralInner(hex: "#FFFFFF", dark: false))
    XCTAssertFalse(awRingNeedsNeutralInner(hex: "#0A5CFF", dark: false))
    XCTAssertTrue(awRingNeedsNeutralInner(hex: "#FFFF00", dark: false))
    XCTAssertTrue(awRingNeedsNeutralInner(hex: "#1A1A1A", dark: true))
    XCTAssertFalse(awRingNeedsNeutralInner(hex: "#3E9BFF", dark: true))
    XCTAssertFalse(awRingNeedsNeutralInner(hex: "3E9BFF", dark: true), "the # is optional")
    XCTAssertFalse(awRingNeedsNeutralInner(hex: nil, dark: false))
    XCTAssertFalse(awRingNeedsNeutralInner(hex: "#12345", dark: false))
    XCTAssertFalse(awRingNeedsNeutralInner(hex: "#GG0000", dark: true))
    XCTAssertNil(awHexRGB("+12345"))

    // The numbers behind it (WCAG 2): white on white is 1, #0A5CFF on white 5.27.
    let white = (1.0, 1.0, 1.0)
    XCTAssertEqual(awContrastRatio(white, white), 1, accuracy: 0.001)
    XCTAssertEqual(awContrastRatio(try XCTUnwrap(awHexRGB("#0A5CFF")), white), 5.27, accuracy: 0.01)
    XCTAssertEqual(awRelativeLuminance((0, 0, 0)), 0, accuracy: 0.0001)
    XCTAssertEqual(awRelativeLuminance(white), 1, accuracy: 0.0001)
    // Today's number on the dark primary: white fails (2.86), onPrimary passes.
    let darkPrimary = try XCTUnwrap(awHexRGB("#3E9BFF"))
    XCTAssertLessThan(awContrastRatio(white, darkPrimary), 4.5)
    XCTAssertGreaterThanOrEqual(awContrastRatio(try XCTUnwrap(awHexRGB("#04234E")), darkPrimary), 4.5)
  }

  func testCalendarDiscFitsTheDigits() {
    // Review fix: the disc was capped at the row height, and on the smallest
    // cards (SE 321×148: rows of 15 pt; Display Zoom 292×141: 13.8 pt) two
    // bold 12 pt digits poked out of today's circle.
    let se = awCalendarDiscDiameter(rowHeight: 15, columnWidth: (321 - 24) / 7.0)
    XCTAssertEqual(se, 17, accuracy: 0.001)
    XCTAssertEqual(awCalendarNumberSize(diameter: se), 10.2, accuracy: 0.001)
    let zoomed = awCalendarDiscDiameter(rowHeight: 83 / 6.0, columnWidth: (292 - 24) / 7.0)
    XCTAssertEqual(zoomed, 83 / 6.0 + 2, accuracy: 0.001)
    XCTAssertEqual(awCalendarNumberSize(diameter: zoomed), 10, accuracy: 0.001)
    for (row, column) in [(15.0, 42.4), (83 / 6.0, 38.3), (20.0, 50.0), (30.0, 60.0)] {
      let d = awCalendarDiscDiameter(rowHeight: row, columnWidth: column)
      let size = awCalendarNumberSize(diameter: d)
      // Two tabular digits are about 1.2 em wide, the cap height about 0.72
      // em: the circle's chord at the cap's top and bottom must hold them.
      let half = 0.36 * size
      let chord = 2 * (pow(d / 2, 2) - half * half).squareRoot()
      XCTAssertGreaterThanOrEqual(chord, 1.2 * size, "row \(row)")
    }
    // The big cards keep the mockup's 22 pt disc and 12 pt number.
    XCTAssertEqual(awCalendarDiscDiameter(rowHeight: 30, columnWidth: 60), 22)
    XCTAssertEqual(awCalendarNumberSize(diameter: 22), 12)
    XCTAssertEqual(awCalendarDiscDiameter(rowHeight: -5, columnWidth: 2), 0)
  }

  func testCalendarTodayOnATintedHomeScreen() {
    // Review fix: in the accented mode a filled circle and its number take
    // one tint and today's number vanished — a ring there instead.
    XCTAssertEqual(awCalendarTodayMark(accented: false), .filled)
    XCTAssertEqual(awCalendarTodayMark(accented: true), .ring)
  }

  func testWeekendRedOnAMarkClearsTheTextFloor() throws {
    // Review fix: at the mockup's 22% the dark mark put #FF6961 at 4.25:1.
    let darkSurface = try XCTUnwrap(awHexRGB("#1C1C1E"))
    let darkMark = awBlend(
      try XCTUnwrap(awHexRGB("#3E9BFF")), over: darkSurface, alpha: awCalendarMarkAlpha(dark: true))
    let darkRed = try XCTUnwrap(awHexRGB("#FF6961"))
    XCTAssertGreaterThanOrEqual(awContrastRatio(darkRed, darkMark), 4.5)
    XCTAssertGreaterThanOrEqual(awContrastRatio((1, 1, 1), darkMark), 4.5)
    let old = awBlend(try XCTUnwrap(awHexRGB("#3E9BFF")), over: darkSurface, alpha: 0.22)
    XCTAssertLessThan(awContrastRatio(darkRed, old), 4.5, "the alpha the review caught")

    let white = (1.0, 1.0, 1.0)
    let lightMark = awBlend(
      try XCTUnwrap(awHexRGB("#0A5CFF")), over: white, alpha: awCalendarMarkAlpha(dark: false))
    XCTAssertGreaterThanOrEqual(awContrastRatio(try XCTUnwrap(awHexRGB("#D70015")), lightMark), 4.5)
    XCTAssertGreaterThanOrEqual(awContrastRatio((0, 0, 0), lightMark), 4.5)
  }

  func testMarksDecodeAndSurviveTheDayPick() throws {
    // A snapshot with `marks` carries them into every entry's content: the
    // day pick, a project's view and the stale day all keep the app's marks.
    let withMarks = v6.replacingOccurrences(
      of: "\"v\":6,",
      with: #""v":6,"marks":{"from":"2026-11-01","to":"2026-12-31","days":["2026-11-03"]},"#)
    let snapshot = try decode(withMarks)
    let expected = AWMarks(from: "2026-11-01", to: "2026-12-31", days: ["2026-11-03"])
    XCTAssertEqual(snapshot.marks, expected)
    for (listId, time) in [(nil, "2026-11-13 00:01"), ("p1", "2026-11-13 00:01"), (nil, "2026-11-20 12:00")]
      as [(String?, String)]
    {
      XCTAssertEqual(
        awEntryContent(snapshot, listId: listId, at: at(time), calendar: calendar).snapshot.marks,
        expected, "\(listId ?? "all") at \(time)")
    }
    XCTAssertNil(try decode(v6).marks, "no marks key: an older app")
  }
}
