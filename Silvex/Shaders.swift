// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

// A queue sample describes the pipelines that WinMac has discovered so far.
struct ShaderTick: Equatable {
    let time: Double
    let left, built: Int

    static func read(_ line: String) -> Self? {
        guard line.hasPrefix("FPS_SAMPLE ") || line.hasPrefix("SHADER_SAMPLE ") else { return nil }
        var fields: [Substring:Substring] = [:]
        for field in line.split(separator:" ").dropFirst() {
            let pair = field.split(separator:"=",maxSplits:1)
            if pair.count == 2 { fields[pair[0]] = pair[1] }
        }
        guard let t = fields["t"].flatMap({ Double($0) }), t.isFinite, t >= 0,
              let left = fields["queue"].flatMap({ Int($0) }), (0...Int(Int32.max)).contains(left),
              let built = fields["built"].flatMap({ Int($0) }), (0...Int(Int32.max)).contains(built)
        else { return nil }
        return Self(time:t,left:left,built:built)
    }
}

struct ShaderQueue {
    private(set) var latest: ShaderTick?
    private var history = [ShaderTick]()
    private var emptySince: Double?
    var settled: Bool {
        guard let latest, let emptySince else { return false }
        // Give a completely cold start time to report its first work.
        return latest.left == 0 && latest.time - emptySince >= (latest.built == 0 ? 10 : 5)
    }
    var fraction: Double? {
        guard let tick = latest else { return nil }
        if tick.left == 0 { return settled ? 1 : nil }
        return Double(tick.built) / Double(tick.built + tick.left)
    }
    var percent: String {
        guard let fraction else { return "—" }
        return "\(Int(fraction * 100))%"
    }
    var eta: Int? {
        guard let latest, latest.left > 0, let first = history.first,
              latest.time-first.time >= 2, latest.built > first.built else { return nil }
        let rate = Double(latest.built-first.built)/(latest.time-first.time)
        let seconds = Double(latest.left)/rate
        guard seconds.isFinite, seconds < 86400 else { return nil }
        return max(1,Int(ceil(seconds)))
    }
    var remaining: String {
        if settled { return "Ready" }
        guard let eta else { return "—" }
        return String(format:"~%d:%02d",eta/60,eta%60)
    }
    mutating func receive(_ tick: ShaderTick) {
        if let last = latest {
            guard tick.time > last.time else { return }
            if tick.built < last.built || tick.time-last.time > 15 || (tick.left > 0 && last.left == 0) {
                history.removeAll()
                emptySince = nil
            }
        }
        latest = tick
        if tick.left == 0 {
            if emptySince == nil { emptySince = tick.time }
        } else {
            emptySince = nil
        }
        history.removeAll { tick.time-$0.time > 21 }
        history.append(tick)
        if history.count > 128 { history.removeFirst(history.count-128) }
    }
}

/// How far the engine is while it makes every shader the game lists.
struct Preparation: Equatable {
    let done, total: Int
    /// The shaders are translated first. Then the GPU's own programs are built from them, which takes longer.
    let building: Bool
    var fraction: Double { min(1,Double(done)/Double(total)) }
    var percent: String { "\(Int(fraction * 100))%" }
    static func read(_ line: String) -> Self? {
        guard let match = line.firstMatch(of:#/: ([0-9]{1,9}) of ([0-9]{1,9}) (containers|pipelines to make) \(/#),
              let done = Int(match.1), let total = Int(match.2), total > 0 else { return nil }
        return Self(done:done,total:total,building:match.3 != "containers")
    }
}

extension Library {
    var cacheRoot: URL? {
        guard let game = current else { return nil }
        if game.linked {
            // Linked profiles own their own Metal directory. Never create or redirect it.
            let home = URL(fileURLWithPath:game.path).deletingLastPathComponent().deletingLastPathComponent()
            let root = home.appendingPathComponent("work/fps/runtime/ir-cache",isDirectory:true)
            return FileManager.default.fileExists(atPath:root.path) ? root : nil
        }
        return Self.directory.appendingPathComponent("MetalCache",isDirectory:true)
    }
    var waitsForQueue: Bool {
        if let waitForShaders { return waitForShaders }
        if current?.linked == true { return options.hud }
        return !engine.isEmpty && URL(fileURLWithPath:engine).standardizedFileURL.path == Installer.root.standardizedFileURL.path
    }
}

struct CacheSummary: Equatable {
    var files = 0
    var bytes: Int64 = 0
    var size: String {
        ByteCountFormatter.string(fromByteCount:bytes,countStyle:.file)
    }
}

// Only recognised Metal artifacts are included. Saves, user profiles, temporary
// files and other contents of the parent directory never enter the snapshot.
enum ShaderCache {
    private struct Entry: Equatable {
        let name: String
        let size: Int64
        let modified: Date
    }
    private static let fm = FileManager.default
    private static func entries(_ source: URL) throws -> [Entry] {
        let root = source.standardizedFileURL
        guard root.path != "/", root.path == root.resolvingSymlinksInPath().path else {
            throw Problem("The shader folder must be a local directory without links.")
        }
        if !fm.fileExists(atPath:root.path) { return [] }
        let keys: Set<URLResourceKey> = [.isDirectoryKey,.isSymbolicLinkKey,.isRegularFileKey,.fileSizeKey,.contentModificationDateKey]
        func children(_ dir: URL) throws -> [URL] {
            try fm.contentsOfDirectory(at:dir,includingPropertiesForKeys:Array(keys),options:.skipsHiddenFiles)
        }
        var items = [Entry]()
        for folder in try children(root) {
            let name = folder.lastPathComponent
            // metal-cache-v1-f1010 (WinMac 1.2), metal-cache-m4-v2-f1010-c0123456789abcdef-h1 (1.3).
            guard name.range(of:"^metal-cache-(m4-)?v[0-9]+-f[0-9]+(-c?[0-9a-f]+)?(-h[0-9a-f]+)?$",options:.regularExpression) != nil else { continue }
            let meta = try folder.resourceValues(forKeys:keys)
            guard meta.isDirectory == true, meta.isSymbolicLink == false else { throw Problem("Invalid Metal cache folder.") }
            var candidates = try children(folder).filter { $0.lastPathComponent.hasPrefix("pipelines") && $0.pathExtension == "metallib" }
            let ir = folder.appendingPathComponent("ir",isDirectory:true)
            if fm.fileExists(atPath:ir.path) {
                let info = try ir.resourceValues(forKeys:keys)
                guard info.isDirectory == true && info.isSymbolicLink == false else { throw Problem("Invalid shader subfolder.") }
                candidates += try children(ir).filter { url in
                    let key = url.deletingPathExtension().lastPathComponent
                    return url.pathExtension == "ir" && key.count == 64 && key.allSatisfy { $0.isHexDigit }
                }
            }
            for file in candidates {
                let info = try file.resourceValues(forKeys:keys)
                guard info.isRegularFile == true, info.isSymbolicLink == false,
                      let bytes = info.fileSize, let modified = info.contentModificationDate else {
                    throw Problem("Invalid file in the Metal shader cache.")
                }
                let relative = String(file.path.dropFirst(root.path.count+1))
                items.append(Entry(name:relative,size:Int64(bytes),modified:modified))
            }
        }
        return items.sorted { $0.name < $1.name }
    }

    static func measure(_ root: URL) throws -> CacheSummary {
        let list = try entries(root)
        return CacheSummary(files:list.count,bytes:list.reduce(0) { $0 + $1.size })
    }

    static func backup(_ root: URL, into parent: URL) throws -> URL {
        let target = parent.resolvingSymlinksInPath().standardizedFileURL
        let src = root.standardizedFileURL
        guard !target.path.hasPrefix(src.path + "/"), target.path != src.path else {
            throw Problem("Choose a backup destination outside the active cache.")
        }
        let list = try entries(src)
        guard !list.isEmpty else { throw Problem("There are no compiled shaders to back up yet.") }
        let stamp = ISO8601DateFormatter().string(from:Date()).replacingOccurrences(of:":",with:"-")
        let token = UUID().uuidString
        let staging = target.appendingPathComponent(".Silvex-\(token)")
        let final = target.appendingPathComponent("Silvex Shaders \(stamp) \(token.prefix(5))")
        try fm.createDirectory(at:staging,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        var finished = false
        defer { if !finished { try? fm.removeItem(at:staging) } }
        for file in list {
            let original = src.appendingPathComponent(file.name)
            let copy = staging.appendingPathComponent(file.name)
            guard original.resolvingSymlinksInPath().path == original.path,
                  try original.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile == true else {
                throw Problem("A cache file changed during backup. Try again after quitting the game.")
            }
            try fm.createDirectory(at:copy.deletingLastPathComponent(),withIntermediateDirectories:true)
            try fm.copyItem(at:original,to:copy)
            guard try copy.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink == false,
                  fm.contentsEqual(atPath:original.path,andPath:copy.path) else {
                throw Problem("Shader backup did not match. Your active cache was left untouched.")
            }
        }
        guard try entries(src) == list else { throw Problem("Shaders changed during backup. Try again when the game is closed.") }
        try fm.moveItem(at:staging,to:final)
        finished = true
        return final
    }
}
