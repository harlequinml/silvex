// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Combine
import SwiftUI
import UniformTypeIdentifiers

enum Page: String, CaseIterable {
    case play = "Play", graphics = "Graphics", controls = "Controls", shaders = "Shaders", setup = "Setup"
    var icon: String {
        switch self {
        case .play: return "play.fill"
        case .graphics: return "display"
        case .controls: return "gamecontroller.fill"
        case .shaders: return "square.3.layers.3d.top.filled"
        case .setup: return "gearshape.fill"
        }
    }
}

// Drain both output streams, retaining only the last diagnostic and real sample lines.
enum Session {
    static func run(_ job: Job, output: (String) -> Void = { _ in }, queue: @escaping (ShaderTick) -> Void = { _ in }, sample: @escaping (Sample) -> Void) throws {
        let task = job.process()
        let pipe = Pipe()
        task.standardOutput = pipe
        task.standardError = pipe
        try task.run()
        pipe.fileHandleForWriting.closeFile()
        var line = Data()
        var last = "", crashed = false
        // The engine's own log lines start with a time, sometimes after a colour code. They explain nothing to a player.
        func log(_ text: String) -> Bool {
            text.range(of:"^(\u{1B}\\[[0-9;]*m)*[0-9]{4}-[0-9]{2}-[0-9]{2}T",options:.regularExpression) != nil
        }
        func consume(_ chunk: Data) {
            let text = String(decoding:chunk,as:UTF8.self).trimmingCharacters(in:.whitespacesAndNewlines)
            output(text)
            let tick = ShaderTick.read(text)
            if let tick { queue(tick) }
            if text.contains("unhandled exception") { crashed = true }
            if let value = Sample.read(text) { sample(value) }
            else if tick == nil && !text.isEmpty && !log(text) {
                last = String(text.unicodeScalars.filter { !CharacterSet.controlCharacters.contains($0) }.prefix(220).map(Character.init))
            }
        }
        while true {
            let data = pipe.fileHandleForReading.availableData
            if data.isEmpty { break }
            line.append(data)
            while let n = line.firstIndex(of:10) {
                consume(line[..<n])
                line = line[line.index(after:n)...]
            }
            if line.count > 8192 { line.removeAll() }
        }
        if !line.isEmpty { consume(line) }
        task.waitUntilExit()
        if task.terminationStatus != 0 {
            if crashed { throw Problem("The game stopped unexpectedly. If this keeps happening, choose Automatic in Graphics, then change one setting at a time.") }
            throw Problem(last.isEmpty ? "WinMac exited with code \(task.terminationStatus). Check your installation." : last)
        }
    }
}

@MainActor final class Store: ObservableObject {
    @Published var library = Library() {
        didSet {
            guard persistent else { return }
            do { try library.save() } catch { problem = error.localizedDescription }
        }
    }
    @Published var page = Page.play
    @Published var language = Language.saved {
        didSet {
            Language.current = language
            if !isPreview { UserDefaults.standard.set(language.rawValue,forKey:Language.key) }
        }
    }
    @Published var busy = ""
    @Published var status = ""
    @Published var problem: String?
    @Published var sample: Sample?
    @Published var gpu: Int?
    @Published var ram: Double?
    @Published var heat = ProcessInfo.processInfo.thermalState
    @Published var scene: NSImage?
    private var sceneDate: Date?
    private var played: PlayLog?
    private var warnedBackup = false
    @Published var verified = false
    @Published var benchmark = Benchmark()
    @Published var measuring = false
    @Published var performanceOpen = false
    @Published var testLength = TestLength.quick
    var testedGraphics: Graphics?
    @Published var recovery = false
    // Large apps that are open while the player clicks Play. The panel is on screen while there are any.
    @Published var openApps = [OpenApp]()
    @Published var appsToQuit = Set<pid_t>()
    @Published var quitting = false
    @Published var quitNote = ""
    private var heldApproval: GameFile?
    var canTune: Bool { game?.supportsTuning == true }
    var enhanced: Bool {
        if isPreview { return true }
        if game?.linked == true { return canTune }
        guard !library.engine.isEmpty else { return false }
        return FileManager.default.fileExists(atPath:library.engine + "/.silvex-studio")
    }
    var managed: Bool {
        guard !library.engine.isEmpty, game?.linked != true else { return false }
        return URL(fileURLWithPath:library.engine).standardizedFileURL.path == Installer.root.standardizedFileURL.path
    }
    var isPreview = false
    var diskSpace: String {
        if isPreview { return "Example installation" }
        guard let n = try? FileManager.default.homeDirectoryForCurrentUser
                .resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity else { return "Space unknown" }
        return ByteCountFormatter.string(fromByteCount:Int64(n),countStyle:.file) + " free"
    }
    func locate() {
        guard !locked, let game, !game.linked,
              let url = pick(title:"Locate the same game folder or executable",folder:false) else { return }
        do {
            try library.relocate(url)
            confirmed.remove(game.id)
            approvedFiles[game.id] = nil
            resetStatus()
            status = "Game location updated"
        } catch { problem = error.localizedDescription }
    }
    func restoreProfile() {
        guard !locked, let saved = game?.previous else { return }
        library.graphics = saved
        library.edit { $0.pendingProfile = nil }
        recovery = false
        status = "Restored last successful profile"
    }
    func startMeasurement() {
        guard tracking, !measuring, sample?.time != nil, !missing else { return }
        benchmark = Benchmark(length:testLength)
        testedGraphics = game?.pendingProfile ?? library.graphics
        measuring = true
    }
    func handleSample(_ value:Sample) {
        guard tracking else { return }
        sample = value
        sampleAt = Date()
        played = played ?? PlayLog()
        played?.add(value)
        guard measuring else { return }
        let thermal = ProcessInfo.processInfo.thermalState
        benchmark.record(value,settled:shaders.settled && !missing,
                         constrained:memoryConstrained,thermal:thermal == .serious || thermal == .critical,
                         gpu:gpu,measuringShaders:!missing && shaders.latest != nil)
        if benchmark.complete {
            measuring = false
            if let config = testedGraphics, let result = RunReport(benchmark,profile:config) {
                library.edit { $0.results = Array(([result] + ($0.results ?? [])).prefix(6)) }
            }
        }
    }
    @Published var shaders = ShaderQueue()
    @Published var cache: CacheSummary?
    @Published var cacheError = ""
    @Published var scanning = false
    @Published var tracking = false
    @Published var missing = false
    @Published var waiting = false
    @Published var installing = false
    @Published var autoPlay = false
    var pendingGame: UUID?
    @Published var requirement: Requirement?
    /// What setup still needs. Nil until the first check finishes.
    @Published var absent: Set<Requirement>?
    @Published var packed = PackedEngine.usable() != nil
    @Published var setupProgress = SetupProgress()
    @Published var showSetupPanel = false
    var setupID = UUID()
    private var launchStart = Date.distantPast
    @Published var launchSeconds = 0
    var launchNote: String {
        if sample != nil { return "Frames detected. Waiting for the shader queue." }
        if launchSeconds >= 30 { return "First launch can take a few minutes while WinMac builds components." }
        return "Starting WinMac. Waiting for the first frame."
    }
    func skipAutoPlay() {
        autoPlay = false
        pendingGame = nil
    }
    @Published var toolkit: URL?
    private var scanDate = Date.distantPast
    private var sessionID = UUID()
    private var queueDate = Date.distantPast
    private var scanID = UUID()
    var shaderTitle: String {
        if missing { return "Queue data unavailable" }
        if shaders.settled { return "Queue clear" }
        if let last = shaders.latest { return last.left > 0 ? "Compiling shaders" : "Checking the queue" }
        return tracking ? "Waiting for WinMac" : "No session running"
    }
    private var memoryWatch: DispatchSourceMemoryPressure?
    private var memoryConstrained = false
    private var persistent = false
    private var sampleAt = Date.distantPast
    private var confirmed = Set<UUID>()
    private var approvedFiles = [UUID:GameFile]()
    var locked: Bool { !busy.isEmpty }
    var game: Game? { library.current }
    var preset: Preset { library.preset }
    var needsEngine: Bool { game?.linked != true && library.engine.isEmpty }
    /// The engine of an earlier Silvex, while this copy carries a newer one.
    var outdated: Bool {
        guard !isPreview, !library.engine.isEmpty, game?.linked != true, Installer.root != Installer.previous else { return false }
        return URL(fileURLWithPath:library.engine).standardizedFileURL.path == Installer.previous.standardizedFileURL.path
    }
    /// This copy of Silvex carries a newer build of the engine that is installed.
    var engineUpdate: String? {
        guard !isPreview, managed, packed, let new = PackedEngine.usable()?.version,
              let text = try? String(contentsOf:Installer.root.appendingPathComponent(".silvex-prebuilt"),encoding:.utf8) else { return nil }
        let old = text.trimmingCharacters(in:.whitespacesAndNewlines)
        return new == old ? nil : new
    }
    /// WinMac 1.3 has its own key editor, pad options and shared keyboard and pad.
    var modernEngine: Bool {
        if isPreview { return true }
        return game?.linked != true && !library.engine.isEmpty && FileManager.default.fileExists(atPath:library.engine + "/.silvex-next")
    }
    var needsMetalUpdate: Bool { managed && !Installer.hasMetalUpdate(at:Installer.root) }
    var needsSmoothUpdate: Bool { managed && !Installer.hasSmoothUpdate(at:Installer.root) }
    var needsSteadyUpdate: Bool { managed && !Installer.hasSteadyUpdate(at:Installer.root) }
    var needsAudioUpdate: Bool { managed && !Installer.hasAudioUpdate(at:Installer.root) }
    var readyLabel: String {
        if installing { return setupProgress.summary }
        if tracking {
            if measuring {
                return benchmark.started ? "Benchmark · \(SetupProgress.clock(Int(benchmark.seconds))) / \(SetupProgress.clock(benchmark.length.rawValue))" : "Benchmark · waiting for shaders"
            }
            if let latest = shaders.latest, latest.left > 0 {
                return "Compiling shaders · \(shaders.percent) · \(latest.left) left"
            }
            if missing { return "WinMac running · Queue data unavailable" }
            if shaders.latest == nil && sample == nil {
                return "Starting WinMac · \(SetupProgress.clock(launchSeconds))"
            }
            if shaders.settled { return "WinMac running · Shader queue clear" }
        }
        if !busy.isEmpty { return busy }
        if !status.isEmpty { return status }
        if game == nil { return "Bring a game you own" }
        if needsEngine { return "Get the engine to play" }
        if needsMetalUpdate { return "Update WinMac to fix shader loading" }
        return game?.linked == true ? "Linked launcher" : "Ready to play"
    }
    init(preview: Bool = false) {
        Language.current = language
        if preview {
            isPreview = true
            library.games = [Game(name:"Your game",path:"Example.exe",preset:7)]
            library.engine = "WinMac-16GB"
            status = "Ready to play"
            return
        }
        do {
            library = try Library.openForUpgrade()
            recovery = game?.pendingProfile != nil
            if recovery { status = "Session interrupted · Check Graphics" }
            if library.engine.isEmpty && Installer.ready { library.engine = Installer.root.path }
            persistent = true
        } catch {
            problem = "Cannot read Library.json. Your original file will be preserved. \(error.localizedDescription)"
        }
        let watch = DispatchSource.makeMemoryPressureSource(eventMask:[.warning,.critical,.normal],queue:.main)
        watch.setEventHandler { [weak self] in
            guard let self, let event = self.memoryWatch?.data else { return }
            self.memoryConstrained = event.contains(.warning) || event.contains(.critical)
        }
        memoryWatch = watch
        watch.resume()
        scanCache()
        refresh()
        checkSteps()
    }

    func scanCache() {
        guard persistent, !scanning, let root = library.cacheRoot else { return }
        let id = UUID()
        scanID = id
        scanning = true
        scanDate = Date()
        DispatchQueue.global(qos:.utility).async {
            let result = Result { try ShaderCache.measure(root) }
            DispatchQueue.main.async {
                guard self.scanID == id else { return }
                self.scanning = false
                switch result {
                case .success(let summary): self.cache = summary; self.cacheError = ""
                case .failure(let error): self.cache = nil; self.cacheError = error.localizedDescription
                }
            }
        }
    }
    func backupShaders() {
        guard !locked, let root = library.cacheRoot, let dest = pick(title:"Choose a local shader backup destination",folder:true) else { return }
        busy = "Verifying shader backup…"
        DispatchQueue.global(qos:.utility).async {
            let result = Result { try ShaderCache.backup(root,into:dest) }
            DispatchQueue.main.async {
                self.busy = ""
                switch result {
                case .success(let dest):
                    self.status = "Shader backup verified"
                    NSWorkspace.shared.activateFileViewerSelecting([dest])
                case .failure(let error): self.problem = error.localizedDescription
                }
            }
        }
    }
    func beginTracking() {
        let id = UUID()
        sessionID = id
        tracking = true
        played = nil
        benchmark = Benchmark()
        measuring = false
        testedGraphics = nil
        shaders = ShaderQueue()
        missing = false
        queueDate = Date()
        launchStart = queueDate
        launchSeconds = 0
        waiting = library.waitsForQueue
        if waiting { page = .shaders }
        // First launch can involve a lengthy engine rebuild. Give the bridge
        // time to start, but still dismiss the panel if no readings arrive.
        DispatchQueue.main.asyncAfter(deadline:.now()+90) { [weak self] in
            guard let self, self.sessionID == id, self.tracking, self.shaders.latest == nil else { return }
            self.missing = true
            self.waiting = false
        }
    }
    func receive(_ tick: ShaderTick) {
        guard tracking else { return }
        if let last = shaders.latest, last.time >= tick.time { return }
        queueDate = Date()
        missing = false
        shaders.receive(tick)
        if shaders.settled { waiting = false }
        else if measuring && benchmark.length == .quick { benchmark.reset() }
    }
    func endTracking() {
        waiting = false
        tracking = false
        measuring = false
        testedGraphics = nil
        if let played {
            library.edit { $0.lastPlay = played; $0.playTime = ($0.playTime ?? 0) + played.seconds }
        }
        played = nil
        shaders = ShaderQueue()
        missing = false
        scanCache()
    }
    func refresh() {
        if tracking && !missing && shaders.latest == nil {
            launchSeconds = max(0,Int(Date().timeIntervalSince(launchStart)))
        }
        if tracking, shaders.latest != nil, Date().timeIntervalSince(queueDate) > 15 {
            missing = true
            if measuring { cancelMeasurement(); status = "Benchmark stopped · missing shader data" }
            shaders = ShaderQueue()
            waiting = false
        }
        if page == .shaders && Date().timeIntervalSince(scanDate) >= 30 { scanCache() }
        gpu = Hardware.gpu()
        ram = Hardware.ram()
        heat = ProcessInfo.processInfo.thermalState
        loadScene()
        if sample != nil && Date().timeIntervalSince(sampleAt) > 14 {
            sample = nil
            if measuring { measuring = false; benchmark = Benchmark(); status = "Benchmark stopped · missing FPS data" }
        }
    }
    /// The engine replaces this file while a game runs.
    func loadScene() {
        guard persistent else { return }
        let date = library.hidesScene == true ? nil :
            (try? FileManager.default.attributesOfItem(atPath:Library.scene.path)[.modificationDate]) as? Date
        guard date != sceneDate else { return }
        sceneDate = date
        scene = date == nil ? nil : (try? Data(contentsOf:Library.scene)).flatMap { NSImage(data:$0) }
    }
    func setScene(kept: Bool) {
        library.hidesScene = kept ? nil : true
        if !kept { try? FileManager.default.removeItem(at:Library.scene) }
        loadScene()
    }
    /// The included engine keeps every save in one folder. Earlier engines need the folder pointed out.
    var saveFolder: URL? {
        if modernEngine { return Library.saves }
        guard let path = game?.saves, !path.isEmpty else { return nil }
        return URL(fileURLWithPath:path)
    }
    func showSaves() {
        guard let saveFolder else { return }
        try? FileManager.default.createDirectory(at:saveFolder,withIntermediateDirectories:true)
        NSWorkspace.shared.open(saveFolder)
    }
    var hasSaves: Bool {
        guard let saveFolder else { return false }
        guard modernEngine else { return true }
        let folders = (try? FileManager.default.contentsOfDirectory(at:saveFolder,includingPropertiesForKeys:nil)) ?? []
        return folders.contains { folder in
            let files = FileManager.default.enumerator(at:folder.appendingPathComponent("saves"),includingPropertiesForKeys:[.isRegularFileKey])
            while let file = files?.nextObject() as? URL {
                if (try? file.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile) == true { return true }
            }
            return false
        }
    }
    func pick(title:String, folder: Bool) -> URL? {
        let panel = NSOpenPanel()
        panel.title = tr(title)
        panel.message = tr(title)
        panel.canChooseDirectories = true
        panel.canChooseFiles = !folder
        panel.canCreateDirectories = folder
        panel.allowsMultipleSelection = false
        if !folder { panel.allowedContentTypes = [UTType(filenameExtension:"exe") ?? .data, .folder] }
        return panel.runModal() == .OK ? panel.url : nil
    }
    func resetStatus() {
        pendingGame = nil
        benchmark = Benchmark()
        recovery = game?.pendingProfile != nil
        requirement = nil
        verified = false
        status = ""
        scanID = UUID()
        scanning = false
        cache = nil
        cacheError = ""
        scanCache()
    }
    func select(_ game: Game) {
        guard !locked else { return }
        library.selected = game.id
        resetStatus()
    }
    func add() {
        guard !locked, let url = pick(title:"Choose your own game folder or its main .exe",folder:false) else { return }
        do {
            let count = library.games.count
            try library.add(url)
            // Silvex chooses for a new game, unless the player already set up graphics of their own.
            if library.games.count > count, library.defaultGraphics == nil { library.automatic = true }
            resetStatus()
            page = .play
        } catch { problem = error.localizedDescription }
    }
    func chooseEngine() {
        guard !locked, let folder = pick(title:"Choose your trusted, patched WinMac-16GB folder",folder:true) else { return }
        let root = folder.resolvingSymlinksInPath()
        guard FileManager.default.fileExists(atPath:root.appendingPathComponent(".winmac-root").path) else {
            problem = "Select the WinMac-16GB folder containing .winmac-root."; return
        }
        useEngine(root)
    }
    func useEngine(_ root: URL) {
        library.engine = root.path
        requirement = nil
        toolkit = nil
        confirmed.removeAll()
        approvedFiles.removeAll()
        resetStatus()
    }
    func confirm(_ title:String, _ details:String, button:String) -> Bool {
        let alert = NSAlert()
        alert.messageText = tr(title)
        alert.informativeText = tr(details)
        alert.addButton(withTitle:tr(button))
        alert.addButton(withTitle:tr("Cancel")).keyEquivalent = "\u{1b}"
        return alert.runModal() == .alertFirstButtonReturn
    }
    /// Always asks in English, so that nobody ends up in a language they cannot read.
    func choose(_ next: Language) {
        guard next != language else { return }
        let alert = NSAlert()
        alert.messageText = "Change the language to \(next.englishName)?"
        alert.informativeText = "Silvex will use \(next == .english ? next.name : "\(next.name) (\(next.englishName))") right away. You can change it back here at any time."
        alert.addButton(withTitle:"Change Language")
        alert.addButton(withTitle:"Cancel").keyEquivalent = "\u{1b}"
        if alert.runModal() == .alertFirstButtonReturn { language = next }
    }
    func setAskBeforePlay(_ ask: Bool) {
        guard !locked, let game, game.linked else { return }
        do {
            let key = ask ? nil : try game.linkedPlayKey()
            confirmed.remove(game.id)
            library.edit { $0.directPlayKey = key }
        } catch { problem = error.localizedDescription }
    }
    func needsPlayPrompt(_ game: Game) -> Bool {
        !confirmed.contains(game.id) && !game.directPlay
    }
    func remove() {
        guard !locked, let game, !game.linked,
              confirm("Remove \(game.name) from Silvex?", "Your game files and saves will stay on disk.", button:"Remove") else { return }
        library.removeCurrent()
        resetStatus()
    }
    func rename() {
        guard !locked, let game else { return }
        let field = NSTextField(string:game.name)
        field.frame.size = CGSize(width:280,height:24)
        let alert = NSAlert()
        alert.accessoryView = field
        alert.messageText = tr("Game title")
        alert.window.initialFirstResponder = field
        alert.addButton(withTitle:tr("Save"))
        alert.addButton(withTitle:tr("Cancel")).keyEquivalent = "\u{1b}"
        if alert.runModal() == .alertFirstButtonReturn {
            let name = String(field.stringValue.trimmingCharacters(in:.whitespacesAndNewlines).prefix(65))
            if !name.isEmpty { library.edit { $0.name = name } }
        }
    }
    func chooseSaves() {
        guard !locked, game != nil, let url = pick(title:"Choose only the folder containing your saves",folder:true) else { return }
        library.edit { $0.saves = url.resolvingSymlinksInPath().path; $0.automaticBackup = nil }
    }
    func backup() {
        guard !locked, game != nil, let source = saveFolder else { return }
        guard hasSaves else { problem = NothingToBackUp().localizedDescription; return }
        guard let dest = pick(title:"Choose a backup destination outside your saves",folder:true) else { return }
        busy = "Backing up saves…"
        DispatchQueue.global(qos:.userInitiated).async {
            let result = Result { try SaveCopy.backup(from:source,into:dest) }
            DispatchQueue.main.async {
                self.busy = ""
                switch result {
                case .success(let url):
                    self.status = "Backup verified"
                    NSWorkspace.shared.activateFileViewerSelecting([url])
                case .failure(let error): self.problem = error.localizedDescription
                }
            }
        }
    }
    enum AppsAnswer { case cancel, play, quit }
    /// True when the player has to answer first.
    private func askAboutApps(_ approved: GameFile?) -> Bool {
        guard library.options.appWarning != false else { return false }
        let apps = OpenApps.running()
        guard !apps.isEmpty else { return false }
        heldApproval = approved
        quitNote = ""
        appsToQuit = Set(apps.filter(\.browser).map(\.id))
        openApps = apps
        return true
    }
    func closeApps(_ answer: AppsAnswer) {
        guard !quitting, !openApps.isEmpty else { return }
        let approved = heldApproval
        func done(play: Bool) {
            quitting = false
            openApps = []
            appsToQuit = []
            heldApproval = nil
            // The panel has to be gone before launch can ask anything else.
            if play, !isPreview { DispatchQueue.main.asyncAfter(deadline:.now()+0.4) { self.launch(approved:approved,asked:true) } }
        }
        guard answer == .quit else { done(play:answer == .play); return }
        let chosen = openApps.filter { appsToQuit.contains($0.id) }
        guard !isPreview, !chosen.isEmpty else { done(play:true); return }
        quitting = true
        quitNote = "Closing \(chosen.map(\.name).joined(separator:", "))…"
        OpenApps.quit(chosen)
        func wait(_ turns: Int) {
            let left = OpenApps.stillOpen(chosen)
            if left.isEmpty { done(play:true); return }
            guard turns > 0 else {
                quitting = false
                openApps = openApps.filter { app in !chosen.contains(app) || left.contains(app) }
                appsToQuit = Set(left.map(\.id))
                quitNote = "\(left.map(\.name).joined(separator:", ")) \(left.count == 1 ? "is" : "are") still open. Finish there, then try again, or play anyway."
                return
            }
            DispatchQueue.main.asyncAfter(deadline:.now()+0.5) { wait(turns-1) }
        }
        wait(20)
    }
    func launch(check: Bool = false, approved: GameFile? = nil, asked: Bool = false) {
        guard !locked else { return }
        if !check && game == nil { add(); return }
        if needsEngine || needsMetalUpdate || timingRequired {
            let stepsLeft = needsEngine ? absent?.isEmpty != true : requirement != nil
            if check || stepsLeft { page = .setup } else { install(play:true) }
            return
        }
        if !check, !asked, askAboutApps(approved) { return }
        do {
            let job = try Job.make(library,check:check)
            if !check, let game, !game.linked {
                let file = try GameFile.inspect(URL(fileURLWithPath:game.path))
                if approved == file { approvedFiles[game.id] = file; confirmed.insert(game.id) }
                if approvedFiles[game.id] != file { confirmed.remove(game.id) }
                approvedFiles[game.id] = file
            }
            if !check, let game, needsPlayPrompt(game) {
                let warning = game.linked
                    ? "Silvex cannot verify the source of these game files. This linked launcher limits file access and keeps the game offline. Your Mac stays connected. Continue only if you trust the game."
                    : "Only run compatible files you own and trust. The selected WinMac folder runs local scripts. Wine can access your files.\n\n\(game.path)"
                guard confirm("Play \(game.name)?",warning,button:"Play") else { return }
                confirmed.insert(game.id)
            }
            let backupGame = check ? nil : game.flatMap { $0.automaticBackup == true ? $0 : nil }
            let saves = saveFolder
            if !check {
                if recovery, let last = game?.previous, last != library.graphics,
                   confirm("Restore last working graphics?", "The previous session did not finish normally. Restore your last successful profile or cancel to review it.",button:"Restore") {
                    restoreProfile()
                    page = .graphics
                    return
                } else if recovery, game?.previous != nil, game?.previous != library.graphics {
                    recovery = false
                    page = .graphics
                    return
                }
                recovery = false
                if backupGame == nil { library.beginProfile(); beginTracking() }
            }
            busy = check ? "Checking setup…" : "WinMac running"
            if backupGame != nil { busy = "Backing up saves…" }
            sample = nil
            status = ""
            DispatchQueue.global(qos:.userInitiated).async {
                let result = Result {
                    if let backupGame {
                        // A copy that cannot be made is worth a message, but never keeps the player out of the game.
                        let failure: Error?
                        do { _ = try SaveCopy.automatic(backupGame,source:saves); failure = nil } catch { failure = error }
                        DispatchQueue.main.async {
                            if let failure, !self.warnedBackup {
                                self.warnedBackup = true
                                self.problem = "The game is starting, but your saves were not backed up first. \(failure.localizedDescription)"
                            }
                            self.busy = "WinMac running"
                            self.library.beginProfile()
                            self.beginTracking()
                        }
                    }
                    try Session.run(job,queue:{ tick in
                        DispatchQueue.main.async { self.receive(tick) }
                    }) { value in
                        DispatchQueue.main.async { self.handleSample(value) }
                    }
                }
                DispatchQueue.main.async {
                    let started = self.tracking
                    if started { self.endTracking() }
                    self.busy = ""
                    self.sample = nil
                    switch result {
                    case .success:
                        if !check { self.library.endProfile(success:true) }
                        self.verified = true
                        self.status = check ? "Setup checked" : "Session ended"
                    case .failure(let error):
                        if started {
                            self.recovery = self.game?.previous != nil
                            self.library.endProfile(success:false)
                        }
                        self.verified = false
                        self.status = "Check your setup"
                        self.problem = error.localizedDescription
                    }
                }
            }
        } catch { problem = error.localizedDescription }
    }
}
