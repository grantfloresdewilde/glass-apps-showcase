import Foundation

// Exercise the full transport and confirmation path with in-memory replies only.
final class Fake:URLProtocol {
    static var changed = false
    static var writes = 0
    static var requests = 0
    static let ids = ["10000000-0000-4000-8000-000000000102","10000000-0000-4000-8000-000000000103"]
    override class func canInit(with request:URLRequest)->Bool {true}
    override class func canonicalRequest(for request:URLRequest)->URLRequest {request}
    override func stopLoading(){}
    override func startLoading(){
        precondition(request.url?.host == "api.notion.com")
        precondition(request.value(forHTTPHeaderField:"Authorization") == "Bearer test-only")
        let method = request.httpMethod!
        if method == "PATCH" { Self.writes += 1 }
        let step = Self.requests
        Self.requests += 1
        let row:Object = ["id":Self.ids[step == 1 ? 1 : 0],"parent":["data_source_id":sources[0].id],"properties":["Name":["title":[["plain_text":Self.changed ? "Changed":"Test"]]],"Status":["status":["name":method == "PATCH" ? sources[0].done:"In progress"]]]]
        var result = row
        if method == "POST" {
            precondition(request.url!.path == "/v1/data_sources/"+sources[0].id+"/query")
            result = ["results":[row],"has_more":step==0]
            if step == 0 {result["next_cursor"] = "cursor"}
        } else {precondition(request.url!.path == "/v1/pages/"+Self.ids[0])}
        client!.urlProtocol(self,didReceive:HTTPURLResponse(url:request.url!,statusCode:200,httpVersion:nil,headerFields:nil)!,cacheStoragePolicy:.notAllowed)
        client!.urlProtocol(self,didLoad:try! JSONSerialization.data(withJSONObject:result))
        client!.urlProtocolDidFinishLoading(self)
    }
}
@main struct Test {
    static func main() async throws {
        let api = Notion(token:"test-only")
        let items = try await api.fetch(0)
        precondition(items.count == 2)
        try await api.complete(items[0])
        precondition(Fake.writes == 1)
        Fake.changed = true
        do {try await api.complete(items[0]); fatalError("Unexpected write")} catch is Problem {}
        precondition(Fake.writes == 1)
        print("PASS mock API pagination, read-before-write, patch confirmation and stale edit rejection")
    }
}
