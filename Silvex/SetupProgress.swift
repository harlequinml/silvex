// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Darwin

enum SetupPhase: Int, CaseIterable {
    case prepare, libraries, wine, graphics, engine, verify

    var name: String {
        switch self {
        case .prepare: return "Prepare"
        case .libraries: return "Libraries"
        case .wine: return "Wine"
        case .graphics: return "Apple GPU"
        case .engine: return "WinMac"
        case .verify: return "Verify"
        }
    }
    var note: String {
        switch self {
        case .prepare: return "Checking tools and preparing a separate WinMac installation."
        case .libraries: return "These libraries let Wine work with graphics, text and controllers."
        case .wine: return "The first Wine build is usually the longest step. It can take about 30 minutes."
        case .graphics: return "Adding the graphics framework from Apple’s Game Porting Toolkit."
        case .engine: return "Building the engine and Metal bridge. Some components can take a few minutes."
        case .verify: return "Checking the runtime, graphics bridge and input patches before launch."
        }
    }
}

extension SetupPhase {
    /// What engine.zsh does: far shorter than a build, so it has its own names.
    static let packedSteps: [(step:String, phase:SetupPhase)] = [
        ("Checking this Mac",.prepare), ("Checking the engine",.prepare), ("Unpacking the engine",.wine),
        ("Adding Apple graphics",.graphics), ("Starting Wine for the first time",.engine), ("Checking the finished engine",.verify)]
    static func shown(packed:Bool) -> [SetupPhase] { packed ? [.prepare,.wine,.graphics,.engine,.verify] : allCases }
    func name(packed:Bool) -> String {
        guard packed else { return name }
        switch self {
        case .prepare, .libraries: return "Check"
        case .wine: return "Unpack"
        case .graphics: return "Apple GPU"
        case .engine: return "First start"
        case .verify: return "Verify"
        }
    }
    func note(packed:Bool) -> String {
        guard packed else { return note }
        switch self {
        case .prepare, .libraries: return "Making sure the engine inside Silvex is complete."
        case .wine: return "Copying Wine and WinMac to your Silvex folder."
        case .graphics: return note
        case .engine: return "Wine sets up its Windows folder once. This can take a minute."
        case .verify: return "Checking that everything is in place before you play."
        }
    }
}

struct SetupProgress {
    var packed = false
    /// The whole ready-built install, 0 to 100. A build has no total, only a count for some steps.
    var overall: Int?
    var phase = SetupPhase.prepare
    var title = "Checking this Mac"
    var elapsed = 0
    var quiet = 0
    var completed = 0
    var total = 0
    var estimate: Int?
    var fraction: Double? { overall.map { Double($0)/100 } ?? (total > 0 ? Double(completed)/Double(total) : nil) }
    var percent: String? { if let overall { return "\(overall)%" }; return fraction.map { String(format:"%.1f%%",$0*100) } }
    var paused: Bool { quiet >= 90 }
    var activity: String {
        quiet < 5 ? "Just now" : (quiet < 60 ? "\(quiet)s ago" : "\(quiet/60)m \(quiet%60)s ago")
    }
    static func clock(_ duration:Int) -> String {
        String(format:"%d:%02d",duration/60,duration%60)
    }
    var detail: String {
        if total > 0 {
            return "\(completed.formatted()) of \(total.formatted()) " + (phase == .wine ? "Wine files" : "libraries")
        }
        return phase.note(packed:packed)
    }
    var summary: String {
        title + (percent.map { " · " + $0 } ?? "") + " · " + Self.clock(elapsed)
    }
    var advice: String {
        if packed { return "Keep Silvex open until this finishes." }
        if paused { return "No recent output. Some steps take several minutes. Check for a prompt or a lost connection." }
        if phase == .wine && total > 0 {
            return "Progress counts Wine files only. Some files are optional. Installation follows compilation."
        }
        if total > 0 { return phase.note }
        return "Keep Silvex open. You can minimize this window and follow progress in the floating panel."
    }
}

// All filesystem access happens on the install monitor's serial utility queue.
// Only count outputs below the managed build directory. Never run commands from
// the compile database or treat game files as telemetry.
final class SetupReader {
    private let target: URL
    private let started: Date
    private var lastChange: Date
    private var state = SetupProgress()
    private var wineOutputs: Set<String>?
    private var lastCount: (time:Date, count:Int)?
    private var speed: Double?
    private var rateSamples = 0
    private static let libraries = ["libgmp.10","libnettle.8","libgnutls.30","libfreetype.6","libSDL2-2.0.0"]
    private let build = "crossover/build/"
    private let fm = FileManager.default

    init(root: URL, packed: Bool = false, now: Date = Date()) {
        state = SetupProgress(packed:packed)
        target = root.appendingPathComponent("target",isDirectory:true)
        started = now
        lastChange = now
    }
    private func local(_ name:String) -> URL? {
        let url = target.appendingPathComponent(name)
        guard url.resolvingSymlinksInPath().path == url.path else { return nil }
        return url
    }
    private func modificationDate(_ name:String) -> Date {
        guard let url = local(name) else { return .distantPast }
        return (try? url.resourceValues(forKeys:[.contentModificationDateKey]).contentModificationDate) ?? .distantPast
    }
    private func wineCount() -> (Int,Int)? {
        struct Entry: Decodable { let output: String }
        guard let dir = local(build) else { return nil }
        if wineOutputs == nil {
            guard let file = local(build+"compile_commands.json"),
                  let info = try? file.resourceValues(forKeys:[.fileSizeKey,.isRegularFileKey]),
                  info.isRegularFile == true, let size = info.fileSize, (1...24_000_000).contains(size),
                  let data = try? Data(contentsOf:file),
                  let entries = try? JSONDecoder().decode([Entry].self,from:data) else { return nil }
            let paths = Set(entries.map(\.output))
            guard !paths.isEmpty, paths.count <= 30000, paths.allSatisfy({
                $0.hasSuffix(".o") && !$0.hasPrefix("/") && !$0.split(separator:"/").contains("..")
            }) else { return nil }
            wineOutputs = paths
        }
        guard let outputs = wineOutputs, let files = fm.enumerator(atPath:dir.path) else { return nil }
        let prefix = dir.path + "/"
        var count = 0
        for case let file as String in files where outputs.contains(file) {
            var info = stat()
            if lstat(prefix+file,&info) == 0, info.st_mode & S_IFMT == S_IFREG,
               info.st_size > 0 { count += 1 }
        }
        return (count,outputs.count)
    }
    func record(_ stage: String, now: Date = Date()) {
        var phase: SetupPhase
        switch stage {
        case "Building libraries": phase = .libraries
        case "Building Wine", "Updating Wine": phase = .wine
        case "Preparing Apple graphics": phase = .graphics
        case "Building WinMac", "Building the Metal bridge": phase = .engine
        case "Checking the finished build": phase = .verify
        default: phase = .prepare
        }
        if state.packed { phase = SetupPhase.packedSteps.first { $0.step == stage }?.phase ?? state.phase }
        guard phase.rawValue >= state.phase.rawValue, state.title != stage else { return }
        state = SetupProgress(packed:state.packed,overall:state.overall,phase:phase,title:stage)
        lastChange = now
        speed = nil
        rateSamples = 0
        lastCount = nil
    }
    func record(percent: Int, now: Date = Date()) {
        guard state.packed, percent > state.overall ?? -1 else { return }
        state.overall = percent
        lastChange = now
    }
    func snapshot(now: Date = Date()) -> SetupProgress {
        if state.packed {
            state.elapsed = max(0,Int(now.timeIntervalSince(started)))
            state.quiet = max(0,Int(now.timeIntervalSince(lastChange)))
            return state
        }
        // A restored file with a future timestamp must not look perpetually active.
        func modified(_ name:String) -> Date {
            let stamp = modificationDate(name)
            return stamp <= now ? stamp : .distantPast
        }
        var latest = lastChange
        var counts: (Int,Int)?
        switch state.phase {
        case .prepare:
            latest = max(latest,modified("native-tools"))
        case .libraries:
            let count = Self.libraries.filter { name in
                // libnettle's versioned library is a symlink to a sibling.
                let folder = "deps-x86/lib/"
                guard let dir = local(folder) else { return false }
                let file = dir.appendingPathComponent(name+".dylib").resolvingSymlinksInPath()
                guard file.deletingLastPathComponent().path == dir.path,
                      (try? file.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile) == true else { return false }
                let stamp = modified(folder+file.lastPathComponent)
                latest = max(latest,stamp)
                return stamp != .distantPast
            }.count
            counts = (count,Self.libraries.count)
            if let dir = local("deps-build"), let folders = try? fm.contentsOfDirectory(atPath:dir.path) {
                for folder in folders.prefix(10) {
                    for log in ["configure","make","install"] {
                        latest = max(latest,modified("deps-build/\(folder)/\(log).log"))
                    }
                }
            }
        case .wine:
            let make = modified(build+"make.log")
            let install = modified(build+"install.log")
            latest = max(latest,make,install,modified(build+"configure.log"),modified("crossover"))
            // A cached manifest or old install log from a repair isn't fresh progress.
            if install >= started && install >= make {
                state.title = "Installing Wine"
            } else if make >= started && state.title != "Updating Wine" {
                counts = wineCount()
                if counts != nil { state.title = "Compiling Wine" }
            }
        case .graphics:
            latest = max(latest,modified("wine-cx/lib/external"))
        case .engine:
            latest = max(latest,modified("release/deps"),modified("x86_64-pc-windows-gnullvm/release/deps"),
                         modified("wineprefix-play"),modified("metal"))
        case .verify: break
        }
        let (count,total) = counts ?? (0,0)
        if state.completed != count || state.total != total {
            if state.phase == .wine, total > 0 {
                if let previous = lastCount, count > previous.count {
                    let seconds = now.timeIntervalSince(previous.time)
                    if seconds >= 2 {
                        let rate = Double(count-previous.count)/seconds
                        rateSamples += 1
                        speed = speed.map { 0.75*$0 + 0.25*rate } ?? rate
                        lastCount = (now,count)
                    }
                } else {
                    lastCount = (now,count)
                    speed = nil
                    rateSamples = 0
                }
            }
            latest = now
        }
        lastChange = min(now,latest)
        state.elapsed = max(0,Int(now.timeIntervalSince(started)))
        state.quiet = max(0,Int(now.timeIntervalSince(lastChange)))
        state.completed = count
        state.total = total
        state.estimate = nil
        if state.phase == .wine, rateSamples >= 3, let speed, speed > 0, state.quiet < 12, total > count, count >= 100 {
            let seconds = Double(total-count)/speed
            if (10..<7200).contains(seconds) { state.estimate = Int(ceil(seconds)) }
        }
        return state
    }
}

// The reader and its counters are confined to queue. Cancellation is thread-safe.
final class SetupMonitor: @unchecked Sendable {
    private let queue = DispatchQueue(label:"Silvex.setup.progress",qos:.utility)
    private let reader: SetupReader
    private let timer: DispatchSourceTimer
    private let report: (SetupProgress) -> Void
    init(root:URL, packed:Bool = false, report:@escaping (SetupProgress)->Void) {
        reader = SetupReader(root:root,packed:packed)
        self.report = report
        timer = DispatchSource.makeTimerSource(queue:queue)
        timer.schedule(deadline:.now(),repeating:.seconds(3),leeway:.milliseconds(250))
        timer.setEventHandler { [weak self] in self?.update() }
        timer.resume()
    }
    func record(_ stage:String) {
        queue.async { [weak self] in
            self?.reader.record(stage)
            self?.update()
        }
    }
    func record(percent:Int) {
        queue.async { [weak self] in
            self?.reader.record(percent:percent)
            self?.update()
        }
    }
    private func update() { report(reader.snapshot()) }
    func stop() { timer.cancel() }
    deinit { timer.cancel() }
}
