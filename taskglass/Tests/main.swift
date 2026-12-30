import Foundation
let id = "10000000-0000-4000-8000-000000000101"
func page(_ i:Int, _ status:String) -> Object {
    let s = sources[i]
    return ["id":id,"properties":[s.title:["title":[["plain_text":"Read "],["plain_text":"notes"]]],"Status":[s.kind:["name":status]],s.date:["date":["start":"2026-12-13","end":"2026-12-14"]],"Class":["select":["name":"Engineering","color":"purple"]]]]
}
for i in sources.indices {
    let row = try Notion.parse(page(i,"In progress"),source:i)!
    precondition(row.name == "Read notes" && row.due == "2026-12-14")
    let hidden = try Notion.parse(page(i,sources[i].done),source:i)
    precondition(hidden == nil)
    let patch = Notion.change(row)
    let status = ((patch["properties"] as! Object)["Status"] as! Object)[sources[i].kind] as! Object
    precondition(status["name"] as? String == sources[i].done)
    let body = String(data:try JSONSerialization.data(withJSONObject:Notion.query(i,cursor:"next")),encoding:.utf8)!
    precondition(body.contains(ownerID) == (i != 0) && body.contains("next"))
}
let data = try Data(contentsOf:URL(fileURLWithPath:"Snapshot.json"))
let rows = try JSONDecoder().decode([Item].self,from:data)
let items = Item.ordered(rows + rows)
precondition(items.count == 3 && items.last?.due == nil)
let now = Calendar.current.date(from:DateComponents(year:2026,month:12,day:14,hour:19))!
precondition(items.map{$0.label(now)} == ["Today","Tomorrow","No date"])
precondition(items[0].deadline! > now)
var timed = items[0]
timed.due = "2026-12-14T12:34:56.000-05:00"
precondition(timed.deadline == ISO8601DateFormatter().date(from:"2026-12-14T17:34:56Z"))
print("PASS 3 source configurations, completion payloads, owners, paging, dates, order, links, snapshot")
