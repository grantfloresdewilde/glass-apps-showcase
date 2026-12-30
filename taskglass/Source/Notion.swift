import Foundation
#if !WIDGET_EXTENSION
import Security
#endif

struct Source {
    var id: String
    var label: String
    var title: String
    var date: String
    var kind: String
    var done: String
}
let sources = [
    Source(id:"00000000-0000-0000-0000-000000000001", label:"Personal tasks", title:"Name", date:"Due Date", kind:"status", done:"✅ Completed"),
    Source(id:"00000000-0000-0000-0000-000000000002", label:"Project tasks", title:"Name", date:"Due date", kind:"select", done:"Done"),
    Source(id:"00000000-0000-0000-0000-000000000003", label:"Project operations", title:"Task", date:"Due", kind:"status", done:"Done")
]
let ownerID = "00000000-0000-0000-0000-000000000004"
let boardURL = "https://www.notion.so/00000000000000000000000000000005"
// Deliberately false in the public source. Enable only with your own integration
// and all valid local source IDs. Never commit actual IDs or token values.
let showcaseLiveEnabled = false
let showcaseConfigured = showcaseLiveEnabled && sources.allSatisfy{
    UUID(uuidString:$0.id) != nil && !$0.id.hasPrefix("00000000-0000-0000-0000-")
} && UUID(uuidString:ownerID) != nil && !ownerID.hasPrefix("00000000-0000-0000-0000-")

let colors = ["Humanities":"orange","Math":"blue","Engineering":"purple","Lab":"red","Computing":"green","Project":"brown","Science":"pink","Research":"yellow","Chores":"gray"]

struct Item: Identifiable, Codable, Equatable {
    var id: String
    var source: Int
    var name: String
    var category: String
    var color: String
    var due: String?
    var status: String
    var link: String { "https://www.notion.so/" + id.replacingOccurrences(of:"-",with:"") }
    var inferredProject:Bool {
        source == 0 && category == "Personal" && name.range(of:#"^(PROJECT|WORK)\b"#,options:[.regularExpression,.caseInsensitive]) != nil
    }
    var timed: Bool { due?.contains("T") == true }
    var deadline: Date? {
        guard let due else {return nil}
        if timed {
            let iso = ISO8601DateFormatter()
            iso.formatOptions = [.withInternetDateTime,.withFractionalSeconds]
            return iso.date(from:due) ?? ISO8601DateFormatter().date(from:due)
        }
        let p = due.split(separator:"-").compactMap { Int($0) }
        guard p.count == 3 else {return nil}
        let cal = Calendar.current
        guard let day = cal.date(from:DateComponents(year:p[0],month:p[1],day:p[2])) else {return nil}
        return cal.date(byAdding:.day,value:1,to:day)?.addingTimeInterval(-0.001)
    }
    static func ordered(_ items:[Item]) -> [Item] {
        var ids = Set<String>()
        return items.filter {ids.insert($0.id).inserted}.sorted {
            let a = $0.deadline ?? .distantFuture, b = $1.deadline ?? .distantFuture
            if a == b {return $0.name.localizedStandardCompare($1.name) == .orderedAscending}
            return a < b
        }
    }
    func label(_ now:Date) -> String {
        guard let d = deadline else {return "No date"}
        let c = Calendar.current
        let days = c.dateComponents([.day],from:c.startOfDay(for:now),to:c.startOfDay(for:d)).day ?? 0
        let time = d.formatted(date:.omitted,time:.shortened)
        if days == 0 { return timed ? time : "Today" }
        if days == 1 { return "Tomorrow" }
        if days < 0 && days > -8 { return "\(-days)d late" }
        return d.formatted(.dateTime.month(.abbreviated).day())
    }
}

#if !WIDGET_EXTENSION
struct Problem: LocalizedError {
    let errorDescription: String?
    init(_ message:String) {errorDescription = message}
}

enum Vault {
    static let key:[String:Any] = [kSecClass as String:kSecClassGenericPassword,
        kSecAttrService as String:"local.glassshowcase.Taskglass.notion", kSecAttrAccount as String:"Notion"]
    static func read() throws -> String? {
        var q = key
        q[kSecReturnData as String] = true
        var result:CFTypeRef?
        let code = SecItemCopyMatching(q as CFDictionary,&result)
        if code == errSecItemNotFound {return nil}
        guard code == errSecSuccess, let data = result as? Data else {throw Problem("Keychain unavailable. Reopen Taskglass to retry.")}
        return String(data:data,encoding:.utf8)
    }
    static func save(_ token:String) throws {
        let fields = [kSecValueData as String:Data(token.utf8)]
        var code = SecItemUpdate(key as CFDictionary,fields as CFDictionary)
        if code == errSecItemNotFound {
            var q = key
            q[kSecValueData as String] = Data(token.utf8)
            q[kSecAttrAccessible as String] = kSecAttrAccessibleWhenUnlockedThisDeviceOnly
            code = SecItemAdd(q as CFDictionary,nil)
        }
        guard code == errSecSuccess else {throw Problem("Couldn’t save this token in Keychain.")}
    }
    static func remove() throws {
        let code = SecItemDelete(key as CFDictionary)
        if code != errSecSuccess && code != errSecItemNotFound {throw Problem("Couldn’t remove the token from Keychain.")}
    }
}

typealias Object = [String:Any]
struct Notion {
    var token: String
    static let session: URLSession = {
        let config = URLSessionConfiguration.ephemeral
        config.timeoutIntervalForRequest = 18
        config.timeoutIntervalForResource = 35
        config.urlCache = nil
        config.httpCookieStorage = nil
        return URLSession(configuration:config)
    }()
    func request(_ path:String, method:String, body:Object? = nil) async throws -> Object {
        var req = URLRequest(url:URL(string:"https://api.notion.com/v1/"+path)!)
        req.httpMethod = method
        req.setValue("Bearer "+token,forHTTPHeaderField:"Authorization")
        req.setValue("2026-03-11",forHTTPHeaderField:"Notion-Version")
        if let body {
            req.setValue("application/json",forHTTPHeaderField:"Content-Type")
            req.httpBody = try JSONSerialization.data(withJSONObject:body)
        }
        let (data,response) = try await Self.session.data(for:req)
        switch (response as? HTTPURLResponse)?.statusCode ?? 0 {
        case 200...299:
            guard let json = try JSONSerialization.jsonObject(with:data) as? Object else {throw Problem("Unexpected Notion reply.")}
            return json
        case 401: throw Problem("Token rejected. Check your Notion connection.")
        case 403,404: throw Problem("Check access to this database and its pages.")
        case 429: throw Problem("Notion is busy. Try again in a minute.")
        case 400: throw Problem("Check the database fields and status options.")
        default: throw Problem("Notion didn’t confirm the request. Refresh to check.")
        }
    }
    static func query(_ index:Int, cursor:String?) -> Object {
        let s = sources[index]
        var filters:[Object] = [["property":"Status",s.kind:["does_not_equal":s.done]]]
        if index == 0 { filters.append(["property":"Status","status":["does_not_equal":"Other"]]) }
        else { filters.append(["property":"Owner","people":["contains":ownerID]]) }
        var body:Object = ["page_size":100,"filter":["and":filters]]
        if let cursor {body["start_cursor"] = cursor}
        return body
    }
    static func parse(_ obj:Object, source i:Int) throws -> Item? {
        if obj["in_trash"] as? Bool == true || obj["archived"] as? Bool == true {return nil}
        let s = sources[i]
        guard let raw = obj["id"] as? String, let id = UUID(uuidString:raw),
              let props = obj["properties"] as? Object,
              let parts = (props[s.title] as? Object)?["title"] as? [Object],
              let state = props["Status"] as? Object, state[s.kind] != nil else {throw Problem("Database fields changed. Check the task setup.")}
        let status = (state[s.kind] as? Object)?["name"] as? String ?? ""
        if status == s.done || (i == 0 && status == "Other") {return nil}
        let title = parts.compactMap{$0["plain_text"] as? String}.joined()
        let date = (props[s.date] as? Object)?["date"] as? Object
        let cls = (props["Class"] as? Object)?["select"] as? Object
        let category = i == 0 ? (cls?["name"] as? String ?? "Personal") : s.label
        return Item(id:id.uuidString.lowercased(),source:i,name:title.isEmpty ? "Untitled" : title,
            category:category,color:cls?["color"] as? String ?? colors[category] ?? (i == 0 ? "gray":"brown"),
            due:(date?["end"] ?? date?["start"]) as? String,status:status)
    }
    func fetch(_ index:Int) async throws -> [Item] {
        var items = [Item](), cursor:String?
        repeat {
            let json = try await request("data_sources/"+sources[index].id+"/query",method:"POST",body:Self.query(index,cursor:cursor))
            guard let rows = json["results"] as? [Object] else {throw Problem("Expected a Notion task list.")}
            items += try rows.compactMap{try Self.parse($0,source:index)}
            cursor = json["next_cursor"] as? String
            if cursor != nil {try await Task.sleep(nanoseconds:350_000_000)}
        } while cursor != nil
        return items
    }
    static func change(_ item:Item) -> Object {
        let s = sources[item.source]
        return ["properties":["Status":[s.kind:["name":s.done]]]]
    }
    func complete(_ item:Item) async throws {
        guard UUID(uuidString:item.id) != nil else {throw Problem("Invalid task link.")}
        let path = "pages/"+item.id
        let old = try await request(path,method:"GET")
        guard let parent = old["parent"] as? Object, (parent["data_source_id"] as? String)?.lowercased() == sources[item.source].id,
            let current = try Self.parse(old,source:item.source), current.status == item.status, current.name == item.name else {
            throw Problem("This task changed. Refresh before completing it.")
        }
        if item.source != 0 {
            let props = old["properties"] as? Object
            let people = (props?["Owner"] as? Object)?["people"] as? [Object]
            guard people?.contains(where:{$0["id"] as? String == ownerID}) == true else {throw Problem("Assignment changed. Please refresh.")}
        }
        let result = try await request(path,method:"PATCH",body:Self.change(item))
        guard let state = ((result["properties"] as? Object)?["Status"] as? Object)?[sources[item.source].kind] as? Object,
              state["name"] as? String == sources[item.source].done else {throw Problem("Refresh to verify completion.")}
    }
}

#endif
