import AppKit
import SwiftUI
@main struct Taskglass {
    @MainActor static func main(){
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = Delegate()
        app.delegate = delegate
        withExtendedLifetime(delegate){app.run()}
    }
}
