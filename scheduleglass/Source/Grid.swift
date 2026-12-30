import SwiftUI

extension Color {
    static func event(_ rgb: Int) -> Color {
        let r = Double((rgb >> 16) & 255)/255, g = Double((rgb >> 8) & 255)/255, b = Double(rgb & 255)/255
        let lift = max(0.12,0.58 - (0.21*r + 0.72*g + 0.07*b)*0.64)
        return Color(red:r+(1-r)*lift,green:g+(1-g)*lift,blue:b+(1-b)*lift)
    }
}
extension Week {
    var accent: Color { Color(hue:hue,saturation:saturation,brightness:1) }
    var glow: Color { Color(hue:hue,saturation:min(0.91,saturation*1.8),brightness:0.95) }
}
struct WeekGrid: View {
    let week: Week
    let now: Date
    var selected: Int = 0
    var choose: ((Int)->Void)?
    var panel: Bool { choose != nil }
    var body: some View {
        let days = week.days
        let blocks = days.flatMap(\.blocks)
        let low = min(8,Int(floor(blocks.map(\.start).min() ?? 8)))
        let high = max(21,Int(ceil(blocks.map(\.end).max() ?? 21)))
        let banner = days.contains{!$0.allDay.isEmpty}
        GeometryReader { proxy in
            let narrow = proxy.size.width < 450
            let gap:CGFloat = narrow ? 2 : 4
            let gutter:CGFloat = narrow ? 26 : 38
            let top:CGFloat = (panel ? 42 : 34) + (banner ? 20 : 0)
            let height = max(1,proxy.size.height - top - 6)
            let width = max(1,(proxy.size.width - gutter)/7)
            let step = height / CGFloat(high-low)
            let stride = step >= 22 ? 2 : (step >= 13 ? 2 : 3)
            ZStack(alignment:.topLeading) {
                ForEach(Array(Swift.stride(from:low,through:high,by:stride)),id:\.self) { h in
                    let y = top+CGFloat(h-low)*step
                    Text("\(h % 12 == 0 ? 12 : h % 12)\(h%24 < 12 ? "a":"p")")
                        .font(.system(size:panel ? 11 : 9,weight:.medium,design:.rounded))
                        .foregroundStyle(.white.opacity(0.64)).frame(width:gutter-6,alignment:.trailing)
                        .position(x:(gutter-6)/2,y:y)
                    Rectangle().fill(.white.opacity(0.13)).frame(width:proxy.size.width-gutter,height:0.65)
                        .offset(x:gutter,y:y)
                }
                ForEach(0..<7,id:\.self) { index in
                    let day = days[index]
                    let content = column(day,index,narrow,width-gap,top,height,low,step,banner)
                        .frame(width:width-gap,height:top+height,alignment:.top)
                        .contentShape(Rectangle())
                        .accessibilityElement(children:.ignore)
                        .accessibilityLabel(day.date.formatted(date:.complete,time:.omitted) + ", \(day.events.count) events")
                    Group {
                        if let choose {
                            Button {choose(index)} label:{content}.buttonStyle(.plain)
                        } else {
                            Link(destination:URL(string:"scheduleglass-showcase://day/\(Int(day.date.timeIntervalSince1970))")!) {content}
                        }
                    }.offset(x:gutter+CGFloat(index)*width+gap/2)
                }
            }.frame(width:proxy.size.width,height:proxy.size.height,alignment:.topLeading)
        }
    }
    func column(_ day: DayPlan,_ i:Int,_ narrow:Bool,_ width:CGFloat,_ top:CGFloat,_ height:CGFloat,_ low:Int,_ step:CGFloat,_ banner:Bool) -> some View {
        let today = day.date == Dates.day(now)
        let active = i == selected
        let name = day.date.formatted(.dateTime.weekday(.abbreviated))
        let count = day.allDay.count
        let y = (Dates.hour(now)-Double(low))*step
        return ZStack(alignment:.topLeading) {
            RoundedRectangle(cornerRadius:9).fill(active ? week.accent.opacity(0.095) : .white.opacity(Dates.cal.isDateInWeekend(day.date) ? 0.015 : 0.037))
            HStack(spacing:narrow ? 2:5) {
                Text(narrow ? String(name.prefix(1)):name).font(.system(size:panel ? 12:10,weight:.medium))
                Text(String(Dates.cal.component(.day,from:day.date))).font(.system(size:panel ? 15:12,weight:.bold,design:.rounded))
            }.lineLimit(1).minimumScaleFactor(0.75)
                .foregroundStyle(active ? Color(red:0.04,green:0.08,blue:0.12) : today ? week.accent : .white.opacity(0.87))
                .frame(width:width,height:panel ? 29:23)
                .background(active ? week.accent : .clear,in:RoundedRectangle(cornerRadius:8))
            if banner,let first = day.allDay.first {
                let tint = Color.event(first.rgb)
                Text(narrow ? "• \(count)" : first.title + (count > 1 ? " +\(count-1)" : ""))
                    .font(.system(size:10,weight:.semibold)).lineLimit(1).foregroundStyle(tint)
                    .frame(width:width,height:16).background(tint.opacity(0.19),in:RoundedRectangle(cornerRadius:4))
                    .offset(y:top-23)
            }
            ForEach(Array(day.blocks.enumerated()),id:\.offset) { _, block in
                let lane = width / CGFloat(block.lanes)
                let h = max(2,(block.end-block.start)*step-1)
                let w = max(1,lane-1)
                let tint = Color.event(block.event.rgb)
                ZStack(alignment:.leading) {
                    RoundedRectangle(cornerRadius: min(5,h/3)).fill(tint.opacity(block.event.busy ? (narrow ? 0.63:0.25) : 0.08))
                    if !narrow && lane > 12 {
                        Capsule().fill(tint).frame(width:2.5)
                    }
                    if !narrow && h >= 10 && w > 30 {
                        VStack(alignment:.leading,spacing:1) {
                            Text(block.event.title).font(.system(size:h < 14 ? 9 : (panel ? 11.5:10),weight:.semibold))
                                .lineLimit(h > 47 ? 2:1).minimumScaleFactor(0.85)
                            if h >= 31 && w > 56 {
                                Text(Dates.clock(block.event.start)).font(.system(size:10,weight:.medium)).foregroundStyle(tint).lineLimit(1)
                            }
                        }.padding(.leading,6).padding(.trailing,2)
                    }
                }.frame(width:w,height:h).clipped()
                    .offset(x:CGFloat(block.lane)*lane,y:top+(block.start-Double(low))*step)
            }
            if today && y >= 0 && y < height {
                Capsule().fill(Color(red:1,green:0.48,blue:0.44)).frame(width:width,height:1.6)
                    .overlay(alignment:.leading){Circle().fill(Color(red:1,green:0.48,blue:0.44)).frame(width:6,height:6)}
                    .offset(y:top+y)
            }
        }.frame(width:width,height:top+height)
    }
}
