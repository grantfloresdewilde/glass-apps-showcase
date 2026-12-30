import AppKit
import SwiftUI
@main struct Render {
    @MainActor static func main() throws {
        _ = NSApplication.shared
        let dir = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
        try FileManager.default.createDirectory(at:dir,withIntermediateDirectories:true)
        defer {try? FileManager.default.removeItem(at:dir)}
        let muted = WallpaperTone.choose([32,32,32,255,240,240,240,255])
        precondition(muted == .silver)
        let blue = WallpaperTone.choose([10,10,255,255])
        precondition((0.65...0.68).contains(blue.hue) && blue.saturation <= 0.35)
        let sunset = WallpaperTone.choose([UInt8](repeating:0,count:400)+[252,120,20,255])
        precondition((0.05...0.10).contains(sunset.hue))
        let red = WallpaperTone.choose([240,5,20,255,241,20,5,255])
        precondition(red.hue < 0.02 || red.hue > 0.98)
        func sample(_ name:String,_ color:[UInt8])throws ->URL {
            let file = dir.appendingPathComponent(name)
            let rep = NSBitmapImageRep(bitmapDataPlanes:nil,pixelsWide:8,pixelsHigh:8,bitsPerSample:8,samplesPerPixel:4,hasAlpha:true,isPlanar:false,colorSpaceName:.deviceRGB,bytesPerRow:0,bitsPerPixel:0)!
            for i in 0..<64 { for j in 0..<4 {rep.bitmapData![4*i+j] = color[j]} }
            try rep.representation(using:.png,properties:[:])!.write(to:file)
            return file.standardizedFileURL
        }
        let first = try sample("one-3024-0-0.png",[0,0,255,255])
        let missing = dir.appendingPathComponent("absent")
        func current(_ direct:URL? = nil)->URL? {
            WallpaperFile.current(direct:direct,width:3024,cache:dir,index:missing)?.url.standardizedFileURL
        }
        precondition(current() == first)
        let next = try sample("two-3024-0-0.png",[255,130,0,255])
        let other = try sample("three-3840-0-0.png",[180,0,255,255])
        precondition(current() == next && current(first) == first && current(other) == other)
        let result = WallpaperTone.extract(next)!
        precondition((0.02...0.15).contains(result.hue))
        print("PASS shuffle, display width, static files, grayscale, low light, warm and cool colors")
        let m = Model()
        m.tone = result
        m.load(URL(fileURLWithPath:"Snapshot.json"))
        m.now = Calendar.current.date(from:DateComponents(year:2026,month:12,day:14,hour:1))!
        precondition(m.visible.count == 3)
        m.filter = 1
        precondition(m.visible.count == 1)
        m.filter = 0
        func capture<V:View>(_ view:V,_ path:String) throws {
            let host = NSHostingView(rootView:view)
            host.frame.size = host.fittingSize
            let w = NSWindow(contentRect:host.frame,styleMask:.borderless,backing:.buffered,defer:false)
            w.contentView = host
            w.backgroundColor = .clear
            w.isOpaque = false
            host.layoutSubtreeIfNeeded()
            let rep = host.bitmapImageRepForCachingDisplay(in:host.bounds)!
            host.cacheDisplay(in:host.bounds,to:rep)
            try rep.representation(using:.png,properties:[:])!.write(to:dir.appendingPathComponent(path))
            print(path,host.bounds)
        }
        try capture(Widget(model:m),"Taskglass-preview.png")
        precondition(m.height == 337)
        m.filter = 1
        precondition(m.height == 278)
        try capture(Widget(model:m),"today.png")
        m.filter = 0
        let seed = m.items[0]
        m.items = (1...9).map{ i in
            var row = seed
            row.id = UUID().uuidString
            row.name = "Example task number " + String(i)
            return row
        }
        precondition(m.height == 514)
        try capture(Widget(model:m),"long.png")
        m.items = []
        precondition(m.height == 278)
        try capture(Widget(model:m),"empty.png")
        try capture(SettingsView(model:m).background(Color(nsColor:.windowBackgroundColor)),"Taskglass-settings.png")
        // This executable uses a test-only delegate with start() removed.
        #if PANEL_TEST
        let d = Delegate()
        let headless = NSScreen.screens.isEmpty
        print("Panel test. Headless:",headless)
        fflush(stdout)
        d.model.prefs.removeObject(forKey:"panelHidden")
        d.applicationDidFinishLaunching(Notification(name:NSApplication.didFinishLaunchingNotification))
        precondition(d.panel.isVisible && d.clock?.isValid == true)
        d.model.filter = 2
        d.model.hide()
        precondition(d.hidden && !d.panel.isVisible && d.clock == nil && d.timer?.isValid == true)
        precondition(d.visibilityItem.title == "Show tasks")
        d.screens()
        d.wake()
        precondition(!d.panel.isVisible && Delegate().hidden)
        if let button = d.status?.button {button.performClick(nil)} else {d.statusClick()}
        precondition(!d.hidden && d.panel.isVisible && d.model.filter == 2 && d.clock?.isValid == true)
        precondition(d.visibilityItem.title == "Hide tasks")
        d.toggle()
        _ = d.applicationShouldHandleReopen(NSApp,hasVisibleWindows:false)
        precondition(d.panel.isVisible && !d.hidden)
        d.model.hide()
        d.reset()
        precondition(d.panel.isVisible && !d.hidden)
        d.panel.orderOut(nil)
        if let status = d.status {NSStatusBar.system.removeStatusItem(status)}
        print("PASS hide, status button, clock suspension, wake, visibility preference, reopen, reset, panel sizes")
        #endif
    }
}
