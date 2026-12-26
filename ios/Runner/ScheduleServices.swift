import Flutter
import Foundation
import UserNotifications
import WidgetKit

/// The main app owns the database. The extension sees only its display entries.
final class ScheduleServices: NSObject, UNUserNotificationCenterDelegate {
  private let center = UNUserNotificationCenter.current()
  private let updates = ScheduleNotifications()
  private var initialPage: String?
  private var incomingSchedule: URL?
  private var isReady = false
  private var channel: FlutterMethodChannel?
  static let shared = ScheduleServices()

  func attach(_ channel: FlutterMethodChannel) {
    self.channel = channel
    isReady = false
    center.delegate = self
  }

  func takePage() -> String? {
    isReady = true
    defer { initialPage = nil }
    return initialPage
  }

  func requestRefresh() {
    if isReady { channel?.invokeMethod("refreshSchedule", arguments: nil) }
  }

  private let routes = ["today", "tomorrow", "week"]

  func open(_ page: String) {
    guard
      routes.contains(page)
        || page.range(of: #"^(week|day)/[0-9]{4}-[0-9]{2}-[0-9]{2}$"#, options: .regularExpression)
          != nil
    else { return }
    if isReady, let channel {
      channel.invokeMethod("openPage", arguments: page)
    } else {
      initialPage = page
    }
  }

  func takeScheduleDocument() -> URL? {
    defer { incomingSchedule = nil }
    return incomingSchedule
  }

  func handle(_ url: URL) -> Bool {
    if url.isFileURL {
      guard ["json", "ics"].contains(url.pathExtension.lowercased()),
        url.host == nil || url.host == "" || url.host == "localhost"
      else { return false }
      incomingSchedule = url
      if isReady, let channel {
        channel.invokeMethod("openPage", arguments: "scheduleDocument")
      } else {
        initialPage = "scheduleDocument"
      }
      return true
    }
    guard url.scheme == "nexio-schedule", let target = url.host,
      routes.contains(target)
    else { return false }
    open(target)
    return true
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter, didReceive response: UNNotificationResponse,
    withCompletionHandler completionHandler: @escaping () -> Void
  ) {
    let target = response.notification.request.content.userInfo["target"] as? String ?? "today"
    DispatchQueue.main.async {
      self.open(target)
      completionHandler()
    }
  }

  func userNotificationCenter(
    _ center: UNUserNotificationCenter, willPresent notification: UNNotification,
    withCompletionHandler completionHandler: @escaping (UNNotificationPresentationOptions) -> Void
  ) {
    completionHandler([.banner, .list, .sound])
  }

  func status(_ result: @escaping FlutterResult) {
    center.getNotificationSettings { access in
      let enabled =
        access.authorizationStatus == .authorized || access.authorizationStatus == .provisional
      DispatchQueue.main.async {
        var flags = ["notifications": enabled]
        if #available(iOS 16.2, *) { flags["activity"] = CourseActivities.enabled }
        result(flags)
      }
    }
  }

  func test(_ labels: [String: String], _ result: @escaping FlutterResult) {
    let content = UNMutableNotificationContent()
    content.title = labels["title"] ?? "课程提醒测试"
    content.body = labels["body"] ?? "本机通知已开启"
    content.sound = .default
    content.userInfo = ["target": "today"]
    center.add(UNNotificationRequest(identifier: "nexio-demo", content: content, trigger: nil)) {
      error in
      DispatchQueue.main.async {
        if let error {
          result(
            FlutterError(code: "NOTIFICATIONS", message: error.localizedDescription, details: nil))
        } else {
          result(nil)
        }
      }
    }
  }

  func refresh(_ source: String, result: @escaping FlutterResult) {
    Task {
      do {
        try await updates.apply(source)
        await MainActor.run { result(nil) }
      } catch {
        await MainActor.run {
          result(FlutterError(code: "REFRESH", message: "通知或小组件无法刷新，请检查权限", details: nil))
        }
      }
    }
  }
}

private actor ScheduleNotifications {
  private var generation = 0
  private let center = UNUserNotificationCenter.current()

  func apply(_ source: String) async throws {
    generation += 1
    let current = generation
    let plan = try JSONDecoder().decode(SystemPlan.self, from: Data(source.utf8))
    if let url = Snapshot.url {
      let encoder = JSONEncoder()
      encoder.outputFormatting = .sortedKeys
      let reduced = try encoder.encode(Snapshot(events: plan.events, widget: plan.widget))
      let previous = try? Data(contentsOf: url)
      if previous != reduced {
        let group = url.deletingLastPathComponent()
        let images = plan.widget.thumbnails
        let files = FileManager.default
        let saved = previous.flatMap { try? JSONDecoder().decode(Snapshot.self, from: $0) }
        // The extension gets the small, pre-rendered crop, never the original.
        if !images.isEmpty {
          let folder = try files.url(
            for: .applicationSupportDirectory, in: .userDomainMask, appropriateFor: nil,
            create: false)
          for name in images {
            let dest = group.appendingPathComponent(name)
            if !files.fileExists(atPath: dest.path),
              let png = try? Data(contentsOf: folder.appendingPathComponent(name))
            {
              try png.write(
                to: dest, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
            }
          }
        }
        try reduced.write(
          to: url, options: [.atomic, .completeFileProtectionUntilFirstUserAuthentication])
        for name in (saved?.widget.thumbnails ?? []).subtracting(images) {
          try? files.removeItem(at: group.appendingPathComponent(name))
        }
        WidgetCenter.shared.reloadAllTimelines()
      }
    }
    let access = await center.notificationSettings()
    let allowed =
      access.authorizationStatus == .authorized || access.authorizationStatus == .provisional
    guard generation == current else { return }
    var registered = Set<String>()
    if #available(iOS 16.2, *) {
      registered = await CourseActivities.shared.reconcile(plan, allowed: allowed)
    }
    let pending = await center.pendingNotificationRequests()
    guard generation == current else { return }
    var wanted = [String: UNNotificationRequest]()
    for item in plan.alarms
    where allowed && item.startDate > Date() && !registered.contains(item.key) {
      let content = UNMutableNotificationContent()
      content.title = item.title
      content.body = item.body
      content.userInfo = ["target": item.target]
      content.sound = item.kind == "live" ? nil : .default
      content.threadIdentifier = "nexio-schedule"
      let components = Calendar.current.dateComponents(
        [.year, .month, .day, .hour, .minute, .second],
        from: item.startDate)
      let trigger = UNCalendarNotificationTrigger(dateMatching: components, repeats: false)
      wanted[item.key] = UNNotificationRequest(
        identifier: item.key, content: content, trigger: trigger)
      if wanted.count >= 60 { break }
    }
    let obsolete = pending.filter {
      $0.identifier.hasPrefix("schedule-") && wanted[$0.identifier] == nil
    }
    center.removePendingNotificationRequests(withIdentifiers: obsolete.map(\.identifier))
    for entry in wanted.values {
      guard generation == current else { return }
      if pending.contains(where: {
        $0.identifier == entry.identifier && $0.content == entry.content
      }) {
        continue
      }
      try await center.add(entry)
    }
  }
}
