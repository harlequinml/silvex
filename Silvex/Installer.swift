// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import UniformTypeIdentifiers

// A header check catches common selection errors. WinMac must still load the title.
struct GameFile: Equatable {
    let url: URL
    let size: Int
    let modified: Date
    let inode: UInt64

    /// Takes the game's folder, the folder around it, or any program in it, and finds the game itself.
    static func choose(_ selection: URL) throws -> GameFile {
        let chosen = selection.resolvingSymlinksInPath().standardizedFileURL
        if try chosen.resourceValues(forKeys:[.isDirectoryKey]).isDirectory == true {
            let here = programs(in:chosen)
            if here.count == 1, let file = try? inspect(here[0]) { return file }
            let fits = matches(around:chosen,above:!here.isEmpty)
            if fits.count == 1 { return fits[0] }
            if here.count == 1 { return try inspect(here[0]) }
            throw Problem(fits.count > 1 ? "There is more than one game here. Open the folder of the one you want and select its main .exe."
                          : here.isEmpty ? "The game was not found in this folder. Choose the extracted folder that has the main .exe and the .rpf files."
                          : "This folder contains several programs. Open it and select the main game .exe.")
        }
        do { return try inspect(chosen) } catch {
            // Often a launcher or an installer was picked, and the game is in the same folder or the one beside it.
            guard chosen.pathExtension.lowercased() == "exe" else { throw error }
            let fits = matches(around:chosen.deletingLastPathComponent(),above:true)
            if fits.count == 1 { return fits[0] }
            throw error
        }
    }
    private static func list(_ dir: URL) -> [URL] {
        (try? FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:[.isSymbolicLinkKey,.isDirectoryKey],options:[.skipsHiddenFiles,.skipsPackageDescendants])) ?? []
    }
    private static func programs(in dir: URL) -> [URL] {
        list(dir).filter { $0.pathExtension.lowercased() == "exe" && (try? $0.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink) == false }
    }
    private static func folders(in dir: URL) -> [URL] {
        list(dir).filter {
            let kind = try? $0.resourceValues(forKeys:[.isSymbolicLinkKey,.isDirectoryKey])
            return kind?.isDirectory == true && kind?.isSymbolicLink == false && $0.pathExtension.lowercased() != "app"
        }
    }
    /// Games in a folder and two levels below it. With `above`, also in the folders beside it, unless
    /// those are the player's own Downloads, Desktop and the like.
    private static func matches(around dir: URL, above: Bool) -> [GameFile] {
        var places = [dir]
        let inside = folders(in:dir)
        places += inside + inside.prefix(50).flatMap(folders)
        let parent = dir.deletingLastPathComponent().standardizedFileURL
        let home = FileManager.default.homeDirectoryForCurrentUser.standardizedFileURL
        let shared = [home.path,"/","/Users","/Volumes","/Applications"] + ["Downloads","Desktop","Documents","Movies","Music","Pictures","Library"].map { home.appendingPathComponent($0).path }
        if above, !shared.contains(parent.path), !shared.contains(dir.path) { places += [parent] + folders(in:parent) }
        var seen = Set<String>()
        return places.prefix(400).filter { seen.insert($0.path).inserted }.flatMap(programs).compactMap { try? inspect($0) }
    }

    static func inspect(_ file: URL) throws -> GameFile {
        let url = file.standardizedFileURL
        guard url.pathExtension.lowercased() == "exe", !url.path.contains("\n"),
              url.resolvingSymlinksInPath().path == url.path,
              !url.path.hasPrefix(Library.directory.path + "/") else {
            throw Problem("Choose a local .exe outside Silvex from a game you own.")
        }
        let info = try url.resourceValues(forKeys:[.isRegularFileKey,.fileSizeKey,.contentModificationDateKey])
        let invalid = Problem("Choose the original 64-bit x86 game executable. This file has an unsupported or incomplete header.")
        guard info.isRegularFile == true, let size = info.fileSize, size >= 64,
              let modified = info.contentModificationDate else { throw invalid }
        let handle = try FileHandle(forReadingFrom:url)
        defer { try? handle.close() }
        guard let dos = try handle.read(upToCount:64), dos.count == 64, dos.starts(with:[77,90]) else { throw invalid }
        let offset = dos[60..<64].reversed().reduce(0) { ($0 << 8) | Int($1) }
        guard offset >= 64, offset <= size - 84 else { throw invalid }
        try handle.seek(toOffset:UInt64(offset))
        guard let pe = try handle.read(upToCount:84), pe.count == 84,
              pe.starts(with:[80,69,0,0,0x64,0x86]), pe[22] & 2 != 0, pe[23] & 0x20 == 0,
              pe[24] == 0x0b, pe[25] == 2 else { throw invalid }
        // This WinMac build reads fixed title locations (see winmac-game/src/hooks.rs).
        // Check the PE SizeOfImage, which can differ substantially from the file size.
        let imageSize = pe[80..<84].reversed().reduce(0) { ($0 << 8) | Int($1) }
        guard imageSize >= 0x513_F308 else {
            throw Problem("\u{201C}\(url.lastPathComponent)\u{201D} is not the game itself. It may be a launcher or an installer, or a version of the game that Silvex does not support. Choose the large .exe that is in the same folder as the .rpf files.")
        }
        let folder = url.deletingLastPathComponent()
        let archive = folder.appendingPathComponent("appdata0.rpf")
        // A game with .rpf archives cannot start without this one.
        if (try? FileManager.default.contentsOfDirectory(atPath:folder.path))?.contains(where:{ $0.lowercased().hasSuffix(".rpf") }) == true {
            guard (try? archive.resourceValues(forKeys:[.isRegularFileKey]).isRegularFile) == true,
                  archive.resolvingSymlinksInPath().path == archive.path else {
                throw Problem("The startup file appdata0.rpf must be beside the game executable. Select the complete extracted game folder.")
            }
            let data = try FileHandle(forReadingFrom:archive)
            defer { try? data.close() }
            guard try data.read(upToCount:4) == Data("9FPR".utf8) else {
                throw Problem("The appdata0.rpf header is invalid. Check the files from your original game package.")
            }
        }
        let attrs = try FileManager.default.attributesOfItem(atPath:url.path)
        return GameFile(url:url,size:size,modified:modified,inode:(attrs[.systemFileNumber] as? NSNumber)?.uint64Value ?? 0)
    }
}

enum Requirement: String, CaseIterable {
    case tools, rosetta, brew, toolkit
    var name: String {
        switch self {
        case .tools: return "Apple's Command Line Tools"
        case .rosetta: return "Rosetta"
        case .brew: return "Homebrew"
        case .toolkit: return "Apple's Game Porting Toolkit"
        }
    }
    var help: String {
        switch self {
        case .tools: return "Click Install, then follow Apple's window."
        case .rosetta: return "Copies Apple's install command. Paste it into Terminal and press Return."
        case .brew: return "Download the .pkg file from the page that opens, then run it."
        case .toolkit: return "Sign in to Apple, download the .dmg, then choose it here."
        }
    }
    var title: String {
        switch self {
        case .brew: return "Install Homebrew"
        case .tools: return "Install Command Line Tools"
        case .rosetta: return "Install Rosetta"
        case .toolkit: return "Select Apple’s Game Porting Toolkit"
        }
    }
    var link: String {
        switch self {
        case .brew: return "https://github.com/Homebrew/brew/releases/latest"
        case .rosetta: return "https://support.apple.com/en-us/102527"
        case .toolkit: return "https://developer.apple.com/download/all/?q=game%20porting%20toolkit"
        case .tools: return "https://developer.apple.com/xcode/resources/"
        }
    }
}

/// The ready-built engine inside the app, as described by Engine.txt.
struct PackedEngine: Equatable {
    let version: String
    let macOS: OperatingSystemVersion
    static func == (a: PackedEngine, b: PackedEngine) -> Bool { a.version == b.version }

    init?(_ text: String) {
        var facts = [Substring:Substring]()
        for line in text.split(separator:"\n") {
            let pair = line.split(separator:"=",maxSplits:1)
            if pair.count == 2 { facts[pair[0]] = pair[1] }
        }
        let numbers = (facts["macos"] ?? "").split(separator:".").compactMap { Int($0) }
        guard let version = facts["version"], numbers.count == 2, facts["sha256"]?.count == 64 else { return nil }
        self.version = String(version)
        macOS = OperatingSystemVersion(majorVersion:numbers[0],minorVersion:numbers[1],patchVersion:0)
    }
    /// Nil when this copy of Silvex has no engine, this macOS is too old for it, or an engine was built on this Mac.
    static func usable(bundle: URL = Job.resources, root: URL = Installer.root) -> PackedEngine? {
        let fm = FileManager.default
        guard let text = try? String(contentsOf:bundle.appendingPathComponent("Engine.txt"),encoding:.utf8),
              let engine = PackedEngine(text), ProcessInfo.processInfo.isOperatingSystemAtLeast(engine.macOS),
              fm.fileExists(atPath:bundle.appendingPathComponent("Engine.tar.xz").path),
              !fm.fileExists(atPath:root.path) || fm.fileExists(atPath:root.appendingPathComponent(".silvex-prebuilt").path)
        else { return nil }
        return engine
    }
}

enum Installer {
    /// The engine Silvex built or unpacked before 1.1. It stays as it is when the new one is installed.
    static let previous = Library.directory.appendingPathComponent("Engines/WinMac-1.2",isDirectory:true)
    /// A copy of Silvex without a packed engine builds the earlier one from source.
    static let root = FileManager.default.fileExists(atPath:Job.resources.appendingPathComponent("Engine.txt").path)
        ? Library.directory.appendingPathComponent("Engines/WinMac-1.3",isDirectory:true) : previous
    /// Apple's files can come from the earlier engine, so an update asks for no download.
    static var inherits: Bool {
        root != previous && FileManager.default.fileExists(atPath:previous.appendingPathComponent("target/wine-cx/lib/external/D3DMetal.framework").path)
    }
    static var ready: Bool { FileManager.default.fileExists(atPath:root.appendingPathComponent(".silvex-ready").path) }
    /// Setup of the ready-built engine began and did not reach its end, so its files may be a mix of two builds.
    static func unfinished(at folder: URL) -> Bool {
        func has(_ name: String) -> Bool { FileManager.default.fileExists(atPath:folder.appendingPathComponent(name).path) }
        return has(".silvex-prebuilt") && !has(".silvex-ready")
    }
    /// Apple's files are in the engine. The ready-built one also marks a finished copy.
    static func hasAppleFiles(at folder: URL, packed: Bool) -> Bool {
        let wine = folder.appendingPathComponent("target/wine-cx")
        return (["lib/external/D3DMetal.framework"] + (packed ? [".apple-added"] : [])).allSatisfy {
            FileManager.default.fileExists(atPath:wine.appendingPathComponent($0).path)
        }
    }
    static func hasMetalUpdate(at folder: URL) -> Bool {
        let fm = FileManager.default
        return fm.fileExists(atPath:folder.appendingPathComponent(".silvex-metal-ir").path)
            && fm.fileExists(atPath:folder.appendingPathComponent("target/metal/x86_64-unix/winmac_metal.so").path)
    }
    static func hasAudioUpdate(at folder: URL) -> Bool {
        FileManager.default.fileExists(atPath:folder.appendingPathComponent(".silvex-audio").path)
    }
    static func hasSmoothUpdate(at folder: URL) -> Bool {
        FileManager.default.fileExists(atPath:folder.appendingPathComponent(".silvex-smooth").path)
    }
    /// Steadier frames, for engines built from source. The ready-built engine has its own version number.
    static func hasSteadyUpdate(at folder: URL) -> Bool {
        ["steady","prebuilt"].contains { FileManager.default.fileExists(atPath:folder.appendingPathComponent(".silvex-"+$0).path) }
    }
    static func job(toolkit: URL?, bundle: URL = Job.resources) throws -> Job {
        let script = bundle.appendingPathComponent(PackedEngine.usable(bundle:bundle) != nil ? "engine.zsh" : "install.zsh")
        guard FileManager.default.fileExists(atPath:script.path) else { throw Problem("Reinstall Silvex to restore the setup script.") }
        return Job(script:script,arguments:[],environment:toolkit.map { ["GPTK_DMG":$0.path] } ?? [:])
    }
    static func steps(packed: Bool) -> [Requirement] { packed ? [.rosetta,.toolkit] : Requirement.allCases }
    /// The same tests engine.zsh and install.zsh make, so a finished checklist means setup can start.
    static func missing(toolkit: URL?, packed: Bool) -> Set<Requirement> {
        func passes(_ tool: String, _ arguments: [String]) -> Bool {
            let process = Process()
            process.executableURL = URL(fileURLWithPath:tool)
            process.arguments = arguments
            process.standardOutput = FileHandle.nullDevice
            process.standardError = FileHandle.nullDevice
            guard (try? process.run()) != nil else { return false }
            process.waitUntilExit()
            return process.terminationStatus == 0
        }
        let fm = FileManager.default
        var result = Set<Requirement>()
        if !packed && !passes("/usr/bin/xcode-select",["-p"]) { result.insert(.tools) }
        if !passes("/usr/bin/arch",["-x86_64","/usr/bin/true"]) { result.insert(.rosetta) }
        if !packed && !fm.isExecutableFile(atPath:"/opt/homebrew/bin/brew") { result.insert(.brew) }
        if !hasAppleFiles(at:root,packed:packed) && !(packed && inherits) && !(toolkit.map { fm.fileExists(atPath:$0.path) } ?? false) { result.insert(.toolkit) }
        return result
    }
    static func percent(_ line: String) -> Int? {
        guard line.hasPrefix("SX_PERCENT "), let value = Int(line.dropFirst(11)), (0...100).contains(value) else { return nil }
        return value
    }
    static func stage(_ line: String) -> String? {
        if line.hasPrefix("SX_STEP ") {
            let label = String(line.dropFirst(8))
            let allowed = ["Checking this Mac", "Downloading WinMac", "Applying controls and graphics patches",
                           "Verifying WinMac source", "Updating controller and performance support",
                           "Updating the Metal shader cache", "Adding frame timing support", "Adding smooth audio support", "Adding 60 Hz frame generation", "Updating the engine source", "Installing build tools", "Checking the finished build"] + SetupPhase.packedSteps.map(\.step)
            return allowed.contains(label) ? label : nil
        }
        if line.contains("building the x86_64 libraries") { return "Building libraries" }
        if line.contains("setting up Rust") { return "Preparing Rust" }
        if line.contains("building CrossOver Wine") { return "Building Wine" }
        if line.contains("rebuilding Wine") { return "Updating Wine" }
        if line.contains("adding D3DMetal") || line.contains("D3DMetal already added") { return "Preparing Apple graphics" }
        if line.contains("building WinMac") { return "Building WinMac" }
        if line.contains("building the Metal bridge") { return "Building the Metal bridge" }
        return nil
    }
}

extension Store {
    func openRequirement(_ item: Requirement) {
        guard !locked else { return }
        if item == .tools {
            let process = Process()
            process.executableURL = URL(fileURLWithPath:"/usr/bin/xcode-select")
            process.arguments = ["--install"]
            do { try process.run() } catch { problem = error.localizedDescription }
        } else if item == .rosetta {
            NSPasteboard.general.clearContents()
            NSPasteboard.general.setString("softwareupdate --install-rosetta",forType:.string)
            NSWorkspace.shared.open(URL(fileURLWithPath:"/System/Applications/Utilities/Terminal.app"))
        } else if let link = URL(string:item.link) { NSWorkspace.shared.open(link) }
    }
    func chooseToolkit() {
        guard !locked else { return }
        let panel = NSOpenPanel()
        panel.message = tr("Choose the Game Porting Toolkit .dmg downloaded from Apple.")
        panel.allowedContentTypes = [UTType(filenameExtension:"dmg") ?? .diskImage]
        panel.directoryURL = FileManager.default.urls(for:.downloadsDirectory,in:.userDomainMask).first
        guard panel.runModal() == .OK, let url = panel.url else { return }
        toolkit = url
        status = "Toolkit selected"
        checkSteps()
    }
    /// Looks for the tools setup needs, away from the main thread.
    func checkSteps() {
        guard !isPreview, needsEngine, !locked else { return }
        let selected = toolkit
        DispatchQueue.global(qos:.userInitiated).async {
            let packed = PackedEngine.usable() != nil
            let found = Installer.missing(toolkit:selected,packed:packed)
            DispatchQueue.main.async {
                guard self.toolkit == selected else { return }
                if self.packed != packed { self.packed = packed }
                if self.absent != found { self.absent = found }
            }
        }
    }
    func install(play: Bool) {
        guard !locked, game?.linked != true else { return }
        let packed = PackedEngine.usable() != nil
        let space = packed ? 2 : 15
        if !Installer.ready, let capacity = try? FileManager.default.homeDirectoryForCurrentUser
            .resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity,
            capacity < space * 1_073_741_824 {
            problem = "WinMac setup needs \(space) GB available. Your home drive has \(diskSpace)."
            return
        }
        do {
            let job = try Installer.job(toolkit:toolkit)
            let selected = play ? game : nil
            let original = try selected.map { try GameFile.inspect(URL(fileURLWithPath:$0.path)) }
            let detail = packed ? (engineUpdate != nil ? "Silvex replaces the engine files with the newer build it came with. Your games, saves and finished shaders stay in place. This takes about a minute." : managed ? "Silvex puts the engine files back. Your games and saves stay in place." : outdated ? "Silvex unpacks its new engine beside the one you have, and copies your saves to it. The old engine and its saves stay where they are. This takes about a minute and 2 GB." : "Silvex unpacks the engine that came with it and adds Apple's graphics from your toolkit. This takes about a minute and 2 GB.") : managed ? "Verify the managed source and rebuild WinMac components in place. Setup can install missing tools. Your game folder, Wine prefix and saves stay in place." : "Silvex downloads pinned WinMac source, installs build tools with Homebrew and Rust, and builds Wine in a separate folder. Allow about an hour and 15 GB free. Apple may ask you to sign in for the toolkit."
            let notice = selected.map { "\n\nAfter setup, Wine will run the following file and can access your files. Continue only if you own and trust this game.\n\n" + $0.path } ?? ""
            let title = packed ? (engineUpdate != nil ? "Update the engine?" : managed ? "Repair the engine?" : outdated ? "Update the engine?" : play ? "Install the engine and play?" : "Install the engine?") : needsMetalUpdate ? "Update WinMac for shader loading?" : needsPerformanceUpdate ? "Update WinMac for frame timing?" : needsAudioUpdate ? "Update WinMac for smoother audio?" : needsSmoothUpdate ? "Update WinMac for 60 Hz frame generation?" : needsSteadyUpdate ? "Update WinMac for steadier frames?" : (play ? "Download WinMac and play?" : managed ? "Set up WinMac?" : "Download WinMac?")
            let action = packed ? (engineUpdate != nil ? "Update" : managed ? "Repair" : outdated ? "Update" : play ? "Install & Play" : "Install") : needsMetalUpdate || needsPerformanceUpdate || needsAudioUpdate || needsSmoothUpdate || needsSteadyUpdate ? (play ? "Update & Play" : "Update WinMac") : (play ? "Download & Play" : managed ? "Install" : "Download")
            guard confirm(title,detail+notice,button:action) else { return }
            page = .setup
            busy = packed ? "Installing the engine…" : "Setting up WinMac…"
            installing = true
            pendingGame = selected?.id
            autoPlay = play
            requirement = nil
            setupProgress = SetupProgress(packed:packed)
            let runID = UUID()
            setupID = runID
            showSetupPanel = false
            let monitor = SetupMonitor(root:Installer.root,packed:packed) { [weak self] snapshot in
                DispatchQueue.main.async {
                    guard let self, self.installing, self.setupID == runID else { return }
                    self.setupProgress = snapshot
                }
            }
            verified = false
            status = ""
            let stopper = beginRun()
            DispatchQueue.global(qos:.userInitiated).async {
                let result = Result {
                    try Session.run(job,stop:stopper,output:{ line in
                        if line.hasPrefix("SX_ACTION "), let item = Requirement(rawValue:String(line.dropFirst(10))) {
                            DispatchQueue.main.async { self.requirement = item }
                        } else if let percent = Installer.percent(line) {
                            monitor.record(percent:percent)
                        } else if let stage = Installer.stage(line) {
                            monitor.record(stage)
                        }
                    }) { _ in }
                    guard Installer.ready, Installer.hasMetalUpdate(at:Installer.root),
                          FileManager.default.fileExists(atPath:Installer.root.appendingPathComponent(".silvex-timing").path),
                          Installer.hasAudioUpdate(at:Installer.root), Installer.hasSmoothUpdate(at:Installer.root), Installer.hasSteadyUpdate(at:Installer.root) else { throw Problem("WinMac setup did not finish. Retry from Setup.") }
                }
                monitor.stop()
                DispatchQueue.main.async {
                    guard self.setupID == runID else { return }
                    self.showSetupPanel = false
                    self.endRun()
                    self.busy = ""
                    self.installing = false
                    defer { self.autoPlay = false }
                    switch result {
                    case .failure(let error) where error is Stopped:
                        self.status = "Setup stopped"
                        self.pendingGame = nil
                        self.checkSteps()
                    case .failure(let error):
                        self.status = "Setup paused"
                        self.checkSteps()
                        if self.requirement == nil {
                            if self.toolkit != nil { self.requirement = .toolkit }
                            self.problem = error.localizedDescription
                        }
                    case .success:
                        self.useEngine(Installer.root)
                        self.verified = true
                        self.status = "WinMac ready"
                        self.page = .play
                        guard self.autoPlay, let selected, let original else { return }
                        guard self.game?.id == selected.id, self.game?.path == selected.path,
                              (try? GameFile.inspect(original.url)) == original else {
                            self.problem = "Game selection changed during setup. Select your game again."
                            return
                        }
                        self.launch(approved:original)
                    }
                }
            }
        } catch { problem = error.localizedDescription }
    }
}
