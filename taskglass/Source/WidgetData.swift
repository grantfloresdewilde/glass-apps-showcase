import Foundation

// The extension has read-only access to this single file. No credentials.
struct WidgetData:Codable,Equatable {
    static let kind = "TaskglassShowcaseTasks"
    static var file:URL {
        let home = getpwuid(getuid()).map { URL(fileURLWithPath:String(cString:$0.pointee.pw_dir),isDirectory:true) }
        return (home ?? FileManager.default.homeDirectoryForCurrentUser).appendingPathComponent("Library/Caches/local.glassshowcase.Taskglass/widget.json")
    }
    var rows:[Item]
    var count:Int
    var hue:Double
    var saturation:Double
    var synced:Date?
    var issue:Bool
    var connected:Bool
    static let empty = Self(rows:[],count:0,hue:0,saturation:0,synced:nil,issue:false,connected:false)
    static func read(from url:URL = file)->Self? {
        guard let data = try? Data(contentsOf:url) else {return nil}
        return try? JSONDecoder().decode(Self.self,from:data)
    }
    func matchesContent(_ other:Self)->Bool {
        var copy = self
        copy.synced = other.synced
        return copy == other
    }
    func write(to url:URL = file)throws {
        let fm = FileManager.default
        try fm.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        try JSONEncoder().encode(self).write(to:url,options:.atomic)
        try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:url.path)
    }
}
enum TaskRoute:Equatable {
    case show, settings, complete(String), open(String)
    init?(_ u:URL){
        guard u.scheme == "taskglass-showcase",u.query == nil,u.fragment == nil,u.port == nil,u.user == nil,u.password == nil else {return nil}
        switch u.host {
        case "show" where u.path.isEmpty:self = .show
        case "settings" where u.path.isEmpty:self = .settings
        case "complete","open":
            guard u.pathComponents.count == 2,let id = UUID(uuidString:u.lastPathComponent)?.uuidString.lowercased() else {return nil}
            self = u.host == "complete" ? .complete(id):.open(id)
        default:return nil
        }
    }
}
