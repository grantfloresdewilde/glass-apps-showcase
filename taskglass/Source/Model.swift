import AppKit
import SwiftUI
import ServiceManagement

func browse(_ url:String) {
    if let link = URL(string:url) { NSWorkspace.shared.open(link) }
}
@MainActor final class Model:ObservableObject {
    @Published var tone = WallpaperTone.silver
    @Published var items = [Item]()
    @Published var now = Date()
    @Published var busy = false
    @Published var active: String?
    @Published var message = ""
    @Published var connected = false
    @Published var last:Date?
    @Published var filter = 0
    @Published var partial = false
    @Published var enabled = [true,true,true]
    @Published var launch = SMAppService.mainApp.status == .enabled
    var token = ""
    var hide:()->Void = {}
    var settings:()->Void = {}
    var reset:()->Void = {}
    var resize:()->Void = {}
    let prefs = UserDefaults.standard
    let cache = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent("Library/Caches/local.glassshowcase.Taskglass/open.json")
    var visible:[Item] {
        items.filter {item in
            if filter == 1 {return item.deadline.map{$0 <= now || Calendar.current.isDate($0,inSameDayAs:now)} ?? false}
            if filter == 2 {return item.source > 0 || item.category == "Project" || item.inferredProject}
            return true
        }
    }
    var height:CGFloat { CGFloat(min(6,max(2,visible.count))*59 + 160) }
    func load(_ file:URL) {
        guard let data = try? Data(contentsOf:file),let rows = try? JSONDecoder().decode([Item].self,from:data) else {return}
        items = Item.ordered(rows.filter{sources.indices.contains($0.source) && enabled[$0.source] && UUID(uuidString:$0.id) != nil})
        last = try? file.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate
    }
    func start() {
        if !showcaseConfigured {
            loadDemo()
            return
        }
        if let flags = prefs.array(forKey:"sources") as? [Bool],flags.count == 3,flags[0] {enabled = flags}
        do { token = try Vault.read() ?? "" } catch {message = error.localizedDescription}
        connected = !token.isEmpty
        if connected {load(cache)}
        else if !prefs.bool(forKey:"hasConnected") {load(Bundle.main.bundleURL.deletingLastPathComponent().appendingPathComponent("Snapshot.json"))}
        if connected {refresh()}
    }
    func save() {
        do {
            try FileManager.default.createDirectory(at:cache.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
            try JSONEncoder().encode(items).write(to:cache,options:.atomic)
            try FileManager.default.setAttributes([.posixPermissions:0o600],ofItemAtPath:cache.path)
        } catch { message = "Couldn’t save the offline copy." }
    }
    func disconnect() {
        guard !busy else {return}
        do {
            try Vault.remove()
            token = ""
            connected = false
            last = nil
            items = []
            message = ""
            partial = false
            resize()
            if FileManager.default.fileExists(atPath:cache.path) {try FileManager.default.removeItem(at:cache)}
        } catch {message = error.localizedDescription}
    }
    func loadDemo() {
        let tomorrow = Calendar.current.date(byAdding:.day,value:1,to:Date()) ?? Date()
        let fmt = DateFormatter()
        fmt.calendar = Calendar(identifier:.gregorian)
        fmt.locale = Locale(identifier:"en_US_POSIX")
        fmt.dateFormat = "yyyy-MM-dd"
        items = Item.ordered([
            Item(id:"10000000-0000-4000-8000-000000000111",source:0,name:"Review sample notes",category:"Learning",color:"purple",due:fmt.string(from:Date()),status:"In progress"),
            Item(id:"10000000-0000-4000-8000-000000000112",source:0,name:"Sketch a prototype",category:"Project",color:"blue",due:fmt.string(from:tomorrow),status:"Not started"),
            Item(id:"10000000-0000-4000-8000-000000000113",source:0,name:"Plan next week",category:"Personal",color:"gray",due:nil,status:"Not started")
        ])
        last = Date()
        resize()
    }
    func refresh(candidate:String? = nil) {
        guard showcaseConfigured else {loadDemo();return}
        guard !busy else {return}
        let proposed = (candidate ?? token).trimmingCharacters(in:.whitespacesAndNewlines)
        guard !proposed.isEmpty else {settings();return}
        guard proposed.count > 12, proposed.allSatisfy({$0.isASCII && !$0.isWhitespace && !$0.isNewline}) else {message = "Paste only your Notion token.";return}
        busy = true
        message = ""
        Task {
            defer {busy = false; resize()}
            let api = Notion(token:proposed)
            var all = [Item]()
            var problems = [String]()
            for i in sources.indices where enabled[i] {
                do {
                    if i > 0 {try await Task.sleep(nanoseconds:380_000_000)}
                    let rows = try await api.fetch(i)
                    if i == 0 && candidate != nil {
                        try Vault.save(proposed)
                        token = proposed
                        connected = true
                        prefs.set(true,forKey:"hasConnected")
                    }
                    all += rows
                } catch {
                    if i == 0 {message = sources[i].label+" · "+error.localizedDescription;return}
                    problems.append(sources[i].label)
                    if candidate == nil {all += items.filter{$0.source == i}}
                }
            }
            partial = !problems.isEmpty
            if partial {message = "Couldn’t refresh "+problems.joined(separator:", ")+". Check access or deselect in settings."}
            items = Item.ordered(all)
            now = Date()
            last = now
            save()
        }
    }
    func finish(_ row:Item) {
        guard showcaseConfigured else {return}
        guard !busy, connected else {if !connected {settings()};return}
        busy = true
        active = row.id
        message = ""
        Task {
            defer {active = nil; busy = false;resize()}
            do {
                try await Notion(token:token).complete(row)
                items.removeAll{$0.id == row.id}
                last = Date()
                save()
            } catch {message = error.localizedDescription}
        }
    }
    func updateSources() {
        prefs.set(enabled,forKey:"sources")
        items.removeAll{!enabled[$0.source]}
        resize()
        if connected {refresh()}
    }
    func login(_ on:Bool) {
        do {
            if on {try SMAppService.mainApp.register()} else {try SMAppService.mainApp.unregister()}
            launch = SMAppService.mainApp.status == .enabled
            if on && !launch {SMAppService.openSystemSettingsLoginItems()}
        } catch {message = "Add Taskglass in System Settings → General → Login Items."}
    }
}
