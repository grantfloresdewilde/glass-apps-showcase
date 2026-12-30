import SwiftUI
import AppKit
import ServiceManagement

struct SettingsView:View {
    @ObservedObject var model:Model
    @State var input = ""
    @State var confirm = false
    var body:some View {
        VStack(alignment:.leading,spacing:14){
            HStack {
                Image(systemName:"checklist").foregroundStyle(model.tone.glow).font(.title)
                Text("Taskglass").font(.system(size:23,weight:.semibold,design:.rounded))
                Spacer()
                if model.busy {ProgressView().controlSize(.small)}
                Text(!showcaseConfigured ? "Offline demo" : model.connected ? "Connected":"Snapshot only").foregroundStyle(.secondary)
            }
            Divider()
            Text("Connect to Notion").font(.headline)
            Text(showcaseConfigured ? "Use a workspace-approved integration token limited to your configured task databases." : "Public showcase uses fictional data. Live Notion is disabled; see the README.")
                .fixedSize(horizontal:false,vertical:true)
            HStack {
                Button("Open Notion"){browse(boardURL)}.disabled(!showcaseConfigured)
                Link("Connection guide ↗",destination:URL(string:"https://www.notion.com/help/create-integrations-with-the-notion-api")!)
            }
            HStack {
                SecureField(model.connected ? "Replace token…":"Paste token here",text:$input)
                    .textFieldStyle(.roundedBorder).onSubmit{connect()}.disabled(!showcaseConfigured)
                Button(model.connected ? "Replace":"Connect"){connect()}.disabled(input.isEmpty || model.busy || !showcaseConfigured)
                    .keyboardShortcut(.defaultAction)
            }
            Text("Saved in Mac Keychain after verification. The token goes only to api.notion.com. Open tasks are cached locally.").font(.caption).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Divider()
            Text("Task lists").font(.headline)
            Text("Personal tasks   ·   All open tasks")
            ForEach(1..<3,id:\.self) {i in
                Toggle(sources[i].label+"   ·   Assigned to me",isOn:Binding(get:{model.enabled[i]},set:{model.enabled[i] = $0;model.updateSources()}))
                    .disabled(model.busy)
            }
            if !model.message.isEmpty {
                Text(model.message).foregroundStyle(.orange).font(.callout).fixedSize(horizontal:false,vertical:true).textSelection(.enabled)
            } else {
                Text(model.connected ? "Checks every five minutes while running.":"You can open tasks now. Connect to refresh and mark tasks complete.")
                    .foregroundStyle(.secondary).font(.callout).fixedSize(horizontal:false,vertical:true)
            }
            Divider()
            Toggle("Open at login",isOn:Binding(get:{model.launch},set:{model.login($0)}))
            HStack {
                Button("Reset position"){model.reset()}
                Spacer()
                if model.connected {Button("Disconnect"){confirm = true}.disabled(model.busy)}
                Button("Done"){input = ""; NSApp.keyWindow?.close()}.keyboardShortcut(.cancelAction)
            }
        }.padding(22).frame(width:422).fixedSize(horizontal:false,vertical:true)
        .alert("Disconnect Notion?",isPresented:$confirm){
            Button("Cancel",role:.cancel){}
            Button("Disconnect",role:.destructive){model.disconnect()}
        } message:{Text("Removes the saved token and task cache from this Mac. Your Notion pages stay unchanged.")}
    }
    func connect(){
        guard showcaseConfigured && !input.isEmpty && !model.busy else {return}
        model.refresh(candidate:input)
        input = ""
    }
}

@MainActor final class Delegate:NSObject,NSApplicationDelegate,NSWindowDelegate {
    let model = Model()
    let wallpaper = WallpaperMonitor()
    var pendingRoute:TaskRoute?
    var reviewing = false
    var widgetCompletion = false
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
        model.resize = {[weak self] in self?.modelChanged()}
        model.start()
        panel = NSPanel(contentRect:NSRect(x:0,y:0,width:356,height:model.height),styleMask:[.borderless,.nonactivatingPanel],backing:.buffered,defer:false)
        panel.title = "Taskglass"
        panel.isFloatingPanel = false
        panel.level = NSWindow.Level(rawValue:Int(CGWindowLevelForKey(.desktopIconWindow))+1)
        panel.collectionBehavior = [.canJoinAllSpaces,.stationary,.ignoresCycle,.fullScreenNone]
        panel.hidesOnDeactivate = false
        panel.isReleasedWhenClosed = false
        panel.backgroundColor = .clear
        panel.isOpaque = false
        panel.hasShadow = true
        let host = NSHostingView(rootView:Widget(model:model))
        host.sizingOptions = []
        panel.contentView = host
        place()
        panel.delegate = self
        installMenu()
        setHidden(hidden)
        startSync()
        model.publishWidget(force:true)
        processRoute()
    }
    func startClock(){
        guard clock == nil else {return}
        clock = Timer.scheduledTimer(withTimeInterval:30,repeats:true){[weak self] _ in
            Task { @MainActor in guard let self, !self.hidden else {return}; self.model.now = Date(); self.place(); self.wallpaper.refresh() }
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
    @objc func spaceChanged(){wallpaper.refresh(delay:650)}
    func autoSync(){if !reviewing && model.connected {model.refresh()};wallpaper.refresh()}
    @objc func wake(){model.now = Date();autoSync();wallpaper.refresh(delay:900)}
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
        let corner = saved ?? NSPoint(x:f.minX+22,y:f.maxY-22)
        let x = min(max(f.minX+4,corner.x),f.maxX-360)
        let top = min(max(f.minY+model.height+4,corner.y),f.maxY-4)
        let target = NSRect(x:x,y:top-model.height,width:356,height:model.height)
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
        main.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu = NSMenu(title:"Taskglass")
        main.addItem(withTitle:"",action:nil,keyEquivalent:"").submenu = editMenu
        NSApp.mainMenu = main
        if !NSScreen.screens.isEmpty {status = NSStatusBar.system.statusItem(withLength:NSStatusItem.squareLength)}
        status?.button?.image = NSImage(systemSymbolName:"checklist",accessibilityDescription:"Taskglass")
        status?.button?.target = self
        status?.button?.action = #selector(statusClick)
        status?.button?.sendAction(on:[.leftMouseUp,.rightMouseUp])
        let menu = actions
        for (name,action) in [("Show or hide tasks",#selector(toggle)),("Refresh",#selector(sync)),("Settings…",#selector(showSettings)),("Reset position",#selector(reset)),("Quit Taskglass",#selector(quit))] {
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
            model.now = Date()
            place()
            panel.orderFrontRegardless()
            startClock()
            wallpaper.start(panel,model)
        }
        visibilityItem.title = hide ? "Show tasks" : "Hide tasks"
        status?.button?.toolTip = "Taskglass • " + visibilityItem.title + " • Right-click for settings"
        status?.button?.setAccessibilityLabel("Taskglass, " + visibilityItem.title)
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
            w.title = "Taskglass Settings"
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
