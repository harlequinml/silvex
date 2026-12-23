// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

enum Output: Int, Codable, CaseIterable {
    case hd = 720, plus = 936, full = 1080
    var width: Int { rawValue * 16 / 9 }
    var dimensions: String { "\(width)x\(rawValue)" }
    var name: String { "\(rawValue)p" }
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
    var percent: Int { min(100, max(40, scale ?? base.scale)) }
    var sharpen: Int { min(100,max(0, sharpness ?? ([4,7].contains(base.id) ? 35 : base.id == 5 ? 25 : base.id == 6 ? 40 : base.id >= 8 ? 30 : 0))) }
    var render: String {
        let pixels = { (n: Int) in min(n / 16, Int((Double(n * percent) / 1600).rounded())) * 16 }
        return "\(pixels(output.width)) × \(pixels(output.rawValue))"
    }
    static var modern: Bool {
        if #available(macOS 26, *) { return true }
        return false
    }
    var fg: Bool { Self.modern && base.temporal && (generation ?? (base.id != 6)) }
    var custom: Bool { output != (base.full ? .full : .hd) || scale != nil || sharpness != nil || generation != nil || multiplier != nil || extraDetail == true || lightWorld == true || pacing != 0 || sharpScreen == false }
    static func auto(chip: String = Hardware.chip, memory: Int = Hardware.memory, modern: Bool = modern) -> Self {
        let id = Preset.recommend(chip:chip, memory:memory, modern:modern)
        return Graphics(preset:id)
    }
    var environment: [String:String] {
        var env = ["SILVEX_OUTPUT":output.dimensions, "SILVEX_SCALE":String(percent),
                   "SILVEX_FG":fg ? "1":"0"]
        if fg { env["SILVEX_FG_MULTIPLIER"] = String(frames) }
        if extraDetail == true { env["SILVEX_DETAIL"] = "1" }
        if sharpScreen == false { env["SILVEX_SCREEN_SCALE"] = "0" }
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
            if current == nil { defaultPreset = id; defaultGraphics = newValue; return }
            edit { $0.preset = id; $0.graphics = newValue }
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
            fresh.graphics = fresh.suggestedGraphics
            return fresh
        }
        let raw = try Data(contentsOf:url)
        let value = try JSONDecoder().decode(Library.self,from:raw)
        guard (value.format ?? 1) <= 2 else { throw Problem("Use a newer version of Silvex to open this library.") }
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
    // Automatic copies are local and capped. Never delete an old save without asking.
    static func automatic(_ game:Game, root:URL = Library.directory) throws -> URL {
        let fm = FileManager.default
        let dir = root.appendingPathComponent("Backups/Autosaves/" + game.id.uuidString, isDirectory:true)
        guard !game.saves.isEmpty, dir.resolvingSymlinksInPath().path == dir.path else {
            throw Problem("Check your save and backup folders in Setup.")
        }
        let source = URL(fileURLWithPath:game.saves).standardizedFileURL
        guard !dir.path.hasPrefix(source.path + "/"), dir.path != source.path else {
            throw Problem("Select a separate folder for your game saves.")
        }
        try fm.createDirectory(at:dir,withIntermediateDirectories:true,attributes:[.posixPermissions:0o700])
        let copies = try fm.contentsOfDirectory(atPath:dir.path).filter { $0.hasPrefix("Silvex ") }
        guard copies.count < 10 else { throw Problem("10 automatic backups saved. Move older copies from Backups or switch off automatic backup in Setup.") }
        return try backup(from:source,into:dir)
    }
}
