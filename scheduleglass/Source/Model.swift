import SwiftUI
import EventKit
import WidgetKit
import ServiceManagement
import AppKit

struct CalendarInfo: Identifiable {
    var id: String
    var name: String
    var account: String
    var color: Int
}

@MainActor final class Model: ObservableObject {
    let prefs = UserDefaults.standard
    private lazy var store = EKEventStore()
    @Published var now = Date()
    @Published var week = Week.empty("Connect your calendars")
    @Published var calendars: [CalendarInfo] = []
    @Published var hiddenIDs = Set(UserDefaults.standard.stringArray(forKey:"excluded") ?? [])
    @Published var tone = WallpaperTone(hue:0.51,saturation:0.42)
    @Published var selected = 0
    @Published var offset = 0
    @Published var error = ""
    @Published var launch = SMAppService.mainApp.status == .enabled
    @Published var permission: EKAuthorizationStatus = showcaseUseLiveCalendar ? EKEventStore.authorizationStatus(for:.event) : .fullAccess
    @Published var asking = false
    var todayWeek = Week.empty("Connect your calendars")
    var settings: ()->Void = {}
    var hide: ()->Void = {}
    var reset: ()->Void = {}
    var connected: Bool { permission == .fullAccess }
    var lastPublish: Week?
    var day: DayPlan {week.days[selected]}
    func login(_ value:Bool) {
        do {
            if value {try SMAppService.mainApp.register()} else {try SMAppService.mainApp.unregister()}
            error = ""
            if SMAppService.mainApp.status == .requiresApproval {SMAppService.openSystemSettingsLoginItems()}
        } catch {self.error = error.localizedDescription}
        launch = SMAppService.mainApp.status == .enabled
    }
    func connect() {
        guard showcaseUseLiveCalendar else {refresh();return}
        if permission == .denied || permission == .restricted {
            NSWorkspace.shared.open(URL(string:"x-apple.systempreferences:com.apple.preference.security?Privacy_Calendars")!)
            return
        }
        guard !asking else {return}
        asking = true
        Task {
            do {_ = try await store.requestFullAccessToEvents(); error = ""}
            catch {self.error = error.localizedDescription}
            asking = false
            refresh()
        }
    }
    func update(_ id:String, enabled: Bool) {
        if enabled {hiddenIDs.remove(id)} else {hiddenIDs.insert(id)}
        prefs.set(Array(hiddenIDs),forKey:"excluded")
        refresh()
    }
    func travel(_ pages:Int) {
        offset = max(-52,min(52,pages))
        selected = 0
        refresh()
    }
    func tick() {
        let old = now
        now = Date()
        if Dates.day(old) != Dates.day(now) || (showcaseUseLiveCalendar && permission != EKEventStore.authorizationStatus(for:.event)) {
            selected = 0
            refresh()
        }
    }
    private func rgb(_ calendar:EKCalendar) -> Int {
        guard let cg = calendar.cgColor, let color = NSColor(cgColor:cg)?.usingColorSpace(.sRGB) else {return 0x7ac8ff}
        return Int(color.redComponent*255)*65536 + Int(color.greenComponent*255)*256 + Int(color.blueComponent*255)
    }
    func read(_ first:Date,_ enabled:[EKCalendar]) -> Week {
        var output = Week(first:first,hue:tone.hue,saturation:tone.saturation,updated:now)
        guard !enabled.isEmpty else {
            output.message = calendars.isEmpty ? "No calendars synced to this Mac" : "Select calendars in Settings"
            return output
        }
        let end = Dates.add(7,first)
        let query = store.predicateForEvents(withStart:first,end:end,calendars:enabled)
        let events = store.events(matching:query)
        output.events = events.compactMap { e in
            guard e.status != .canceled, e.startDate < end,
                  e.attendees?.contains(where:{$0.isCurrentUser && $0.participantStatus == .declined}) != true else {return nil}
            let stop = e.endDate > e.startDate ? e.endDate! : e.startDate.addingTimeInterval(60)
            guard stop > first else {return nil}
            let name = e.title?.trimmingCharacters(in:.whitespacesAndNewlines) ?? ""
            let location = e.location ?? ""
            let url = [e.url,URL(string:location)].compactMap{$0}.first{$0.scheme?.lowercased() == "https" && $0.host != nil}
            let busy = e.availability != .free && (!e.isAllDay || [.busy,.tentative,.unavailable].contains(e.availability))
            return Event(title:name.isEmpty ? "Untitled event" : name,start:e.startDate,end:stop,rgb:rgb(e.calendar),
                         allDay:e.isAllDay,busy:busy,place:location == url?.absoluteString ? "" : location,
                         link:url,source:e.calendar.title)
        }.sorted{$0.start == $1.start ? $0.title < $1.title : $0.start < $1.start}
        return output
    }
    func refresh() {
        let previousDay = Dates.day(now)
        now = Date()
        let first = Dates.day(now)
        if previousDay != first {selected = 0}
        if !showcaseUseLiveCalendar {
            permission = .fullAccess
            todayWeek = Week.example(now)
            week = offset == 0 ? todayWeek : Week.example(Dates.add(offset*7,first))
            publishWidget()
            return
        }
        permission = EKEventStore.authorizationStatus(for:.event)
        guard connected else {
            calendars = []
            week = .empty(permission == .notDetermined ? "Connect your calendars" : "Allow calendar access in System Settings")
            todayWeek = week
            publishWidget()
            return
        }
        let list = store.calendars(for:.event)
        calendars = list.map{CalendarInfo(id:$0.calendarIdentifier,name:$0.title,account:$0.source?.title ?? "",color:rgb($0))}
            .sorted{($0.account,$0.name) < ($1.account,$1.name)}
        let enabled = list.filter{!hiddenIDs.contains($0.calendarIdentifier)}
        todayWeek = read(first,enabled)
        week = offset == 0 ? todayWeek : read(Dates.add(offset*7,first),enabled)
        publishWidget()
    }
    func publishWidget() {
        var snapshot = todayWeek.snapshot()
        snapshot.hue = tone.hue
        snapshot.saturation = tone.saturation
        if !connected {
            let hadCache = FileManager.default.fileExists(atPath:Week.file.path)
            if hadCache {
                do {try FileManager.default.removeItem(at:Week.file)} catch {self.error = error.localizedDescription}
            }
            if hadCache || lastPublish != nil {WidgetCenter.shared.reloadTimelines(ofKind:Week.kind)}
            lastPublish = nil
            return
        }
        var compare = snapshot
        compare.updated = lastPublish?.updated ?? now
        let changed = lastPublish != compare || !FileManager.default.fileExists(atPath:Week.file.path)
        guard changed || now.timeIntervalSince(lastPublish?.updated ?? .distantPast) > 1200 else {return}
        do {
            try snapshot.write()
            lastPublish = snapshot
            if changed {WidgetCenter.shared.reloadTimelines(ofKind:Week.kind)}
        } catch {self.error = "Couldn’t save widget data. " + error.localizedDescription}
    }
}
