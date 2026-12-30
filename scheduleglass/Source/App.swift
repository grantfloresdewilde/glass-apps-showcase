import SwiftUI
import AppKit
import EventKit

@MainActor final class Delegate:NSObject,NSApplicationDelegate,NSWindowDelegate {
    let model = Model()
    let wallpaper = WallpaperMonitor()
    var pendingRoute: Date?
    var pendingChange: Task<Void,Never>?
    var panel:NSPanel!
    var prefs:NSWindow?
    var status:NSStatusItem?
    var clock:Timer?
    var timer:Timer?
    var moving = false
    let actions = NSMenu()
    var visibilityItem:NSMenuItem!
    var hidden:Bool {model.prefs.bool(forKey:"panelHidden")}
    func applicationDidFinishLaunching(_ note:Notification){
        model.hide = {[weak self] in self?.setHidden(true)}
        model.settings = {[weak self] in self?.showSettings()}
        model.reset = {[weak self] in self?.reset()}
        
        model.refresh()
        panel = NSPanel(contentRect:NSRect(x:0,y:0,width:780,height:580),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.title = "Scheduleglass"
        panel.isFloatingPanel = false
        panel.level = NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.desktopIconWindow))+1)
        panel.collectionBehavior = [.canJoinAllSpaces,.stationary,.ignoresCycle,.fullScreenNone]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        let host = NSHostingView(rootView:PanelView(model:model))
        host.sizingOptions = []
        panel.contentView = host
        place()
        panel.delegate = self
        installMenu()
        setHidden(hidden)
        startSync()
        let center = NotificationCenter.default
        for note in [Notification.Name.EKEventStoreChanged, .NSCalendarDayChanged, .NSSystemTimeZoneDidChange] {
            center.addObserver(self,selector:#selector(changed),name:note,object:nil)
        }
        processRoute()
    }
    @objc func changed() {
        pendingChange?.cancel()
        pendingChange = Task { [weak self] in
            try? await Task.sleep(for:.milliseconds(500))
            if !Task.isCancelled {self?.model.refresh()}
        }
    }
    func application(_ app:NSApplication,open urls:[URL]) {
        guard let u = urls.first, u.scheme == "scheduleglass-showcase" else {return}
        if u.host == "show" {pendingRoute = Date()}
        else if u.host == "day", let stamp = Int(u.lastPathComponent), abs(Double(stamp)-Date().timeIntervalSince1970) < 8*86400 {
            pendingRoute = Date(timeIntervalSince1970:Double(stamp))
        }
        processRoute()
    }
    func processRoute(){
        guard panel != nil,let day = pendingRoute else {return}
        pendingRoute = nil
        model.travel(0)
        model.selected = model.week.days.firstIndex(where:{$0.date == Dates.day(day)}) ?? 0
        setHidden(false)
    }
    func startClock(){
        guard clock == nil else {return}
        clock = Timer.scheduledTimer(withTimeInterval:30,repeats:true){[weak self] _ in
            Task { @MainActor in guard let self, !self.hidden else {return}; self.model.tick(); self.place(); self.wallpaper.refresh() }
        }
        clock?.tolerance = 4
    }
    func startSync(){
        timer = Timer.scheduledTimer(withTimeInterval:300,repeats:true){[weak self] _ in
            Task { @MainActor in self?.autoSync() }
        }
        timer?.tolerance = 15
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(wake),name:NSWorkspace.didWakeNotification,object:nil)
        NSWorkspace.shared.notificationCenter.addObserver(self,selector:#selector(spaceChanged),name:NSWorkspace.activeSpaceDidChangeNotification,object:nil)
        NotificationCenter.default.addObserver(self,selector:#selector(screens),name:NSApplication.didChangeScreenParametersNotification,object:nil)
    }
    @objc func spaceChanged(){model.tick();wallpaper.refresh(delay:650)}
    func autoSync(){model.refresh();wallpaper.refresh()}
    @objc func wake(){model.tick();autoSync();wallpaper.refresh(delay:900)}
    @objc func screens(){
        if status == nil && !NSScreen.screens.isEmpty {
            actions.removeAllItems()
            installMenu()
            setHidden(hidden)
        }
        place()
        wallpaper.refresh(delay:450)
    }
    func windowDidChangeScreen(_ notification:Notification) {wallpaper.refresh(delay:450)}
    func place(reset:Bool = false){
        guard let panel else {return}
        guard let main = NSScreen.screens.first ?? NSScreen.main else {return}
        if reset {model.prefs.removeObject(forKey:"corner")}
        let saved = model.prefs.string(forKey:"corner").map(NSPointFromString)
        let screen = NSScreen.screens.first{screen in saved.map{screen.frame.contains(NSPoint(x:$0.x+30,y:$0.y-30))} ?? false} ?? main
        let f = screen.visibleFrame
        let width = min(798,f.width-16)
        let height = min(600,f.height-16)
        let corner = saved ?? NSPoint(x:f.maxX-width-22,y:f.maxY-22)
        let x = min(max(f.minX+4,corner.x),f.maxX-width-4)
        let top = min(max(f.minY+height+4,corner.y),f.maxY-4)
        let target = NSRect(x:x,y:top-height,width:width,height:height)
        if panel.frame != target {
            moving = true
            panel.setFrame(target,display:true)
            moving = false
        }
    }
    func windowDidMove(_ n:Notification){
        if let w = n.object as? NSPanel, w === panel && !moving {
            model.prefs.set(NSStringFromPoint(NSPoint(x:w.frame.minX,y:w.frame.maxY)),forKey:"corner")
        }
    }
    func windowWillClose(_ n:Notification){
        if let w = n.object as? NSWindow, w === prefs {prefs = nil}
    }
    func installMenu(){
        let editMenu = NSMenu(title:"Edit")
        for (name,key,action) in [("Cut","x","cut:"),("Copy","c","copy:"),("Paste","v","paste:"),("Select All","a","selectAll:")] {
            editMenu.addItem(withTitle:name,action:NSSelectorFromString(action),keyEquivalent:key)
        }
        let main = NSMenu()
        main.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu = NSMenu(title:"Scheduleglass")
        main.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu = editMenu
        NSApp.mainMenu = main
        if !NSScreen.screens.isEmpty {status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)}
        status?.button?.image = NSImage(systemSymbolName:"calendar.badge.clock",accessibilityDescription:"Scheduleglass")
        status?.button?.target = self
        status?.button?.action = #selector(statusClick)
        status?.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
        let menu = actions
        for (name,action) in [("Show or hide schedule",#selector(toggle)),("Refresh",#selector(sync)),("Settings…",#selector(showSettings)),("Reset position",#selector(reset)),("Quit Scheduleglass",#selector(quit))] {
            if name.hasPrefix("Quit"){menu.addItem(.separator())}
            menu.addItem(withTitle:name,action:action,keyEquivalent:"").target = self
        }
        visibilityItem = menu.items[0]
    }
    @objc func statusClick(){
        let event = NSApp.currentEvent
        if let button = status?.button, event?.type == .rightMouseUp || event?.modifierFlags.contains(.control) == true {
            actions.popUp(positioning:nil,at:NSPoint(x:0,y:button.bounds.maxY+3),in:button)
        } else {toggle()}
    }
    func setHidden(_ hide:Bool) {
        model.prefs.set(hide,forKey:"panelHidden")
        if hide {
            clock?.invalidate()
            clock = nil
            wallpaper.start(panel,model)
            panel.orderOut(nil)
        } else {
            model.tick()
            place()
            panel.orderFrontRegardless()
            startClock()
            wallpaper.start(panel,model)
        }
        visibilityItem.title = hide ? "Show schedule" : "Hide schedule"
        status?.button?.toolTip = "Scheduleglass • " + visibilityItem.title + " • Right-click for settings"
        status?.button?.setAccessibilityLabel("Scheduleglass, " + visibilityItem.title)
    }
    @objc func reset(){place(reset:true);setHidden(false)}
    @objc func toggle(){setHidden(!hidden)}
    @objc func quit(){NSApp.terminate(nil)}
    @objc func sync(){model.refresh()}
    @objc func showSettings(){
        if prefs == nil {
            let view = NSHostingController(rootView:SettingsView(model:model))
            view.sizingOptions = [.preferredContentSize]
            let w = NSWindow(contentViewController:view)
            w.styleMask = [.titled,.closable]
            w.title = "Scheduleglass Settings"
            w.isReleasedWhenClosed = false
            w.delegate = self
            w.center()
            prefs = w
        }
        NSApp.activate(ignoringOtherApps:true)
        prefs?.makeKeyAndOrderFront(nil)
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool)->Bool {
        if panel != nil && pendingRoute == nil {setHidden(false)}
        return true
    }
}
