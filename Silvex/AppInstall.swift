// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import Darwin

/// Only the app bundle is installed. Never open or migrate a library from the DMG.
struct AppInstall {
    static let identifier = "io.github.zidhuship.Silvex"
    struct Copy: Equatable {
        let version: String
        let build: Int
        let inode: UInt64
        var label: String { "\(version) (build \(build))" }

        func canReplace(_ installed: Copy) -> Bool {
            guard build >= installed.build else { return false }
            return installed.version.compare(version, options:.numeric) != .orderedDescending
        }

        init(at url: URL) throws {
            let fm = FileManager.default
            let attrs = try fm.attributesOfItem(atPath: url.path)
            let plist = url.appendingPathComponent("Contents/Info.plist")
            let executable = url.appendingPathComponent("Contents/MacOS/Silvex")
            guard attrs[.type] as? FileAttributeType == .typeDirectory,
                  let id = attrs[.systemFileNumber] as? NSNumber,
                  let data = try? Data(contentsOf: plist),
                  let info = try? PropertyListSerialization.propertyList(from: data, format: nil) as? [String:Any],
                  info["CFBundleIdentifier"] as? String == AppInstall.identifier,
                  info["CFBundleExecutable"] as? String == "Silvex",
                  let v = info["CFBundleShortVersionString"] as? String, !v.isEmpty,
                  let number = info["CFBundleVersion"] as? String, let b = Int(number),
                  fm.isExecutableFile(atPath: executable.path) else {
                throw Problem("An unexpected file or shortcut is in the way at \(url.path). Review it in Finder first.")
            }
            version = v
            build = b
            inode = id.uint64Value
        }
    }
    let source: URL
    let incoming: Copy
    let target: URL
    let existing: Copy?
    private let folders: [URL]
    var action: String { existing == nil ? "Install" : "Replace" }

    static func isInstaller(_ url: URL, home: URL) -> Bool {
        let parent = url.deletingLastPathComponent()
        return url.pathComponents.contains("AppTranslocation")
            || parent.path == home.appendingPathComponent("Downloads").path
            || (url.path.hasPrefix("/Volumes/") &&
                FileManager.default.fileExists(atPath:parent.appendingPathComponent("Install Silvex.txt").path))
    }

    init(source: URL, folders: [URL]) throws {
        self.source = source
        self.folders = folders
        incoming = try Copy(at:source)
        let fm = FileManager.default
        var found: [(URL, Copy)] = []
        for folder in folders {
            let url = folder.appendingPathComponent("Silvex.app")
            do {
                let copy = try Copy(at:url)
                if !found.contains(where: { $0.0.resolvingSymlinksInPath().path == url.resolvingSymlinksInPath().path }) {
                    found.append((url,copy))
                }
            } catch CocoaError.fileReadNoSuchFile { continue }
              catch CocoaError.fileNoSuchFile { continue }
        }
        guard found.count <= 1 else {
            throw Problem("Two installations already exist. Keep the one you use and move the other app to Trash in Finder, then reopen the installer.\n\n" + found.map { $0.0.path }.joined(separator:"\n"))
        }
        if let (url, copy) = found.first {
            guard incoming.canReplace(copy) else {
                throw Problem("Silvex \(copy.label) is newer. Open \(url.path) instead.")
            }
            target = url
            existing = copy
        } else {
            guard let folder = folders.first(where: { fm.isWritableFile(atPath:$0.path) }) ?? folders.last else {
                throw Problem("No Applications folder is available.")
            }
            target = folder.appendingPathComponent("Silvex.app")
            existing = nil
        }
    }

    func apply(isRunning: () -> Bool, verify: (URL) throws -> Void) throws {
        let fm = FileManager.default
        let parent = target.deletingLastPathComponent()
        try fm.createDirectory(at:parent, withIntermediateDirectories:true)
        guard fm.isWritableFile(atPath:parent.path) else {
            throw Problem("Ask an administrator to replace \(target.path) in Finder. Keep the same folder.")
        }
        if existing != nil { try verify(target) }
        let stage = parent.appendingPathComponent(".Silvex-\(UUID().uuidString).noindex")
        try fm.createDirectory(at:stage, withIntermediateDirectories:false, attributes:[.posixPermissions:0o700])
        defer { try? fm.removeItem(at:stage) }
        let app = stage.appendingPathComponent("Silvex.app")
        try fm.copyItem(at:source,to:app)
        try verify(app)
        let staged = try Copy(at:app)
        // The user may have rearranged Applications while the alert was visible.
        let latest = try AppInstall(source:source,folders:folders)
        guard latest.target.path == target.path, latest.existing == existing, latest.incoming == incoming,
              staged.build == incoming.build, staged.version == incoming.version else {
            throw Problem("The installation changed. Reopen the disk image and try again.")
        }
        guard !isRunning() else { throw Problem("Quit the game and Silvex, then try again.") }
        // Same-volume atomic commit. Never clobber a new file on a fresh install.
        let mode = existing == nil ? RENAME_EXCL : RENAME_SWAP
        guard renamex_np(app.path,target.path,UInt32(mode)) == 0 else {
            let reason = String(cString:strerror(errno))
            throw Problem("Could not install at \(target.path). \(reason)")
        }
    }

    static func verifySignature(_ url: URL) throws {
        let check = Process()
        check.executableURL = URL(fileURLWithPath:"/usr/bin/codesign")
        check.arguments = ["--verify","--deep","--strict",url.path]
        try check.run()
        check.waitUntilExit()
        guard check.terminationStatus == 0 else {
            throw Problem("The code signature check failed for \(url.path). Check your download and the installed copy in Finder.")
        }
    }

    @MainActor static func present(source: URL, home: URL) {
        NSApp.activate(ignoringOtherApps:true)
        do {
            guard !CommandLine.arguments.contains("--just-installed") else {
                throw Problem("Eject the installer and open Silvex from Applications.")
            }
            let plan = try AppInstall(source:source, folders:[
                URL(fileURLWithPath:"/Applications"), home.appendingPathComponent("Applications")
            ])
            let prompt = NSAlert()
            prompt.messageText = plan.existing.map { "Replace Silvex \($0.label)?" } ?? "Install Silvex?"
            prompt.informativeText = "Silvex \(plan.incoming.label) will open from\n\(plan.target.path)\n\nOnly the launcher will be installed. Your games, saves and settings stay in place."
            prompt.addButton(withTitle:plan.action)
            prompt.addButton(withTitle:"Cancel").keyEquivalent = "\u{1b}"
            guard prompt.runModal() == .alertFirstButtonReturn else { NSApp.terminate(nil); return }
            try plan.apply(isRunning:{
                NSRunningApplication.runningApplications(withBundleIdentifier:identifier).contains {
                    $0.processIdentifier != ProcessInfo.processInfo.processIdentifier && !$0.isTerminated
                }
            }, verify:verifySignature)
            let options = NSWorkspace.OpenConfiguration()
            options.createsNewApplicationInstance = true
            options.arguments = ["--just-installed"]
            NSWorkspace.shared.openApplication(at:plan.target, configuration:options) { _, error in
                DispatchQueue.main.async {
                    if error != nil {
                        NSWorkspace.shared.activateFileViewerSelecting([plan.target])
                        NSAlert(error:Problem("Silvex was installed. Open \(plan.target.path) in Finder.")).runModal()
                    }
                    NSApp.terminate(nil)
                }
            }
        } catch {
            NSAlert(error:error).runModal()
            NSApp.terminate(nil)
        }
    }
}
