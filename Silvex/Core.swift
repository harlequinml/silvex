// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import CryptoKit
import IOKit
import Metal

struct Preset: Identifiable {
    let id: Int
    let name, resolution, symbol, hint: String
    let tint: UInt32
    var temporal: Bool { id >= 3 }
    var scale: Int { [60, 40, 60, 80, 100, 40, 45, 60, 66, 60][id-1] }
    var quality: String { id == 8 || id == 9 ? "High" : id == 5 || id == 7 ? "Low" : "Ultra Low" }
    var legacy: Int { [6:3, 7:4, 8:5, 9:5, 10:3][id] ?? id } // for linked launchers, which only know 1 to 5
    var full: Bool { id >= 6 && id != 10 } // 1080p output
    // IDs are persisted and passed to existing engines. The five UI positions
    // are independent of these IDs. 1 to 5 are the 720p presets of earlier versions, kept for saved libraries.
    static let visible = [6,7,8,10,9].map { find($0) }
    var position: Int { [6,7,8,10,9].firstIndex(of:id).map { $0+1 } ?? 0 }
    static let all = [
        Preset(id: 1, name: "Classic", resolution: "768 × 432", symbol: "cube", hint: "Spatial scaling without generated frames. Try it if moving objects leave trails.", tint: 0x80C9FF),
        Preset(id: 2, name: "Legacy", resolution: "512 × 288", symbol: "bolt.fill", hint: "Saved 2.0 profile. Choose one of the four presets to upgrade.", tint: 0xFFBC78),
        Preset(id: 3, name: "Smooth", resolution: "768 × 432", symbol: "waveform.path.ecg", hint: "Temporal upscaling with frame generation on supported Macs.", tint: 0xBBA2FF),
        Preset(id: 4, name: "Balanced", resolution: "1024 × 576", symbol: "slider.horizontal.3", hint: "80% render scale with mild sharpening. A good starting point for 16 GB Macs.", tint: 0x65F1CF),
        Preset(id: 5, name: "Detail", resolution: "1280 × 720", symbol: "viewfinder", hint: "Full 720p with longer draw distance. Switch to Balanced if the game stutters.", tint: 0xFF88BF),
        Preset(id: 6, name: "Native 40", resolution: "768 × 432", symbol: "bolt.fill", hint: "No generated frames, so the lowest input delay. Up to 40 FPS on fast Macs.", tint: 0x80C9FF),
        Preset(id: 7, name: "Smooth 1080", resolution: "864 × 480", symbol: "waveform.path.ecg", hint: "Frame generation on a light render. The smoothest and coolest choice for MacBook Air and 16 GB Macs.", tint: 0x65F1CF),
        Preset(id: 8, name: "Quality 1080", resolution: "1152 × 656", symbol: "slider.horizontal.3", hint: "A sharper picture with a longer view, and frame generation. Runs hotter with fewer rendered frames.", tint: 0xBBA2FF),
        Preset(id: 9, name: "Detail 1080", resolution: "1264 × 720", symbol: "viewfinder", hint: "The largest picture the game can render, with the longest view. For Max and Ultra chips with 32 GB or more.", tint: 0xFF88BF),
        Preset(id: 10, name: "Low Memory", resolution: "768 × 432", symbol: "memorychip", hint: "A 720p picture, a steady 30 FPS limit and fewer textures. For when this Mac swaps or the game quits.", tint: 0xFFBC78)
    ]
    static func find(_ id: Int) -> Preset { all.first { $0.id == id } ?? all[6] }
    static var suggested: Int {
        if #available(macOS 26, *) { return recommend(chip:Hardware.chip, memory:Hardware.memory, modern:true) }
        return 1
    }
    static func recommend(chip: String, memory: Int, modern: Bool) -> Int {
        guard modern else { return 1 }
        if memory < 16 { return 1 }
        if chip.contains("M1 ") || chip.contains("M2 ") || chip.hasSuffix("M1") || chip.hasSuffix("M2") { return 3 }
        if memory >= 24 && ["Pro","Max","Ultra"].contains(where:chip.contains) {
            return memory >= 32 && !chip.contains("Pro") ? 9 : 8
        }
        return 7
    }
}

struct Options: Codable {
    var sensitivity = 1.0
    var mouse = true
    var smoothing = true
    var hud = true
    var fullscreen: Bool?
    var input: InputSettings?
    // The question about other open apps before a game starts. Asked unless turned off.
    var appWarning: Bool?
    var environment: [String: String] {
        ["WINMAC_MOUSE_SENS":String(min(3.0, max(0.25, sensitivity))),
         "WINMAC_MOUSE_PAD":mouse ? "1":"0", "WINMAC_STEER_RAMP":smoothing ? "1":"0",
         "WINMAC_METAL_FPS_OVERLAY":hud ? "1":"0"]
    }
}

struct Game: Codable, Identifiable {
    var id = UUID()
    var name: String
    var path: String
    var preset: Int = Preset.suggested
    var saves = ""
    var graphics: Graphics?
    var previous: Graphics?
    var automaticBackup: Bool?
    var pendingProfile: Graphics?
    var beforeOptimization: Graphics?
    var results: [RunReport]?
    // True while Silvex keeps choosing the graphics for this Mac. The choice itself is in `graphics`.
    var automatic: Bool?
    var lastPlay: PlayLog?
    var playTime: Double?
    /// What every shader was made for: the game's files, the engine, macOS and the chip. A change starts over.
    var prepared: String?
    // This launcher currently has only one playable title. File names are
    // retained in Setup so users can distinguish their own installations.
    var homeTitle: String {
        // The executable's own name says nothing to a player.
        let plain = name.lowercased().replacingOccurrences(of:"_",with:" ")
        return plain.hasPrefix("game ") && plain.hasSuffix(" master") ? "Your game" : name
    }
    // A linked launcher is a separately enrolled, checksum-pinned local adapter.
    // It owns its executable and restrictions. Never fall back to the public engine.
    var linkedHash: String? = nil
    var linked: Bool { linkedHash != nil }
    var directPlayKey: String? = nil

    // A local preference applies only to this entry and the same restricted adapter.
    // Job.make still checks the launcher, and the adapter checks the game before play.
    func linkedPlayKey() throws -> String {
        let file = URL(fileURLWithPath:path).resolvingSymlinksInPath()
        guard let pin = linkedHash, file.lastPathComponent == "Play Silvex.command",
              try Job.digest(file) == pin else {
            throw Problem("Check your linked launcher before changing Play confirmation.")
        }
        let folder = file.deletingLastPathComponent().deletingLastPathComponent().appendingPathComponent("work/fps")
        let parts = [id.uuidString, file.path, pin, try Job.digest(folder.appendingPathComponent("start.py")),
                     try Job.digest(folder.appendingPathComponent("bench.sb"))]
        let data = Data(parts.joined(separator:"\u{0}").utf8)
        return SHA256.hash(data:data).map { String(format:"%02x",$0) }.joined()
    }
    var supportsTuning: Bool {
        guard linked else { return true }
        let file = URL(fileURLWithPath:path).deletingLastPathComponent().deletingLastPathComponent()
            .appendingPathComponent("work/fps/start.py")
        guard let info = try? file.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey,.isSymbolicLinkKey]),
              info.isRegularFile == true, info.isSymbolicLink != true, (info.fileSize ?? Int.max) < 1_048_576,
              let source = try? String(contentsOf:file,encoding:.utf8) else { return false }
        return source.contains("# Silvex tuning v2")
    }
    var directPlay: Bool {
        guard let directPlayKey, linked else { return false }
        return (try? linkedPlayKey()) == directPlayKey
    }
}

/// What the Play page says about the last time.
struct PlayLog: Codable, Equatable {
    var date = Date()
    var seconds = 0.0
    var rendered = 0.0
    var shown = 0.0
    mutating func add(_ sample: Sample) {
        guard sample.duration > 0 else { return }
        let total = seconds + sample.duration
        rendered = (rendered * seconds + sample.real * sample.duration) / total
        shown = (shown * seconds + sample.total * sample.duration) / total
        seconds = total
    }
    static func length(_ seconds: Double) -> String {
        let minutes = Int(seconds / 60)
        if minutes < 1 { return "Under a minute" }
        return minutes < 60 ? "\(minutes) min" : "\(minutes / 60) h \(minutes % 60) min"
    }
}

struct Library: Codable {
    var games: [Game] = []
    var selected: UUID?
    var engine = ""
    var options = Options()
    var defaultPreset = Preset.suggested
    var defaultGraphics: Graphics?
    var waitForShaders: Bool?
    var defaultAutomatic: Bool?
    var hidesScene: Bool?
    var format: Int?
    var current: Game? { games.first { $0.id == selected } ?? games.first }
    var preset: Preset { .find(current?.preset ?? defaultPreset) }
    mutating func edit(_ update: (inout Game) -> Void) {
        if let id = current?.id, let i = games.firstIndex(where: { $0.id == id }) { update(&games[i]) }
    }
    mutating func choose(_ id: Int) {
        let valid = Preset.find(id).id
        if current == nil { defaultPreset = valid; defaultGraphics = nil } else { edit { $0.preset = valid; $0.graphics = nil } }
    }
    mutating func add(_ file: URL) throws {
        let url = try GameFile.choose(file).url
        if let existing = games.first(where: { $0.path == url.path }) { selected = existing.id; return }
        let title = url.deletingPathExtension().lastPathComponent.replacingOccurrences(of: "_", with: " ")
        let game = Game(name: title, path: url.path, preset: defaultPreset, graphics:defaultGraphics, automatic:defaultAutomatic)
        games.append(game)
        selected = game.id
    }
    mutating func removeCurrent() {
        let id = current?.id
        games.removeAll { $0.id == id }
        selected = games.first?.id
    }
    static let directory = FileManager.default.urls(for: .applicationSupportDirectory, in: .userDomainMask)[0]
        .appendingPathComponent("Silvex", isDirectory: true)
    static let file = directory.appendingPathComponent("Library.json")
    /// A picture of the last session, which the engine keeps for the Play page.
    static let scene = directory.appendingPathComponent("Last scene.jpg")
    /// Where the included engine keeps what the game saves.
    static let saves = directory.appendingPathComponent("Saves", isDirectory: true)
    static func load(from url: URL = file) throws -> Library {
        guard FileManager.default.fileExists(atPath: url.path) else { return Library() }
        return try JSONDecoder().decode(Library.self, from: Data(contentsOf: url))
    }
    func save(to url: URL = file) throws {
        let fm = FileManager.default
        try fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true,
                               attributes: [.posixPermissions:0o700])
        var outgoing = self
        outgoing.format = 2
        try JSONEncoder().encode(outgoing).write(to: url, options: .atomic)
        try fm.setAttributes([.posixPermissions:0o600], ofItemAtPath: url.path)
    }
}

struct Problem: LocalizedError {
    let message: String
    init(_ message: String) { self.message = message }
    var errorDescription: String? { message }
}

struct Job {
    let script: URL
    let arguments: [String]
    var environment: [String:String]
    static let resources = Bundle.main.resourceURL ?? Bundle.main.bundleURL
    static func digest(_ url: URL) throws -> String {
        let attrs = try url.resourceValues(forKeys: [.fileSizeKey,.isRegularFileKey])
        guard attrs.isRegularFile == true, (attrs.fileSize ?? Int.max) < 1_048_576 else { throw Problem("Invalid launcher file.") }
        return SHA256.hash(data: try Data(contentsOf: url)).map { String(format:"%02x",$0) }.joined()
    }
    static func make(_ library: Library, check: Bool, bundle: URL = resources) throws -> Job {
        let fm = FileManager.default
        let game = library.current
        var env = library.options.environment
        let choice = String(library.preset.id)
        if game?.linked != true || game?.supportsTuning == true {
            env.merge(library.graphics.environment) { _,new in new }
            env.merge(library.input.environment) { _,new in new }
        }
        if !check && library.waitsForQueue && game?.linked == true && game?.supportsTuning != true {
            // This local bridge emits queue samples as part of the FPS HUD.
            env["WINMAC_METAL_FPS_OVERLAY"] = "1"
        }
        if let game, let pin = game.linkedHash {
            if game.supportsTuning {
                env["SILVEX_FULLSCREEN"] = library.options.fullscreen == true ? "1" : "0"
            }
            let file = URL(fileURLWithPath:game.path).resolvingSymlinksInPath()
            guard file.lastPathComponent == "Play Silvex.command", try digest(file) == pin else {
                throw Problem("The linked launcher changed. Check your original installation before using it again.")
            }
            return Job(script:file, arguments:check ? ["--check"] : ["--silvex",String(library.preset.legacy)], environment:env)
        }
        let root = URL(fileURLWithPath: library.engine).resolvingSymlinksInPath().standardizedFileURL
        guard !library.engine.isEmpty, fm.fileExists(atPath:root.appendingPathComponent(".winmac-root").path),
              fm.isExecutableFile(atPath:root.appendingPathComponent("tools/macos/repro-native.sh").path) else {
            throw Problem("Choose the WinMac-16GB folder in Setup.")
        }
        let script = bundle.appendingPathComponent("Play Silvex.command")
        guard fm.fileExists(atPath:script.path) else { throw Problem("Reinstall Silvex. The bundled launcher is missing.") }
        env["WINMAC_ROOT"] = root.path
        if let game {
            let file = try GameFile.inspect(URL(fileURLWithPath:game.path))
            guard !file.url.path.hasPrefix(root.path + "/"), !file.url.path.hasPrefix(bundle.path + "/") else {
                throw Problem("Select a game executable outside WinMac and Silvex.")
            }
        }
        env["SILVEX_FULLSCREEN"] = library.options.fullscreen == true ? "1" : "0"
        if check { return Job(script:script, arguments:["--check-runtime"], environment:env) }
        guard let game else { throw Problem("Add a game first.") }
        env["SILVEX_SAVED_ID"] = "1"
        env["SILVEX_SHADER_STATUS"] = "1"
        if library.graphics.lightWorld == true { env["SILVEX_LIGHT_WORLD"] = "1" }
        env["SILVEX_PRESENT_HZ"] = String(library.graphics.pacing)
        if library.hidesScene != true { env["SILVEX_PICTURE"] = Library.scene.path }
        env["WINMAC_METAL_CACHE"] = library.cacheRoot?.path
        return Job(script:script,arguments:[choice,game.path],environment:env)
    }
    func process() -> Process {
        let task = Process()
        task.executableURL = URL(fileURLWithPath:"/bin/zsh")
        task.arguments = ["-f",script.path] + arguments
        let source = ProcessInfo.processInfo.environment
        var env = source.filter { ["HOME","USER","LOGNAME","TMPDIR","LANG","__CF_USER_TEXT_ENCODING"].contains($0.key) }
        env["PATH"] = "/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin:/usr/sbin:/sbin"
        env.merge(environment) { _, new in new }
        task.environment = env
        task.currentDirectoryURL = script.deletingLastPathComponent()
        task.standardInput = FileHandle.nullDevice
        return task
    }
}

struct Sample {
    var real, total: Double
    var duration: Double = 0
    var time: Double?
    var gap: Double = 0
    var intervals: [UInt32]?
    static func read(_ line: String) -> Sample? {
        guard line.hasPrefix("FPS_SAMPLE ") else { return nil }
        var values = [Substring:Double]()
        for field in line.split(separator:" ") {
            let pair = field.split(separator:"=", maxSplits:1)
            if pair.count == 2, let value = Double(pair[1]), value.isFinite { values[pair[0]] = value }
        }
        guard let time = values["duration"], time > 0, let real = values["real"], real >= 0,
              let gen = values["generated"], gen >= 0 else { return nil }
        var result = Sample(real:real/time,total:(real+gen)/time,duration:time,time:values["t"],gap:values["max_ms"] ?? 0)
        if let raw = line.split(separator:" ").first(where:{ $0.hasPrefix("us=") }),
           (1...512).contains(real), real.rounded() == real, raw.utf8.count <= 5635 {
            let words = raw.dropFirst(3).split(separator:",",omittingEmptySubsequences:false)
            let list = words.compactMap { UInt32($0) }
            if words.count == Int(real), list.count == words.count, list.allSatisfy({ $0 > 0 }),
               abs(list.reduce(0.0) { $0 + Double($1) } - time * 1e6) <= real + 2 {
                result.intervals = list
            }
        }
        return result.total.isFinite ? result : nil
    }
}

/// A new game has no saves yet. That is never a reason to stop.
struct NothingToBackUp: LocalizedError {
    var errorDescription: String? { "Nothing to back up yet. The game makes its first save as you play." }
}

enum SaveCopy {
    static func backup(from source: URL, into parent: URL) throws -> URL {
        let fm = FileManager.default
        let root = source.standardizedFileURL
        let target = parent.resolvingSymlinksInPath().standardizedFileURL
        guard root.resolvingSymlinksInPath().path == root.path, root.path != "/",
              target.path != root.path, !target.path.hasPrefix(root.path + "/") else {
            throw Problem("Choose a regular save folder and a separate backup destination.")
        }
        let keys: Set<URLResourceKey> = [.isSymbolicLinkKey,.isDirectoryKey,.isRegularFileKey,.fileSizeKey,.isPackageKey]
        var list = [URL]()
        var size = 0
        func findFiles(_ dir: URL) throws {
            for file in try fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: Array(keys)) {
                let props = try file.resourceValues(forKeys:keys)
                guard props.isSymbolicLink != true, props.isPackage != true else {
                    throw Problem("Save folders with links or app packages are unsupported.")
                }
                if props.isDirectory == true { try findFiles(file); continue }
                guard props.isRegularFile == true, file.pathExtension.lowercased() != "exe" else {
                    throw Problem("Choose only the directory containing your saves.")
                }
                size += props.fileSize ?? 0
                guard size < 1_073_741_824, list.count < 10000 else { throw Problem("Select a save folder under 1 GB with fewer than 10,000 files.") }
                list.append(file)
            }
        }
        try findFiles(root)
        guard !list.isEmpty else { throw NothingToBackUp() }
        let date = ISO8601DateFormatter().string(from: Date()).replacingOccurrences(of:":", with:"-")
        let token = UUID().uuidString
        // Only a complete, verified copy gets the name of a backup.
        let staging = target.appendingPathComponent(".Silvex-\(token)")
        let dir = target.appendingPathComponent("Silvex \(date) \(token.prefix(5))")
        try fm.createDirectory(at:staging,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
        var finished = false
        defer { if !finished { try? fm.removeItem(at:staging) } }
        for file in list {
            guard file.resolvingSymlinksInPath().path == file.path else { throw Problem("Source folder changed. Check the backup.") }
            let dest = staging.appendingPathComponent(String(file.path.dropFirst(root.path.count+1)))
            try fm.createDirectory(at:dest.deletingLastPathComponent(),withIntermediateDirectories:true)
            try fm.copyItem(at:file,to:dest)
            guard fm.contentsEqual(atPath:file.path,andPath:dest.path) else { throw Problem("Backup verification failed. Originals are unchanged.") }
        }
        try fm.moveItem(at:staging,to:dir)
        finished = true
        return dir
    }
}

enum Hardware {
    static let chip = MTLCreateSystemDefaultDevice()?.name ?? "Apple Silicon"
    static let memory = Int(ProcessInfo.processInfo.physicalMemory / 1_073_741_824)
    static let model: String = {
        let product = IORegistryEntryFromPath(kIOMainPortDefault, "IODeviceTree:/product")
        defer { if product != 0 { IOObjectRelease(product) } }
        guard product != 0, let data = IORegistryEntryCreateCFProperty(product, "product-name" as CFString, nil, 0)?.takeRetainedValue() as? Data,
              let name = String(data: data, encoding: .utf8) else { return "Mac" }
        return name.trimmingCharacters(in: .controlCharacters).components(separatedBy: " (")[0]
    }()
    static let fanless = model.contains("MacBook Air")
    /// The launcher asks for the same number.
    static let fastCores: Int = {
        var cores: Int32 = 0, size = MemoryLayout<Int32>.size
        return sysctlbyname("hw.perflevel0.physicalcpu",&cores,&size,nil,0) == 0 ? Int(cores) : 8
    }()
    static func ram() -> Double? {
        var stats = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout.size(ofValue: stats)/MemoryLayout<integer_t>.stride)
        let host = mach_host_self()
        defer { mach_port_deallocate(mach_task_self_,host) }
        let result = withUnsafeMutablePointer(to:&stats) { ptr in
            ptr.withMemoryRebound(to:integer_t.self,capacity:Int(count)) {
                host_statistics64(host, HOST_VM_INFO64, $0, &count)
            }
        }
        guard result == KERN_SUCCESS else { return nil }
        let pages = UInt64(stats.active_count) + UInt64(stats.wire_count) + UInt64(stats.compressor_page_count)
        return Double(pages) * Double(vm_kernel_page_size) / 1_073_741_824
    }
    static func gpu() -> Int? {
        let handle = IOServiceGetMatchingService(kIOMainPortDefault,IOServiceMatching("IOAccelerator"))
        guard handle != 0 else { return nil }
        defer { IOObjectRelease(handle) }
        let info = IORegistryEntryCreateCFProperty(handle, "PerformanceStatistics" as CFString,nil,0)?.takeRetainedValue() as? [String:Any]
        return info?["Device Utilization %"] as? Int
    }
}
