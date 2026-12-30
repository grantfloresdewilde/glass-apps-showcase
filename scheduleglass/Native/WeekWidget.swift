import SwiftUI
import WidgetKit

struct Entry: TimelineEntry {
    let date: Date
    let week: Week
}

struct Provider: TimelineProvider {
    func placeholder(in context:Context) -> Entry { Entry(date:Date(),week:.example(Date())) }
    func getSnapshot(in context:Context,completion:@escaping(Entry)->Void) {
        completion(context.isPreview ? placeholder(in:context) : Entry(date:Date(),week:.load()))
    }
    func getTimeline(in context:Context,completion:@escaping(Timeline<Entry>)->Void) {
        let now = Date(), week = Week.load()
        let end = min(Dates.add(1,Dates.day(now)),now.addingTimeInterval(900))
        let times = Set(week.events.flatMap{[$0.start,$0.end]}.filter{$0 > now && $0 < end} + [now])
        let entries = times.sorted().prefix(16).map { Entry(date:$0,week:week) }
        completion(Timeline(entries:entries,policy:.after(end)))
    }
}

struct WeekCard: View {
    let entry: Entry
    var week: Week {entry.week}
    var background: some View {
        ZStack {
            Color(red:0.085,green:0.102,blue:0.139)
            RadialGradient(colors:[week.glow.opacity(0.36),.clear],center:.topLeading,startRadius:0,endRadius:264)
            LinearGradient(colors:[.white.opacity(0.055),.clear,week.glow.opacity(0.16)],startPoint:.topLeading,endPoint:.bottomTrailing)
        }
    }
    var body: some View {
        let status = week.status(entry.date,exactTime:true)
        VStack(alignment:.leading,spacing:10) {
            HStack(spacing:7) {
                Image(systemName:"calendar").foregroundStyle(week.accent).widgetAccentable()
                Text(Dates.range(week.first)).font(.system(size:17,weight:.semibold,design:.rounded))
                Spacer(minLength:4)
                Text(showcaseUseLiveCalendar ? "7 DAYS":"DEMO · 7 DAYS").font(.system(size:10,weight:.bold)).tracking(0.7).foregroundStyle(week.accent)
                    .padding(.horizontal,8).padding(.vertical,4).background(.white.opacity(0.09),in:Capsule())
            }
            if week.message.isEmpty {
                WeekGrid(week:week,now:entry.date)
                HStack {
                    VStack(alignment:.leading,spacing:3) {
                        Text(status.0).font(.system(size:13,weight:.semibold)).foregroundStyle(week.accent)
                        Text(status.1).font(.system(size:11,weight:.medium)).foregroundStyle(.white.opacity(0.81))
                    }
                    Spacer(minLength:4)
                    Image(systemName:"arrow.up.right").foregroundStyle(week.accent)
                }.lineLimit(1)
            } else {
                Spacer()
                Text(week.message).font(.headline).foregroundStyle(week.accent)
                Text("Click to open Scheduleglass ↗").font(.callout)
                Spacer()
            }
        }.foregroundStyle(.white).padding(14)
            .frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.topLeading).privacySensitive()
    }
}

#if !WIDGET_TEST
@main struct ScheduleWidget: Widget {
    var body: some WidgetConfiguration {
        StaticConfiguration(kind:Week.kind,provider:Provider()) { entry in
            let card = WeekCard(entry:entry)
            card.containerBackground(for:.widget){card.background}
                .widgetURL(URL(string:"scheduleglass-showcase://show"))
        }.configurationDisplayName("Next seven days")
            .description("See your rolling week and select any day for its agenda.")
            .supportedFamilies([.systemLarge,.systemExtraLarge]).contentMarginsDisabled()
    }
}
#endif
