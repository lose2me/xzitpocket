import ActivityKit
import UIKit

/// Schedules and reconciles local activities using the same plan as reminders.
@available(iOS 16.2, *)
@MainActor
final class CourseActivities {
  static let shared = CourseActivities()
  typealias Live = Activity<CourseActivity>
  private var boundary: Timer?

  static var enabled: Bool { ActivityAuthorizationInfo().areActivitiesEnabled }

  /// Returns the alarm keys already handled by ActivityKit. Other reminders
  /// should stay in UNUserNotificationCenter, including on older systems.
  func reconcile(_ plan: SystemPlan, allowed: Bool) async -> Set<String> {
    boundary?.invalidate()
    boundary = nil
    let now = Date()
    let useLive = allowed && Self.enabled && plan.settings.activity != false
    let relevant =
      useLive
      ? plan.alarms.filter {
        $0.supportsActivity && $0.endDate > now && $0.startDate < now.addingTimeInterval(86400)
      } : []
    // Leave capacity for other applications, even with overlapping classes.
    let selected = Array(relevant.prefix(2))
    let keys = Set(selected.map(\.key))
    var registered = Set<String>()
    for activity in Live.activities where !keys.contains(activity.attributes.key) {
      await activity.end(nil, dismissalPolicy: .immediate)
    }
    for item in selected {
      let leading = item.slot(plan.settings.leftSlot)
      let trailing = item.slot(plan.settings.rightSlot(item))
      let completion = item.kind == "next" ? "inClass" : "finished"
      let state = CourseActivity.ContentState(
        title: String(item.activityTitle.prefix(150)), detail: String(item.body.prefix(250)),
        shortTitle: leading ?? "", color: item.color ?? 0xff34_82ff,
        start: item.startDate, end: item.endDate, finished: plan.widget.labels?[completion],
        leftTimer: leading == nil, trailingTitle: trailing
      )
      let attributes = CourseActivity(key: item.key)
      let content = ActivityContent(state: state, staleDate: state.end)
      if let match = Live.activities.first(where: { $0.attributes.key == item.key }) {
        if match.content.state != state { await match.update(content) }
        registered.insert(item.key)
        continue
      }
      guard UIApplication.shared.applicationState == .active else { continue }
      do {
        if state.start <= now {
          _ = try Live.request(attributes: attributes, content: content, pushType: nil)
        } else if #available(iOS 26.0, *) {
          let alert = AlertConfiguration(
            title: "\(state.title)", body: "\(state.detail)", sound: .default)
          _ = try Live.request(
            attributes: attributes, content: content, pushType: nil,
            style: .standard, alertConfiguration: alert, start: state.start)
        } else {
          continue
        }
        registered.insert(item.key)
      } catch {
        // Capacity or system preference may change after the status check.
        // The caller retains the ordinary local notification in this case.
      }
    }
    if let next = selected.flatMap({ [$0.startDate, $0.endDate] }).filter({ $0 > now }).min() {
      boundary = Timer.scheduledTimer(
        withTimeInterval: max(0.5, next.timeIntervalSinceNow + 0.2),
        repeats: false
      ) { _ in
        ScheduleServices.shared.requestRefresh()
      }
    }
    return registered
  }
}
