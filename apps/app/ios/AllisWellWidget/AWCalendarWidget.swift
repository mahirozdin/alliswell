// The calendar widget "Takvim" (OPH-496): this month at a glance on a
// systemMedium (4×2) card, iPhone only. Monday-first weeks, Saturday and
// Sunday in red, today in a primary circle, and a soft round mark behind
// every day of this month the app marked — a day with an open task or a
// calendar event, the same days Home's calendar dots (OPH-495).
//
// Native code computes no marks (DESIGN §8 W9): the app writes them into the
// snapshot (`marks`), the server twin into its view, and this file only lays
// out the month (awCalendarGrid) and looks a key up (awIsMarked). The weekday
// labels and the week line are the app's words; the month name and the year
// are the OS's, from the entry's date (WIDGETS §3.1).
//
// iOS only: the macOS widget's build script does not list this file, and the
// whole file sits behind `os(iOS)` as well.

#if os(iOS)
  import SwiftUI
  import WidgetKit

  /// One entry: its date (the month and today come from it) and the snapshot
  /// the turn drew — marks, strings and locale are read from it whole, never
  /// from a day or a list narrowed out of it.
  @available(iOS 17.0, *)
  struct AWCalendarEntry: TimelineEntry {
    let date: Date
    let snapshot: AWSnapshot
  }

  @available(iOS 17.0, *)
  struct AWCalendarProvider: TimelineProvider {
    func placeholder(in context: Context) -> AWCalendarEntry {
      AWCalendarEntry(date: Date(), snapshot: .empty)
    }

    /// The gallery's preview: the App Group snapshot, no request.
    func getSnapshot(in context: Context, completion: @escaping (AWCalendarEntry) -> Void) {
      completion(AWCalendarEntry(date: Date(), snapshot: loadAWSnapshot()))
    }

    /// The same turn the list widget takes (loadAWDrawnSnapshot): the app's
    /// snapshot or the server's newer view, by the same choice; the fetch is
    /// held to the fetcher's claim and its minimum interval, so two widgets
    /// on one screen make one request.
    func getTimeline(
      in context: Context, completion: @escaping (Timeline<AWCalendarEntry>) -> Void
    ) {
      Task {
        let snapshot = await loadAWDrawnSnapshot(fetch: true)
        let now = Date()
        let entries = awCalendarEntryDates(now: now, calendar: .current).map {
          AWCalendarEntry(date: $0, snapshot: snapshot)
        }
        completion(
          Timeline(
            entries: entries,
            policy: .after(now.addingTimeInterval(kAWReloadInterval + awReloadJitter()))))
      }
    }
  }

  @available(iOS 17.0, *)
  struct AWCalendarView: View {
    let entry: AWCalendarEntry
    @Environment(\.colorScheme) private var scheme
    @Environment(\.widgetRenderingMode) private var renderingMode

    var body: some View {
      let snap = entry.snapshot
      let calendar = Calendar.current
      let locale = Locale(identifier: snap.locale)
      let title = awCalendarTitle(for: entry.date, locale: locale, timeZone: calendar.timeZone)
      let week = awCalendarWeekLabel(
        awISOWeek(of: entry.date, timeZone: calendar.timeZone), strings: snap.strings)
      let labels = awCalendarWeekdayLabels(strings: snap.strings, locale: locale)
      let grid = awCalendarGrid(for: entry.date, calendar: calendar, marks: snap.marks)
      let spoken = [title.month + " " + title.year, week].compactMap { $0 }.joined(separator: ", ")

      VStack(alignment: .leading, spacing: 4) {
        HStack(alignment: .firstTextBaseline, spacing: 4) {
          Text(title.month).foregroundStyle(awWeekendRed).widgetAccentable()
          Text(title.year).foregroundStyle(.primary)
          Spacer(minLength: 4)
          if let week {
            Text(week)
              .font(.system(size: 12))
              .foregroundStyle(.secondary)
              .monospacedDigit()
          }
        }
        .font(.system(size: 15, weight: .bold))
        .lineLimit(1)
        .minimumScaleFactor(0.8)
        .frame(height: 18)

        HStack(spacing: 0) {
          ForEach(0..<7, id: \.self) { column in
            Text(column < labels.count ? labels[column] : "")
              .font(.system(size: 10, weight: .semibold))
              .foregroundStyle(column >= 5 ? awWeekendRed : Color.secondary)
              .lineLimit(1)
              .minimumScaleFactor(0.7)
              .widgetAccentable(column >= 5)
              .frame(maxWidth: .infinity)
          }
        }
        .frame(height: 14)

        // Fixed point sizes, so Dynamic Type cannot push a row off the card.
        // The grid gets the card minus 10 + 8 padding, the 18 pt header, the
        // 14 pt weekday row and two 4 pt gaps: on the SE's medium card
        // (321×148 pt) 90 pt, six rows of 15 pt (disc 17, number 10.2 pt); on
        // a Display Zoom card (292×141 pt) 83 pt, rows of 13.8 pt (disc 15.8,
        // number 10 pt). awCalendarDiscDiameter / awCalendarNumberSize.
        GeometryReader { geo in
          let rowHeight = geo.size.height / 6
          let columnWidth = geo.size.width / 7
          let diameter = CGFloat(
            awCalendarDiscDiameter(rowHeight: Double(rowHeight), columnWidth: Double(columnWidth)))
          VStack(spacing: 0) {
            ForEach(0..<grid.count, id: \.self) { row in
              HStack(spacing: 0) {
                ForEach(0..<grid[row].count, id: \.self) { column in
                  AWCalendarCell(
                    day: grid[row][column], diameter: diameter, dark: scheme == .dark,
                    accented: renderingMode == .accented
                  )
                  .frame(width: columnWidth, height: rowHeight)
                }
              }
            }
          }
        }
      }
      .padding(.top, 10)
      .padding(.bottom, 8)
      .padding(.horizontal, 12)
      .accessibilityElement(children: .ignore)
      .accessibilityLabel(spoken)
      .containerBackground(for: .widget) { awWidgetBackground }
      .widgetURL(URL(string: "alliswell://calendar"))
    }
  }

  /// One day: today in a primary circle with its number in `onPrimary`, a
  /// marked day on a soft primary disc, another month's day faded. Weekend
  /// numbers in the weekend red. On a tinted home screen (`accented`) today
  /// is a ring around a primary number, and the weekend joins the accent.
  @available(iOS 17.0, *)
  private struct AWCalendarCell: View {
    let day: AWCalendarDay
    let diameter: CGFloat
    let dark: Bool
    let accented: Bool

    var body: some View {
      let todayMark = awCalendarTodayMark(accented: accented)
      ZStack {
        if day.isToday {
          switch todayMark {
          case .filled:
            Circle().fill(awPrimary).frame(width: diameter, height: diameter)
          case .ring:
            Circle().strokeBorder(Color.primary, lineWidth: 1.5)
              .frame(width: diameter, height: diameter)
              .widgetAccentable()
          }
        } else if day.marked {
          Circle()
            .fill(awPrimary.opacity(awCalendarMarkAlpha(dark: dark)))
            .frame(width: diameter, height: diameter)
        }
        Text(verbatim: String(day.day))
          .font(
            .system(
              size: CGFloat(awCalendarNumberSize(diameter: Double(diameter))),
              weight: day.isToday ? .bold : .regular)
          )
          .monospacedDigit()
          .lineLimit(1)
          .minimumScaleFactor(0.8)
          .foregroundStyle(ink(todayMark))
          .widgetAccentable(day.isWeekend && !day.isToday)
      }
    }

    /// Today's number is `onPrimary`, not white: white on the dark primary is
    /// 2.86:1 and fails I-11 (#04234E is 5.41:1). Inside the accented ring
    /// there is no fill to sit on, so it is the primary ink.
    private func ink(_ todayMark: AWCalendarTodayMark) -> Color {
      if day.isToday { return todayMark == .filled ? awOnPrimary : Color.primary }
      let hue = day.isWeekend ? awWeekendRed : Color.primary
      return day.inMonth ? hue : hue.opacity(0.4)
    }
  }

  @available(iOS 17.0, *)
  struct AWCalendarWidget: Widget {
    var body: some WidgetConfiguration {
      StaticConfiguration(kind: kAWCalendarWidgetKind, provider: AWCalendarProvider()) { entry in
        AWCalendarView(entry: entry)
      }
      .configurationDisplayName("Calendar")
      .description("This month at a glance — days with tasks or events are highlighted.")
      .supportedFamilies([.systemMedium])
      .contentMarginsDisabled()
    }
  }
#endif
