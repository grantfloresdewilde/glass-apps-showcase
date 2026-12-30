import AppKit
import SwiftUI
@main struct Scheduleglass {
    @MainActor static func main(){
        let app = NSApplication.shared
        app.setActivationPolicy(.accessory)
        let delegate = Delegate()
        app.delegate = delegate
        withExtendedLifetime(delegate){app.run()}
    }
}
