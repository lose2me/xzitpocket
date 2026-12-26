import ActivityKit
import Foundation
import SwiftUI
import UIKit
import WidgetKit

extension Color {
  fileprivate init(argb: Int) {
    self.init(
      red: Double(argb >> 16 & 255) / 255, green: Double(argb >> 8 & 255) / 255,
      blue: Double(argb & 255) / 255, opacity: Double(argb >> 24 & 255) / 255)
  }
}

extension Lesson {
  var accent: Color { Color(argb: color | 0xff00_0000) }
}

struct ScheduleEntry: TimelineEntry {
  let date: Date
  let data: Snapshot
}

struct Provider: TimelineProvider {
  func placeholder(in context: Context) -> ScheduleEntry {
    let now = Date()
    let lesson = Lesson(
      compactTitle: String(localized: "高等数学"), compactRoom: "A101", teacher: "", start: "08:00",
      finish: "09:40",
      begin: now.timeIntervalSince1970 * 1000,
      end: now.addingTimeInterval(3600).timeIntervalSince1970 * 1000, color: 0x3482ff)
    return ScheduleEntry(date: now, data: Snapshot(events: [lesson], widget: Preferences()))
  }
  func getSnapshot(in context: Context, completion: @escaping (ScheduleEntry) -> Void) {
    completion(
      context.isPreview ? placeholder(in: context) : ScheduleEntry(date: Date(), data: .load()))
  }
  func getTimeline(in context: Context, completion: @escaping (Timeline<ScheduleEntry>) -> Void) {
    let data = Snapshot.load()
    let timeline = data.timeline(at: Date())
    let entries = timeline.dates.map { ScheduleEntry(date: $0, data: data) }
    completion(Timeline(entries: entries, policy: .after(timeline.reload)))
  }
}

@available(iOSApplicationExtension 16.0, *)
private struct LessonBackground: View {
  @Environment(\.widgetRenderingMode) private var renderingMode
  let opacity: Double

  var body: some View {
    if renderingMode == .fullColor {
      RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(opacity))
    }
  }
}

struct DayColumn: View {
  let entry: ScheduleEntry
  let offset: Int
  let limit: Int
  let prefs: Preferences
  var nextOnly = false
  var paired = false

  var body: some View {
    let target = Calendar.current.date(byAdding: .day, value: offset, to: entry.date) ?? entry.date
    let events = entry.data.visible(at: entry.date, offset: offset, unfinishedOnly: nextOnly)
    let scale = min(1.5, max(0.8, prefs.scale ?? 1))
    let ink = prefs.ink.flatMap { $0 == 0 ? nil : Color(argb: $0) }
    let muted = ink?.opacity(0.68) ?? .secondary
    VStack(alignment: .leading, spacing: 5) {
      HStack(spacing: 5) {
        Text(
          offset == 0
            ? prefs.labels?["today"] ?? String(localized: "今日")
            : prefs.labels?["tomorrow"] ?? String(localized: "明日")
        )
        .bold().lineLimit(1).minimumScaleFactor(0.7)
        Text(target, format: .dateTime.month(.twoDigits).day(.twoDigits)).foregroundColor(muted)
        if events.count > limit {
          Text("+\(events.count-limit)").foregroundColor(ink ?? .blue)
        } else if !paired, let title = prefs.weekTitle(at: target) {
          Text(title).foregroundColor(muted)
        }
      }.font(.caption).lineLimit(1).minimumScaleFactor(0.7)
      if events.isEmpty {
        Text(prefs.labels?["empty"] ?? String(localized: "暂无安排")).font(.callout).foregroundColor(
          muted)
      }
      ForEach(Array(events.prefix(limit).enumerated()), id: \.offset) { _, item in
        HStack(spacing: 6) {
          Capsule().fill(item.accent).frame(width: 3)
          VStack(alignment: .leading, spacing: 2) {
            Text(item.compactTitle).font(.system(size: 15 * scale, weight: .semibold)).lineLimit(1)
              .minimumScaleFactor(0.75)
            if item.inClass(at: entry.date), nextOnly,
              #available(iOSApplicationExtension 16.0, *)
            {
              HStack(spacing: 4) {
                Text(prefs.labels?["inClass"] ?? "").lineLimit(1)
                Text(timerInterval: item.beginDate...item.endDate, countsDown: true)
                  .monospacedDigit().frame(maxWidth: 64, alignment: .leading)
              }.font(.caption).minimumScaleFactor(0.72)
            }
            Text(
              [
                item.inClass(at: entry.date) && !nextOnly ? prefs.labels?["inClass"] ?? "" : "",
                "\(item.start)–\(item.finish)", item.compactRoom,
                prefs.teacher == false ? "" : item.teacher,
              ]
              .filter { !$0.isEmpty }.joined(separator: " ")
            )
            .font(.system(size: 12 * scale)).lineLimit(2).foregroundColor(muted)
          }.frame(maxWidth: .infinity, alignment: .leading)
        }.padding(5).frame(maxHeight: .infinity)
          .background {
            if #available(iOSApplicationExtension 16.0, *) {
              LessonBackground(opacity: prefs.rowOpacity)
            } else {
              RoundedRectangle(cornerRadius: 10).fill(Color.secondary.opacity(prefs.rowOpacity))
            }
          }
          .privacySensitive()
      }
      Spacer(minLength: 0)
    }.foregroundColor(ink ?? .primary)
      .frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .topLeading)
  }
}

struct ScheduleView: View {
  let entry: ScheduleEntry
  let face: ScheduleFace
  @Environment(\.widgetFamily) var family
  @Environment(\.colorScheme) var system
  private var prefs: Preferences { entry.data.widget.appearance(face, dark: system == .dark) }
  private var palette: ColorScheme {
    switch prefs.theme {
    case 1: return .light
    case 2: return .dark
    default: return system
    }
  }
  @ViewBuilder private var background: some View {
    let opacity = prefs.backgroundOpacity
    let color = palette == .dark ? Color.black : Color.white
    if let name = prefs.thumbnail,
      let file = Snapshot.url?.deletingLastPathComponent().appendingPathComponent(name),
      let picture = UIImage(contentsOfFile: file.path)
    {
      GeometryReader { proxy in
        Image(uiImage: picture).resizable().scaledToFill()
          .frame(width: proxy.size.width, height: proxy.size.height).clipped()
          .overlay(color.opacity(0.4)).opacity(opacity)
      }
    } else {
      color.opacity(opacity)
    }
  }
  var body: some View {
    let wide = family != .systemSmall && face == .pair
    let isLarge = family == .systemLarge || family == .systemExtraLarge
    let offset = face.offset(at: entry.date, preferences: entry.data.widget)
    let main = HStack(alignment: .top, spacing: 9) {
      DayColumn(
        entry: entry, offset: offset, limit: face == .upcoming ? 1 : (isLarge ? 5 : 2),
        prefs: prefs, nextOnly: face == .upcoming, paired: wide)
      if wide, let destination = URL(string: "nexio-schedule://tomorrow") {
        Link(destination: destination) {
          DayColumn(entry: entry, offset: 1, limit: isLarge ? 5 : 2, prefs: prefs, paired: true)
        }.buttonStyle(.plain)
      }
    }.environment(\.colorScheme, palette)
      .widgetURL(URL(string: offset == 0 ? "nexio-schedule://today" : "nexio-schedule://tomorrow"))
    if #available(iOSApplicationExtension 17.0, *) {
      main.containerBackground(for: .widget) { background }
    } else {
      main.padding(12).background(background)
    }
  }
}

struct DayWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "NexioDay", provider: Provider()) { entry in
      ScheduleView(entry: entry, face: .schedule)
    }.configurationDisplayName("课程提醒").description("查看今天的课程、日程和考试。")
      .supportedFamilies([.systemSmall, .systemMedium, .systemLarge])
  }
}
struct CompactWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "NexioCompact", provider: Provider()) { entry in
      ScheduleView(entry: entry, face: .compact)
    }.configurationDisplayName("小尺寸").description("紧凑显示今天的课程和日程。")
      .supportedFamilies([.systemSmall])
  }
}

struct UpcomingWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "NexioUpcoming", provider: Provider()) { entry in
      ScheduleView(entry: entry, face: .upcoming)
    }.configurationDisplayName("今日课程").description("查看下一项课程、日程或考试。")
      .supportedFamilies([.systemSmall, .systemMedium])
  }
}

struct PairWidget: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "NexioPair", provider: Provider()) { entry in
      ScheduleView(entry: entry, face: .pair)
    }.configurationDisplayName("今明课程").description("对照今天和明天的安排。")
      .supportedFamilies([.systemMedium, .systemLarge, .systemExtraLarge])
  }
}
@main
struct CourseWidgets: WidgetBundle {
  var body: some Widget {
    DayWidget()
    CompactWidget()
    PairWidget()
    UpcomingWidget()
    if #available(iOS 16.1, *) { LockScreenCourse() }
    if #available(iOSApplicationExtension 16.2, *) { LiveCourseWidget() }
  }
}
