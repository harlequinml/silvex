// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

extension Graphics {
    // Keep 2.0 defaults when reading an existing library. Explicit choices use
    // these settings and are sent through the same validated launch variables.
    static func refined(_ preset: Preset, linked: Bool = false) -> Self {
        switch preset.id {
        case 1: return Graphics(preset:1,scale:65)
        case 3:
            return Graphics(preset:3,scale:70,sharpness:40,generation:false,
                            lightWorld:linked ? nil : true,presentHz:linked ? nil : 40)
        case 4: return Graphics(preset:4,scale:80,sharpness:40)
        case 5: return Graphics(preset:5,scale:100,sharpness:30)
        case 6: return Graphics(preset:6,output:.full,lightWorld:linked ? nil : true,presentHz:linked ? nil : 40)
        default: return Graphics(preset:preset.id)
        }
    }
    /// The most frames a Mac can give: a 720p picture, a lighter world and, where Silvex makes them, the quicker way to make frames.
    static let fastest = Graphics(preset:7,output:.hd,scale:60,lightWorld:true,sharpScreen:false,method:FrameMethod.own ? .fast : nil)
    var shortLabel: String {
        "\(output.name) · \(percent)% · \(base.temporal ? "Temporal" : "Spatial") · FG \(fg ? "on" : "off")"
            + (shortcuts == false ? " · No shortcuts" : "") + (threadOrder.map { " · Frames \($0 ? "first" : "in the game's order")" } ?? "")
    }
}

enum TestLength: Int, CaseIterable, Codable {
    case quick = 60, sustained = 900
    var title: String { self == .quick ? "60 seconds" : "15 minutes" }
}

struct Benchmark {
    static let target = 35.0
    let length: TestLength
    private(set) var seconds = 0.0
    private(set) var real = 0.0
    private(set) var total = 0.0
    private(set) var worst = 0.0
    private(set) var memory = false
    private(set) var hot = false
    private(set) var shaderTime = 0.0
    private(set) var low: Double?
    private var durations = [UInt32]()
    private var detailed = true
    private var gpuSeconds = 0.0
    private var gpuTime = 0.0
    private var last: Double?
    init(length:TestLength = .quick) { self.length = length }
    var complete: Bool { seconds >= Double(length.rawValue) }
    var rendered: Double { seconds == 0 ? 0 : real/seconds }
    var displayed: Double { seconds == 0 ? 0 : total/seconds }
    var pressure: Bool { hot || memory }
    var gpu: Int? { gpuSeconds > 0 && gpuSeconds >= seconds * 0.5 ? Int((gpuTime/gpuSeconds).rounded()) : nil }
    var adviseLower: Bool { complete && (rendered < Self.target || pressure || worst > 180) }
    var started: Bool { last != nil }
    mutating func reset() { self = Benchmark(length:length) }
    mutating func record(_ value:Sample, settled:Bool, constrained:Bool, thermal:Bool = false,
                         gpu:Int? = nil, measuringShaders:Bool = false) {
        guard !complete else { return }
        // Short tests require uninterrupted quiet. Once warmed, a long drive
        // includes new shader stutters, but never missing telemetry.
        guard settled || (length == .sustained && started && measuringShaders),
              let time = value.time, time.isFinite, time >= 0, value.duration >= 0.25, value.duration <= 10,
              value.real > 0, value.total >= value.real, value.total < 1000,
              value.gap.isFinite, value.gap >= 0 else { reset(); return }
        if let last {
            guard time > last else { return }
            if abs(time-last-value.duration) > 0.25 { reset() }
        }
        guard settled || started else { return }
        defer { last = time }
        guard started else { return }
        seconds += value.duration
        real += value.real * value.duration
        total += value.total * value.duration
        memory = memory || constrained
        hot = hot || thermal
        if !settled { shaderTime += value.duration }
        if let gpu, (0...100).contains(gpu) {
            gpuSeconds += value.duration
            gpuTime += value.duration * Double(gpu)
        }
        worst = max(worst,value.gap)
        if detailed, let series = value.intervals, series.count <= 512,
           abs(Double(series.count)-value.real*value.duration) < 0.001 {
            durations.append(contentsOf:series)
        } else { detailed = false }
        if complete {
            if detailed && durations.count >= 100 {
                // Reciprocal of the mean duration of the slowest 1% of real frames.
                let count = (durations.count+99)/100
                let sum = durations.sorted(by:>).prefix(count).reduce(0.0) { $0+Double($1) }
                if sum > 0 { low = Double(count)*1e6/sum }
            }
            durations.removeAll()
        }
    }
}

struct RunReport: Codable, Identifiable {
    var id = UUID()
    let date:Date
    let profile:Graphics
    let length:TestLength
    let fps, displayed, gap:Double
    let low:Double?
    let gpu:Int?
    let memory, hot:Bool
    let shaderTime:Double
    init?(_ run:Benchmark, profile:Graphics, date:Date = Date()) {
        guard run.complete else { return nil }
        self.date = date
        self.profile = profile
        length = run.length
        fps = run.rendered
        displayed = run.displayed
        low = run.low
        gap = run.worst
        gpu = run.gpu
        memory = run.memory
        hot = run.hot
        shaderTime = run.shaderTime
    }
    var generated:Bool { displayed > fps + 0.0001 }
    var reached:Bool { fps >= Benchmark.target }
    var cleanTarget:Bool { reached && !profile.fg && !generated }
    var observation:String {
        if hot { return "High thermal pressure. Let the Mac cool before comparing runs." }
        if memory { return "Memory pressure detected. Close unused apps before retesting." }
        if profile.pacing == 30 { return "Try experimental 40 FPS pacing to test the 35 FPS target." }
        if generated || profile.fg { return "Repeat with frame generation off to verify the rendered target." }
        if shaderTime > 0 { return "Shader activity affected \(Int(ceil(shaderTime))) s. Repeat the same route." }
        if gap > 180 { return "Long frame gaps detected. Repeat the route after the cache warms." }
        if reached { return "35+ rendered FPS on this run. Repeat the test in a busier scene." }
        if profile.pacing == 0 { return "Below target. The default engine can limit rendering to 30 FPS." }
        if let gpu, gpu >= 90 { return "High system GPU load. Try a lower render scale and retest." }
        return "Below 35 rendered FPS. Compare the same route after tuning."
    }
    // A bounded next-launch experiment. Never silently overwrite manual choices.
    func next(linked:Bool) -> Graphics? {
        var config = profile
        if profile.pacing == 30 { config.presentHz = 40 }
        else if profile.fg { config.generation = false; if !linked { config.presentHz = 40 } }
        else if generated || reached || hot || memory || shaderTime > 0 { return nil }
        else if !linked && profile.pacing == 0 { config.presentHz = 40 }
        else if config.extraDetail == true { config.extraDetail = nil }
        else if !linked && (gpu ?? 100) < 80 && config.lightWorld != true { config.lightWorld = true }
        else if config.preset >= 8 { config = Graphics(preset:7) }
        else if config.preset == 5 {
            config.preset = 4
            config.sharpness = 40
            config.generation = false
        } else if config.percent > 55 {
            // Estimate a GPU-bound starting point, then cap each change at 10 points.
            let candidate = Int((Double(config.percent)*sqrt(max(0,fps)/Benchmark.target)/5).rounded())*5
            config.scale = max(55,config.percent-10,min(config.percent-5,candidate))
        } else if config.output != .hd {
            config.output = config.output == .full ? .plus : .hd
        } else if config.base.temporal {
            config.preset = 1
            config.sharpness = nil
        } else { return nil }
        return config == profile ? nil : config
    }
}

extension Store {
    var supportsTiming:Bool {
        if isPreview { return true }
        guard game?.linked != true, !library.engine.isEmpty else { return false }
        return FileManager.default.fileExists(atPath:library.engine+"/.silvex-timing")
    }
    var timingRequired:Bool { needsPerformanceUpdate && library.graphics.pacing != 0 }
    var needsPerformanceUpdate:Bool { managed && !supportsTiming }
    var profileLabel:String {
        let config = library.graphics
        if config == profile(config.base) { return config.base.name }
        return config.custom ? "Custom" : config.base.name + " · saved"
    }
    func profile(_ preset:Preset) -> Graphics {
        if game?.supportsTuning == false { return Graphics(preset:preset.id) }
        var result = Graphics.refined(preset,linked:game?.linked == true)
        if !managed && !needsEngine && !supportsTiming { result.presentHz = nil }
        return result
    }
    func chooseProfile(_ preset:Preset) {
        guard !locked else { return }
        library.graphics = profile(preset)
    }
    var speedProfile:Graphics { profile(.find(6)) }
    var runs:[RunReport] { game?.results ?? [] }
    var suggestion:Graphics? {
        guard canTune, let result = runs.first, result.profile == library.graphics else { return nil }
        let next = result.next(linked:game?.linked == true)
        if next?.pacing == 40 && !managed && !supportsTiming { return nil }
        return next
    }
    func applyPerformance(_ config:Graphics) {
        guard !locked, canTune, config != library.graphics else { return }
        let old = library.graphics
        var next = library
        next.edit { $0.beforeOptimization = old }
        next.graphics = config
        library = next
        status = "Graphics saved for next launch"
    }
    func undoPerformance() {
        guard !locked, let old = game?.beforeOptimization else { return }
        var next = library
        next.graphics = old
        next.edit { $0.beforeOptimization = nil }
        library = next
        status = "Previous graphics restored"
    }
    func cancelMeasurement() {
        measuring = false
        benchmark.reset()
        testedGraphics = nil
    }
}
