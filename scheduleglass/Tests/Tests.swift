import SwiftUI
import AppKit
import WidgetKit

@main struct Tests {
    @MainActor static func render<V:View>(_ body:V,_ width:CGFloat,_ height:CGFloat,_ filename:String) throws {
        let host = NSHostingView(rootView:body.frame(width:width,height:height))
        host.frame.size = NSSize(width:width,height:height)
        let win = NSWindow(contentRect:host.frame,styleMask:.borderless,backing:.buffered,defer:false)
        win.contentView = host
        win.backgroundColor = .clear
        win.isOpaque = false
        host.layoutSubtreeIfNeeded()
        let bitmap = host.bitmapImageRepForCachingDisplay(in:host.bounds)!
        host.cacheDisplay(in:host.bounds,to:bitmap)
        try bitmap.representation(using:.png,properties:[:])!.write(to:URL(fileURLWithPath:CommandLine.arguments[1]).appendingPathComponent(filename+".png"))
    }
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let today = Dates.cal.date(from:DateComponents(year:2026,month:12,day:16))!
        let now = today.addingTimeInterval(11*3600+15*60)
        let week = Week.example(now)
        precondition(week.days.count == 7 && week.days.first?.date == today)
        precondition(week.days[6].date == Dates.add(6,today))
        precondition(week.status(now).0 == "Free for 2h 45m")
        var busy = Week(first:today)
        func event(_ a:Double,_ b:Double) -> Event {
            Event(title:"Overlap",start:today.addingTimeInterval(a*3600),end:today.addingTimeInterval(b*3600),rgb:0x68b0ff)
        }
        busy.events = [event(9,12),event(11,13),event(13,14),event(16,17),event(23,26)]
        let blocks = busy.days[0].blocks
        precondition(blocks.map(\.lanes) == [2,2,1,1,1])
        precondition(blocks.last?.end == 24 && busy.days[1].blocks[0].start == 0)
        precondition(busy.status(now).0 == "Busy until " + Dates.clock(event(13,14).end))
        busy.events[1].busy = false
        precondition(busy.status(now).0 == "Busy until " + Dates.clock(event(9,12).end))
        var full = event(0,24)
        full.allDay = true
        busy.events.append(full)
        precondition(busy.days[0].allDay.count == 1 && busy.days[1].allDay.isEmpty)
        precondition(busy.status(now).0 == "Busy through today")
        precondition(Week(first:today).days.allSatisfy{$0.events.isEmpty})
        for (month,d) in [(3,7),(10,31),(12,29)] {
            let base = Dates.cal.date(from:DateComponents(year:2026,month:month,day:d))!
            let dates = Week(first:base).days.map(\.date)
            precondition(Set(dates).count == 7 && dates.allSatisfy{Dates.hour($0)==0})
        }
        let file = URL(fileURLWithPath:CommandLine.arguments[1]).appendingPathComponent("test.json")
        var cached = week
        cached.events[0].link = URL(string:"https://example.org/private")
        cached.events[0].source = "Test Calendar"
        try cached.write(file)
        precondition(Week.load(file,now:now) == week.snapshot())
        let data = try String(contentsOf:file,encoding:.utf8)
        precondition(!data.contains("example.org") && !data.contains("Room A") && !data.contains("Test Calendar"))
        precondition(!Week.load(file,now:Dates.add(1,now)).message.isEmpty)
        let model = Model()
        model.now = now;model.permission = .fullAccess
        for (name,w) in [("Week",week),("Overlap",busy),("NoEvents",Week(first:today)),("Connect",Week.empty("Connect your calendars"))] {
            model.week = w;model.todayWeek = w
            if name == "Connect" {model.permission = .notDetermined}
            let panel = PanelView(model:model).frame(width:798,height:600)
                .background(Color(red:0.085,green:0.14,blue:0.2)).clipShape(RoundedRectangle(cornerRadius:29))
            try render(panel,798,600,name)
            let card = WeekCard(entry:Entry(date:now,week:w))
            for width:CGFloat in [329,680] {
                let view = card.frame(width:width,height:345).background(card.background).clipShape(RoundedRectangle(cornerRadius:22))
                try render(view,width,345,name+"-\(Int(width))")
            }
        }
        print("PASS rolling dates, DST, free time, overlap, midnight, all-day events, snapshot privacy, expiry and 12 renderings.")
    }
}
