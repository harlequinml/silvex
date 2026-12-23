// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import UniformTypeIdentifiers

// A header check catches common selection errors. WinMac must still load the title.
struct GameFile: Equatable {
    let url: URL
    let size: Int
    let modified: Date
    let inode: UInt64

    static func choose(_ selection: URL) throws -> GameFile {
        let dir = selection.resolvingSymlinksInPath().standardizedFileURL
        guard try dir.resourceValues(forKeys:[.isDirectoryKey]).isDirectory == true else {
            return try inspect(dir)
        }
        let files = try FileManager.default.contentsOfDirectory(at:dir,includingPropertiesForKeys:[.isSymbolicLinkKey],
                                                               options:[.skipsHiddenFiles])
        let candidates = files.filter { $0.pathExtension.lowercased() == "exe" &&
            (try? $0.resourceValues(forKeys:[.isSymbolicLinkKey]).isSymbolicLink) == false }
        guard candidates.count == 1, let file = candidates.first else {
            throw Problem(candidates.isEmpty ? "No .exe here. Choose the extracted folder containing the main executable."
                          : "This folder contains several programs. Open it and select the main game .exe.")
        }
        return try inspect(file)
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
            throw Problem("This executable is too small in memory for the supported WinMac profile. Choose the main game executable.")
        }
        let name = url.deletingPathExtension().lastPathComponent.lowercased().filter { $0.isLetter || $0.isNumber }
        let archive = url.deletingLastPathComponent().appendingPathComponent("appdata0.rpf")
        if ["americas", "gta6", "gtavi", "grandtheftautovi", "grandtheftauto6"].contains(where:name.hasPrefix)
            || FileManager.default.fileExists(atPath:archive.path) {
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

enum Requirement: String {
    case brew, tools, rosetta, toolkit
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

enum Installer {
    static let root = Library.directory.appendingPathComponent("Engines/WinMac-1.2",isDirectory:true)
    static var ready: Bool { FileManager.default.fileExists(atPath:root.appendingPathComponent(".silvex-ready").path) }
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
    static func job(toolkit: URL?, bundle: URL = Job.resources) throws -> Job {
        let script = bundle.appendingPathComponent("install.zsh")
        guard FileManager.default.fileExists(atPath:script.path) else { throw Problem("Reinstall Silvex to restore the setup script.") }
        return Job(script:script,arguments:[],environment:toolkit.map { ["GPTK_DMG":$0.path] } ?? [:])
    }
    static func stage(_ line: String) -> String? {
        if line.hasPrefix("SX_STEP ") {
            let label = String(line.dropFirst(8))
            let allowed = ["Checking this Mac", "Downloading WinMac", "Applying controls and graphics patches",
                           "Verifying WinMac source", "Updating controller and performance support",
                           "Updating the Metal shader cache", "Adding frame timing support", "Adding smooth audio support", "Adding 60 Hz frame generation", "Installing build tools", "Checking the finished build"]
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
        } else if let link = URL(string:item.link) { NSWorkspace.shared.open(link) }
    }
    func chooseToolkit() {
        guard !locked else { return }
        let panel = NSOpenPanel()
        panel.message = "Choose the Game Porting Toolkit .dmg downloaded from Apple."
        panel.allowedContentTypes = [UTType(filenameExtension:"dmg") ?? .diskImage]
        panel.directoryURL = FileManager.default.urls(for:.downloadsDirectory,in:.userDomainMask).first
        guard panel.runModal() == .OK, let url = panel.url else { return }
        toolkit = url
        status = "Toolkit selected"
    }
    func install(play: Bool) {
        guard !locked, game?.linked != true else { return }
        if !Installer.ready, let capacity = try? FileManager.default.homeDirectoryForCurrentUser
            .resourceValues(forKeys:[.volumeAvailableCapacityKey]).volumeAvailableCapacity,
            capacity < 15 * 1_073_741_824 {
            problem = "WinMac setup needs 15 GB available. Your home drive has \(diskSpace)."
            return
        }
        do {
            let job = try Installer.job(toolkit:toolkit)
            let selected = play ? game : nil
            let original = try selected.map { try GameFile.inspect(URL(fileURLWithPath:$0.path)) }
            let detail = managed ? "Verify the managed source and rebuild WinMac components in place. Setup can install missing tools. Your game folder, Wine prefix and saves stay in place." : "Silvex downloads pinned WinMac source, installs build tools with Homebrew and Rust, and builds Wine in a separate folder. Allow about an hour and 15 GB free. Apple may ask you to sign in for the toolkit."
            let notice = selected.map { "\n\nAfter setup, Wine will run the following file and can access your files. Continue only if you own and trust this game.\n\n" + $0.path } ?? ""
            let title = needsMetalUpdate ? "Update WinMac for shader loading?" : needsPerformanceUpdate ? "Update WinMac for frame timing?" : needsAudioUpdate ? "Update WinMac for smoother audio?" : needsSmoothUpdate ? "Update WinMac for 60 Hz frame generation?" : (play ? "Set up WinMac and play?" : "Set up WinMac?")
            let action = needsMetalUpdate || needsPerformanceUpdate || needsAudioUpdate || needsSmoothUpdate ? (play ? "Update & Play" : "Update WinMac") : (play ? "Set up & Play" : "Install")
            guard confirm(title,detail+notice,button:action) else { return }
            page = .setup
            busy = "Setting up WinMac…"
            installing = true
            pendingGame = selected?.id
            autoPlay = play
            requirement = nil
            setupProgress = SetupProgress()
            let runID = UUID()
            setupID = runID
            showSetupPanel = false
            let monitor = SetupMonitor(root:Installer.root) { [weak self] snapshot in
                DispatchQueue.main.async {
                    guard let self, self.installing, self.setupID == runID else { return }
                    self.setupProgress = snapshot
                }
            }
            verified = false
            status = ""
            DispatchQueue.global(qos:.userInitiated).async {
                let result = Result {
                    try Session.run(job,output:{ line in
                        if line.hasPrefix("SX_ACTION "), let item = Requirement(rawValue:String(line.dropFirst(10))) {
                            DispatchQueue.main.async { self.requirement = item }
                        } else if let stage = Installer.stage(line) {
                            monitor.record(stage)
                        }
                    }) { _ in }
                    guard Installer.ready, Installer.hasMetalUpdate(at:Installer.root),
                          FileManager.default.fileExists(atPath:Installer.root.appendingPathComponent(".silvex-timing").path),
                          Installer.hasAudioUpdate(at:Installer.root), Installer.hasSmoothUpdate(at:Installer.root) else { throw Problem("WinMac setup did not finish. Retry from Setup.") }
                }
                monitor.stop()
                DispatchQueue.main.async {
                    guard self.setupID == runID else { return }
                    self.showSetupPanel = false
                    self.busy = ""
                    self.installing = false
                    defer { self.autoPlay = false }
                    switch result {
                    case .failure(let error):
                        self.status = "Setup paused"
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
