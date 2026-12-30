import AppKit
import SwiftUI
import ImageIO


struct WallpaperTone:Equatable,Sendable {
    let hue:Double
    let saturation:Double
    static let silver = Self(hue:0,saturation:0)
    var accent:Color {Color(hue:hue,saturation:saturation,brightness:1)}
    var glow:Color {Color(hue:hue,saturation:min(0.9,saturation*1.75),brightness:0.96)}
    var hex:String {
        let rgb = NSColor(srgbRed:1,green:1,blue:1,alpha:1)
        let c = NSColor(calibratedHue:hue,saturation:saturation,brightness:1,alpha:1).usingColorSpace(.sRGB) ?? rgb
        return String(format:"#%02X%02X%02X",Int(round(c.redComponent*255)),Int(round(c.greenComponent*255)),Int(round(c.blueComponent*255)))
    }
    static func extract(_ url:URL)->Self? {
        let n = 72
        let opts:[CFString:Any] = [kCGImageSourceCreateThumbnailFromImageAlways:true,kCGImageSourceThumbnailMaxPixelSize:n,kCGImageSourceCreateThumbnailWithTransform:true]
        guard let src = CGImageSourceCreateWithURL(url as CFURL,nil),
              let img = CGImageSourceCreateThumbnailAtIndex(src,0,opts as CFDictionary),
              let space = CGColorSpace(name:CGColorSpace.sRGB),
              let ctx = CGContext(data:nil,width:n,height:n,bitsPerComponent:8,bytesPerRow:n*4,space:space,bitmapInfo:CGImageAlphaInfo.premultipliedLast.rawValue | CGBitmapInfo.byteOrder32Big.rawValue) else {return nil}
        ctx.draw(img,in:CGRect(x:0,y:0,width:n,height:n))
        guard let bytes = ctx.data else {return nil}
        return choose(Array(UnsafeBufferPointer(start:bytes.assumingMemoryBound(to:UInt8.self),count:n*n*4)))
    }

    // A colorful subject should outweigh a large area of dark sky.
    static func choose(_ pixels:[UInt8])->Self {
        var weights = [Double](repeating:0,count:36)
        var colorfulness = weights
        for i in 0..<(pixels.count/4) {
            let r = Double(pixels[i*4])/255, g = Double(pixels[i*4+1])/255, b = Double(pixels[i*4+2])/255
            let hi = max(r,g,b), chroma = hi-min(r,g,b)
            guard hi > 0.095, chroma > 0.045 else {continue}
            let hue:Double
            if hi == r {hue = (g-b)/chroma}
            else if hi == g {hue = (b-r)/chroma + 2}
            else {hue = (r-g)/chroma + 4}
            let bin = Int(((hue+6)*6).rounded()) % 36
            let weight = chroma * chroma * (0.45+hi)
            weights[bin] += weight
            colorfulness[bin] += weight*chroma/hi
        }
        var best = 0, score = 0.0
        for i in weights.indices {
            let a = weights[i] + 0.7*(weights[(i+35)%36]+weights[(i+1)%36]) + 0.3*(weights[(i+34)%36]+weights[(i+2)%36])
            if a > score {score = a; best = i}
        }
        guard score > Double(pixels.count/4)*0.00065 else {return .silver}
        var sum = 0.0, offset = 0.0, sat = 0.0
        for j in -2...2 {
            let i = (best+j+36)%36
            sum += weights[i]
            offset += Double(j)*weights[i]
            sat += colorfulness[i]
        }
        let h = (Double(best)+offset/sum+36).truncatingRemainder(dividingBy:36)/36
        let limit = (0.52...0.81).contains(h) ? 0.34 : (h < 0.04 || h > 0.92 ? 0.41 : 0.52)
        return Self(hue:h,saturation:min(limit,0.14+0.50*sat/sum))
    }
}

struct WallpaperFile:Equatable,Sendable {
    let url:URL
    let modified:Date
    static let home = FileManager.default.homeDirectoryForCurrentUser
    static let store = home.appendingPathComponent("Library/Application Support/com.apple.wallpaper/Store")
    static let previews = home.appendingPathComponent("Library/Containers/com.apple.wallpaper.agent/Data/Library/Caches/com.apple.wallpaper.caches/extension-com.apple.wallpaper.extension.image")

    static func current(direct:URL?,width:Int,cache:URL = previews,index:URL = store.appendingPathComponent("Index.plist"))->Self? {
        let fm = FileManager.default
        let keys:Set<URLResourceKey> = [.contentModificationDateKey,.contentAccessDateKey,.isRegularFileKey,.isSymbolicLinkKey]
        func image(_ url:URL)->(Self,Date)? {
            guard url.isFileURL, ["png","jpg","jpeg","heic","heif","tif","tiff","webp","avif","bmp","gif"].contains(url.pathExtension.lowercased()),
                  let info = try? url.resourceValues(forKeys:keys),info.isRegularFile == true,info.isSymbolicLink != true,
                  let modified = info.contentModificationDate else {return nil}
            return (Self(url:url,modified:modified),info.contentAccessDate ?? modified)
        }
        if let url = direct,let file = image(url) {return file.0}
        // Sequoia returns a directory for shuffles. Check recently used
        // desktop previews, preferring those rendered for this screen.
        if let list = try? fm.contentsOfDirectory(at:cache,includingPropertiesForKeys:Array(keys),options:.skipsHiddenFiles) {
            let pngs = list.filter{$0.pathExtension.lowercased()=="png"}
            let matching = pngs.filter{$0.lastPathComponent.contains("-" + String(width) + "-")}
            let candidates = (matching.isEmpty ? pngs : matching).compactMap(image)
            if let latest = candidates.max(by:{$0.1 < $1.1}) {return latest.0}
        }
        // Only consider the configured shuffle folder, never its parent.
        typealias Dict = [String:Any]
        guard let data = try? Data(contentsOf:index),
              let root = try? PropertyListSerialization.propertyList(from:data,format:nil) as? Dict,
              let all = root["AllSpacesAndDisplays"] as? Dict,let desk = all["Desktop"] as? Dict,
              let content = desk["Content"] as? Dict,let choices = content["Choices"] as? [Dict],
              let choice = choices.first,let files = choice["Files"] as? [Dict],
              let relative = files.first?["relative"] as? String,let url = URL(string:relative),url.isFileURL else {return nil}
        if let file = image(url) {return file.0}
        guard choice["Provider"] as? String == "com.apple.wallpaper.choice.image-folder",
              let list = try? fm.contentsOfDirectory(at:url,includingPropertiesForKeys:Array(keys),options:.skipsHiddenFiles) else {return nil}
        return list.compactMap(image).max(by:{$0.1 < $1.1})?.0
    }
}

@MainActor final class WallpaperMonitor {
    private var watchers:[DispatchSourceFileSystemObject] = []
    private var pending:Task<Void,Never>?
    private var previous:WallpaperFile?
    private weak var panel:NSPanel?
    private weak var model:Model?

    func start(_ panel:NSPanel,_ model:Model) {
        self.panel = panel
        self.model = model
        if watchers.isEmpty {
            for url in [WallpaperFile.store,WallpaperFile.previews] {
                let fd = open(url.path,O_EVTONLY|O_CLOEXEC)
                guard fd >= 0 else {continue}
                let source = DispatchSource.makeFileSystemObjectSource(fileDescriptor:fd,eventMask:[.write,.rename,.delete],queue:.main)
                source.setEventHandler { [weak self] in
                    Task { @MainActor in self?.refresh(delay:650) }
                }
                source.setCancelHandler {close(fd)}
                source.resume()
                watchers.append(source)
            }
        }
        refresh()
    }
    func stop() {
        watchers.forEach{$0.cancel()}
        watchers.removeAll()
        pending?.cancel()
        panel = nil
    }
    func refresh(delay:Int = 0) {
        guard let panel,let screen = panel.screen ?? NSScreen.main else {return}
        pending?.cancel()
        pending = Task { [weak self] in
            if delay > 0 {try? await Task.sleep(for:.milliseconds(delay))}
            guard !Task.isCancelled,let self,let model = self.model else {return}
            let direct = NSWorkspace.shared.desktopImageURL(for:screen)
            let width = Int((screen.frame.width*screen.backingScaleFactor).rounded())
            let last = self.previous
            let sample = await Task.detached(priority:.utility) { () -> (WallpaperFile,WallpaperTone)? in
                guard let file = WallpaperFile.current(direct:direct,width:width), file != last,
                      let tone = WallpaperTone.extract(file.url) else {return nil}
                return (file,tone)
            }.value
            guard !Task.isCancelled,let (file,tone) = sample else {return}
            self.previous = file
            model.tone = tone
            model.publishWidget()
            model.prefs.set(tone.hex,forKey:"wallpaperAccent")
        }
    }
}
