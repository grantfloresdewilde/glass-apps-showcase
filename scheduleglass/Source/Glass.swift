import SwiftUI
import AppKit

struct Glass:NSViewRepresentable {
    func makeNSView(context:Context)->NSVisualEffectView {
        let view = NSVisualEffectView()
        view.material = .hudWindow
        view.blendingMode = .behindWindow
        view.state = .active
        view.appearance = NSAppearance(named:.darkAqua)
        return view
    }
    func updateNSView(_ view:NSVisualEffectView,context:Context){}
}
struct Handle:NSViewRepresentable {
    class Grip:NSView {
        override func mouseDown(with event:NSEvent) { window?.performDrag(with:event) }
        override func resetCursorRects() {addCursorRect(bounds,cursor:.openHand)}
    }
    func makeNSView(context:Context)->NSView {Grip()}
    func updateNSView(_ view:NSView,context:Context){}
}
struct Lens: View {
    let glow:Color
    @Environment(\.accessibilityReduceTransparency) var opaque
    @Environment(\.colorSchemeContrast) var contrast
    var body:some View {
        let shape = RoundedRectangle(cornerRadius:29,style:.continuous)
        ZStack {
            if opaque || contrast == .increased {
                Color(red:0.07,green:0.11,blue:0.15)
            } else {
                Glass()
                Color(red:0.025,green:0.055,blue:0.10).opacity(0.32)
                RadialGradient(colors:[glow.opacity(0.26),.clear],center:UnitPoint(x:0.06,y:-0.08),startRadius:0,endRadius:234)
                RadialGradient(colors:[glow.opacity(0.15),.clear],center:.bottomTrailing,startRadius:0,endRadius:231)
                LinearGradient(stops:[.init(color:.white.opacity(0.14),location:0),.init(color:.white.opacity(0.025),location:0.32),.init(color:.clear,location:0.56),.init(color:.white.opacity(0.065),location:1)],startPoint:.topLeading,endPoint:.bottomTrailing)
            }
            shape.strokeBorder(LinearGradient(colors:[.white.opacity(0.86),.white.opacity(0.24),.white.opacity(0.08),.white.opacity(0.42)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:1)
            shape.inset(by:1.4).strokeBorder(LinearGradient(colors:[.white.opacity(0.17),.clear,.clear,.white.opacity(0.07)],startPoint:.top,endPoint:.bottom),lineWidth:1.6)
        }.clipShape(shape).allowsHitTesting(false)
    }
}

struct Tool:View {
    var icon:String
    var label:String
    var action:()->Void
    @State private var hovered = false
    var body:some View {
        Button(action:action){
            Image(systemName:icon).font(.system(size:14,weight:.medium))
                .frame(width:30,height:30).contentShape(Circle())
                .background(.white.opacity(hovered ? 0.16 : 0),in:Circle())
        }.help(label).accessibilityLabel(label).onHover{hovered = $0}
    }
}

