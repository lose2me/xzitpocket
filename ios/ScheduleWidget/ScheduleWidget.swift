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
  let color: Color

  var body: some View {
    if renderingMode == .fullColor { RoundedRectangle(cornerRadius: 12).fill(color) }
  }
}

struct DayColumn: View {
  let entry: ScheduleEntry
  let face: ScheduleFace
  let offset: Int
  let prefs: Preferences
  @Environment(\.colorScheme) private var scheme

  private var scale: CGFloat { min(1.5, max(0.8, prefs.scale ?? 1)) }
  private var ink: Color? { prefs.ink.flatMap { $0 == 0 ? nil : Color(argb: $0) } }
  private var secondary: Color { ink ?? .secondary }
  private var activeColor: Color { ink ?? Color(argb: 0xff21_96f3) }

  var body: some View {
    let target = Calendar.current.date(byAdding: .day, value: offset, to: entry.date) ?? entry.date
    let events = entry.data.visible(at: entry.date, offset: offset, unfinishedOnly: face == .upcoming)
    GeometryReader { bounds in
      let size = bounds.size
      let wide = size.width >= 226 * min(1.15, scale)
      let capacity = max(1, min(5, Int((size.height - 20 * scale) / (49 * scale))))
      VStack(alignment: .leading, spacing: 6) {
        HStack(spacing: 4) {
          Text(prefs.heading(at: target, face: face, tomorrow: offset == 1))
          Spacer(minLength: 0)
          if face != .pair, let week = prefs.weekTitle(at: target) { Text(week) }
        }.font(.system(size: 14 * scale, weight: .bold))
          .foregroundColor(secondary).lineLimit(1).minimumScaleFactor(0.7).padding(.horizontal, 3)
        if let first = events.first {
          if face == .upcoming {
            overview(first, events: events, width: size.width)
          } else {
            ForEach(Array(events.prefix(capacity).enumerated()), id: \.offset) { _, item in
              row(item, wide: wide, timer: size.width >= 274 * scale)
            }
          }
        } else {
          Text(entry.data.emptyMessage(for: target, tomorrow: offset == 1))
            .font(.system(size: 14 * scale)).foregroundColor(secondary).minimumScaleFactor(0.75)
            .lineLimit(2).frame(maxWidth: .infinity, maxHeight: .infinity)
        }
      }.foregroundColor(ink ?? .primary).frame(width: size.width, height: size.height)
    }
  }

  @ViewBuilder private func countdown(_ item: Lesson) -> some View {
    if #available(iOSApplicationExtension 16.0, *) {
      Text(timerInterval: item.beginDate...item.endDate, countsDown: true)
        .monospacedDigit().font(.system(size: 13 * scale, weight: .semibold))
        .foregroundColor(activeColor).frame(width: 60 * scale, alignment: .trailing)
        .minimumScaleFactor(0.75).lineLimit(1)
    } else {
      Text(item.finish).font(.caption.bold()).foregroundColor(activeColor)
    }
  }

  private func row(_ item: Lesson, wide: Bool, timer: Bool) -> some View {
    let active = item.inClass(at: entry.date)
    let light = scheme == .light
    let surface = light ? Color.white : Color(argb: 0xff26_2626)
    let highlight = prefs.thumbnail == nil ? Color(argb: 0xff21_96f3)
      : Color(argb: light ? 0xffd6_ecfd : 0xff25_3b4c)
    let fill = (active ? highlight : surface).opacity(prefs.rowOpacity(active: active))
    let info = item.details(wide: wide, showTeacher: prefs.teacher != false)
    return HStack(spacing: 8) {
      if wide {
        VStack(alignment: .leading, spacing: 1) {
          Text(item.start)
          Text(item.finish).opacity(0.7)
        }.font(.system(size: 12 * scale, weight: .medium)).foregroundColor(secondary)
          .monospacedDigit().fixedSize(horizontal: true, vertical: false)
      }
      Capsule().fill(item.accent).frame(width: 4).padding(.vertical, 6)
      VStack(alignment: .leading, spacing: 1) {
        Text(item.compactTitle).font(.system(size: 14 * scale, weight: .medium))
        if !wide {
          Text("\(item.start)-\(item.finish)").font(.system(size: 12 * scale)).foregroundColor(secondary)
        }
        if !info.isEmpty {
          Text(info).font(.system(size: 12 * scale)).foregroundColor(secondary)
        }
      }.frame(maxWidth: .infinity, alignment: .leading)
      if active && timer { countdown(item) }
    }.lineLimit(1).minimumScaleFactor(0.72)
      .padding(.horizontal, wide ? 10 : 6).padding(.vertical, 2)
      .frame(maxHeight: .infinity)
      .background {
        if #available(iOSApplicationExtension 16.0, *) {
          LessonBackground(color: fill)
        } else {
          RoundedRectangle(cornerRadius: 12).fill(fill)
        }
      }
      .privacySensitive()
  }

  private func detail(_ text: String, icon: String, size: CGFloat) -> some View {
    HStack(spacing: 6) {
      Image(systemName: icon).font(.system(size: 12))
      Text(text).font(.system(size: size, weight: .medium))
    }.foregroundColor(secondary)
  }

  private func overview(_ first: Lesson, events: [Lesson], width: CGFloat) -> some View {
    let detailSize = min(14 * scale, (width - 24) / 6)
    let active = first.inClass(at: entry.date)
    let next = events.dropFirst(active ? 1 : 0).prefix(8)
    return VStack(alignment: .leading, spacing: 3) {
      Spacer(minLength: 0).frame(maxHeight: 7)
      HStack(spacing: 4) {
        Text(first.compactTitle).font(.system(size: 17 * scale, weight: .semibold))
        if active && width >= 274 * scale {
          Spacer(minLength: 0)
          countdown(first)
        }
      }.padding(.bottom, 3)
      detail("\(first.start)-\(first.finish)", icon: "clock.fill", size: detailSize)
      if !first.compactRoom.isEmpty {
        detail(first.compactRoom, icon: "location.circle.fill", size: detailSize)
      }
      Spacer(minLength: 0)
      HStack(spacing: 4) {
        Text(prefs.remaining(events.count)).font(.system(size: 12 * scale))
          .foregroundColor(secondary).layoutPriority(1)
        if !next.isEmpty {
          HStack(spacing: 4) {
            ForEach(Array(next.enumerated()), id: \.offset) { _, item in
              Circle().fill(item.accent).frame(maxWidth: 7 * scale, maxHeight: 7 * scale)
            }
          }.frame(maxWidth: CGFloat(next.count) * 11 * scale, maxHeight: 7 * scale)
        }
      }
    }.lineLimit(1).minimumScaleFactor(0.7)
      .padding(.horizontal, 3).frame(maxWidth: .infinity, maxHeight: .infinity, alignment: .leading)
      .privacySensitive()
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
    let color = palette == .dark ? Color(argb: 0xff1a_1a1a)
      : face == .upcoming ? Color.white : Color(argb: 0xfff7_f7f7)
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
    let offset = face.offset(at: entry.date, preferences: entry.data.widget)
    let main = HStack(alignment: .top, spacing: 9) {
      DayColumn(entry: entry, face: face, offset: offset, prefs: prefs)
      if wide, let destination = URL(string: "nexio-schedule://tomorrow") {
        Link(destination: destination) {
          DayColumn(entry: entry, face: face, offset: 1, prefs: prefs)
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
