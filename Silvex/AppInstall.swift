// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

/// Silvex is installed by dragging it to Applications in Finder. It never copies itself:
/// a copy made by the app keeps the download's quarantine, and macOS can refuse to open it.
enum AppInstall {
    /// True when the app runs from the disk image, Downloads or a translocated path.
    static func isMisplaced(_ url: URL, home: URL) -> Bool {
        let parent = url.deletingLastPathComponent()
        if url.pathComponents.contains("AppTranslocation") { return true }
        if parent.path == home.appendingPathComponent("Downloads").path { return true }
        let shortcut = parent.appendingPathComponent("Applications").path
        return url.path.hasPrefix("/Volumes/")
            && (try? FileManager.default.destinationOfSymbolicLink(atPath:shortcut)) == "/Applications"
    }

    @MainActor static func explain() {
        Language.current = Language.saved
        NSApp.activate(ignoringOtherApps:true)
        let alert = NSAlert()
        alert.messageText = tr("Move Silvex to Applications first")
        alert.informativeText = tr("In Finder, drag Silvex onto the Applications folder. Then open it from Applications.\n\nYour games, saves and settings stay where they are.")
        alert.addButton(withTitle:tr("Open Applications"))
        alert.addButton(withTitle:tr("Quit")).keyEquivalent = "\u{1b}"
        if alert.runModal() == .alertFirstButtonReturn {
            NSWorkspace.shared.open(URL(fileURLWithPath:"/Applications"))
        }
        NSApp.terminate(nil)
    }
}
