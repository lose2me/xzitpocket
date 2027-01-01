import CoreLocation
import EventKit
import Foundation
import UIKit
import XCTest

@testable import Runner

final class RunnerTests: XCTestCase {
  @MainActor
  func testStatusBubblesStayReadableAndDoNotBlockSmallWindows() async throws {
    let presenter = ToastPresenter()
    let page = UIViewController()
    let host = try XCTUnwrap(page.view)
    host.frame = CGRect(x: 0, y: 0, width: 844, height: 390)
    presenter.show("已复制", longDuration: false, in: page)
    presenter.show("本机：备份成功\n云端：备份失败", longDuration: true, in: page)
    let stack = try XCTUnwrap(host.subviews.compactMap { $0 as? UIStackView }.first)
    XCTAssertFalse(stack.isUserInteractionEnabled)
    for size in [CGSize(width: 844, height: 390), CGSize(width: 240, height: 480)] {
      host.frame.size = size
      host.layoutIfNeeded()
      XCTAssertEqual(stack.arrangedSubviews.count, 2)
      XCTAssertGreaterThan(stack.bounds.height, 70)
      XCTAssertGreaterThanOrEqual(stack.frame.minX, 12)
      XCTAssertLessThanOrEqual(stack.frame.maxX, size.width - 12)
      XCTAssertLessThan(stack.frame.maxY, size.height)
      XCTAssertGreaterThan(stack.arrangedSubviews[0].bounds.height, stack.arrangedSubviews[1].bounds.height)
    }
    try await Task.sleep(nanoseconds: 2_600_000_000)
    XCTAssertEqual(stack.arrangedSubviews.count, 1)
    try await Task.sleep(nanoseconds: 1_500_000_000)
    XCTAssertNil(stack.superview)
  }

  @MainActor
  func testCardShareSheetUsesAnAnchorOnIPad() throws {
    let host = UIViewController()
    host.view.frame = CGRect(x: 0, y: 0, width: 640, height: 780)
    let png = UIGraphicsImageRenderer(size: CGSize(width: 18, height: 18)).pngData { ctx in
      ctx.fill(CGRect(x: 0, y: 0, width: 18, height: 18))
    }
    let sheet = try XCTUnwrap(DeviceBridge.shareSheet(text: "Code 123456", png: png, in: host))
    if UIDevice.current.userInterfaceIdiom == .pad {
      let popover = try XCTUnwrap(sheet.popoverPresentationController)
      XCTAssertTrue(popover.sourceView === host.view)
      XCTAssertTrue(host.view.bounds.contains(popover.sourceRect))
    }
    XCTAssertNil(DeviceBridge.shareSheet(text: "Test", png: Data(), in: host))
    let file = FileManager.default.temporaryDirectory
      .appendingPathComponent(UUID().uuidString).appendingPathExtension("txt")
    try Data("test log".utf8).write(to: file)
    defer { try? FileManager.default.removeItem(at: file) }
    let logSheet = DeviceBridge.activitySheet([file], in: host)
    if UIDevice.current.userInterfaceIdiom == .pad {
      let popover = try XCTUnwrap(logSheet.popoverPresentationController)
      XCTAssertTrue(popover.sourceView === host.view)
      XCTAssertTrue(host.view.bounds.contains(popover.sourceRect))
    }
  }

  func testScopedBackupFolderSurvivesRestartAndRejectsStaleHandles() throws {
    let suite = "nexio.directory.tests." + UUID().uuidString
    let prefs = try XCTUnwrap(UserDefaults(suiteName: suite))
    let manager = FileManager.default
    let parent = manager.temporaryDirectory.appendingPathComponent(suite)
    let root = parent.appendingPathComponent("semester")
    try manager.createDirectory(at: root, withIntermediateDirectories: true)
    defer {
      prefs.removePersistentDomain(forName: suite)
      try? manager.removeItem(at: parent)
    }
    let chosen = try BackupFolder(prefs: prefs).select(root)
    XCTAssertEqual(chosen["label"], "semester")
    let folder = BackupFolder(prefs: prefs)
    let id = try XCTUnwrap(folder.status["id"])
    XCTAssertEqual(folder.status, chosen)
    let name = "backup_20261221_004512_full-2-abcdef12.json"
    let contents = Data("fixture".utf8)
    XCTAssertTrue(try folder.handle("write", id: id, name: name, bytes: contents) as? Bool == true)
    XCTAssertThrowsError(try folder.handle("write", id: id, name: name, bytes: Data("other".utf8)))
    XCTAssertThrowsError(try folder.handle("read", id: id, name: "../" + name))
    XCTAssertEqual(try folder.handle("read", id: id, name: name) as? Data, contents)
    let cmp = "秋季_20261221_105543.json"
    try contents.write(to: root.appendingPathComponent(cmp))
    let ignored = root.appendingPathComponent("other.json")
    try contents.write(to: ignored)
    let link = "backup_20261221_005912.json"
    try manager.createSymbolicLink(
      at: root.appendingPathComponent(link), withDestinationURL: ignored)
    XCTAssertEqual(
      try (folder.handle("list", id: id) as? [String])?.sorted(), [cmp, name].sorted())
    XCTAssertThrowsError(try folder.handle("remove", id: id, name: link))
    XCTAssertThrowsError(try folder.handle("read", id: id, name: link))
    XCTAssertThrowsError(try folder.handle("remove", id: id, name: "other.json"))
    let next = try folder.select(root)
    XCTAssertThrowsError(try folder.handle("remove", id: id, name: name))
    XCTAssertTrue(try folder.handle("remove", id: next["id"], name: name) as? Bool == true)
    XCTAssertFalse(manager.fileExists(atPath: root.appendingPathComponent(name).path))
    XCTAssertTrue(try folder.handle("forget", id: next["id"]) as? Bool == true)
    XCTAssertTrue(folder.status.isEmpty)
    XCTAssertTrue(manager.fileExists(atPath: root.appendingPathComponent(cmp).path))
    XCTAssertTrue(manager.fileExists(atPath: ignored.path))
    XCTAssertThrowsError(try folder.handle("read", id: next["id"], name: cmp))
  }

  func testWeatherCoarsensValidCoordinatesAndRejectsStaleFixes() {
    let now = Date()
    let fix = CLLocation(latitude: 39.91234, longitude: -73.98123)
    XCTAssertEqual(WeatherLocation.approximate(fix, now: now), [39.9, -74.0])
    XCTAssertNil(WeatherLocation.approximate(fix, now: now.addingTimeInterval(901)))
  }

  func testScheduleFileDoesNotBecomeANavigationRouteOrRepeat() throws {
    let service = ScheduleServices()
    let json = URL(fileURLWithPath: "/tmp/Example.JSON")
    XCTAssertTrue(service.handle(json))
    XCTAssertEqual(service.takePage(), "scheduleDocument")
    XCTAssertNil(service.takePage())
    XCTAssertEqual(service.takeScheduleDocument(), json)
    XCTAssertNil(service.takeScheduleDocument())
    XCTAssertFalse(service.handle(URL(fileURLWithPath: "/tmp/other.txt")))
    XCTAssertFalse(service.handle(try XCTUnwrap(URL(string: "https://example.invalid/data.ics"))))
    XCTAssertFalse(service.handle(try XCTUnwrap(URL(string: "file://remote.example/data.ics"))))
    XCTAssertNil(service.takeScheduleDocument())
    let ics = URL(fileURLWithPath: "/tmp/Term.ics")
    XCTAssertTrue(service.handle(ics))
    XCTAssertEqual(service.takeScheduleDocument(), ics)
  }

  func testIncomingScheduleReadsOnlyRegularInboxCopiesAsBoundedUTF8() throws {
    let files = FileManager.default
    let inbox = files.temporaryDirectory.appendingPathComponent(
      "\(try XCTUnwrap(Bundle.main.bundleIdentifier))-Inbox", isDirectory: true)
    try files.createDirectory(at: inbox, withIntermediateDirectories: true)
    let name = UUID().uuidString + ".ics"
    let copy = inbox.appendingPathComponent(name)
    let local = files.temporaryDirectory.appendingPathComponent(name)
    defer {
      try? files.removeItem(at: copy)
      try? files.removeItem(at: local)
    }
    let text = "BEGIN:VCALENDAR\r\nSUMMARY:英语\r\nEND:VCALENDAR"
    try Data(text.utf8).write(to: copy)
    XCTAssertEqual(try DeviceBridge.readIncomingSchedule(copy) as? String, text)
    XCTAssertEqual(try String(contentsOf: copy, encoding: .utf8), text)
    try Data([0xff, 0xfe]).write(to: copy)
    XCTAssertThrowsError(try DeviceBridge.readIncomingSchedule(copy))
    try Data(count: 8 * 1024 * 1024 + 1).write(to: copy)
    XCTAssertThrowsError(try DeviceBridge.readIncomingSchedule(copy))
    try Data(text.utf8).write(to: local)
    XCTAssertThrowsError(try DeviceBridge.readIncomingSchedule(local))
    try files.removeItem(at: copy)
    try files.createSymbolicLink(at: copy, withDestinationURL: local)
    XCTAssertThrowsError(try DeviceBridge.readIncomingSchedule(copy))
  }

  func testColdNotificationPreservesTargetDate() {
    let service = ScheduleServices()
    service.open("week/2026-12-28")
    service.open("week/2026-12-28/details")
    XCTAssertEqual(service.takePage(), "week/2026-12-28")
    XCTAssertNil(service.takePage())
    service.open("day/2027-01-01")
    XCTAssertEqual(service.takePage(), "day/2027-01-01")
  }

  func testOnlyTheConfiguredWidgetReceivesItsStyleAndCroppedImage() throws {
    let name = "widget-12345678-1234-1234-1234-0123456789ab.png"
    let configured = Preferences(
      faces: [
        "pair": FaceAppearance(theme: 2, scale: 1.35, opacity: 0, image: name),
        "schedule": FaceAppearance(image: "../wallpaper-private.img"),
      ], labels: ["today": "Today"], theme: 1, scale: 1)
    let saved = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(configured))
    XCTAssertEqual(saved.thumbnails, [name])
    XCTAssertEqual(saved.appearance(.pair).theme, 2)
    XCTAssertEqual(saved.appearance(.pair).rowOpacity(active: false), 0)
    XCTAssertEqual(saved.appearance(.pair).labels?["today"], "Today")
    XCTAssertEqual(saved.appearance(.schedule).scale, 1)
    XCTAssertEqual(saved.appearance(.compact).theme, 1)
  }

  func testPhotoAndInkReturnAfterNightModeWithoutChangingOtherFaces() throws {
    let name = "widget-12345678-1234-1234-1234-0123456789ab.png"
    let data = """
      {"faces":{"compact":{"image":"\(name)","theme":1,"hideDarkPhoto":true,"ink":2148606515},
                "pair":{"theme":1,"ink":4278190080}}}
      """
    let saved = try JSONDecoder().decode(Preferences.self, from: Data(data.utf8))
    let night = saved.appearance(.compact, dark: true)
    XCTAssertEqual(night.theme, 2)
    XCTAssertEqual(night.ink, 0xffff_ffff)
    XCTAssertNil(night.thumbnail)
    XCTAssertEqual(saved.appearance(.pair, dark: true).ink, 0xff00_0000)
    let day = saved.appearance(.compact)
    XCTAssertEqual(day.theme, 1)
    XCTAssertEqual(day.ink, 0x8011_2233)
    XCTAssertEqual(day.thumbnail, name)
    XCTAssertEqual(saved.thumbnails, [name])
  }

  func testTransparentWidgetClearsEverySurface() {
    XCTAssertEqual(Preferences().backgroundOpacity, 1)
    XCTAssertEqual(Preferences(opacity: 0).rowOpacity(active: false), 0)
    XCTAssertEqual(Preferences(opacity: -0.1).backgroundOpacity, 0)
    XCTAssertEqual(Preferences(opacity: 2).backgroundOpacity, 1)
    XCTAssertEqual(Preferences(opacity: 0.5).rowOpacity(active: true), 0.05, accuracy: 0.001)
  }

  func testCalendarUpdatesSkipUnmarkedEvents() throws {
    #if targetEnvironment(simulator)
      guard #available(iOS 17, *), EKEventStore.authorizationStatus(for: .event) == .fullAccess
      else {
        throw XCTSkip("The test simulator requires calendar access for this integration test")
      }
      let suite = "test.nexio." + UUID().uuidString
      let defaults = try XCTUnwrap(UserDefaults(suiteName: suite))
      let store = EKEventStore()
      let exporter = SystemCalendar(store: store, defaults: defaults, name: suite)
      defer {
        if let id = defaults.string(forKey: "nexio.courseCalendar"),
          let calendar = store.calendar(withIdentifier: id), calendar.title == suite
        {
          try? store.removeCalendar(calendar, commit: true)
        }
        defaults.removePersistentDomain(forName: suite)
      }
      let raw =
        #"{"alarm":10,"events":[{"title":"课程","uid":"test-1","location":"A101","teacher":"测试","begin":1797832800000,"end":1797838800000}]}"#
      XCTAssertEqual(try exporter.replace(raw), 1)
      let id = try XCTUnwrap(defaults.string(forKey: "nexio.courseCalendar"))
      let calendar = try XCTUnwrap(store.calendar(withIdentifier: id))
      let event = EKEvent(eventStore: store)
      event.calendar = calendar
      event.title = "课程"
      event.startDate = Date(timeIntervalSince1970: 1_797_832_800)
      event.endDate = Date(timeIntervalSince1970: 1_797_838_800)
      try store.save(event, span: .thisEvent)
      XCTAssertEqual(try exporter.replace(raw.replacingOccurrences(of: "A101", with: "B202")), 1)
      let filter = store.predicateForEvents(
        withStart: event.startDate, end: event.endDate, calendars: [calendar])
      let list = store.events(matching: filter)
      XCTAssertEqual(list.count, 2)
      XCTAssertEqual(list.filter { $0.url == nil }.count, 1)
      let updated = try XCTUnwrap(list.first(where: { $0.url != nil }))
      XCTAssertEqual(updated.location, "B202")
      XCTAssertEqual(updated.alarms?.first?.relativeOffset, -600)
      let agenda =
        #"{"kind":"agenda","events":[{"title":"读书","uid":"a-1","location":"自习室","description":"带书","begin":1797832800000,"end":1797838800000,"rule":{"unit":2,"interval":2,"days":[1,3],"count":3}}]}"#
      let month = store.predicateForEvents(
        withStart: event.startDate, end: event.endDate.addingTimeInterval(35 * 86400),
        calendars: [calendar])
      for _ in 0..<2 {
        XCTAssertEqual(try exporter.replace(agenda), 1)
        let events = store.events(matching: month)
        XCTAssertEqual(events.count, 5)
        let repeatDates = events.filter { $0.title == "读书" }.sorted { $0.startDate < $1.startDate }
        XCTAssertEqual(
          repeatDates.map {
            Int(($0.startDate.timeIntervalSince(event.startDate) / 86400).rounded())
          }, [0, 2, 14])
        XCTAssertTrue(repeatDates.allSatisfy { $0.notes == "带书" && !$0.hasAlarms })
      }
      XCTAssertEqual(try exporter.replace(raw), 1)
      XCTAssertEqual(store.events(matching: month).count, 5)
      XCTAssertEqual(try exporter.replace(#"{"kind":"agenda","events":[]}"#), 0)
      let kept = store.events(matching: month)
      XCTAssertEqual(kept.count, 2)
      XCTAssertEqual(kept.filter { $0.url == nil }.count, 1)
      XCTAssertEqual(kept.filter { $0.location == "A101" }.count, 1)
    #endif
  }

  func testInvalidCalendarInputIsRejectedBeforeOpeningAStore() {
    let exporter = SystemCalendar()
    XCTAssertThrowsError(try exporter.replace(#"{"events":[]}"#))
    XCTAssertThrowsError(
      try exporter.replace(
        #"{"events":[{"title":"课程","uid":"1","location":"","teacher":"","begin":100,"end":0}]}"#))
  }

  func testSQLiteKeepsTheLastTwoCompleteRevisions() throws {
    let folder = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    try FileManager.default.createDirectory(at: folder, withIntermediateDirectories: true)
    defer { try? FileManager.default.removeItem(at: folder) }
    let db = try LocalStore(directory: folder)
    XCTAssertNil(try db.load(previous: false))
    try db.save("original")
    let large = String(repeating: "跨午夜🌙", count: 230000)
    try db.save(large)
    try db.save("current")
    let reopened = try LocalStore(directory: folder)
    XCTAssertEqual(try reopened.load(previous: true), large)
    XCTAssertEqual(try reopened.load(previous: false), "current")
  }

  func testRouteOnlyAcceptsKnownDestinations() {
    let routes = ScheduleServices()
    XCTAssertFalse(routes.handle(URL(string: "https://today")!))
    XCTAssertFalse(routes.handle(URL(string: "nexio-schedule://other")!))
    XCTAssertTrue(routes.handle(URL(string: "nexio-schedule://today")!))
    XCTAssertEqual(routes.takePage(), "today")
    XCTAssertNil(routes.takePage())
    let second = ScheduleServices()
    XCTAssertTrue(second.handle(URL(string: "nexio-schedule://week")!))
    XCTAssertEqual(second.takePage(), "week")
    let third = ScheduleServices()
    XCTAssertTrue(third.handle(URL(string: "nexio-schedule://tomorrow")!))
    XCTAssertEqual(third.takePage(), "tomorrow")
  }

  func testWidgetHeadingsAndMetadataUseTheSameDayAsTheLessons() throws {
    let calendar = Calendar(identifier: .gregorian)
    let day = try XCTUnwrap(calendar.date(from: DateComponents(year: 2026, month: 12, day: 27)))
    let monday = try XCTUnwrap(calendar.date(byAdding: .day, value: 1, to: day))
    var prefs = Preferences(
      labels: [
        "today": "Today", "tomorrowTitle": "Tomorrow", "nextDay": "Next", "more": "%d more",
        "noMore": "Last", "done": "Done", "emptyToday": "Free", "emptyTomorrow": "Free tomorrow"
      ], weekdays: ["M", "T", "W", "Th", "F", "Sa", "Su"])
    XCTAssertEqual(prefs.heading(at: day, face: .schedule, tomorrow: false), "Today / Su")
    XCTAssertEqual(prefs.heading(at: day, face: .compact, tomorrow: false), "Su")
    XCTAssertEqual(prefs.heading(at: monday, face: .schedule, tomorrow: true), "Tomorrow / M")
    XCTAssertEqual(prefs.heading(at: monday, face: .pair, tomorrow: true), "Next / M")
    XCTAssertEqual(prefs.heading(at: monday, face: .upcoming, tomorrow: true), "Next")
    XCTAssertEqual(prefs.remaining(5), "4 more")
    XCTAssertEqual(prefs.remaining(1), "Last")
    let start = day.timeIntervalSince1970 * 1000
    let item = Lesson(
      compactTitle: "A", compactRoom: "A102", teacher: "Lin", start: "00:00", finish: "00:45",
      begin: start, end: start + 2_700_000, color: 0xff34_82ff, course: true, section: "P1")
    XCTAssertEqual(item.details(wide: true, showTeacher: true), "P1｜A102｜Lin")
    XCTAssertEqual(item.details(wide: false, showTeacher: false), "A102")
    let empty = Snapshot(events: [], widget: prefs)
    XCTAssertEqual(empty.emptyMessage(for: day, tomorrow: false), "Free")
    XCTAssertEqual(empty.emptyMessage(for: monday, tomorrow: true), "Free tomorrow")
    let today = Snapshot(events: [item], widget: prefs)
    XCTAssertEqual(today.emptyMessage(for: day, tomorrow: false), "Done")
    prefs.emptyDays = ["2026-12-27": "Holiday"]
    XCTAssertEqual(Snapshot(events: [], widget: prefs).emptyMessage(for: day, tomorrow: false), "Holiday")
  }

  func testWidgetFamiliesAgreeWithTheSchedulePreview() throws {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    let today = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 31)))
    let summary = today.addingTimeInterval(21 * 3600)
    let prefs = Preferences(
      hideFinished: false, tomorrowAt: [Int64(summary.timeIntervalSince1970 * 1000)])
    for face in [ScheduleFace.schedule, .compact, .pair, .upcoming] {
      let next = face == .schedule || face == .upcoming
      XCTAssertEqual(
        face.offset(at: summary, preferences: prefs, calendar: cal), next ? 1 : 0)
      XCTAssertEqual(
        face.offset(at: today.addingTimeInterval(86400), preferences: prefs, calendar: cal), 0)
    }
    func lesson(_ name: String, _ hour: Int) -> Lesson {
      let begin = today.addingTimeInterval(Double(hour) * 3600).timeIntervalSince1970 * 1000
      return Lesson(
        compactTitle: name, compactRoom: "A102", teacher: "Lin", start: "", finish: "",
        begin: begin, end: begin + 2_700_000, color: 0xff34_82ff)
    }
    var first = lesson("A", 8)
    XCTAssertFalse(first.inClass(at: first.beginDate))
    first.course = true
    XCTAssertFalse(first.inClass(at: first.beginDate.addingTimeInterval(-1)))
    XCTAssertTrue(first.inClass(at: first.beginDate))
    XCTAssertFalse(first.inClass(at: first.endDate))
    let second = lesson("B", 12)
    let list = Snapshot(events: [lesson("D", 32), lesson("C", 15), second, first], widget: prefs)
    let now = first.endDate
    XCTAssertEqual(
      list.visible(at: now, offset: 0, calendar: cal).map(\.compactTitle), ["A", "B", "C"])
    XCTAssertEqual(
      list.visible(at: now, offset: 0, unfinishedOnly: true, calendar: cal).map(\.compactTitle),
      ["B", "C"])
    XCTAssertEqual(
      list.visible(at: summary, offset: 1, unfinishedOnly: true, calendar: cal).first?.compactTitle,
      "D")
  }

  func testWidgetTimelineRollsOverAtLocalMidnightAcrossBothClockChanges() throws {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = try XCTUnwrap(TimeZone(identifier: "America/Los_Angeles"))
    let empty = Snapshot(events: [], widget: Preferences())
    for (month, day, hours) in [(3, 8, 23), (11, 1, 25)] {
      let start = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: month, day: day)))
      let result = empty.timeline(at: start, calendar: cal)
      let tomorrow = start.addingTimeInterval(Double(hours * 3600))
      XCTAssertEqual(result.dates, [start, tomorrow])
      XCTAssertEqual(result.reload, tomorrow)
    }
  }

  func testDenseWidgetTimelineCoalescesChangesAndRequestsAnEarlyReload() throws {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    let now = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 21)))
    let events = (1...360).map { minute in
      let begin = now.addingTimeInterval(Double(minute * 60)).timeIntervalSince1970 * 1000
      return Lesson(
        compactTitle: "Item", compactRoom: "", teacher: "", start: "", finish: "",
        begin: begin, end: begin + 30000, color: 0xff34_82ff)
    }
    let data = Snapshot(events: events, widget: Preferences())
    let result = data.timeline(at: now, calendar: cal)
    XCTAssertEqual(result.dates.count, 48)
    XCTAssertEqual(result.dates.first, now)
    XCTAssertEqual(result.dates.last, now.addingTimeInterval(86400))
    XCTAssertLessThan(result.reload, now.addingTimeInterval(86400))
    XCTAssertGreaterThan(result.reload, now)
    for (a, b) in zip(result.dates, result.dates.dropFirst()) {
      XCTAssertGreaterThanOrEqual(b.timeIntervalSince(a), 300)
    }
  }

  func testWidgetWeekTitleIsKeyedByLocalCivilDate() throws {
    let cal = Calendar(identifier: .gregorian)
    let before = try XCTUnwrap(cal.date(from: DateComponents(year: 2026, month: 12, day: 31, hour: 23)))
    let after = try XCTUnwrap(cal.date(byAdding: .hour, value: 1, to: before))
    let config = Preferences(weekTitles: ["2026-12-31": "第2周", "2027-01-01": "放假中"])
    let restored = try JSONDecoder().decode(Preferences.self, from: JSONEncoder().encode(config))
    XCTAssertEqual(restored.weekTitle(at: before), "第2周")
    XCTAssertEqual(restored.weekTitle(at: after), "放假中")
    XCTAssertNil(Preferences().weekTitle(at: before))
  }

  func testWidgetDayRolloverAndReset() throws {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    let now = Date(timeIntervalSince1970: 1_797_897_600)
    let at = now.addingTimeInterval(21 * 3600)
    let prefs = Preferences(tomorrowAt: [Int64(at.timeIntervalSince1970) * 1000])
    XCTAssertEqual(prefs.offset(at: at.addingTimeInterval(-1), calendar: cal), 0)
    XCTAssertEqual(prefs.offset(at: at, calendar: cal), 1)
    XCTAssertEqual(prefs.offset(at: now.addingTimeInterval(86400), calendar: cal), 0)
    XCTAssertEqual(Preferences().offset(at: at, calendar: cal), 0)
  }

  func testOvernightAndVisibilityFilters() throws {
    var cal = Calendar(identifier: .gregorian)
    cal.timeZone = TimeZone(secondsFromGMT: 0)!
    let now = Date(timeIntervalSince1970: 1_797_897_600)  // 2026-12-22 at midnight UTC
    let item = Lesson(
      compactTitle: "观测", compactRoom: "A102", teacher: "",
      start: "23:00", finish: "00:30",
      begin: now.addingTimeInterval(-3600).timeIntervalSince1970 * 1000,
      end: now.addingTimeInterval(1800).timeIntervalSince1970 * 1000, color: 0xff34_82ff,
      agenda: true)
    var view = Snapshot(events: [item], widget: Preferences())
    XCTAssertTrue(view.visible(at: now, offset: 0, calendar: cal).isEmpty)
    view.widget.agenda = true
    XCTAssertEqual(view.visible(at: now, offset: 0, calendar: cal), [item])
    XCTAssertTrue(view.visible(at: now, offset: 1, calendar: cal).isEmpty)
    XCTAssertTrue(view.visible(at: now.addingTimeInterval(1800), offset: 0, calendar: cal).isEmpty)
    view.widget.agenda = false
    XCTAssertTrue(view.visible(at: now, offset: 0, calendar: cal).isEmpty)
    let encoded = try JSONEncoder().encode(view)
    XCTAssertEqual(try JSONDecoder().decode(Snapshot.self, from: encoded).events, [item])
    XCTAssertNotNil(Snapshot.url)
  }

  func testLiveSlotsAndStartBoundary() throws {
    let data = """
      {
        "settings":{"activity":true,"islandLeft":1,"islandRight":2,"islandInClass":0},
        "events":[], "widget":{},
        "alarms":[
          {"kind":"next","time":60000,"begins":120000,"end":900000,"title":"1 minute","courseTitle":"Lecture","room":"R11","body":"","target":"today"},
          {"kind":"live","time":120000,"end":900000,"title":"Section 1 Lecture","courseTitle":"Lecture","body":"","target":"today"},
          {"kind":"next","time":120000,"begins":120000,"title":"Started","body":"","target":"today"},
          {"kind":"agenda","time":60000,"end":900000,"title":"Meeting","body":"","target":"today"}
        ]
      }
      """
    let plan = try JSONDecoder().decode(SystemPlan.self, from: Data(data.utf8))
    let before = plan.alarms[0]
    let during = plan.alarms[1]
    XCTAssertEqual(before.endDate, during.startDate)
    XCTAssertEqual(before.activityTitle, "Lecture")
    XCTAssertEqual(during.activityTitle, "Section 1 Lecture")
    XCTAssertEqual(before.slot(plan.settings.leftSlot), "R11")
    XCTAssertNil(before.slot(plan.settings.rightSlot(before)))
    XCTAssertEqual(during.slot(plan.settings.leftSlot), "Lecture")
    XCTAssertEqual(during.slot(plan.settings.rightSlot(during)), "Lecture")
    XCTAssertEqual(plan.alarms.map(\.supportsActivity), [true, true, false, false])
    let legacy = try JSONDecoder().decode(
      SystemPlan.Mode.self, from: Data(#"{"compactRoom":true}"#.utf8))
    XCTAssertEqual(legacy.leftSlot, 1)
    XCTAssertEqual(legacy.rightSlot(during), 2)
  }

  func testLiveActivityUsesOneSlotAcrossAnAdjacentBell() throws {
    let data = """
      {"settings":{}, "events":[], "widget":{}, "alarms":[
       {"kind":"next","identity":"b","time":5000,"begins":10000,"title":"B","body":"","target":"today"},
       {"kind":"next","identity":"a","time":6000,"begins":10000,"title":"A","body":"","target":"today"},
       {"kind":"live","identity":"a","time":10000,"end":50000,"title":"A","body":"","target":"today"},
       {"kind":"live","identity":"b","time":30000,"end":40000,"title":"B","body":"","target":"today"}]}
      """
    let plan = try JSONDecoder().decode(SystemPlan.self, from: Data(data.utf8))
    let pre = plan.activityWindows(at: Date(timeIntervalSince1970: 7))
    let live = plan.activityWindows(at: Date(timeIntervalSince1970: 10))
    XCTAssertEqual(pre.count, 2)
    XCTAssertNil(pre[0].following)
    XCTAssertEqual(pre[0].handled, [plan.alarms[0].key])
    XCTAssertEqual(pre[1].following?.identity, "a")
    XCTAssertEqual(pre[1].handled, [plan.alarms[1].key, plan.alarms[2].key])
    XCTAssertEqual(pre[1].key, live.first?.key)
    XCTAssertTrue(plan.activityWindows(at: Date(timeIntervalSince1970: 50)).isEmpty)
    if #available(iOS 16.2, *) {
      let bell = Date(timeIntervalSince1970: 10)
      let end = Date(timeIntervalSince1970: 50)
      let preState = CourseActivity.ContentState(
        title: "A", detail: "", shortTitle: "", color: 0, start: bell.addingTimeInterval(-4),
        end: bell, classEnd: end)
      let early = bell.addingTimeInterval(-1)
      XCTAssertEqual(preState.clock(at: early, stale: false), .countdown)
      XCTAssertEqual(preState.clock(at: early, stale: true), .endsAt(end))
      XCTAssertEqual(preState.clock(at: bell, stale: false), .endsAt(end))
      XCTAssertEqual(preState.clock(at: end, stale: true), .finished)
    }
  }

  func testPlanHandlesSimultaneousNotificationsAndDoesNotExposeNotes() throws {
    let data = """
      {
        "settings":{"enabled":true,"activity":true},
        "events":[{"compactTitle":"数学","teacher":"","compactRoom":"A1","color":4294967295,
                   "start":"08:00","finish":"09:00","begin":1797897600000,"end":1797901200000,
                   "note":"private"}],
        "widget":{"labels":{"today":"Today","tomorrow":"Tomorrow"}},
        "alarms":[
          {"kind":"next","time":1797897600000,"identity":"a","title":"数学","body":"A1","target":"today"},
          {"kind":"next","time":1797897600000,"identity":"b","title":"数学","body":"A2","target":"today"}
        ]
      }
      """
    let plan = try JSONDecoder().decode(SystemPlan.self, from: Data(data.utf8))
    XCTAssertNotEqual(plan.alarms[0].key, plan.alarms[1].key)
    XCTAssertEqual(plan.alarms[0].startDate.timeIntervalSince1970, 1_797_897_600)
    let reduced = try JSONEncoder().encode(Snapshot(events: plan.events, widget: plan.widget))
    let widget = try JSONDecoder().decode(Snapshot.self, from: reduced)
    XCTAssertEqual(widget.widget.labels?["today"], "Today")
    XCTAssertEqual(widget.widget.labels?["tomorrow"], "Tomorrow")
    XCTAssertFalse(String(decoding: reduced, as: UTF8.self).contains("private"))
  }
}
