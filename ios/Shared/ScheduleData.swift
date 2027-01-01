import ActivityKit
import Foundation

struct Lesson: Codable, Hashable {
  let compactTitle: String
  let compactRoom: String
  let teacher: String
  let start: String
  let finish: String
  let begin: Double
  let end: Double
  let color: Int
  var agenda: Bool?
  var course: Bool?
  var section: String?

  func details(wide: Bool, showTeacher: Bool) -> String {
    [wide ? section ?? "" : "", compactRoom, showTeacher ? teacher : ""]
      .filter { !$0.isEmpty }.joined(separator: "｜")
  }

  func inClass(at date: Date) -> Bool {
    course == true && beginDate <= date && date < endDate
  }

  var beginDate: Date { Date(timeIntervalSince1970: begin / 1000) }
  var endDate: Date { Date(timeIntervalSince1970: end / 1000) }
}

struct FaceAppearance: Codable {
  var theme: Int?
  var scale: Double?
  var opacity: Double?
  var image: String?
  var hideDarkPhoto: Bool?
  var ink: Int?

  var thumbnail: String? {
    guard let image,
      image.range(of: #"^widget-[a-f0-9-]{36}[.]png$"#, options: .regularExpression) != nil
    else { return nil }
    return image
  }
}

struct Preferences: Codable {
  var faces: [String: FaceAppearance]?

  var labels: [String: String]?
  var theme: Int?
  var agenda: Bool?
  var hideFinished: Bool?
  var teacher: Bool?
  var scale: Double?
  var opacity: Double?
  var tomorrowAt: [Int64]?
  var weekTitles: [String: String]?
  var weekdays: [String]?
  var emptyDays: [String: String]?

  static func dayKey(_ date: Date) -> String {
    let calendar = Calendar(identifier: .gregorian)
    return String(format: "%04d-%02d-%02d", calendar.component(.year, from: date),
      calendar.component(.month, from: date), calendar.component(.day, from: date))
  }

  func weekTitle(at date: Date) -> String? { weekTitles?[Self.dayKey(date)] }

  func heading(at date: Date, face: ScheduleFace, tomorrow: Bool) -> String {
    let index = (Calendar.current.component(.weekday, from: date) + 5) % 7
    let weekday = weekdays.flatMap { $0.indices.contains(index) ? $0[index] : nil }
      ?? date.formatted(.dateTime.weekday(.abbreviated))
    let next = labels?["nextDay"] ?? String(localized: "明日")
    switch face {
    case .compact: return weekday
    case .upcoming: return tomorrow ? next : weekday
    case .schedule, .pair:
      let future = face == .schedule ? labels?["tomorrowTitle"] ?? next : next
      let today = labels?["today"] ?? String(localized: "今日")
      return "\(tomorrow ? future : today) / \(weekday)"
    }
  }

  func remaining(_ count: Int) -> String {
    if count <= 1 { return labels?["noMore"] ?? String(localized: "没有其他课程") }
    return (labels?["more"] ?? String(localized: "还有%d节课"))
      .replacingOccurrences(of: "%d", with: String(count - 1))
  }

  var ink: Int?
  var thumbnail: String?

  func appearance(_ face: ScheduleFace, dark: Bool = false) -> Preferences {
    guard let style = faces?[face.rawValue] else { return self }
    var result = self
    let photo = style.thumbnail
    let hidden = dark && photo != nil && style.hideDarkPhoto == true
    result.thumbnail = hidden ? nil : photo
    result.ink = hidden ? 0xffff_ffff : style.ink
    result.theme = hidden ? 2 : style.theme ?? theme
    result.scale = style.scale ?? scale
    result.opacity = style.opacity ?? opacity
    return result
  }

  var thumbnails: Set<String> {
    Set(faces?.values.compactMap(\.thumbnail) ?? [])
  }

  var transitions: [Date] {
    (tomorrowAt ?? []).map { Date(timeIntervalSince1970: Double($0) / 1000) }
  }

  func offset(at instant: Date, calendar: Calendar = .current) -> Int {
    let start = calendar.startOfDay(for: instant)
    return transitions.contains { $0 >= start && $0 <= instant } ? 1 : 0
  }

  var backgroundOpacity: Double { min(1, max(0, opacity ?? 1)) }
  func rowOpacity(active: Bool) -> Double {
    if thumbnail != nil { return backgroundOpacity * 0.6 }
    return active ? backgroundOpacity * 0.1 : backgroundOpacity
  }
}

enum ScheduleFace: String {
  case schedule, compact, pair, upcoming

  func offset(at date: Date, preferences: Preferences, calendar: Calendar = .current) -> Int {
    switch self {
    case .compact, .pair: return 0
    case .schedule, .upcoming: return preferences.offset(at: date, calendar: calendar)
    }
  }
}

struct Snapshot: Codable {
  var events: [Lesson]
  var widget: Preferences

  static var url: URL? {
    guard let group = Bundle.main.infoDictionary?["ScheduleGroup"] as? String else { return nil }
    return FileManager.default.containerURL(forSecurityApplicationGroupIdentifier: group)?
      .appendingPathComponent("widget.json")
  }

  static func load() -> Snapshot {
    if let url, let bytes = try? Data(contentsOf: url),
      let snapshot = try? JSONDecoder().decode(Self.self, from: bytes)
    {
      return snapshot
    }
    return Snapshot(events: [], widget: Preferences())
  }

  /// Limit ordinary changes to one every five minutes. Keep the local day
  /// boundary even on busy dates when WidgetKit defers the requested reload.
  func timeline(at now: Date, calendar: Calendar = .current) -> (dates: [Date], reload: Date) {
    let start = calendar.startOfDay(for: now)
    let tomorrow =
      calendar.date(byAdding: .day, value: 1, to: start)
      ?? start.addingTimeInterval(86400)
    let horizon =
      calendar.date(byAdding: .day, value: 1, to: tomorrow)
      ?? tomorrow.addingTimeInterval(86400)
    let transitions = widget.transitions.filter { $0 > now && $0 < horizon }
    var anchors = Set(transitions)
    anchors.insert(tomorrow)
    var changes = anchors
    for item in events where widget.agenda == true || item.agenda != true {
      for date in [item.beginDate, item.endDate] where date > now && date < horizon {
        changes.insert(date)
      }
    }
    var dates = [now]
    var reload = tomorrow
    for date in changes.sorted() {
      let last = dates.last ?? now
      if date <= last { continue }
      if !anchors.contains(date) && date.timeIntervalSince(last) < 300 {
        let next = last.addingTimeInterval(300)
        // Let the exact summary or midnight transition take precedence.
        if anchors.contains(where: { $0 > last && $0 <= next }) || next >= horizon { continue }
        dates.append(next)
      } else {
        if anchors.contains(date), dates.count > 1, date.timeIntervalSince(last) < 300,
          !anchors.contains(last)
        {
          dates.removeLast()
        }
        dates.append(date)
      }
      if dates.count == 47 {
        reload = min(tomorrow, dates.last ?? tomorrow)
        if reload < tomorrow { dates.append(tomorrow) }
        break
      }
    }
    return (dates, reload)
  }

  func emptyMessage(for target: Date, tomorrow: Bool) -> String {
    if let hint = widget.emptyDays?[Preferences.dayKey(target)] { return hint }
    let done = !tomorrow && events.contains {
      $0.course == true && Calendar.current.isDate(target, inSameDayAs: $0.beginDate)
    }
    let key = done ? "done" : (tomorrow ? "emptyTomorrow" : "emptyToday")
    return widget.labels?[key] ?? widget.labels?["empty"] ?? String(localized: "暂无安排")
  }

  func visible(
    at instant: Date, offset: Int, unfinishedOnly: Bool = false, calendar: Calendar = .current
  )
    -> [Lesson]
  {
    guard let target = calendar.date(byAdding: .day, value: offset, to: instant) else { return [] }
    let visible = events.filter { item in
      let startsOnDay = calendar.isDate(target, inSameDayAs: item.beginDate)
      let carry = offset == 0 && item.beginDate <= instant && item.endDate > instant
      return (startsOnDay || carry) && (widget.agenda == true || item.agenda != true)
        && ((!unfinishedOnly && widget.hideFinished == false) || item.endDate > instant)
    }.sorted { $0.begin < $1.begin }
    return visible
  }
}

struct ScheduleAlarm: Decodable {
  let kind: String
  let time: Int64
  let end: Int64?
  let title: String
  let body: String
  let target: String
  let identity: String?
  let room: String?
  let begins: Int64?
  let courseTitle: String?
  let color: Int?

  var startDate: Date { Date(timeIntervalSince1970: Double(time) / 1000) }
  var endDate: Date {
    let cutoff = kind == "next" ? begins : end
    return Date(timeIntervalSince1970: Double(cutoff ?? time) / 1000)
  }
  var supportsActivity: Bool {
    (kind == "live" || kind == "next") && endDate > startDate
  }
  var activityTitle: String { kind == "next" ? (courseTitle ?? title) : title }

  /// A nil compact value tells the widget to render the system timer.
  func slot(_ mode: Int) -> String? {
    if mode == 2 { return nil }
    let text = mode == 1 && !(room ?? "").isEmpty ? room : courseTitle
    return String((text ?? title).prefix(24))
  }
  var key: String { "schedule-\(kind)-\(time)-\(identity ?? "daily")" }
}

struct SystemPlan: Decodable {
  let alarms: [ScheduleAlarm]
  let events: [Lesson]
  let widget: Preferences
  let settings: Mode

  struct ActivityWindow {
    let alarm: ScheduleAlarm
    let following: ScheduleAlarm?
    var key: String { (following ?? alarm).key }
    var handled: [String] { following == nil ? [alarm.key] : [alarm.key, key] }
  }

  /// Reserve one island for adjacent reminders of the same lesson. Keep
  /// gaps, later sections, and simultaneous courses as separate windows.
  func activityWindows(at now: Date) -> [ActivityWindow] {
    let horizon = now.addingTimeInterval(86400)
    let pending = alarms.filter {
      $0.supportsActivity && $0.endDate > now && $0.startDate < horizon
    }
    var result = [ActivityWindow]()
    for item in pending {
      if result.contains(where: { $0.key == item.key }) { continue }
      var following: ScheduleAlarm?
      if item.kind == "next", let id = item.identity {
        following = pending.first {
          $0.kind == "live" && $0.identity == id && $0.time == item.begins
        }
      }
      result.append(ActivityWindow(alarm: item, following: following))
      // Leave system capacity for other apps.
      if result.count == 2 { break }
    }
    return result
  }

  struct Mode: Decodable {
    let activity: Bool?
    let compactRoom: Bool?
    let islandLeft: Int?
    let islandRight: Int?
    let islandInClass: Int?

    var leftSlot: Int { islandLeft ?? (compactRoom == true ? 1 : 0) }
    func rightSlot(_ item: ScheduleAlarm) -> Int {
      if item.kind == "live" { return islandInClass ?? 2 }
      return islandRight ?? 1
    }
  }
}

@available(iOS 16.2, *)
struct CourseActivity: ActivityAttributes {
  let key: String

  struct ContentState: Codable, Hashable {
    let title: String
    let detail: String
    let shortTitle: String
    let color: Int
    let start: Date
    let end: Date
    var finished: String?
    var leftTimer: Bool?
    var trailingTitle: String?
    var classEnd: Date?
    var endLabel: String?

    enum Clock: Equatable {
      case countdown
      case endsAt(Date)
      case finished
    }

    // A pre-class stale date can fire while the host is suspended. Show the
    // actual end time until the next host update provides a fresh countdown.
    func clock(at now: Date, stale: Bool) -> Clock {
      if !stale && now < end { return .countdown }
      if let classEnd, now < classEnd { return .endsAt(classEnd) }
      return .finished
    }
  }
}
