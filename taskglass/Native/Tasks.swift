import SwiftUI
import WidgetKit

struct TaskEntry:TimelineEntry {
    var date:Date
    var data:WidgetData
    static func example(_ date:Date)->Self {
        let names = ["Review lecture notes","Finish CAD model","Plan the week"]
        let rows = names.enumerated().map { (i,name) in
            Item(id:UUID().uuidString,source:0,name:name,category:["School","Project","Personal"][i],color:["purple","brown","gray"][i],due:nil,status:"Not started")
        }
        return Self(date:date,data:WidgetData(rows:rows,count:3,hue:0.57,saturation:0.38,synced:date,issue:false,connected:true))
    }
}
// Save one empty marker per stage and build inside the widget's own cache.
// This lets the installer distinguish system discovery from successful startup.
private func recordStage(_ stage:String) {
    #if !WIDGET_TEST
    let fm = FileManager.default
    guard let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String,
          let cache = try? fm.url(for:.cachesDirectory,in:.userDomainMask,appropriateFor:nil,create:true) else {return}
    let marker = cache.appendingPathComponent("Taskglass-\(version)-\(stage)")
    if !fm.fileExists(atPath:marker.path) {try? Data().write(to:marker,options:.withoutOverwriting)}
    #endif
}
struct TaskProvider:TimelineProvider {
    func placeholder(in context:Context)->TaskEntry {.example(Date())}
    func getSnapshot(in context:Context,completion:@escaping(TaskEntry)->Void){
        let now = Date()
        recordStage("snapshot")
        if context.isPreview {completion(.example(now))}
        else {completion(TaskEntry(date:now,data:WidgetData.read() ?? .empty))}
    }
    func getTimeline(in context:Context,completion:@escaping(Timeline<TaskEntry>)->Void){
        let snapshot = WidgetData.read()
        recordStage(snapshot == nil ? "timeline-empty":"timeline")
        let data = snapshot ?? .empty
        let now = Date()
        let next = now.addingTimeInterval(15*60)
        let midnight = Calendar.current.startOfDay(for:now).addingTimeInterval(0)
        let tomorrow = Calendar.current.date(byAdding:.day,value:1,to:midnight) ?? next
        let due = data.rows.compactMap(\.deadline).filter{$0 > now && $0 < next}
        let changes = Set(due + (tomorrow < next ? [tomorrow]:[]))
        let times = [now]+changes.sorted().map{$0.addingTimeInterval(0.1)}
        completion(Timeline(entries:times.map{TaskEntry(date:$0,data:data)},policy:.after(next)))
    }
}

struct TasksCard:View {
    var entry:TaskEntry
    var family:WidgetFamily
    var data:WidgetData {entry.data}
    var small:Bool {family == .systemSmall}
    var large:Bool {family == .systemLarge}
    var accent:Color {Color(hue:data.hue,saturation:data.saturation,brightness:1)}
    var glow:Color {Color(hue:data.hue,saturation:min(0.91,data.saturation*1.8),brightness:0.95)}
    var overdue:Color {Color(red:1,green:0.64,blue:0.59)}
    var show:URL {URL(string:"taskglass-showcase://show")!}
    var background:some View {
        ZStack {
            Color(red:0.085,green:0.102,blue:0.139)
            RadialGradient(colors:[glow.opacity(0.36),.clear],center:.topLeading,startRadius:0,endRadius:small ? 150:236)
            LinearGradient(colors:[.white.opacity(0.055),.clear,glow.opacity(0.16)],startPoint:.topLeading,endPoint:.bottomTrailing)
        }
    }
    private func color(_ item:Item)->Color {
        switch item.inferredProject ? "brown":item.color {
        case "purple":return Color(red:0.81,green:0.72,blue:1)
        case "pink":return Color(red:1,green:0.63,blue:0.79)
        case "brown":return Color(red:0.97,green:0.78,blue:0.56)
        case "blue":return Color(red:0.59,green:0.79,blue:1)
        case "green":return .mint
        case "orange":return .orange
        case "yellow":return .yellow
        case "red":return overdue
        default:return .white.opacity(0.7)
        }
    }
    func row(_ item:Item)->some View {
        let late = (item.deadline ?? .distantFuture) < entry.date
        let today = item.deadline.map{Calendar.current.isDate($0,inSameDayAs:entry.date)} ?? false
        return HStack(spacing:4) {
            Link(destination:URL(string:"taskglass-showcase://complete/"+item.id)!) {
                Image(systemName:"circle").font(.system(size:16,weight:.medium)).foregroundStyle(accent)
                    .frame(width:26,height:28).contentShape(Rectangle())
            }.accessibilityLabel("Review completion of "+item.name)
            Link(destination:URL(string:"taskglass-showcase://open/"+item.id)!) {
                HStack(spacing:7) {
                    VStack(alignment:.leading,spacing:2) {
                        Text(item.name).font(.system(size:large ? 14:13,weight:.medium)).lineLimit(1)
                        if large {
                            Text(item.inferredProject ? "Project" : item.category)
                                .foregroundStyle(color(item)).font(.system(size:11,weight:.medium)).lineLimit(1)
                        }
                    }
                    Spacer(minLength:1)
                    if item.deadline != nil {
                        Text(item.label(entry.date)).foregroundStyle(late ? overdue : today ? accent : .white.opacity(0.78))
                            .font(.system(size:11,weight:.semibold)).fixedSize()
                    } else if !large {
                        Circle().fill(color(item)).frame(width:6,height:6)
                    }
                }.frame(maxWidth:.infinity,alignment:.leading).contentShape(Rectangle())
            }
        }
    }
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:6) {
                Image(systemName:"checklist").foregroundStyle(accent).widgetAccentable()
                Text(showcaseConfigured ? "My tasks":"Demo tasks").lineLimit(1).minimumScaleFactor(0.8)
                Spacer(minLength:2)
                if data.connected || !showcaseConfigured {
                    Text(String(data.count)).font(.system(size:12,weight:.bold,design:.rounded)).foregroundStyle(accent)
                        .padding(.horizontal,7).frame(height:21).background(.white.opacity(0.12),in:Capsule())
                }
            }.font(.system(size:small ? 14:17,weight:.semibold,design:.rounded))
            Spacer(minLength:3)
            if data.rows.isEmpty {
                Text(!data.connected ? "Open Taskglass to sync" : data.issue ? "Check Notion sync" : "All caught up")
                    .font(.system(size:14,weight:.medium)).foregroundStyle(accent).frame(maxWidth:.infinity,alignment:.leading)
                Spacer(minLength:3)
            } else if small {
                if let first = data.rows.first {
                    Text(first.name).font(.system(size:15,weight:.semibold)).lineLimit(2).minimumScaleFactor(0.85)
                    Text(first.deadline == nil ? (first.inferredProject ? "Project" : first.category) : first.label(entry.date))
                        .font(.system(size:12,weight:.medium)).foregroundStyle((first.deadline ?? .distantFuture) < entry.date ? overdue:accent)
                        .padding(.top,4).lineLimit(1)
                }
                Spacer(minLength:3)
            } else {
                ForEach(Array(data.rows.prefix(large ? 6:3))) { item in
                    row(item).frame(maxHeight:large ? 46:31)
                }
                Spacer(minLength:2)
            }
            HStack(spacing:5){
                if !showcaseConfigured {Text("Fictional sample")}
                else if data.issue {
                    Text("Check sync").foregroundStyle(.orange)
                } else if let date = data.synced {
                    Text("Synced")
                    Text(date,style:.time)
                } else {Text("Taskglass")}
                Spacer(minLength:0)
                if !small {Text("View all").foregroundStyle(accent)}
                Image(systemName:"arrow.up.right").foregroundStyle(accent)
            }.font(.system(size:10.5,weight:.medium)).foregroundStyle(.white.opacity(0.74)).lineLimit(1).minimumScaleFactor(0.78)
        }.foregroundStyle(.white).padding(.horizontal,small ? 13:16).padding(.vertical,small ? 13:12)
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading)
            .privacySensitive()
    }
}
struct WidgetRoot:View {
    @Environment(\.widgetFamily) var family
    let entry:TaskEntry
    var body:some View {
        let card = TasksCard(entry:entry,family:family)
        card.containerBackground(for:.widget){card.background}
            .widgetURL(URL(string:entry.data.connected ? "taskglass-showcase://show":"taskglass-showcase://settings"))
    }
}
#if !WIDGET_TEST
@main struct TaskglassWidget:Widget {
    init(){recordStage("started")}
    var body:some WidgetConfiguration {
        StaticConfiguration(kind:WidgetData.kind,provider:TaskProvider()) {entry in WidgetRoot(entry:entry)}
            .configurationDisplayName("My tasks")
            .description("See your next Notion tasks and check them off in Taskglass.")
            .supportedFamilies([.systemSmall,.systemMedium,.systemLarge])
            .contentMarginsDisabled()
    }
}
#endif
