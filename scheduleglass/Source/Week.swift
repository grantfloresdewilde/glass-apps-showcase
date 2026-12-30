import Foundation

// Fictional calendar data is the default in the public showcase.
let showcaseUseLiveCalendar = false

enum Dates {
    static var cal: Calendar {
        var c = Calendar(identifier: .gregorian)
        c.timeZone = .current
        return c
    }
    static func day(_ d: Date) -> Date { cal.startOfDay(for: d) }
    static func add(_ n: Int, _ d: Date) -> Date { cal.date(byAdding: .day, value: n, to: d)! }
    static func hour(_ date: Date) -> Double {
        let c = cal.dateComponents([.hour,.minute,.second], from: date)
        return Double(c.hour!) + Double(c.minute!)/60 + Double(c.second!)/3600
    }
    static func clock(_ d: Date) -> String { d.formatted(date:.omitted,time:.shortened) }
    static func range(_ d: Date) -> String {
        let end = add(6,d)
        let start = d.formatted(.dateTime.month(.abbreviated).day())
        return start + " – " + (cal.isDate(d,equalTo:end,toGranularity:.month)
            ? String(cal.component(.day,from:end)) : end.formatted(.dateTime.month(.abbreviated).day()))
    }
    static func duration(_ t: TimeInterval) -> String {
        let minutes = max(1, Int(t / 60))
        if minutes < 60 { return "\(minutes)m" }
        return "\(minutes/60)h" + (minutes%60 == 0 ? "" : " \(minutes%60)m")
    }
}

struct Event: Equatable, Codable {
    var title: String
    var start: Date
    var end: Date
    var rgb: Int
    var allDay = false
    var busy = true
    var place = ""
    var link: URL?
    var source = ""
    var interval: String { allDay ? "All day" : Dates.clock(start) + " – " + Dates.clock(end) }
    var caption: String { [interval,place,source].filter{!$0.isEmpty}.joined(separator:"  ·  ") }
}

struct Block {
    let event: Event
    let start, end: Double
    var lane = 0, lanes = 1
}

struct DayPlan {
    let date: Date
    let events: [Event]
    var allDay: [Event] { events.filter(\.allDay) }
    var blocks: [Block]
    init(_ date: Date, _ input: [Event]) {
        self.date = date
        let tomorrow = Dates.add(1,date)
        events = input.filter{$0.start < tomorrow && $0.end > date}.sorted {
            if $0.allDay != $1.allDay {return $0.allDay}
            return $0.start == $1.start ? $0.end > $1.end : $0.start < $1.start
        }
        var rows = events.filter{!$0.allDay}.map { event -> Block in
            let a = event.start <= date ? 0 : Dates.hour(event.start)
            let b = event.end >= tomorrow ? 24 : Dates.hour(event.end)
            // Represent the repeated hour at the fall DST change on one wall-clock axis.
            return Block(event:event,start:a,end:b > a ? b : min(24,a+event.end.timeIntervalSince(event.start)/3600))
        }.sorted{$0.start < $1.start}
        var lanes = [Double](), begin = 0
        for i in rows.indices {
            if lanes.allSatisfy({$0 <= rows[i].start}) {
                for j in begin..<i { rows[j].lanes = lanes.count }
                lanes = []
                begin = i
            }
            let lane = lanes.firstIndex(where:{$0 <= rows[i].start}) ?? lanes.count
            if lane == lanes.count {lanes.append(0)}
            lanes[lane] = rows[i].end
            rows[i].lane = lane
        }
        for j in begin..<rows.count { rows[j].lanes = lanes.count }
        blocks = rows
    }
}

struct Week: Codable, Equatable {
    static let kind = "ScheduleglassShowcaseWeek"
    var first: Date
    var events: [Event] = []
    var hue = 0.51, saturation = 0.42
    var message = ""
    var updated = Date()
    var days: [DayPlan] { (0..<7).map{DayPlan(Dates.add($0,first),events)} }
    static func empty(_ msg: String) -> Self { Self(first:Dates.day(Date()),message:msg) }
    func status(_ now: Date, exactTime: Bool = false) -> (String,String) {
        if !message.isEmpty { return (message,"") }
        let tomorrow = Dates.add(1,Dates.day(now))
        let busy = events.filter{ $0.busy && $0.end > now }.sorted{$0.start < $1.start}
        var until = now
        for e in busy where e.start <= until { until = max(until,e.end) }
        let next = busy.first{$0.start > until}
        if until > now {
            let current = busy.first{$0.start <= now}
            return (until >= tomorrow ? "Busy through today" : "Busy until " + Dates.clock(until),
                    current.map{"Now · " + $0.title} ?? "")
        }
        if let next {
            let day = Dates.day(next.start)
            let prefix = day == Dates.day(now) ? "" : (day == tomorrow ? "Tomorrow " : next.start.formatted(.dateTime.weekday(.abbreviated)) + " ")
            let label = prefix + (next.allDay ? "all day" : Dates.clock(next.start))
            return (next.start >= tomorrow ? "Rest of today open" : exactTime ? "Free until " + Dates.clock(next.start) : "Free for " + Dates.duration(next.start.timeIntervalSince(now)), label + " · " + next.title)
        }
        return ("Rest of today open","No upcoming commitments")
    }
    // Keep widget snapshots separate from full event details. Never store links or locations.
    func snapshot() -> Week {
        var copy = self
        copy.events = events.map { e in
            var item = e
            item.title = String(e.title.prefix(100))
            item.place = ""; item.link = nil; item.source = ""
            return item
        }
        return copy
    }
    static var file: URL {
        let home = getpwuid(getuid()).map {URL(fileURLWithPath:String(cString:$0.pointee.pw_dir),isDirectory:true)}
        return (home ?? FileManager.default.homeDirectoryForCurrentUser).appendingPathComponent("Library/Caches/local.glassshowcase.Scheduleglass/widget.json")
    }
    func write(_ path: URL = file) throws {
        let fm = FileManager.default
        try fm.createDirectory(at:path.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        try JSONEncoder().encode(snapshot()).write(to:path,options:.atomic)
        try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:path.path)
    }
    static func load(_ path: URL = file, now: Date = Date()) -> Self {
        guard let data = try? Data(contentsOf:path),let result = try? JSONDecoder().decode(Self.self,from:data) else {return .empty("Open Scheduleglass to connect")}
        guard result.first == Dates.day(now), now.timeIntervalSince(result.updated) < 3600 else {return .empty("Open Scheduleglass to refresh")}
        return result
    }
    static func example(_ now: Date) -> Self {
        let day = Dates.day(now)
        var w = Self(first:day,updated:now)
        let blue = 0x80c1ff, amber = 0xffbc76, mint = 0x67e3be, lilac = 0xc2a1ff
        func add(_ i:Int,_ h:Double,_ hours:Double,_ title:String,_ rgb:Int,_ place:String = "") {
            let start = Dates.add(i,day).addingTimeInterval(h*3600)
            w.events.append(Event(title:title,start:start,end:start.addingTimeInterval(hours*3600),rgb:rgb,place:place))
        }
        add(0,9,1.5,"Thermo",blue,"Room A")
        add(0,14,2,"Design review",amber,"Studio")
        add(0,18,1.5,"Run",mint,"City Park")
        add(1,10,2,"Lab",blue)
        add(1,16,1.5,"Office hours",lilac)
        add(2,9,1.5,"Thermo",blue)
        add(2,12,1,"Lunch",mint)
        add(2,16.5,3,"Prototype build",amber)
        add(3,10.5,2,"Study group",lilac)
        add(4,13,3,"CAD",amber)
        add(5,9,1.5,"Thermo",blue)
        add(5,15,2,"Recitation",lilac)
        add(6,10,2,"Lab",blue)
        add(6,18,2,"Project sync",amber)
        return w
    }
}
