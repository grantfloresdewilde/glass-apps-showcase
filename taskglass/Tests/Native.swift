import SwiftUI
import WidgetKit
import AppKit
@main struct NativeTests {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let folder = URL(fileURLWithPath:CommandLine.arguments[1],isDirectory:true)
        let path = folder.appendingPathComponent("widget.json")
        var entry = TaskEntry.example(Date())
        let first = entry.data.rows[0]
        precondition(TaskRoute(URL(string:"taskglass-showcase://complete/"+first.id)!) == .complete(first.id.lowercased()))
        for address in ["taskglass-showcase://complete/bad","taskglass-showcase://complete/"+first.id+"?x=1","https://complete/"+first.id,"taskglass-showcase://complete/x/"+first.id,"taskglass-showcase://open/"] {
            precondition(TaskRoute(URL(string:address)!) == nil)
        }
        precondition(WidgetData.read(from:path) == nil)
        try entry.data.write(to:path)
        precondition(WidgetData.read(from:path) == entry.data)
        let text = try String(contentsOf:path,encoding:.utf8)
        precondition(!text.contains("token"))
        var changed = entry.data
        changed.synced = Date.distantPast
        precondition(changed.matchesContent(entry.data))
        changed.rows.removeFirst()
        precondition(!changed.matchesContent(entry.data))
        entry.data.rows[0].due = Date().addingTimeInterval(-100000).ISO8601Format()
        entry.data.rows[1].due = Date().addingTimeInterval(1800).ISO8601Format()
        entry.data.rows[2].name = "Study for an exam with a longer task title"
        entry.data.rows += entry.data.rows.map{ item in var copy = item;copy.id = UUID().uuidString;return copy}
        entry.data.count = 12
        for (family,w,h) in [(WidgetFamily.systemSmall,155,155),(.systemMedium,329,155),(.systemLarge,329,345)] {
            for empty in [true,false] {
                var e = entry
                if empty {e.data = .empty}
                let card = TasksCard(entry:e,family:family)
                let view = card.frame(width:CGFloat(w),height:CGFloat(h)).background(card.background).clipShape(RoundedRectangle(cornerRadius:22))
                let host = NSHostingView(rootView:view)
                host.frame.size = host.fittingSize
                let win = NSWindow(contentRect:host.frame,styleMask:.borderless,backing:.buffered,defer:false)
                win.contentView = host
                win.backgroundColor = .clear
                win.isOpaque = false
                host.layoutSubtreeIfNeeded()
                let rep = host.bitmapImageRepForCachingDisplay(in:host.bounds)!
                host.cacheDisplay(in:host.bounds,to:rep)
                let name = "\(w)-\(h)-\(empty).png"
                try rep.representation(using:.png,properties:[:])!.write(to:folder.appendingPathComponent(name))
            }
        }
        print("PASS widget data, URLs, change detection and all three sizes with empty and populated states")
    }
}
