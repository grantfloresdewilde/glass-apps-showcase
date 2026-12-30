import SwiftUI
import AppKit

struct PanelView: View {
    @ObservedObject var model: Model
    var accent: Color {model.tone.accent}
    var header: some View {
        HStack(spacing:3) {
            HStack(spacing:9) {
                Image(systemName:"calendar").foregroundStyle(accent).font(.system(size:20,weight:.semibold))
                Text(Dates.range(model.week.first)).font(.system(size:22,weight:.semibold,design:.rounded))
                Text(showcaseUseLiveCalendar ? model.week.first.formatted(.dateTime.year()) : "DEMO").font(.system(size:14,weight:.medium)).opacity(0.62)
                Spacer(minLength:0)
            }.frame(height:36).overlay{Handle().help("Drag to move")}
            if model.connected {
                Tool(icon:"chevron.left",label:"Previous seven days"){model.travel(model.offset-1)}.disabled(model.offset <= -52)
                Button("Today"){model.travel(0)}.font(.system(size:12,weight:.semibold))
                    .padding(.horizontal,10).padding(.vertical,5).background(.white.opacity(0.11),in:Capsule())
                Tool(icon:"chevron.right",label:"Next seven days"){model.travel(model.offset+1)}.disabled(model.offset >= 52)
                Divider().frame(height:16).padding(.horizontal,5)
                Tool(icon:"arrow.clockwise",label:"Refresh calendars"){model.refresh()}
            }
            Tool(icon:"gearshape",label:"Calendar settings"){model.settings()}
            Tool(icon:"eye.slash",label:"Hide schedule"){model.hide()}
        }
    }
    var agenda: some View {
        let day = model.day
        return HStack(alignment:.top,spacing:12) {
            VStack(alignment:.leading,spacing:5) {
                Text(day.date == Dates.day(model.now) ? "Today" : day.date.formatted(.dateTime.weekday(.wide)))
                    .font(.system(size:14,weight:.semibold,design:.rounded))
                Text("\(day.events.count) " + (day.events.count == 1 ? "event":"events")).foregroundStyle(.white.opacity(0.66)).font(.callout)
            }.padding(.top,3).frame(width:88,alignment:.leading)
            if day.events.isEmpty {
                Text("Nothing scheduled").foregroundStyle(.white.opacity(0.73)).padding(.top,4)
                Spacer()
            } else {
                ScrollView(.vertical) {
                    VStack(spacing:4) {
                        ForEach(Array(day.events.enumerated()),id:\.offset) { _, e in
                            HStack(spacing:8) {
                                Capsule().fill(Color.event(e.rgb)).frame(width:3,height:17)
                                Text(e.interval).monospacedDigit().frame(width:155,alignment:.leading).foregroundStyle(.white.opacity(0.81))
                                Text(e.title).fontWeight(.semibold).layoutPriority(1)
                                if !e.place.isEmpty { Text(e.place).foregroundStyle(.white.opacity(0.68)) }
                                Spacer(minLength:2)
                                if let url = e.link {
                                    Link(destination:url){Image(systemName:"arrow.up.right.square").foregroundStyle(accent)}
                                        .help(url.absoluteString)
                                }
                            }.lineLimit(1).font(.system(size:12)).frame(height:21).help(e.title + "\n" + e.caption)
                        }
                    }.padding(.trailing,8)
                }.id(day.date)
            }
        }.frame(height:73,alignment:.top)
    }
    var body: some View {
        VStack(spacing:12) {
            header
            if model.week.message.isEmpty {
                let status = model.todayWeek.status(model.now)
                HStack(spacing:10) {
                    Image(systemName:"clock").foregroundStyle(accent)
                    Text(status.0).foregroundStyle(accent).fontWeight(.semibold)
                    Divider().frame(height:13)
                    Text(status.1).foregroundStyle(.white.opacity(0.85))
                    Spacer()
                }.font(.system(size:13)).lineLimit(1).padding(.horizontal,12).frame(height:32)
                    .background(.black.opacity(0.14),in:RoundedRectangle(cornerRadius:10))
                WeekGrid(week:model.week,now:model.now,selected:model.selected,choose:{model.selected = $0})
                Divider().overlay(.white.opacity(0.14))
                agenda
            } else {
                Spacer()
                Image(systemName:"calendar.badge.clock").font(.system(size:43,weight:.light)).foregroundStyle(accent)
                Text(model.week.message).font(.system(size:23,weight:.semibold,design:.rounded))
                Text(model.connected ? "Check your accounts in Apple Calendar and select the calendars to display." :
                     "See today and the next six days, including Google calendars synced to this Mac.\nmacOS requires Full Access to read events. Scheduleglass never edits them.")
                    .multilineTextAlignment(.center).lineSpacing(4).foregroundStyle(.white.opacity(0.78))
                Button(model.connected ? "Settings" : model.permission == .notDetermined ? "Connect calendars" : "Open System Settings") {
                    if model.connected {model.settings()} else {model.connect()}
                }.buttonStyle(.plain).font(.headline).foregroundStyle(Color.black).padding(.horizontal,18).padding(.vertical,10)
                    .background(accent,in:Capsule()).disabled(model.asking).padding(.top,5)
                if !model.error.isEmpty {Text(model.error).foregroundStyle(.orange)}
                Spacer()
            }
        }.buttonStyle(.plain).foregroundStyle(.white).padding(.horizontal,21).padding(.vertical,17)
            .background(Lens(glow:model.tone.glow)).environment(\.colorScheme,.dark)
    }
}

struct SettingsView: View {
    @ObservedObject var model: Model
    var body: some View {
        VStack(alignment:.leading,spacing:13) {
            HStack {
                Image(systemName:"calendar").font(.title).foregroundStyle(model.tone.glow)
                Text("Scheduleglass").font(.system(size:22,weight:.semibold,design:.rounded))
                Spacer()
                Button("Refresh"){model.refresh()}
            }
            Divider()
            if model.connected {
                HStack {
                    Text(showcaseUseLiveCalendar ? "Calendars on this Mac" : "Fictional sample week").font(.headline)
                    Spacer()
                    Button("Show all") {
                        model.hiddenIDs.removeAll()
                        model.prefs.removeObject(forKey:"excluded")
                        model.refresh()
                    }.disabled(model.hiddenIDs.isEmpty)
                }
                ScrollView {
                    VStack(alignment:.leading,spacing:9) {
                        ForEach(model.calendars) { c in
                            HStack {
                                Toggle("",isOn:Binding(get:{!model.hiddenIDs.contains(c.id)},set:{model.update(c.id,enabled:$0)})).labelsHidden().accessibilityLabel(c.name)
                                Circle().fill(Color.event(c.color)).frame(width:9,height:9)
                                Text(c.name).lineLimit(1)
                                Spacer()
                                Text(c.account).font(.caption).foregroundStyle(.secondary).lineLimit(1)
                            }
                        }
                    }.padding(.trailing,10)
                }.frame(height:180)
            } else {
                Button("Allow calendar access"){model.connect()}.disabled(model.asking)
            }
            Text(showcaseUseLiveCalendar ? "Add missing accounts in Calendar → Add Account. Titles, times and colors for the next seven days are cached locally for the widget." : "No calendar permission is required in demo mode. See the README for the optional local read-only integration.")
                .font(.callout).foregroundStyle(.secondary).fixedSize(horizontal:false,vertical:true)
            Divider()
            Toggle("Open at login",isOn:Binding(get:{model.launch},set:{model.login($0)}))
            if !model.error.isEmpty {Text(model.error).foregroundStyle(.orange)}
            HStack {
                Button("Reset panel position"){model.reset()}
                Spacer()
                Button("Done"){NSApp.keyWindow?.close()}.keyboardShortcut(.defaultAction)
            }
        }.padding(22).frame(width:445).fixedSize(horizontal:false,vertical:true)
    }
}
