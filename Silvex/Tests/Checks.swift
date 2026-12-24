// SPDX-License-Identifier: GPL-3.0-or-later
import Foundation

@main struct Checks {
    static func reject(_ work: () throws -> Void) {
        do { try work(); fatalError("Invalid input was accepted") } catch { }
    }
    @MainActor static func main() throws {
        let fm = FileManager.default
        let base = URL(fileURLWithPath:CommandLine.arguments[1]).resolvingSymlinksInPath()
        try installTests(base)
        try recoveryTests(base)
        try stopTests(base)
        try progressTests(base)
        try performanceTests(base)
        let files = base.appendingPathComponent("Two Words")
        let backend = base.appendingPathComponent("engine")
        var managedLibrary = Library()
        managedLibrary.engine = Installer.root.path
        precondition(managedLibrary.waitsForQueue)
        managedLibrary.waitForShaders = false
        precondition(!managedLibrary.waitsForQueue)
        let cacheFixture = base.appendingPathComponent("Managed cache test")
        let bridge = cacheFixture.appendingPathComponent("target/metal/x86_64-unix/winmac_metal.so")
        try fm.createDirectory(at:bridge.deletingLastPathComponent(),withIntermediateDirectories:true)
        try Data().write(to:cacheFixture.appendingPathComponent(".silvex-studio"))
        precondition(!Installer.hasMetalUpdate(at:cacheFixture))
        try Data().write(to:cacheFixture.appendingPathComponent(".silvex-metal-ir"))
        precondition(!Installer.hasMetalUpdate(at:cacheFixture))
        try Data("cacheFixture".utf8).write(to:bridge)
        precondition(Installer.hasMetalUpdate(at:cacheFixture))
        print("PASS · managed Metal upgrade detection")
        let script = base.appendingPathComponent("outputs/Play Silvex.command")
        try fm.createDirectory(at:script.deletingLastPathComponent(),withIntermediateDirectories:true)
        let exe = files.appendingPathComponent("Test $(whoami) & copy.exe")
        let settings = base.appendingPathComponent("Library.json")
        let runner = backend.appendingPathComponent("tools/macos/repro-native.sh")
        try fm.createDirectory(at:files,withIntermediateDirectories:true)
        try fm.createDirectory(at:runner.deletingLastPathComponent(),withIntermediateDirectories:true)
        try Data().write(to:exe)
        reject { _ = try GameFile.choose(exe) }
        var header = Data(repeating:0,count:512)
        header[0]=77; header[1]=90; header[60]=128
        header[128]=80; header[129]=69; header[132]=100; header[133]=134
        header[150]=2; header[152]=11; header[153]=2
        try header.write(to:exe)
        reject { _ = try GameFile.choose(files) }
        header[211] = 8  // The in-memory image spans 128 MiB.
        try header.write(to:exe)
        let picked = try GameFile.choose(files)
        precondition(picked.url == exe)
        let alternateFile = files.appendingPathComponent("alternateFile.exe")
        var dll = header
        dll[151] = 32
        try dll.write(to:alternateFile)
        // A wrong program is never taken, but the one game beside it is found.
        reject { _ = try GameFile.inspect(alternateFile) }
        for pick in [files,alternateFile] { let found = try GameFile.choose(pick); precondition(found.url == exe) }
        dll[132] = 76; dll[151] = 0
        try dll.write(to:alternateFile)
        reject { _ = try GameFile.inspect(alternateFile) }
        let beside = try GameFile.choose(alternateFile)
        precondition(beside.url == exe)
        try fm.removeItem(at:alternateFile)
        // The launcher and the game in folders of their own.
        let pack = base.appendingPathComponent("Pack/One")
        for name in ["Launcher","Game","Game 2"] { try fm.createDirectory(at:pack.appendingPathComponent(name),withIntermediateDirectories:true) }
        let starter = pack.appendingPathComponent("Launcher/start.exe"), main = pack.appendingPathComponent("Game/main.exe")
        var small = header; small[211] = 0; small[210] = 0xE5
        try small.write(to:starter)
        reject { _ = try GameFile.choose(starter) }
        reject { _ = try GameFile.choose(pack) }
        try header.write(to:main)
        for pick in [starter,starter.deletingLastPathComponent(),pack,main] { let found = try GameFile.choose(pick); precondition(found.url == main) }
        // Two games: the player decides.
        try header.write(to:pack.appendingPathComponent("Game 2/main.exe"))
        reject { _ = try GameFile.choose(pack) }
        reject { _ = try GameFile.choose(starter) }
        let title = files.appendingPathComponent("Title.exe")
        let archive = files.appendingPathComponent("appdata0.rpf")
        try header.write(to:title)
        _ = try GameFile.inspect(title)
        let second = files.appendingPathComponent("other.rpf")
        try Data("9FPR".utf8).write(to:second)
        reject { _ = try GameFile.inspect(title) }
        try Data("test".utf8).write(to:archive)
        reject { _ = try GameFile.inspect(title) }
        try Data("9FPR".utf8).write(to:archive)
        _ = try GameFile.inspect(title)
        try fm.removeItem(at:title)
        try fm.removeItem(at:archive)
        try fm.removeItem(at:second)
        precondition(Preset.recommend(chip:"Apple M3 Pro",memory:36,modern:true) == 8)
        precondition(Preset.recommend(chip:"Apple M4",memory:16,modern:true) == 7)
        precondition(Preset.recommend(chip:"Apple M5",memory:16,modern:false) == 1)
        precondition(Preset.recommend(chip:"Apple M2",memory:16,modern:true) == 3)
        precondition(Preset.recommend(chip:"Apple M1",memory:8,modern:true) == 1)
        precondition(Installer.stage("SX_STEP Verifying WinMac source") == "Verifying WinMac source")
        let dmg = base.appendingPathComponent("Apple Toolkit.dmg")
        try Data().write(to:base.appendingPathComponent("install.zsh"))
        let install = try Installer.job(toolkit:dmg,bundle:base)
        precondition(install.arguments.isEmpty && install.environment == ["GPTK_DMG":dmg.path])
        print("PASS · folder selection, PE headers, Auto, installer isolation")
        try Data().write(to:backend.appendingPathComponent(".winmac-root"))
        try Data().write(to:runner)
        try fm.setAttributes([.posixPermissions:0o700],ofItemAtPath:runner.path)
        // Emit a split FPS line via a harmless stand-in. It never executes the .exe.
        let stub = """
        [[ "$#" == 2 && ( "$1" == [1-9] || "$1" == 10 ) && -f "$2" ]] || exit 99
        [[ "$WINMAC_MOUSE_SENS" == 1.5 && "$WINMAC_METAL_FPS_OVERLAY" == 0 ]] || exit 98
        printf 'line one\nFPS_SAM'
        printf 'PLE t=55.0 duration=5 real=80 generated=60 queue=6 built=14\n'
        """
        try Data(stub.utf8).write(to:script)
        var lib = Library()
        lib.choose(5)
        try lib.add(files)
        try lib.add(exe)
        precondition(lib.games.count == 1 && lib.preset.id == 5)
        reject { _ = try Job.make(lib,check:false,bundle:base) }
        reject { try lib.add(script) }
        lib.engine = backend.path
        lib.options.sensitivity=1.5
        lib.options.hud=false
        try lib.save(to:settings)
        let old = try Library.load(from:settings)
        precondition(old.options.fullscreen == nil)
        lib.options.fullscreen=true
        try lib.save(to:settings)
        lib = try Library.load(from:settings)
        let kit = base.appendingPathComponent("resources")
        try fm.createDirectory(at:kit,withIntermediateDirectories:false)
        try fm.copyItem(at:script,to:kit.appendingPathComponent("Play Silvex.command"))
        for preset in Preset.all {
            lib.choose(preset.id)
            let job = try Job.make(lib,check:false,bundle:kit)
            precondition(job.arguments == [String(preset.id),exe.path])
            precondition(job.environment["SILVEX_FULLSCREEN"] == "1")
            precondition(job.environment["WINMAC_ROOT"] == backend.path)
            var measured: Sample?
            var queued: ShaderTick?
            try Session.run(job,queue:{ queued=$0 }) { measured=$0 }
            precondition(queued == ShaderTick(time:55,left:6,built:14))
            precondition(job.environment["SILVEX_SHADER_STATUS"] == "1")
            precondition(job.environment["WINMAC_METAL_CACHE"] == lib.cacheRoot?.path)
            precondition(measured?.real == 16 && measured?.total == 28)
        }
        let player = kit.appendingPathComponent("Play Silvex.command"), working = try Data(contentsOf:player)
        func ends(_ body:String) throws -> String {
            try Data(("cat <<'LOG'\n" + body + "\nLOG\nexit 1\n").utf8).write(to:player)
            defer { try? working.write(to:player) }
            do { try Session.run(try Job.make(lib,check:false,bundle:kit)) { _ in }; return "" } catch { return error.localizedDescription }
        }
        let logged = "\u{1B}[2m2026-12-23T22:15:18.948397Z\u{1B}[0m \u{1B}[32m INFO\u{1B}[0m HTTP connection blocked"
        let stopped = try ends("WinMac: unhandled exception 0x80000003 at game\n" + logged), refused = try ends("Choose the main .exe.\n" + logged)
        precondition(stopped.hasPrefix("The game stopped unexpectedly"))
        precondition(refused == "Choose the main .exe.")
        let check = try Job.make(lib,check:true,bundle:kit)
        precondition(check.arguments == ["--check-runtime"])
        try Data().write(to:exe)
        reject { _ = try Job.make(lib,check:true,bundle:kit) }
        reject { _ = try Job.make(lib,check:false,bundle:kit) }
        try header.write(to:exe)
        let pinned = try Job.digest(script)
        lib.games.append(Game(name:"Linked",path:script.path,linkedHash:pinned))
        lib.selected=lib.games.last!.id
        lib.waitForShaders = true
        for n in 1...10 {
            lib.choose(n)
            let job = try Job.make(lib,check:false,bundle:kit)
            precondition(job.arguments == ["--silvex",String(n < 6 ? n : [3,4,5,5,3][n-6])])
            precondition(job.environment["SILVEX_FULLSCREEN"] == nil)
            precondition(job.environment["WINMAC_METAL_FPS_OVERLAY"] == "1")
            precondition(job.environment["WINMAC_METAL_CACHE"] == nil)
        }
        lib.waitForShaders = false
        let noPanel = try Job.make(lib,check:false,bundle:kit)
        precondition(noPanel.environment["WINMAC_METAL_FPS_OVERLAY"] == "0")
        let safety = Store(preview:true)
        safety.library = lib
        precondition(safety.needsPlayPrompt(safety.game!))
        let fps = base.appendingPathComponent("work/fps")
        try fm.createDirectory(at:fps,withIntermediateDirectories:true)
        let guardFile = fps.appendingPathComponent("bench.sb")
        try Data("local".utf8).write(to:fps.appendingPathComponent("start.py"))
        try Data("profile".utf8).write(to:guardFile)
        safety.setAskBeforePlay(false)
        try safety.library.save(to:settings)
        let reopened = Store(preview:true)
        reopened.library = try Library.load(from:settings)
        precondition(!reopened.needsPlayPrompt(reopened.game!))
        var other = reopened.game!
        other.id = UUID()
        precondition(reopened.needsPlayPrompt(other))
        precondition(reopened.needsPlayPrompt(lib.games[0]))
        try Data("changed".utf8).write(to:guardFile)
        precondition(reopened.needsPlayPrompt(reopened.game!))
        try Data("profile".utf8).write(to:guardFile)
        reopened.setAskBeforePlay(true)
        precondition(reopened.needsPlayPrompt(reopened.game!))
        print("PASS · Play preference survives reopening and is scoped to one linked setup")
        try Data("Changed".utf8).write(to:script)
        reject { _ = try Job.make(lib,check:true,bundle:kit) }
        lib.removeCurrent()
        precondition(lib.games.count == 1 && lib.current?.path == exe.path && lib.preset.id == 10)
        lib.removeCurrent()
        precondition(lib.current == nil && fm.fileExists(atPath:exe.path))
        precondition(Sample.read("FPS_SAMPLE duration=0 real=1 generated=0") == nil)
        let saves = base.appendingPathComponent("Saves")
        let save = saves.appendingPathComponent("slot 01/example.sav")
        try fm.createDirectory(at:save.deletingLastPathComponent(),withIntermediateDirectories:true)
        try Data("fixture".utf8).write(to:save)
        let folder = try SaveCopy.backup(from:saves,into:base)
        precondition(fm.contentsEqual(atPath:save.path,andPath:folder.appendingPathComponent("slot 01/example.sav").path))
        reject { _ = try SaveCopy.backup(from:saves,into:saves) }
        try fm.createSymbolicLink(at:saves.appendingPathComponent("link"),withDestinationURL:exe)
        reject { _ = try SaveCopy.backup(from:saves,into:base) }
        // Exercise the bridge-only format, linked HUD samples and a warm empty queue.
        precondition(ShaderTick.read("SHADER_SAMPLE t=nan queue=2 built=3") == nil)
        precondition(ShaderTick.read("SHADER_SAMPLE t=1.0 queue=-1 built=3") == nil)
        precondition(ShaderTick.read("FPS_SAMPLE duration=5 real=10 generated=0") == nil)
        var stats = ShaderQueue()
        stats.receive(ShaderTick.read("SHADER_SAMPLE t=1 queue=120 built=30")!)
        precondition(stats.eta == nil && stats.percent == "20%")
        stats.receive(ShaderTick.read("FPS_SAMPLE t=6 queue=100 built=50 real=10 generated=0")!)
        precondition(stats.eta == 25 && !stats.settled)
        stats.receive(ShaderTick(time:11,left:0,built:150))
        precondition(!stats.settled)
        stats.receive(ShaderTick(time:12,left:4,built:150))
        precondition(!stats.settled && stats.eta == nil)
        stats.receive(ShaderTick(time:14,left:0,built:154))
        stats.receive(ShaderTick(time:19,left:0,built:154))
        precondition(stats.settled && stats.fraction == 1)
        stats.receive(ShaderTick(time:22,left:8,built:155))
        precondition(!stats.settled && stats.eta == nil)
        stats.receive(ShaderTick(time:34,left:0,built:155))
        stats.receive(ShaderTick(time:54,left:0,built:155))
        precondition(!stats.settled)
        let store = Store(preview:true)
        store.library.waitForShaders = true
        store.beginTracking()
        precondition(store.waiting)
        store.receive(ShaderTick(time:2,left:0,built:0))
        store.receive(ShaderTick(time:7,left:0,built:0))
        precondition(store.waiting)
        store.receive(ShaderTick(time:12,left:0,built:0))
        precondition(!store.waiting && store.shaders.settled)
        store.receive(ShaderTick(time:17,left:9,built:0))
        precondition(!store.waiting && !store.shaders.settled)
        store.endTracking()
        precondition(store.shaders.latest == nil)
        store.library.waitForShaders = false
        store.beginTracking()
        precondition(!store.waiting)
        // Nobody can see the window while the game covers it, so only the game's own readings go on.
        store.ram = nil
        store.unseen = true
        store.refresh()
        precondition(store.resting && store.ram == nil)
        store.receive(ShaderTick(time:3,left:4,built:1))
        precondition(store.shaders.latest?.left == 4)
        store.unseen = false
        precondition(!store.resting && store.ram != nil)
        store.unseen = true
        store.endTracking()
        precondition(!store.resting)
        // Progress of every shader made ahead of play, as the engine prints it.
        let translating = Preparation.read("/Games/A: B/shaders.rpf: 120 of 26503 containers (0%), 1 s; all files so far: 25 cached, 95 translated, 0 refused")
        precondition(translating == Preparation(done:120,total:26503,building:false))
        let building = Preparation.read("/Games/shaders.rpf: 14071 of 28142 pipelines to make (50%), 24 s; 14070 Metal states resolved")
        precondition(building?.building == true && building?.percent == "50%" && building?.fraction == 0.5)
        for line in ["","shaders.rpf: 0 of 0 pipelines to make (0%)","Metal pipelines: 28141 of 28164 resolved, 23 skipped","SHADER_SAMPLE t=1 queue=2 built=3"] { precondition(Preparation.read(line) == nil) }
        let metal = base.appendingPathComponent("Test cache")
        let family = metal.appendingPathComponent("metal-cache-v1-f1010")
        let ir = family.appendingPathComponent("ir")
        let newer = metal.appendingPathComponent("metal-cache-m4-v2-f1010-c0123456789abcdef-hd")
        try fm.createDirectory(at:newer,withIntermediateDirectories:true)
        try Data("more".utf8).write(to:newer.appendingPathComponent("pipelines-m-01.metallib"))
        try Data("ignore".utf8).write(to:newer.appendingPathComponent("temporal-scaler.key"))
        let recognised = try ShaderCache.measure(metal)
        precondition(recognised.files == 1 && recognised.bytes == 4)
        try fm.removeItem(at:newer)
        try fm.createDirectory(at:ir,withIntermediateDirectories:true)
        let file = ir.appendingPathComponent(String(repeating:"a",count:64)+".ir")
        try Data("shader".utf8).write(to:file)
        try Data("pipeline".utf8).write(to:family.appendingPathComponent("pipelines.metallib"))
        try Data("ignore".utf8).write(to:ir.appendingPathComponent("unrelated.exe"))
        try Data("ignore".utf8).write(to:metal.appendingPathComponent("slot.sav"))
        let original = try ShaderCache.measure(metal)
        precondition(original.files == 2 && original.bytes == 14)
        let saved = try ShaderCache.backup(metal,into:base)
        let copied = try ShaderCache.measure(saved)
        precondition(original == copied && !fm.fileExists(atPath:saved.appendingPathComponent("slot.sav").path))
        precondition(!fm.fileExists(atPath:saved.appendingPathComponent("metal-cache-v1-f1010/ir/unrelated.exe").path))
        reject { _ = try ShaderCache.backup(metal,into:ir) }
        let evil = ir.appendingPathComponent(String(repeating:"b",count:64)+".ir")
        try fm.createSymbolicLink(at:evil,withDestinationURL:exe)
        reject { _ = try ShaderCache.backup(metal,into:base) }
        print("PASS · shader queue, warm start, ETA, stale/reset conditions, wait panel lifecycle, selective cache copy")
        print("PASS · Library, 4 presets plus legacy compatibility, 2 launch routes, linked integrity, settings, FPS parsing, safe save copy")
        // A frozen 1.2 fixture exercises absent keys, a disconnected external
        // drive and a game-specific preset. No access to the real home directory.
        let v1 = base.appendingPathComponent("OldLibrary.json")
        let v1ID = "00112233-4455-6677-8899-AABBCCDDEEFF"
        let fixture = Data("""
        {"games":[{"id":"\(v1ID)","name":"Original","preset":3,"path":"/Volumes/Absent/\(exe.lastPathComponent)","saves":"/Volumes/Absent/Slots"}],"selected":"\(v1ID)","engine":"/Original/Engine","defaultPreset":4,"options":{"sensitivity":1.75,"mouse":true,"smoothing":false,"hud":true,"fullscreen":true},"waitForShaders":true}
        """.utf8)
        try fixture.write(to:v1)
        var migrated = try Library.openForUpgrade(at:v1)
        let snapshot = base.appendingPathComponent("Library.before-2.0.json")
        let originalBytes = try Data(contentsOf:v1)
        precondition(originalBytes == fixture)
        precondition(migrated.graphics == Graphics(preset:3) && migrated.options.fullscreen == true)
        precondition(migrated.current?.id == UUID(uuidString:v1ID) && migrated.options.sensitivity == 1.75)
        try migrated.relocate(exe)
        precondition(migrated.current?.saves == "/Volumes/Absent/Slots" && migrated.current?.path == exe.path)
        precondition(migrated.engine == "/Original/Engine" && migrated.waitsForQueue)
        migrated.beginProfile()
        migrated.endProfile(success:true)
        migrated.graphics = Graphics(preset:5,output:.full,scale:75,sharpness:45,generation:false,extraDetail:true)
        migrated.input.zone = 20
        migrated.input.buttons = InputSettings.swapping("ABXYLR",in:InputSettings.pad,index:0,key:"B")
        migrated.input.keys = InputSettings.swapping(InputSettings.keyboard,in:InputSettings.keyboard,index:0,key:"S")
        migrated.input.gain = 150
        migrated.input.sound = true
        migrated.beginProfile()
        try migrated.save(to:v1)
        migrated = try Library.openForUpgrade(at:v1)
        let archived = try Data(contentsOf:snapshot)
        precondition(archived == fixture && migrated.format == 2)
        precondition(migrated.current?.pendingProfile == migrated.graphics && migrated.current?.previous == Graphics(preset:3))
        migrated.endProfile(success:false)
        precondition(migrated.current?.previous == Graphics(preset:3) && migrated.current?.pendingProfile == nil)
        let keep = migrated.current!.id
        migrated.engine = backend.path
        let custom = try Job.make(migrated,check:false,bundle:kit).environment
        precondition(custom["SILVEX_FG"] == "0" && custom["SILVEX_OUTPUT"] == "1920x1080")
        precondition(custom["SILVEX_KEYS"]?.hasPrefix("SAWD") == true && custom["SILVEX_BUTTONS"] == "BAXYLR")
        precondition(custom["SILVEX_STICK"] == "1.5" && custom["WINMAC_STICK_DEADZONE"] == "0.2")
        precondition(custom["SILVEX_SHARP"] == "45" && custom["SILVEX_SCALE"] == "66")
        precondition(custom["WINMAC_AUDIO_RT"] == nil && custom["SILVEX_DETAIL"] == "1")
        var soft = Graphics(preset:7)
        precondition(soft.environment["SILVEX_SCREEN_SCALE"] == nil && !soft.custom)
        soft.sharpScreen = false
        precondition(soft.environment["SILVEX_SCREEN_SCALE"] == "0" && soft.custom)
        precondition(!Installer.hasAudioUpdate(at:backend))
        try Data().write(to:backend.appendingPathComponent(".silvex-audio"))
        precondition(Installer.hasAudioUpdate(at:backend) && Installer.stage("SX_STEP Adding smooth audio support") != nil)
        precondition(!Installer.hasSmoothUpdate(at:backend))
        try Data().write(to:backend.appendingPathComponent(".silvex-smooth"))
        precondition(Installer.hasSmoothUpdate(at:backend) && Installer.stage("SX_STEP Adding 60 Hz frame generation") != nil)
        precondition(!Installer.hasSteadyUpdate(at:backend) && Installer.stage("SX_STEP Updating the engine source") != nil)
        try Data().write(to:backend.appendingPathComponent(".silvex-steady"))
        precondition(Installer.hasSteadyUpdate(at:backend))
        migrated.games.append(Game(name:"Other",path:"other.exe",preset:1))
        migrated.selected = migrated.games.last!.id
        precondition(migrated.graphics.output == .hd)
        migrated.selected = keep
        precondition(migrated.graphics.output == .full)
        migrated.choose(1)
        precondition(!migrated.graphics.custom && !migrated.graphics.fg)
        let corrupt = Data("{bad json}".utf8)
        try corrupt.write(to:v1)
        reject { _ = try Library.openForUpgrade(at:v1) }
        let after = try Data(contentsOf:v1)
        precondition(after == corrupt)
        print("PASS · 1.2 migration, backup, offline paths, relocation, recovery and per-game graphics")
        precondition(Graphics.auto(chip:"Apple M5",memory:16,modern:true) == Graphics(preset:7))
        precondition(Graphics.auto(chip:"Apple M5 Pro",memory:24,modern:true) == Graphics(preset:8))
        precondition(Graphics(preset:7).output == .full && Graphics(preset:7).fg && Graphics(preset:7).render == "864 × 480")
        var paced = Graphics(preset:7)
        precondition(paced.frames == 2 && paced.pacing == 0 && paced.environment["SILVEX_FG_MULTIPLIER"] == "2")
        paced.generate(3); paced.presentHz = 20
        precondition(paced.fg && paced.custom && paced.frames == 3 && paced.motion.contains("60 FPS") && paced.environment["SILVEX_FG_MULTIPLIER"] == "3")
        paced = try JSONDecoder().decode(Graphics.self,from:JSONEncoder().encode(paced))
        precondition(paced.frames == 3 && paced.pacing == 20)
        paced.multiplier = 9; paced.presentHz = 35
        precondition(paced.frames == 4 && paced.pacing == 0)
        paced.generate(1)
        precondition(!paced.fg && paced.frames == 1 && paced.environment["SILVEX_FG"] == "0" && paced.environment["SILVEX_FG_MULTIPLIER"] == nil)
        precondition(!Graphics(preset:7).custom && !Graphics(preset:6).fg && Graphics.refined(.find(6)).pacing == 40)
        precondition(Graphics(preset:4).output == .hd && !Graphics(preset:4).custom)
        precondition(Graphics.auto(chip:"Apple M5 Max",memory:36,modern:true).output == .full)
        precondition(Graphics.auto(chip:"Apple M3 Max",memory:36,modern:false).output == .hd)
        precondition(Graphics(preset:4,scale:999).percent == 100)
        precondition(InputSettings.validated("AAAYLR",InputSettings.pad) == "ABXYLR")
        var measure = Benchmark()
        for n in 0...6 {
            measure.record(Sample(real:15,total:30,duration:5,time:Double(n)*5),settled:true,constrained:false)
        }
        precondition(measure.seconds == 30)
        measure.record(Sample(real:20,total:40,duration:5,time:35),settled:false,constrained:false)
        precondition(measure.seconds == 0)
        for n in 0...12 {
            measure.record(Sample(real:15,total:30,duration:5,time:40+Double(n)*5),settled:true,constrained:false)
        }
        precondition(measure.complete && measure.adviseLower && measure.rendered == 15 && measure.displayed == 30)
        precondition(Graphics(preset:4).lighter.percent == 70)
        var autosave = Game(name:"Example",path:exe.path,saves:saves.path)
        try fm.removeItem(at:saves.appendingPathComponent("link"))
        let copy = try SaveCopy.automatic(autosave,root:base)!
        precondition(fm.contentsEqual(atPath:save.path,andPath:copy.appendingPathComponent("slot 01/example.sav").path))
        autosave.saves = base.path
        reject { _ = try SaveCopy.automatic(autosave,root:base) }
        // A game without saves, or with a folder that is gone, still plays.
        let none = base.appendingPathComponent("No saves yet")
        autosave.saves = none.path
        precondition(try! SaveCopy.automatic(autosave,root:base) == nil)
        try fm.createDirectory(at:none.appendingPathComponent("7952987A/temp"),withIntermediateDirectories:true)
        precondition(try! SaveCopy.automatic(autosave,root:base) == nil)
        precondition(try! SaveCopy.automatic(Game(name:"New",path:exe.path),source:none,root:base) == nil)
        do { _ = try SaveCopy.backup(from:none,into:base); preconditionFailure() } catch { precondition(error is NothingToBackUp) }
        let kept = try SaveCopy.automatic(Game(name:"New",path:exe.path),source:saves,root:base)!
        precondition(fm.contentsEqual(atPath:save.path,andPath:kept.appendingPathComponent("slot 01/example.sav").path))
        print("PASS · performance suggestions, measured FPS, shader resets, mapping, automatic backups, playing without saves")
        // Automatic stays until the player changes something, and comes back when asked.
        var auto = Library(games:[Game(name:"A",path:exe.path),Game(name:"B",path:exe.path)])
        auto.selected = auto.games[1].id
        precondition(!auto.automatic)
        auto.automatic = true
        precondition(auto.automatic && auto.graphics == auto.suggestedGraphics && auto.games[0].automatic == nil)
        auto.graphics.water = 2
        precondition(!auto.automatic && auto.graphics.environment["SILVEX_WATER"] == "2" && auto.graphics.custom)
        auto.automatic = true
        precondition(auto.graphics.water == nil && auto.graphics.environment["SILVEX_WATER"] == nil)
        auto.games[1].graphics = Graphics(preset:9)
        auto.games[1].automatic = true
        auto.selected = auto.games[0].id
        auto.refreshAutomatic()
        precondition(auto.selected == auto.games[0].id && auto.games[1].graphics?.preset == Graphics.auto().preset && auto.games[0].automatic == nil)
        let again = try JSONDecoder().decode(Library.self,from:JSONEncoder().encode(auto))
        precondition(again.games[1].automatic == true)
        var world = Graphics(preset:7)
        precondition(world.viewPercent == 50 && world.trafficPercent == 35 && world.waterLevel == 0 && Graphics(preset:8).waterLevel == 0 && Graphics(preset:9).waterLevel == 0)
        // No choice may ask for a picture the game cannot start with.
        for output in Output.allCases { for level in 0...2 {
            var big = Graphics(preset:9,output:output,scale:100); big.water = level
            let pixels = Double(big.percent)/100*Double(output.width) * Double(big.percent)/100*Double(output.rawValue)
            precondition(pixels <= (level == 2 ? 1200*672:1280*720), "\(output) \(level) \(big.percent)")
            precondition(big.environment["SILVEX_SCALE"] == String(big.most))
        } }
        precondition(Graphics(preset:9).render == "1264 × 720" && Graphics(preset:9).render == Preset.find(9).resolution)
        world.crowds = 80; world.viewDistance = 500
        precondition(world.environment["SILVEX_CROWD"] == "80" && world.environment["SILVEX_DRAW"] == "150" && world.environment["SILVEX_TRAFFIC"] == nil)
        precondition(Graphics(preset:7).resolvedRate(fanless:true) == 20 && Graphics(preset:7).resolvedRate(fanless:false) == nil)
        var look = Graphics(preset:7)
        precondition(!look.touched && look.environment.keys.allSatisfy { !["SILVEX_FG_METHOD","SILVEX_STEADY_EDGES","SILVEX_PLANTS"].contains($0) })
        look.method = .fast; look.steadyEdges = true; look.smoothLight = false; look.heatHaze = false; look.richPlants = true
        let sent = look.environment
        precondition(look.custom && sent["SILVEX_FG_METHOD"] == "fast" && sent["SILVEX_STEADY_EDGES"] == "1" && sent["SILVEX_HEAT_HAZE"] == "0" && sent["SILVEX_PLANTS"] == "1" && sent["SILVEX_SMOOTH_LIGHT"] == nil)
        look.generate(1)
        let back = try JSONDecoder().decode(Graphics.self,from:JSONEncoder().encode(look))
        precondition(look.environment["SILVEX_FG_METHOD"] == nil && back == look)
        // Shortcuts are on and the order of threads goes by the Mac, so only a choice against that is sent.
        var quick = Graphics(preset:7)
        precondition(quick.environment["SILVEX_SHORTCUTS"] == nil && quick.environment["SILVEX_THREAD_ORDER"] == nil && Hardware.fastCores > 0)
        let plain = quick.shortLabel
        quick.shortcuts = false; quick.threadOrder = true
        precondition(quick.custom && quick.environment["SILVEX_SHORTCUTS"] == "0" && quick.environment["SILVEX_THREAD_ORDER"] == "1" && quick.shortLabel != plain)
        precondition(try! JSONDecoder().decode(Graphics.self,from:JSONEncoder().encode(quick)) == quick)
        let fastest = Graphics.fastest
        precondition(fastest.output == .hd && fastest.percent == 60 && fastest.render == "768 × 432" && fastest.viewPercent == 40 && fastest.environment["SILVEX_SCREEN_SCALE"] == "0")
        var log = PlayLog()
        log.add(Sample(real:20,total:40,duration:10,time:1)); log.add(Sample(real:10,total:20,duration:10,time:2))
        precondition(log.seconds == 20 && log.rendered == 15 && log.shown == 30 && PlayLog.length(3720) == "1 h 2 min")
        let apps = OpenApps.pick([OpenApp(id:1,name:"Small",bytes:90<<20,browser:false),OpenApp(id:2,name:"Chat",bytes:500<<20,browser:false),OpenApp(id:3,name:"Web",bytes:3<<30,browser:true)])
        precondition(apps.map(\.id) == [3,2] && OpenApp.size(3<<30) == "3.0 GB" && OpenApp.size(500<<20) == "500 MB")
        precondition(OpenApps.isBrowser("com.brave.Browser") && OpenApps.isBrowser("com.apple.Safari") && !OpenApps.isBrowser("com.apple.TextEdit") && !OpenApps.isBrowser(nil))
        precondition(OpenApps.memory(of:[getpid()])[getpid()] ?? 0 > 1<<20)
        let quiet = try JSONDecoder().decode(Options.self,from:JSONEncoder().encode(Options()))
        precondition(quiet.appWarning == nil)
        print("PASS · automatic graphics with overrides, water, world, the last session and open apps")
    }

    @MainActor static func performanceTests(_ base:URL) throws {
        precondition(Preset.visible.map(\.id) == [6,7,8,10,9] && Preset.visible.map(\.position) == [1,2,3,4,5])
        let low = Graphics(preset:10)
        precondition(!low.custom && !low.fg && low.output == .hd && low.render == "768 × 432" && low.resolvedRate(fanless:false) == 30 && low.viewPercent == 40)
        let game = Game(name:"game_example_master",path:"original.exe",preset:2)
        precondition(game.homeTitle == "Your game" && game.name == "game_example_master")
        precondition(Game(name:"game example master",path:"a.exe").homeTitle == "Your game" && Game(name:"Another game",path:"a.exe").homeTitle == "Another game")
        var lib = Library(games:[game])
        precondition(lib.graphics.percent == 40)
        let store = Store(preview:true)
        store.library = lib
        let smooth = store.speedProfile
        precondition(smooth.render == "768 × 432" && smooth.percent == 40 && smooth.pacing == 40)
        precondition(smooth.lightWorld == true && !smooth.fg && smooth.environment["SILVEX_FG"] == "0")
        precondition(Graphics.refined(.find(1)).render == "832 × 464")
        precondition(Graphics.refined(.find(3),linked:true).pacing == 0)
        store.applyPerformance(smooth)
        precondition(store.library.graphics == smooth && store.profileLabel == "Native 40")
        store.undoPerformance()
        precondition(store.library.graphics == Graphics(preset:2))
        precondition(store.profileLabel == "Legacy")
        store.applyPerformance(smooth)
        store.busy = "Testing"
        store.undoPerformance()
        precondition(store.library.graphics == smooth)
        store.beginTracking()
        store.receive(ShaderTick(time:0,left:0,built:500))
        store.receive(ShaderTick(time:6,left:0,built:500))
        let us = ([50000]+[Int](repeating:25000,count:38)).map(String.init).joined(separator:",")
        let line = "FPS_SAMPLE t=6 duration=1 real=39 generated=0 queue=0 built=500 max_ms=50 us=" + us
        let sample = Sample.read(line)!
        precondition(sample.intervals?.count == 39)
        precondition(Sample.read(line+",")?.intervals == nil && Sample.read(line+"0")?.intervals == nil)
        precondition(Sample.read(line.replacingOccurrences(of:"real=39",with:"real=38"))?.intervals == nil)
        store.handleSample(sample)
        store.startMeasurement()
        for t in 7...67 {
            var next = sample
            next.time = Double(t)
            store.receive(ShaderTick(time:Double(t),left:0,built:500))
            store.handleSample(next)
        }
        precondition(!store.measuring && store.runs.count == 1)
        let report = store.runs[0]
        precondition(report.fps == 39 && report.gap == 50 && report.low == 20 && report.cleanTarget)
        store.endTracking()
        store.busy = ""
        lib = try JSONDecoder().decode(Library.self,from:JSONEncoder().encode(store.library))
        precondition(lib.current?.results?.first?.low == 20 && lib.current?.beforeOptimization?.preset == 2)
        var test = Benchmark(length:.sustained)
        for i in 0...900 {
            test.record(Sample(real:27,total:54,duration:1,time:Double(i),gap:95),
                        settled:i != 140,constrained:i == 222,thermal:i == 650,gpu:92,measuringShaders:i == 140)
        }
        precondition(test.complete && test.seconds == 900 && test.shaderTime == 1 && test.pressure)
        let result = RunReport(test,profile:smooth)!
        precondition(result.generated && !result.reached && result.gpu == 92 && result.low == nil)
        precondition(result.memory && result.hot && result.next(linked:false) == nil)
        var quick = Benchmark()
        for n in 0...60 {
            quick.record(Sample(real:28,total:28,duration:1,time:Double(n)),settled:true,constrained:false,gpu:96)
        }
        let under = RunReport(quick,profile:Graphics.refined(.find(3)))!
        precondition(quick.adviseLower && under.next(linked:false)?.percent == 65)
        precondition(RunReport(quick,profile:Graphics(preset:4,generation:false))?.next(linked:false)?.pacing == 40)
        quick.reset()
        quick.record(sample,settled:true,constrained:false)
        quick.record(Sample(real:40,total:40,duration:1,time:9),settled:true,constrained:false)
        precondition(quick.seconds == 0 && !quick.complete)
        quick.record(Sample(real:40,total:40,duration:1,time:.nan),settled:true,constrained:false)
        precondition(!quick.started)
        print("PASS · 2.1 home, four profiles, undo, timing parser, real 1% lows, 15-minute samples, per-game reports and 35 FPS advice")
    }

    @MainActor static func progressTests(_ base:URL) throws {
        let root = base.appendingPathComponent("Build with spaces")
        let target = root.appendingPathComponent("target")
        let fm = FileManager.default
        let start = Date(timeIntervalSince1970:1_700_000_000)
        let reader = SetupReader(root:root, now:start)
        func time(_ seconds:Int) -> Date { start.addingTimeInterval(Double(seconds)) }
        func write(_ file:String, _ text:String, _ when:Int) throws {
            let url = target.appendingPathComponent(file)
            try fm.createDirectory(at:url.deletingLastPathComponent(),withIntermediateDirectories:true)
            try Data(text.utf8).write(to:url)
            try fm.setAttributes([.modificationDate:time(when)],ofItemAtPath:url.path)
        }
        let first=reader.snapshot(now:time(1))
        precondition(first.phase == .prepare && first.percent == nil)
        precondition(Installer.stage("SX_STEP /private/local/path") == nil)
        precondition(Installer.stage("==> building the x86_64 libraries Wine needs") == "Building libraries")
        precondition(Installer.stage("==> building CrossOver Wine (about 30 minutes the first time)") == "Building Wine")
        precondition(Installer.stage("==> adding D3DMetal from sample.dmg") == "Preparing Apple graphics")
        precondition(Installer.stage("==> building WinMac") == "Building WinMac")
        precondition(Installer.stage("==> building the Metal bridge") == "Building the Metal bridge")
        reader.record("Building libraries",now:time(2))
        try write("deps-x86/lib/libgmp.10.dylib","lib",3)
        try write("deps-x86/lib/libnettle.8.9.dylib","lib",4)
        try fm.createSymbolicLink(atPath:target.appendingPathComponent("deps-x86/lib/libnettle.8.dylib").path,
                                  withDestinationPath:"libnettle.8.9.dylib")
        let libs = reader.snapshot(now:time(6))
        precondition(libs.completed == 2 && libs.total == 5)
        let dir = "crossover/build/"
        try write(dir+"make.log","previous run",-60)
        try write(dir+"install.log","previous run",-50)
        reader.record("Building Wine",now:time(10))
        let stale = reader.snapshot(now:time(10))
        precondition(stale.title == "Building Wine" && stale.fraction == nil)
        try write(dir+"make.log","busy",11)
        try write(dir+"compile_commands.json","[",11)
        precondition(reader.snapshot(now:time(12)).fraction == nil)
        try write(dir+"compile_commands.json",#"[{"output":"../escape.o"}]"#,12)
        precondition(reader.snapshot(now:time(12)).fraction == nil)
        let paths = (1...200).map { ["output":"objects/\($0).o"] }
        try write(dir+"compile_commands.json",String(decoding:try JSONEncoder().encode(paths),as:UTF8.self),13)
        try write(dir+"objects/1.o","",13)
        try write(dir+"objects/other.o","ignore",13)
        precondition(reader.snapshot(now:time(13)).completed == 0)
        for i in 1...120 {
            try write(dir+"objects/\(i).o","OK",13+i)
            if i%30 == 0 { _ = reader.snapshot(now:time(13+i)) }
        }
        let wine = reader.snapshot(now:time(133))
        precondition(wine.completed == 120 && wine.total == 200 && wine.percent == "60.0%")
        precondition(wine.estimate == 80 && wine.elapsed == 133 && !wine.paused)
        let quiet = reader.snapshot(now:time(225))
        precondition(quiet.paused && quiet.estimate == nil)
        try write(dir+"make.log","still busy",226)
        precondition(!reader.snapshot(now:time(227)).paused)
        try write(dir+"install.log","linking",228)
        let install = reader.snapshot(now:time(229))
        precondition(install.title == "Installing Wine" && install.percent == nil && install.estimate == nil)
        reader.record("Preparing Apple graphics",now:time(230))
        reader.record("Building WinMac",now:time(231))
        reader.record("Building libraries",now:time(232))
        precondition(reader.snapshot(now:time(232)).phase == .engine)
        reader.record("Checking the finished build",now:time(233))
        precondition(reader.snapshot(now:time(234)).phase == .verify)
        let store = Store(preview:true)
        store.installing = true
        store.setupProgress = wine
        store.autoPlay = true
        store.pendingGame = UUID()
        store.skipAutoPlay()
        precondition(!store.autoPlay && store.pendingGame == nil && store.installing)
        precondition(store.readyLabel.contains("60.0%"))
        store.installing = false
        store.beginTracking()
        precondition(store.readyLabel.contains("Starting WinMac"))
        store.receive(ShaderTick(time:1,left:150,built:50))
        precondition(store.readyLabel.contains("25%"))
        store.endTracking()
        print("PASS · live stages, library symlinks, scoped Wine counts, retries, stale activity, ETA, skip and game startup")
    }

    static func packedTests() throws {
        let fm = FileManager.default
        let folder = fm.temporaryDirectory.appendingPathComponent("Silvex-packed-\(UUID().uuidString)")
        defer { try? fm.removeItem(at:folder) }
        let bundle = folder.appendingPathComponent("app"), root = folder.appendingPathComponent("engine")
        try fm.createDirectory(at:bundle,withIntermediateDirectories:true)
        let hash = String(repeating:"a",count:64)
        func write(_ macOS:String) throws { try Data("version=1.2-1\nmacos=\(macOS)\nfiles=3\nsha256=\(hash)\n".utf8).write(to:bundle.appendingPathComponent("Engine.txt")) }
        func usable() -> PackedEngine? { PackedEngine.usable(bundle:bundle,root:root) }
        try write("15.0")
        precondition(usable() == nil) // no archive
        try Data([1]).write(to:bundle.appendingPathComponent("Engine.tar.xz"))
        precondition(usable()?.version == "1.2-1")
        for name in ["engine.zsh","install.zsh"] { try Data().write(to:bundle.appendingPathComponent(name)) }
        try write("99.0")
        precondition(usable() == nil)
        try write("15.0")
        // An engine built on this Mac is never replaced. A ready-built one can be repaired.
        try fm.createDirectory(at:root,withIntermediateDirectories:true)
        precondition(usable() == nil)
        try Data().write(to:root.appendingPathComponent(".silvex-prebuilt"))
        precondition(usable() != nil)
        precondition(PackedEngine("version=1\nmacos=26\nsha256=\(hash)") == nil && PackedEngine("") == nil)

        precondition(Installer.percent("SX_PERCENT 42") == 42 && Installer.percent("SX_PERCENT 101") == nil && Installer.percent("SX_PERCENT x") == nil)
        let start = Date(timeIntervalSince1970:1_000)
        let reader = SetupReader(root:root,packed:true,now:start)
        var last = -1
        for (index,item) in SetupPhase.packedSteps.enumerated() {
            precondition(Installer.stage("SX_STEP "+item.step) == item.step)
            reader.record(item.step,now:start)
            reader.record(percent:index*20,now:start)
            reader.record(percent:0,now:start) // never moves back
            let now = reader.snapshot(now:start.addingTimeInterval(5))
            precondition(now.phase == item.phase && now.title == item.step && now.overall == index*20 && now.overall! > last)
            precondition(SetupPhase.shown(packed:true).contains(now.phase) && now.percent == "\(index*20)%")
            last = now.overall!
        }
    }
    static func languageTests() throws {
        let text = try String(contentsOf:URL(fileURLWithPath:"Assets/Languages.txt"),encoding:.utf8)
        var seen = Set<String>()
        for block in text.components(separatedBy:"\n\n") {
            let lines = block.split(separator:"\n").filter { !$0.hasPrefix("#") }.map(String.init)
            if lines.isEmpty { continue }
            precondition(lines.count == Language.allCases.count,"Six lines each: \(lines[0])")
            precondition(seen.insert(lines[0]).inserted,"Twice: \(lines[0])")
            for line in lines { precondition(Phrases.found(in:line).sorted() == Phrases.found(in:lines[0]).sorted(),"Marks differ: \(line)") }
        }
        let phrases = Phrases(text)
        func say(_ text:String,_ language:Language) -> String? { phrases.translate(text,to:language) }
        for page in Page.allCases { for language in Language.allCases { precondition(say(page.rawValue,language) != nil) } }
        for preset in Preset.visible { precondition(say(preset.hint + " Press \(preset.position).",.chinese)?.contains("按 \(preset.position)") == true) }
        for step in SetupPhase.packedSteps { precondition(say(step.step,.hindi) != nil && say(step.phase.note(packed:true),.russian) != nil) }
        precondition(say("Compiling shaders · 40% · 12 left",.chinese) == "正在编译着色器 · 40% · 剩余 12")
        precondition(say("Remove Water from Silvex?",.french) == "Retirer Water de Silvex ?")
        precondition(say("1 h 5 min",.russian) == "1 ч 5 мин")
        precondition(say("Something new",.arabic) == nil)
        precondition(say("864 × 480 to 1080p, 2x frames",.arabic)?.contains("\u{2066}864 × 480\u{2069}") == true)
        precondition(Language.current == .english && tr("Play") == "Play")
        print("PASS · six languages, every text complete, names and numbers kept")
    }
    /// An interrupted setup, a lost Apple framework, partial save copies and the ten newest automatic ones.
    static func recoveryTests(_ base: URL) throws {
        let fm = FileManager.default
        let root = base.appendingPathComponent("Recovery")
        defer { try? fm.removeItem(at:root) }
        let engine = root.appendingPathComponent("engine"), wine = engine.appendingPathComponent("target/wine-cx")
        try fm.createDirectory(at:wine,withIntermediateDirectories:true)
        precondition(!Installer.unfinished(at:engine))
        try Data("incomplete\n".utf8).write(to:engine.appendingPathComponent(".silvex-prebuilt"))
        precondition(Installer.unfinished(at:engine))
        try Data().write(to:engine.appendingPathComponent(".silvex-ready"))
        precondition(!Installer.unfinished(at:engine))
        try Data().write(to:wine.appendingPathComponent(".apple-added"))
        precondition(!Installer.hasAppleFiles(at:engine,packed:true))
        try fm.createDirectory(at:wine.appendingPathComponent("lib/external/D3DMetal.framework"),withIntermediateDirectories:true)
        precondition(Installer.hasAppleFiles(at:engine,packed:true) && Installer.hasAppleFiles(at:engine,packed:false))
        try fm.removeItem(at:wine.appendingPathComponent(".apple-added"))
        precondition(!Installer.hasAppleFiles(at:engine,packed:true) && Installer.hasAppleFiles(at:engine,packed:false))

        let saves = root.appendingPathComponent("saves"), copies = root.appendingPathComponent("copies")
        for dir in [saves,copies] { try fm.createDirectory(at:dir,withIntermediateDirectories:true) }
        for name in ["a","b","c"] { try Data(name.utf8).write(to:saves.appendingPathComponent(name)) }
        let locked = saves.appendingPathComponent("b").path
        try fm.setAttributes([.posixPermissions:0],ofItemAtPath:locked)
        reject { _ = try SaveCopy.backup(from:saves,into:copies) }
        let partial = try fm.contentsOfDirectory(atPath:copies.path)
        precondition(partial.isEmpty, "A failed copy stayed behind: \(partial)")
        try fm.setAttributes([.posixPermissions:0o600],ofItemAtPath:locked)

        let game = Game(name:"Example",path:"a.exe")
        let dir = root.appendingPathComponent("Backups/Autosaves/" + game.id.uuidString)
        for day in 10...21 { try fm.createDirectory(at:dir.appendingPathComponent("Silvex 2020-01-\(day)T10-00-00Z ABCDE"),withIntermediateDirectories:true) }
        try fm.createDirectory(at:dir.appendingPathComponent("Silvex 2020-01-01 before the boss"),withIntermediateDirectories:true)
        var gone = [String]()
        let new = try SaveCopy.automatic(game,source:saves,root:root) { gone.append($0.lastPathComponent); try fm.removeItem(at:$0) }!
        let left = try fm.contentsOfDirectory(atPath:dir.path)
        precondition(gone == (10...12).map { "Silvex 2020-01-\($0)T10-00-00Z ABCDE" }, "\(gone)")
        precondition(left.filter(SaveCopy.isAutomatic).count == 10 && left.contains(new.lastPathComponent) && left.contains("Silvex 2020-01-01 before the boss"))
        precondition(fm.contentsEqual(atPath:saves.path,andPath:new.path))
        print("PASS · unfinished engine, lost Apple files, no partial save copies, ten newest automatic copies")
    }
    /// Stop ends the whole process group, by force if needed, and never waits for a helper that left it.
    static func stopTests(_ base: URL) throws {
        let script = base.appendingPathComponent("stop.zsh"), ran = base.appendingPathComponent("stop.ran")
        defer { for file in [script,ran] { try? FileManager.default.removeItem(at:file) } }
        func run(_ text: String, grace: TimeInterval, early: Bool = false) throws -> TimeInterval {
            try? FileManager.default.removeItem(at:ran)
            try Data(": > ${0:h}/stop.ran\n\(text)\n".utf8).write(to:script)
            let stopper = Stopper(), start = Date()
            if early { stopper.stop(grace:grace) }
            else { DispatchQueue.global().asyncAfter(deadline:.now()+1) { stopper.stop(grace:grace) } }
            do {
                try Session.run(Job(script:script,arguments:[],environment:[:]),stop:stopper) { _ in }
                preconditionFailure("The session was not stopped")
            } catch { precondition(error is Stopped, error.localizedDescription) }
            precondition(!stopper.alive)
            return Date().timeIntervalSince(start)
        }
        let plain = try run("/bin/sleep 30 & /bin/sleep 30",grace:10)
        precondition(plain < 5, "\(plain)")
        let stubborn = try run("trap '' TERM\nwhile true; do /bin/sleep 1; done",grace:1)
        precondition(stubborn > 1.9 && stubborn < 6, "\(stubborn)")
        let helper = try run("/usr/bin/perl -MPOSIX -e 'POSIX::setsid(); sleep 12' &\n/bin/sleep 30",grace:10)
        precondition(helper < 6, "\(helper)")
        _ = try run("true",grace:1,early:true)
        precondition(!FileManager.default.fileExists(atPath:ran.path))
        try Data("exit 0\n".utf8).write(to:script)
        try Session.run(Job(script:script,arguments:[],environment:[:]),stop:Stopper()) { _ in }
        print("PASS · stopping a game or setup, a stubborn one, one with a helper left over and one not started yet")
    }
    static func installTests(_ root: URL) throws {
        let home = root.appendingPathComponent("Test User")
        func misplaced(_ path: String) -> Bool { AppInstall.isMisplaced(URL(fileURLWithPath:path),home:home) }
        precondition(misplaced(home.path + "/Downloads/Silvex.app"))
        precondition(misplaced("/private/var/folders/x/AppTranslocation/test/d/Silvex.app"))
        precondition(!misplaced("/Applications/Silvex.app"))
        precondition(!misplaced(home.path + "/Applications/Silvex.app"))
        precondition(!misplaced("/Volumes/No Such Disk/Silvex.app"))
        let toolkit = root.appendingPathComponent("toolkit.dmg")
        precondition(FileManager.default.createFile(atPath:toolkit.path,contents:Data()))
        for packed in [false,true] {
            precondition(!Installer.missing(toolkit:toolkit,packed:packed).contains(.toolkit))
            precondition(Installer.missing(toolkit:toolkit,packed:packed).isSubset(of:Installer.missing(toolkit:nil,packed:packed)))
        }
        precondition(Installer.missing(toolkit:nil,packed:true).isSubset(of:Set(Installer.steps(packed:true))))
        try packedTests()
        try languageTests()
        print("PASS · opening from Downloads or a translocated copy asks for a move to Applications")
    }
}
