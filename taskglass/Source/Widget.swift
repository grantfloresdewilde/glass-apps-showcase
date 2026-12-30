import SwiftUI
import AppKit


let palette:[String:Color] = ["orange":.orange,"blue":Color(red:0.49,green:0.74,blue:1),"purple":Color(red:0.77,green:0.65,blue:1),"red":.red,"pink":Color(red:1,green:0.59,blue:0.76),"green":Color(red:0.54,green:0.93,blue:0.81),"yellow":.yellow,"brown":Color(red:0.92,green:0.72,blue:0.51),"gray":.white.opacity(0.8)]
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
struct Row:View {
    let item:Item
    @ObservedObject var model:Model
    @State var hover = false
    @State var check = false
    var body:some View {
        let tint = palette[item.inferredProject ? "brown" : item.color] ?? model.tone.accent
        let late = (item.deadline ?? .distantFuture) < model.now
        let today = item.deadline.map{Calendar.current.isDate($0,inSameDayAs:model.now)} ?? false
        HStack(spacing:9) {
            Button {model.finish(item)} label:{
                ZStack {
                    Circle().stroke(check ? model.tone.accent : .white.opacity(0.64),lineWidth:1.35).frame(width:17,height:17)
                    if model.active == item.id {ProgressView().controlSize(.mini)}
                    else if check {Image(systemName:"checkmark").font(.system(size:10,weight:.bold)).foregroundStyle(model.tone.accent)}
                }.frame(width:25,height:36).contentShape(Rectangle())
            }.help(model.connected ? "Mark complete in Notion":"Connect Notion to complete tasks")
                .accessibilityLabel("Complete "+item.name).onHover{check = $0}.disabled(model.busy || !showcaseConfigured)
            Button {if showcaseConfigured {browse(item.link)}} label:{
                HStack(spacing:8) {
                    VStack(alignment:.leading,spacing:5){
                        Text(item.name).font(.system(size:14,weight:.medium)).lineLimit(1)
                        HStack(spacing:5){
                            Circle().fill(tint).frame(width:6,height:6)
                            Text(item.inferredProject ? "Project" : item.category).foregroundStyle(tint)
                            if item.status.lowercased().contains("in progress") {
                                Text("·  In progress").foregroundStyle(.white.opacity(0.71))
                            }
                        }.font(.system(size:11,weight:.medium)).lineLimit(1)
                    }
                    Spacer(minLength:1)
                    Text(item.label(model.now)).font(.system(size:11.5,weight:.semibold))
                        .foregroundStyle(late ? Color(red:1,green:0.52,blue:0.50) : today ? model.tone.accent : .white.opacity(0.82))
                        .padding(.horizontal,7).padding(.vertical,4)
                        .background((late ? Color.red : model.tone.accent).opacity(late || today ? 0.16 : 0),in:Capsule()).fixedSize()
                }.frame(height:58).contentShape(Rectangle())
            }.help(item.name + (item.deadline.map{" · "+$0.formatted(date:.abbreviated,time:item.timed ? .shortened:.omitted)} ?? ""))
        }.padding(.horizontal,7).frame(height:59)
        .background(.white.opacity(hover ? 0.1 : 0),in:RoundedRectangle(cornerRadius:10))
        .onHover{hover = $0}
    }
}

// Sequoia supplies the actual desktop blur. Only the rim and reflected light
// are drawn in SwiftUI, so the window does not need a continuous render loop.
private struct Lens: View {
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

private struct Pill:View {
    var selected = false
    var glow:Color = .clear
    var body:some View {
        Capsule().fill(LinearGradient(colors:selected ? [glow.opacity(0.54),glow.opacity(0.27)] : [.white.opacity(0.13),.white.opacity(0.055)],startPoint:.top,endPoint:.bottom))
            .overlay(Capsule().strokeBorder(LinearGradient(colors:[.white.opacity(selected ? 0.65 : 0.38),.white.opacity(0.08),.white.opacity(0.18)],startPoint:.topLeading,endPoint:.bottomTrailing),lineWidth:0.85))
            .allowsHitTesting(false)
    }
}

private struct Tool:View {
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

struct Widget:View {
    @ObservedObject var model:Model
    @Environment(\.accessibilityReduceMotion) var reduceMotion
    @Namespace private var selection
    private var header:some View {
        HStack(spacing:8) {
            HStack(spacing:8){
                Image(systemName:"checklist").foregroundStyle(model.tone.accent).font(.system(size:19,weight:.semibold))
                Text(showcaseConfigured ? "My tasks":"Demo tasks").font(.system(size:21,weight:.semibold,design:.rounded))
                Text("\(model.visible.count)").font(.system(size:12,weight:.bold,design:.rounded))
                    .padding(.horizontal,7).frame(height:21).background(Pill())
                Spacer(minLength:0)
            }.frame(height:48).overlay{Handle().help("Drag to move")}
            HStack(spacing:2) {
                Tool(icon:"arrow.clockwise",label:"Refresh from Notion"){model.refresh()}.disabled(model.busy)
                Tool(icon:"gearshape",label:"Settings"){model.settings()}
                Tool(icon:"eye.slash",label:"Hide tasks · Click the menu bar checklist to show them"){model.hide()}
            }.padding(3).background(Pill())
        }.padding(.leading,9).padding(.trailing,4).frame(height:54)
    }
    private var filters:some View {
        HStack(spacing:4) {
            HStack(spacing:0){
                ForEach(0..<3,id:\.self){i in
                    Button {
                        model.filter = i
                        model.resize()
                    } label:{
                        Text(["All","Today","Project"][i]).font(.system(size:12,weight:.semibold))
                            .frame(width:i == 1 ? 65 : 51,height:26)
                            .foregroundStyle(.white.opacity(model.filter == i ? 1 : 0.8))
                            .background {
                                if model.filter == i {
                                    Pill(selected:true,glow:model.tone.glow).matchedGeometryEffect(id:"filter",in:selection)
                                }
                            }.contentShape(Capsule())
                    }.accessibilityAddTraits(model.filter == i ? .isSelected : [])
                }
            }.padding(3).background(.black.opacity(0.18),in:Capsule())
                .overlay(Capsule().strokeBorder(.white.opacity(0.14),lineWidth:0.8).allowsHitTesting(false))
                .animation(reduceMotion ? nil : .snappy(duration:0.21),value:model.filter)
            Spacer(minLength:0)
            Text(model.now.formatted(.dateTime.weekday(.abbreviated).month(.abbreviated).day()))
                .foregroundStyle(.white.opacity(0.83)).font(.system(size:12,weight:.medium)).lineLimit(1)
        }.padding(.leading,5).padding(.trailing,10).padding(.bottom,6).frame(height:44)
    }
    private var footer:some View {
        HStack(spacing:7) {
            Circle().fill(model.busy ? Color.white : model.connected && model.message.isEmpty && !model.partial ? model.tone.accent : .orange).frame(width:6,height:6)
            Button {model.settings()} label:{
                if model.busy {Text(model.active == nil ? "Syncing…":"Saving…")}
                else if !model.message.isEmpty || model.partial {Text("Check sync").foregroundStyle(.orange)}
                else if !showcaseConfigured {Text("Fictional sample data")}
                else if !model.connected {Text(model.last == nil ? "Connect Notion":"Snapshot  ·  Connect Notion")}
                else if let d = model.last {Text("Synced "+d.formatted(date:.omitted,time:.shortened))}
            }.help(model.message.isEmpty ? "Notion connection":model.message)
            Spacer(minLength:1)
            Button{if showcaseConfigured {browse(boardURL)}} label:{
                HStack(spacing:4){
                    Text("Open Notion")
                    Image(systemName:"arrow.up.right").font(.system(size:10,weight:.semibold))
                }.padding(.horizontal,11).frame(height:28).background(Pill()).contentShape(Capsule())
            }.fixedSize()
        }.font(.system(size:11.5,weight:.medium)).foregroundStyle(.white.opacity(0.88))
            .padding(.leading,11).padding(.trailing,6).frame(height:52)
    }
    var body:some View {
        let rows = model.visible
        VStack(spacing:0) {
            header
            filters
            line
            if rows.isEmpty {
                VStack(spacing:8){
                    Image(systemName:model.connected ? "checkmark.circle":"link").font(.title2).foregroundStyle(model.tone.accent)
                    Text(!model.connected ? "Connect to see your tasks" : model.busy ? "Checking Notion…" : !model.message.isEmpty ? "Check your connection" : "Nothing left in this view")
                        .font(.system(size:13,weight:.medium))
                }.frame(maxWidth:.infinity,maxHeight:.infinity)
            } else {
                ScrollView {
                    VStack(spacing:0) {
                        ForEach(rows){item in
                            Row(item:item,model:model)
                                .overlay(alignment:.bottom){if item.id != rows.last?.id {line.padding(.leading,32).opacity(0.7)}}
                        }
                    }
                }.scrollBounceBehavior(.basedOnSize).id(model.filter)
            }
            line
            footer
        }.padding(.horizontal,12).padding(.top,8).frame(width:356,height:model.height)
        .foregroundStyle(.white).buttonStyle(.plain)
        .background(Lens(glow:model.tone.glow))
        .animation(reduceMotion ? nil : .easeInOut(duration:0.45),value:model.tone)
        .environment(\.colorScheme,.dark)
    }
    private var line:some View {
        Rectangle().fill(.white.opacity(0.17)).frame(height:1).padding(.horizontal,9).allowsHitTesting(false)
    }
}
