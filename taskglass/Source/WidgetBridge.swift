import AppKit
import WidgetKit

@MainActor extension Model {
    func publishWidget(force:Bool = false) {
        #if !PANEL_TEST
        let snapshot = WidgetData(rows:connected || !showcaseConfigured ? Array(items.prefix(6)):[],count:connected || !showcaseConfigured ? items.count:0,
            hue:tone.hue,saturation:tone.saturation,synced:connected ? last:nil,
            issue:partial || !message.isEmpty,connected:connected)
        let old = WidgetData.read()
        do {
            if old != snapshot {try snapshot.write()}
            if force || old?.matchesContent(snapshot) != true {
                WidgetCenter.shared.reloadTimelines(ofKind:WidgetData.kind)
            }
        } catch {
            if !connected {try? FileManager.default.removeItem(at:WidgetData.file)}
            WidgetCenter.shared.reloadTimelines(ofKind:WidgetData.kind)
            message = "Couldn’t update the Notification Center widget."
        }
        #endif
    }
}

@MainActor extension Delegate {
    func application(_ application:NSApplication,open urls:[URL]) {
        guard urls.count == 1,let route = TaskRoute(urls[0]) else {return}
        pendingRoute = route
        processRoute()
    }
    func processRoute() {
        guard panel != nil,let route = pendingRoute,!reviewing else {return}
        if model.busy {return}
        pendingRoute = nil
        switch route {
        case .show:
            model.filter = 0
            setHidden(false)
        case .settings: showSettings()
        case .open(let id):
            if showcaseConfigured,let item = model.items.first(where:{$0.id == id}) {browse(item.link)}
            else {setHidden(false);model.publishWidget(force:true)}
        case .complete(let id):
            guard showcaseConfigured && model.connected else {showSettings();return}
            guard let item = model.items.first(where:{$0.id == id}) else {
                setHidden(false)
                model.publishWidget(force:true)
                return
            }
            // A URL, even one arriving from another app, cannot write to Notion.
            // Resolve it against the current list and require an explicit click.
            reviewing = true
            NSApp.activate(ignoringOtherApps:true)
            let alert = NSAlert()
            alert.messageText = "Mark this task complete?"
            alert.informativeText = item.name + "\n\n" + sources[item.source].label + " · Updates Notion"
            let confirm = alert.addButton(withTitle:"Mark Complete")
            confirm.keyEquivalent = ""
            let cancel = alert.addButton(withTitle:"Cancel")
            cancel.keyEquivalent = "\u{1b}"
            let approved = alert.runModal() == .alertFirstButtonReturn
            reviewing = false
            if approved && !model.busy && model.items.contains(item) {
                widgetCompletion = true
                model.finish(item)
            } else if approved {setHidden(false)}
            pendingRoute = nil
        }
    }
    func modelChanged() {
        place()
        model.publishWidget()
        if widgetCompletion && !model.busy {
            widgetCompletion = false
            if !model.message.isEmpty {showSettings()}
        }
        if pendingRoute != nil && !model.busy {
            Task { @MainActor [weak self] in self?.processRoute() }
        }
    }
}
