// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation
import Metal

enum Output: Int, Codable, CaseIterable {
    case hd = 720, plus = 936, full = 1080
    var width: Int { rawValue * 16 / 9 }
    var dimensions: String { "\(width)x\(rawValue)" }
    var name: String { "\(rawValue)p" }
}

/// How the frame between two rendered ones is made.
enum FrameMethod: String, Codable, CaseIterable {
    case flow, fast, motion, metalfx
    var name: String { ["Smart","Fast","Motion","MetalFX"][Self.allCases.firstIndex(of:self)!] }
    var detail: String {
        switch self {
        case .flow: return "Checks every movement against both frames. The cleanest picture"
        case .fast: return "Like Smart, with a quicker search. A little less exact on smoke and wires"
        case .motion: return "Moves the last frame along with the game. MetalFX takes over in hard spots"
        case .metalfx: return "Apple's own frame generation"
        }
    }
    /// Silvex's own methods need the GPU of an M5 or newer. Others always use MetalFX.
    static let own = MTLCreateSystemDefaultDevice()?.supportsFamily(.apple10) == true
}

struct Graphics: Codable, Equatable {
    var preset: Int
    var output: Output = .hd
    var scale: Int?
    var sharpness: Int?
    var generation: Bool?
    var extraDetail: Bool?
    var lightWorld: Bool?
    var presentHz: Int?
    // Frames shown for each rendered one while frame generation is on.
    var multiplier: Int?
    // MetalFX enlarges the finished picture to the screen's own pixels. On unless turned off.
    var sharpScreen: Bool?
    // 0 is the game's own Series S water, 2 its most detailed. Nil is 0.
    var water: Int?
    // The player's own numbers in percent of what the game itself would do. Nil follows the world detail.
    var viewDistance: Int?
    var traffic: Int?
    var crowds: Int?
    // Nil is Silvex's choice: Smart where the GPU has it.
    var method: FrameMethod?
    // Fixes for the picture. They cost frames, so they are off unless turned on.
    var steadyEdges: Bool?
    var smoothLight: Bool?
    var smoothGlass: Bool?
    // The game's own screen effects. On unless turned off.
    var screenBlur: Bool?
    var darkCorners: Bool?
    var heatHaze: Bool?
    // The game's own quality levels above Series S. Off unless turned on.
    var richPlants: Bool?
    var richLight: Bool?
    // The same picture and sound for less work. On unless turned off.
    var shortcuts: Bool?
    // The threads every frame waits for go ahead of the game's helpers. Nil goes by the Mac's fast cores.
    var threadOrder: Bool?
    var making: FrameMethod { method ?? .flow }
    var touched: Bool { method != nil || [steadyEdges,smoothLight,smoothGlass].contains(true) || [screenBlur,darkCorners,heatHaze].contains(false) || richPlants == true || richLight == true }
    static let rates = [20,24,30,40,60]
    // The most frames the game renders each second. 0 leaves it to the preset.
    var pacing: Int { presentHz.flatMap { Self.rates.contains($0) ? $0 : nil } ?? 0 }
    var frames: Int { fg ? min(4,max(2, multiplier ?? 2)) : 1 }
    var motion: String {
        guard pacing != 0 else { return frames == 1 ? "Only rendered frames" : "\(frames - 1) generated for each rendered frame" }
        return frames == 1 ? "Up to \(pacing) FPS" : "\(pacing) rendered, up to \(pacing * frames) FPS shown"
    }
    mutating func generate(_ count:Int) {
        generation = count > 1
        multiplier = count > 1 ? count : nil
    }
    var base: Preset { .find(preset) }
    var percent: Int { min(most, max(40, scale ?? base.scale)) }
    /// The game stops itself at the start when the picture it renders does not fit the memory it sets aside.
    /// Measured: about 1280 × 720 fits, and 1184 × 672 with Ultra water. The launcher holds the same limits.
    var most: Int {
        switch output {
        case .full: return waterLevel == 2 ? 62 : 66
        case .plus: return waterLevel == 2 ? 71 : 76
        case .hd: return waterLevel == 2 ? 92 : 100
        }
    }
    var sharpen: Int { min(100,max(0, sharpness ?? ([4,7,10].contains(base.id) ? 35 : base.id == 5 ? 25 : base.id == 6 ? 40 : base.id >= 8 ? 30 : 0))) }
    var render: String {
        let pixels = { (n: Int) in min(n / 16, Int((Double(n * percent) / 1600).rounded())) * 16 }
        return "\(pixels(output.width)) × \(pixels(output.rawValue))"
    }
    static var modern: Bool {
        if #available(macOS 26, *) { return true }
        return false
    }
    var fg: Bool { Self.modern && base.temporal && (generation ?? (base.id != 6 && base.id != 10)) }
    var waterLevel: Int { min(2, max(0, water ?? 0)) }
    /// View distance, traffic and crowds, as the launcher sets them.
    private var world: (Int,Int,Int) {
        if lightWorld == true { return (40,20,20) }
        if extraDetail == true { return (100,50,50) }
        switch base.id {
        case 1,2,3: return (50,50,50)
        case 6: return (50,25,25)
        case 7: return (50,35,35)
        case 9: return (100,50,50)
        case 10: return (40,20,20)
        default: return (70,50,50)
        }
    }
    var viewPercent: Int { min(150,max(20,viewDistance ?? world.0)) }
    var trafficPercent: Int { min(150,max(0,traffic ?? world.1)) }
    var crowdPercent: Int { min(150,max(0,crowds ?? world.2)) }
    /// The rate the launcher settles on when the frame rate is on Auto. Nil is the game's own 30.
    func resolvedRate(fanless: Bool = Hardware.fanless) -> Int? { pacing != 0 ? pacing : base.id == 10 ? 30 : fg && fanless ? 20 : nil }
    var custom: Bool { output != (base.full ? .full : .hd) || scale != nil || sharpness != nil || generation != nil || multiplier != nil || extraDetail == true || lightWorld == true || pacing != 0 || sharpScreen == false || water != nil || viewDistance != nil || traffic != nil || crowds != nil || shortcuts != nil || threadOrder != nil || touched }
    static func auto(chip: String = Hardware.chip, memory: Int = Hardware.memory, modern: Bool = modern) -> Self {
        let id = Preset.recommend(chip:chip, memory:memory, modern:modern)
        return Graphics(preset:id)
    }
    var environment: [String:String] {
        var env = ["SILVEX_OUTPUT":output.dimensions, "SILVEX_SCALE":String(percent),
                   "SILVEX_FG":fg ? "1":"0"]
        if fg { env["SILVEX_FG_MULTIPLIER"] = String(frames) }
        if fg, let method { env["SILVEX_FG_METHOD"] = method.rawValue }
        for (name,on) in [("STEADY_EDGES",steadyEdges),("SMOOTH_LIGHT",smoothLight),("SMOOTH_GLASS",smoothGlass)] where on == true {
            env["SILVEX_\(name)"] = "1"
        }
        for (name,on) in [("SCREEN_BLUR",screenBlur),("DARK_CORNERS",darkCorners),("HEAT_HAZE",heatHaze)] where on == false {
            env["SILVEX_\(name)"] = "0"
        }
        if richPlants == true { env["SILVEX_PLANTS"] = "1" }
        if richLight == true { env["SILVEX_LIGHTING"] = "1" }
        if shortcuts == false { env["SILVEX_SHORTCUTS"] = "0" }
        if let threadOrder { env["SILVEX_THREAD_ORDER"] = threadOrder ? "1":"0" }
        if extraDetail == true { env["SILVEX_DETAIL"] = "1" }
        if sharpScreen == false { env["SILVEX_SCREEN_SCALE"] = "0" }
        if water != nil { env["SILVEX_WATER"] = String(waterLevel) }
        if viewDistance != nil { env["SILVEX_DRAW"] = String(viewPercent) }
        if traffic != nil { env["SILVEX_TRAFFIC"] = String(trafficPercent) }
        if crowds != nil { env["SILVEX_CROWD"] = String(crowdPercent) }
        if base.temporal && sharpness != nil { env["SILVEX_SHARP"] = String(sharpen) }
        return env
    }
    var lighter: Self {
        var result = self
        if extraDetail == true { result.extraDetail = false }
        else if percent > 60 { result.scale = max(60,percent-10) }
        else if output != .hd { result.output = output == .full ? .plus : .hd }
        else if percent > 55 { result.scale = max(55,percent-5) }
        return result
    }
}

extension Graphics {
    init(preset: Int) { self.init(preset:preset, output:Preset.find(preset).full ? .full : .hd) }
}

struct InputSettings: Codable {
    static let keyboard = "WASDFGHQEUOVRCPIJKLBXY"
    static let pad = "ABXYLR"
    var keys = keyboard
    var buttons = pad
    var enabled = true
    var unified = false
    var rumble = false
    var zone = 15
    var gain = 100
    var sound = false // Kept to read 2.x libraries. The launcher always prioritizes audio.
    static func validated(_ value:String, _ alphabet:String) -> String {
        value.utf8.count == alphabet.utf8.count && value.utf8.sorted() == alphabet.utf8.sorted() ? value : alphabet
    }
    static func swapping(_ mapping:String, in alphabet:String, index:Int, key:Character) -> String {
        var order = Array(validated(mapping, alphabet))
        if order.indices.contains(index), let other = order.firstIndex(of:key) { order.swapAt(index,other) }
        return String(order)
    }
    var environment: [String:String] {
        [
            "WINMAC_HOST_PADS":enabled ? "1":"0", "WINMAC_PAD_REARM":"1",
            "WINMAC_ONE_PAD":unified && enabled ? "1":"0", "WINMAC_PAD_RUMBLE":rumble && enabled ? "1":"0",
            "WINMAC_STICK_DEADZONE":String(Double(min(40,max(0,zone)))/100),
            "SILVEX_STICK":String(Double(min(200,max(50,gain)))/100),
            "SILVEX_KEYS":Self.validated(keys,Self.keyboard), "SILVEX_BUTTONS":Self.validated(buttons,Self.pad)
        ]
    }
}

extension Library {
    // 1.x stores a preset index. Keep it authoritative and retain its original 720p
    // defaults until the user actually chooses a new profile.
    var graphics: Graphics {
        get {
            if current == nil, let defaultGraphics, defaultGraphics.preset == preset.id { return defaultGraphics }
            if let saved = current?.graphics, saved.preset == preset.id { return saved }
            return Graphics(preset:preset.id)
        }
        set {
            let id = newValue.base.id
            // Choosing anything by hand ends the automatic choice.
            if current == nil { defaultPreset = id; defaultGraphics = newValue; defaultAutomatic = nil; return }
            edit { $0.preset = id; $0.graphics = newValue; $0.automatic = nil }
        }
    }
    var input: InputSettings {
        get { options.input ?? InputSettings() }
        set { options.input = newValue }
    }
    // Create exactly one private, byte-for-byte snapshot before the UI can write
    // the first v2 preference. Never overwrite corrupt or future-version data.
    static func openForUpgrade(at url:URL = file) throws -> Library {
        let fm = FileManager.default
        guard fm.fileExists(atPath:url.path) else {
            var fresh = Library()
            fresh.automatic = true
            return fresh
        }
        let raw = try Data(contentsOf:url)
        var value = try JSONDecoder().decode(Library.self,from:raw)
        guard (value.format ?? 1) <= 2 else { throw Problem("Use a newer version of Silvex to open this library.") }
        value.refreshAutomatic()
        if value.format == nil {
            let dest = url.deletingLastPathComponent().appendingPathComponent("Library.before-2.0.json")
            if !fm.fileExists(atPath:dest.path) {
                try raw.write(to:dest,options:.withoutOverwriting)
                try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:dest.path)
            }
        }
        return value
    }
    mutating func relocate(_ selection:URL) throws {
        guard let game = current, !game.linked else { throw Problem("Linked games use their own location.") }
        let url = try GameFile.choose(selection).url
        guard url.lastPathComponent.caseInsensitiveCompare(URL(fileURLWithPath:game.path).lastPathComponent) == .orderedSame,
              !games.contains(where:{ $0.id != game.id && $0.path == url.path }) else {
            throw Problem("Select the same game executable at its new location.")
        }
        edit { $0.path = url.path }
    }
}

extension Library {
    /// Silvex picks the graphics for this Mac, and again if the library moves to another one.
    var automatic: Bool {
        get { (current == nil ? defaultAutomatic : current?.automatic) == true }
        set {
            graphics = newValue ? suggestedGraphics : graphics
            guard newValue else { return }
            if current == nil { defaultAutomatic = true } else { edit { $0.automatic = true } }
        }
    }
    mutating func refreshAutomatic() {
        if defaultAutomatic == true {
            let choice = Graphics.auto()
            defaultPreset = choice.preset
            defaultGraphics = Graphics.refined(choice.base)
        }
        let chosen = selected
        for id in games.filter({ $0.automatic == true }).map(\.id) {
            selected = id
            automatic = true
        }
        selected = chosen
    }
    var suggestedGraphics: Graphics {
        let choice = Graphics.auto()
        guard current?.supportsTuning != false else { return Graphics(preset:choice.preset) }
        if choice.base.full { return Graphics.refined(choice.base, linked:current?.linked == true) }
        var config = Graphics.refined(choice.base, linked:current?.linked == true)
        if !engine.isEmpty && URL(fileURLWithPath:engine).standardizedFileURL.path != Installer.root.standardizedFileURL.path &&
            !FileManager.default.fileExists(atPath:engine+"/.silvex-timing") {
            config.presentHz = nil
        }
        return config
    }
    mutating func beginProfile() {
        let active = graphics
        edit { $0.pendingProfile = active }
    }
    mutating func endProfile(success:Bool) {
        edit {
            if success { $0.previous = $0.pendingProfile }
            $0.pendingProfile = nil
        }
    }
}

extension SaveCopy {
    /// Automatic copies are local. The newest ten stay, and older ones go to the Trash, where they can be put back.
    static let kept = 10
    /// Only a copy that still has the name Silvex gave it. One the player renamed is theirs to keep.
    static func isAutomatic(_ name:String) -> Bool {
        name.range(of:"^Silvex [0-9]{4}-[0-9]{2}-[0-9]{2}T[0-9]{2}-[0-9]{2}-[0-9]{2}Z [0-9A-F]{5}$",options:.regularExpression) != nil
    }
    /// Nil when there is nothing to copy yet: a new game starts without saves.
    static func automatic(_ game:Game, source saves:URL? = nil, root:URL = Library.directory,
                          discard:(URL) throws -> Void = { try FileManager.default.trashItem(at:$0,resultingItemURL:nil) }) throws -> URL? {
        let fm = FileManager.default
        let dir = root.appendingPathComponent("Backups/Autosaves/" + game.id.uuidString, isDirectory:true)
        guard saves != nil || !game.saves.isEmpty, dir.resolvingSymlinksInPath().path == dir.path else {
            throw Problem("Check your save and backup folders in Setup.")
        }
        let source = (saves ?? URL(fileURLWithPath:game.saves)).standardizedFileURL
        guard fm.fileExists(atPath:source.path) else { return nil }
        guard !dir.path.hasPrefix(source.path + "/"), dir.path != source.path else {
            throw Problem("Select a separate folder for your game saves.")
        }
        try fm.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let made: URL
        do { made = try backup(from:source,into:dir) } catch is NothingToBackUp { return nil }
        // The new copy is complete by now. The names start with the date, so they sort by age.
        let copies = try fm.contentsOfDirectory(atPath:dir.path).filter(isAutomatic).sorted()
        for name in copies.dropLast(kept) where name != made.lastPathComponent {
            try? discard(dir.appendingPathComponent(name,isDirectory:true))
        }
        return made
    }
}
