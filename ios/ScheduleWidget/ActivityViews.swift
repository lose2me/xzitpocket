import ActivityKit
import SwiftUI
import WidgetKit

@available(iOSApplicationExtension 16.0, *)
struct LockScreenCourse: Widget {
  var body: some WidgetConfiguration {
    StaticConfiguration(kind: "NexioLock", provider: Provider()) { entry in
      if #available(iOSApplicationExtension 17.0, *) {
        AccessoryLesson(entry: entry).containerBackground(for: .widget) { Color.clear }
      } else {
        AccessoryLesson(entry: entry)
      }
    }.configurationDisplayName("下一节课")
      .description("锁屏查看下一项课程、日程或考试。")
      .supportedFamilies([.accessoryCircular, .accessoryInline, .accessoryRectangular])
  }
}

@available(iOSApplicationExtension 16.0, *)
struct AccessoryLesson: View {
  let entry: ScheduleEntry
  @Environment(\.widgetFamily) var family

  var body: some View {
    let next = entry.data.visible(at: entry.date, offset: 0).first { $0.endDate > entry.date }
    Group {
      if let item = next {
        if family == .accessoryInline {
          Text("\(item.start) \(item.compactTitle) \(item.compactRoom)")
        } else if family == .accessoryCircular {
          ZStack {
            AccessoryWidgetBackground()
            VStack(spacing: 1) {
              Text(
                item.beginDate > entry.date
                  ? entry.data.widget.labels?["starts"] ?? String(localized: "上课")
                  : entry.data.widget.labels?["ends"] ?? String(localized: "下课")
              ).font(.caption2)
              Text(item.beginDate > entry.date ? item.start : item.finish)
                .monospacedDigit().bold().lineLimit(1).minimumScaleFactor(0.7)
            }
          }
        } else {
          VStack(alignment: .leading, spacing: 1) {
            Text(item.compactTitle).font(.headline).widgetAccentable()
            Text("\(item.start)–\(item.finish)").font(.caption)
            if !item.compactRoom.isEmpty { Text(item.compactRoom).font(.caption) }
          }.lineLimit(1).minimumScaleFactor(0.75)
        }
      } else {
        Label(
          entry.data.widget.labels?["empty"] ?? String(localized: "暂无安排"), systemImage: "calendar"
        ).font(.caption)
          .minimumScaleFactor(0.65)
      }
    }.privacySensitive().widgetURL(URL(string: "nexio-schedule://today"))
  }
}

@available(iOSApplicationExtension 16.2, *)
struct LiveCourseWidget: Widget {
  typealias State = CourseActivity.ContentState

  @ViewBuilder
  private func remaining(_ state: State, stale: Bool) -> some View {
    switch state.clock(at: Date(), stale: stale) {
    case .finished:
      Text(state.finished ?? String(localized: "已下课"))
    case .endsAt(let date):
      Text(date, style: .time)
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
        .accessibilityLabel(Text(state.endLabel ?? String(localized: "下课")))
        .accessibilityValue(Text(date, style: .time))
    case .countdown:
      Text(timerInterval: state.start...state.end, countsDown: true)
        .monospacedDigit().lineLimit(1).minimumScaleFactor(0.7)
    }
  }

  @ViewBuilder
  private func slot(_ title: String?, state: State, stale: Bool) -> some View {
    if let title {
      Text(title).font(.caption).lineLimit(1).minimumScaleFactor(0.75)
        .privacySensitive()
    } else {
      remaining(state, stale: stale).font(.caption).frame(width: 56)
    }
  }

  private func accent(_ state: State) -> Color {
    Color(
      red: Double(state.color >> 16 & 255) / 255, green: Double(state.color >> 8 & 255) / 255,
      blue: Double(state.color & 255) / 255)
  }

  var body: some WidgetConfiguration {
    ActivityConfiguration(for: CourseActivity.self) { context in
      let state = context.state
      VStack(alignment: .leading, spacing: 9) {
        HStack(spacing: 6) {
          Image(systemName: "book.fill").foregroundColor(accent(state))
          Text(state.title).font(.headline).lineLimit(1).privacySensitive()
          Spacer(minLength: 4)
          remaining(state, stale: context.isStale).font(.headline)
            .frame(maxWidth: 98, alignment: .trailing)
        }
        Text(state.detail).font(.subheadline).lineLimit(2).foregroundColor(.secondary)
          .privacySensitive()
        ProgressView(timerInterval: state.start...state.end, countsDown: false) {
          EmptyView()
        } currentValueLabel: {
          EmptyView()
        }.tint(accent(state))
      }.padding(16).widgetURL(URL(string: "nexio-schedule://today"))
    } dynamicIsland: { context in
      let state = context.state
      let clock = state.clock(at: Date(), stale: context.isStale)
      return DynamicIsland {
        DynamicIslandExpandedRegion(.leading) {
          Label(state.title, systemImage: "book.fill").lineLimit(1).privacySensitive()
        }
        DynamicIslandExpandedRegion(.trailing) {
          remaining(state, stale: context.isStale).frame(maxWidth: 92)
        }
        DynamicIslandExpandedRegion(.bottom) {
          Text(state.detail).lineLimit(2).privacySensitive()
        }
      } compactLeading: {
        let label = state.leftTimer == true
          ? (clock == .countdown ? nil : state.title) : state.shortTitle
        slot(label, state: state, stale: context.isStale)
      } compactTrailing: {
        slot(clock == .countdown ? state.trailingTitle : nil, state: state, stale: context.isStale)
      } minimal: {
        switch clock {
        case .countdown:
          ProgressView(timerInterval: state.start...state.end, countsDown: true)
            .progressViewStyle(.circular).tint(accent(state))
        case .endsAt:
          Image(systemName: "clock")
        case .finished:
          Image(systemName: "checkmark.circle")
        }
      }.keylineTint(accent(state)).widgetURL(URL(string: "nexio-schedule://today"))
    }
  }
}
