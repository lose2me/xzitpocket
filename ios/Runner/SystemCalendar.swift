import EventKit
import Foundation

/// Only events in our own calendar carrying this installation's URL marker
/// are eligible for replacement. Manual events in that calendar are retained.
final class SystemCalendar {
  struct Plan: Decodable {
    struct Rule: Decodable {
      let unit, interval: Int
      let days, months, monthDays: [Int]?
      let count, ordinal: Int?
      let expire: Double?
      func native() throws -> EKRecurrenceRule {
        guard (1...99).contains(interval) else { throw SyncError.invalidPlan }
        let frequency: EKRecurrenceFrequency
        switch unit {
        case 1: frequency = .daily
        case 2: frequency = .weekly
        case 3, 4: frequency = .monthly
        case 5: frequency = .yearly
        default: throw SyncError.invalidPlan
        }
        let end: EKRecurrenceEnd?
        if let count, count > 0 {
          end = EKRecurrenceEnd(occurrenceCount: count)
        } else if let expire {
          end = EKRecurrenceEnd(end: Date(timeIntervalSince1970: expire / 1000))
        } else {
          end = nil
        }
        let week = try days?.map { day -> EKRecurrenceDayOfWeek in
          guard (1...7).contains(day), let native = EKWeekday(rawValue: day % 7 + 1) else {
            throw SyncError.invalidPlan
          }
          return EKRecurrenceDayOfWeek(native, weekNumber: unit == 4 ? ordinal ?? 1 : 0)
        }
        return EKRecurrenceRule(
          recurrenceWith: frequency, interval: interval, daysOfTheWeek: week,
          daysOfTheMonth: unit == 3 ? monthDays?.map { NSNumber(value: $0) } : nil,
          monthsOfTheYear: months?.map { NSNumber(value: $0) }, weeksOfTheYear: nil,
          daysOfTheYear: nil, setPositions: nil, end: end)
      }
    }

    struct Entry: Decodable {
      let uid, title, location: String
      let teacher, description: String?
      let begin, end: Double
      let rule: Rule?
    }
    let alarm: Int?
    let kind: String?
    let events: [Entry]
  }

  private let store: EKEventStore
  private let defaults: UserDefaults
  private let name: String
  private let key = "nexio.courseCalendar"
  private enum SyncError: Error { case invalidPlan, noCalendar }

  init(
    store: EKEventStore = EKEventStore(), defaults: UserDefaults = .standard,
    name: String = Bundle.main.object(forInfoDictionaryKey: "CFBundleDisplayName") as? String
      ?? "Nexio课程表"
  ) {
    self.store = store
    self.defaults = defaults
    self.name = name
  }

  func request(_ result: @escaping (Bool) -> Void) {
    let completion: EKEventStoreRequestAccessCompletionHandler = { allowed, _ in
      DispatchQueue.main.async { result(allowed) }
    }
    if #available(iOS 17, *) {
      store.requestFullAccessToEvents(completion: completion)
    } else {
      store.requestAccess(to: .event, completion: completion)
    }
  }

  private func target() throws -> EKCalendar {
    if let id = defaults.string(forKey: key), let existing = store.calendar(withIdentifier: id) {
      guard existing.allowsContentModifications else { throw SyncError.noCalendar }
      return existing
    }
    guard
      let source = store.sources.first(where: { $0.sourceType == .local })
        ?? store.defaultCalendarForNewEvents?.source
    else {
      throw SyncError.noCalendar
    }
    let calendar = EKCalendar(for: .event, eventStore: store)
    calendar.title = name
    calendar.source = source
    try store.saveCalendar(calendar, commit: true)
    defaults.set(calendar.calendarIdentifier, forKey: key)
    return calendar
  }

  private func removePrevious(from calendar: EKCalendar, prefix: String, rangeKey: String) throws {
    guard let range = defaults.array(forKey: rangeKey) as? [Date], range.count == 2 else {
      return
    }
    var start = range[0]
    var visited: Set<String> = []
    while start < range[1] {
      let end = min(start.addingTimeInterval(365 * 86400), range[1])
      let predicate = store.predicateForEvents(withStart: start, end: end, calendars: [calendar])
      for event in store.events(matching: predicate).sorted(by: { $0.startDate < $1.startDate }) {
        guard event.url?.absoluteString.hasPrefix(prefix) == true,
          let eventID = event.eventIdentifier, visited.insert(eventID).inserted
        else { continue }
        try store.remove(
          event, span: event.hasRecurrenceRules ? .futureEvents : .thisEvent, commit: false)
      }
      start = end
    }
  }

  func replace(_ raw: String) throws -> Int {
    let plan = try JSONDecoder().decode(Plan.self, from: Data(raw.utf8))
    let agenda = plan.kind == "agenda"
    guard plan.events.count <= 30000, agenda || !plan.events.isEmpty,
      plan.events.allSatisfy({ $0.begin < $0.end && !$0.uid.isEmpty })
    else { throw SyncError.invalidPlan }
    let rangeKey = key + (agenda ? ".agendaRange" : ".range")
    let calendar = try target()
    let owner = defaults.string(forKey: key + ".owner") ?? UUID().uuidString
    defaults.set(owner, forKey: key + ".owner")
    let category = agenda ? "agenda" : "week"
    let prefix = "nexio-schedule://\(category)/\(owner)/"
    do {
      try removePrevious(from: calendar, prefix: prefix, rangeKey: rangeKey)
      for item in plan.events {
        let event = EKEvent(eventStore: store)
        event.calendar = calendar
        event.title = item.title
        event.location = item.location
        event.notes = agenda ? item.description : item.teacher
        event.timeZone = .current
        event.startDate = Date(timeIntervalSince1970: item.begin / 1000)
        event.endDate = Date(timeIntervalSince1970: item.end / 1000)
        guard let url = URL(string: prefix + item.uid) else { throw SyncError.invalidPlan }
        event.url = url
        if agenda, let rule = item.rule { event.addRecurrenceRule(try rule.native()) }
        if !agenda, let minute = plan.alarm {
          event.alarms = [EKAlarm(relativeOffset: -Double(minute) * 60)]
        } else {
          event.alarms = []
        }
        try store.save(event, span: .thisEvent, commit: false)
      }
      try store.commit()
    } catch {
      store.reset()
      throw error
    }
    guard let first = plan.events.map({ $0.begin }).min(),
      let last = plan.events.map({ $0.end }).max()
    else {
      defaults.removeObject(forKey: rangeKey)
      return 0
    }
    defaults.set(
      [
        Date(timeIntervalSince1970: first / 1000 - 1), Date(timeIntervalSince1970: last / 1000 + 1),
      ], forKey: rangeKey)
    return plan.events.count
  }
}
