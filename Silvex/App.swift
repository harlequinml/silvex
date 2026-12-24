// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SwiftUI
import Combine

@main @MainActor final class SilvexApp: NSObject, NSApplicationDelegate {
    var window: NSWindow!
    private var waitPanel: NSPanel?
    private var waitSubscription: AnyCancellable?
    private var setupSubscription: AnyCancellable?
    private var languageSubscription: AnyCancellable?
    private var setupPanel: NSPanel?
    private func showSetupProgress(_ visible: Bool) {
        guard visible else {
            setupPanel?.orderOut(nil)
            setupPanel = nil
            return
        }
        guard setupPanel == nil else { return }
        let panel = NSPanel(contentRect:NSRect(x:0,y:0,width:398,height:208),
                            styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.isMovableByWindowBackground = true
        panel.level = .floating
        panel.collectionBehavior = [.fullScreenAuxiliary,.moveToActiveSpace]
        panel.contentView = NSHostingView(rootView:SetupMiniView(store:store))
        if let frame = (window.screen ?? NSScreen.main)?.visibleFrame {
            panel.setFrameTopLeftPoint(NSPoint(x:frame.maxX-418,y:frame.maxY-18))
        }
        setupPanel = panel
        panel.orderFrontRegardless()
    }
    @objc private func openReleases() { Links.open(Links.releases) }
    @objc private func openHelp() { Links.open(Links.help) }
    @objc private func openCoffee() { Links.open(Links.coffee) }
    @objc private func didMinimize(_ notification: Notification) {
        if store.installing { store.showSetupPanel = true }
    }
    @objc private func didChangeVisibility(_ notification: Notification) {
        let unseen = !window.occlusionState.contains(.visible)
        if store.unseen != unseen { store.unseen = unseen }
    }
    func showWaitPanel(_ visible: Bool) {
        guard visible else {
            waitPanel?.orderOut(nil)
            waitPanel = nil
            return
        }
        guard waitPanel == nil else { return }
        let panel = NSPanel(contentRect:NSRect(x:0,y:0,width:398,height:137),
                            styleMask:[.nonactivatingPanel,.borderless],backing:.buffered,defer:false)
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hidesOnDeactivate = false
        panel.level = .floating
        panel.isMovableByWindowBackground = true
        panel.collectionBehavior = [.fullScreenAuxiliary,.moveToActiveSpace]
        panel.contentView = NSHostingView(rootView:ShaderPanel(store:store))
        if let frame = window.screen?.visibleFrame {
            panel.setFrameOrigin(NSPoint(x:frame.midX-199,y:frame.maxY-159))
        }
        waitPanel = panel
        panel.orderFrontRegardless()
    }
    var store: Store!
    static func main() {
        do { try run() }
        catch {
            FileHandle.standardError.write(Data(("Silvex: " + error.localizedDescription + "\n").utf8))
            exit(1)
        }
    }
    static func run() throws {
        let args = CommandLine.arguments
        if args.count == 3 && args[1] == "--backup-shaders" {
            guard let root = try Library.load().cacheRoot else { throw Problem("No shader cache is configured.") }
            let url = try ShaderCache.backup(root,into:URL(fileURLWithPath:args[2],isDirectory:true))
            let stats = try ShaderCache.measure(url)
            print("Verified",stats.files,"cache files,",stats.size,"in",url.lastPathComponent)
            return
        }
        if args.count == 2 && args[1] == "--check" {
            let lib = try Library.load()
            let job = try Job.make(lib, check:true)
            try Session.run(job) { _ in }
            print("Silvex setup checked. No game launched.")
            return
        }
        if args.count == 2 && args[1] == "--verify-library" {
            // Rehearse the upgrade only against a disposable copy.
            let fm = FileManager.default
            let folder = fm.temporaryDirectory.appendingPathComponent(UUID().uuidString)
            try fm.createDirectory(at:folder,withIntermediateDirectories:false,attributes:[.posixPermissions:0o700])
            defer { try? fm.removeItem(at:folder) }
            let copy = folder.appendingPathComponent("Library.json")
            try fm.copyItem(at:Library.file,to:copy)
            let before = try Library.load(from:copy)
            let after = try Library.openForUpgrade(at:copy)
            try after.save(to:copy)
            let reopened = try Library.load(from:copy)
            let encoder = JSONEncoder()
            encoder.outputFormatting = [.sortedKeys]
            var expected = before
            expected.format = 2
            guard try encoder.encode(expected) == encoder.encode(reopened),
                  before.cacheRoot == reopened.cacheRoot else { throw Problem("Library round-trip mismatch.") }
            print("Verified \(before.games.count) library entries, paths, options and cache location in an isolated copy.")
            return
        }
        let app = NSApplication.shared
        if args.count == 3 && args[1] == "--artwork" {
            try artwork(URL(fileURLWithPath:args[2]))
            return
        }
        let delegate = SilvexApp()
        app.setActivationPolicy(.regular)
        app.delegate = delegate
        withExtendedLifetime(delegate) { app.run() }
    }
    func applicationDidFinishLaunching(_ notification: Notification) {
        let source = Bundle.main.bundleURL
        let home = FileManager.default.homeDirectoryForCurrentUser
        if AppInstall.isMisplaced(source,home:home) {
            AppInstall.explain()
            return
        }
        // --preview <page>: example data only, for screenshots.
        let args = CommandLine.arguments
        if args.count == 3, args[1] == "--preview" {
            store = Store(preview:true)
            store.language = ProcessInfo.processInfo.environment["SILVEX_LANGUAGE"].flatMap(Language.init) ?? .english
            store.page = Page.allCases.first { $0.rawValue.lowercased() == args[2] } ?? .play
            store.library.graphics = store.profile(.find(7))
            if args[2] == "live" {
                store.page = .setup
                store.setupProgress = SetupProgress(phase:.wine,title:"Compiling Wine",elapsed:535,quiet:1,completed:3191,total:5189,estimate:164)
                store.installing = true
                store.busy = "Setting up WinMac…"
            }
            if args[2] == "installing" {
                store.page = .setup
                store.setupProgress = SetupProgress(packed:true,overall:46,phase:.wine,title:"Unpacking the engine",elapsed:9)
                store.installing = true
                store.busy = "Installing the engine…"
            }
            if args[2] == "benchmark" { store.page = .graphics; store.performanceOpen = true }
            if args[2] == "engine" {
                store.library = Library()
                store.packed = true
                store.absent = [.toolkit]
                store.page = .setup
            }
            if args[2] == "apps" {
                store.openApps = [OpenApp(id:1,name:"Browser",bytes:3_400_000_000,browser:true),OpenApp(id:2,name:"Chat",bytes:880_000_000,browser:false),OpenApp(id:3,name:"Music",bytes:410_000_000,browser:false)]
                store.appsToQuit = [1]
            }
            if args[2] == "welcome" { store.library = Library() }
        } else { store = Store() }
        let screen = NSHostingView(rootView:Dashboard(store:store))
        window = NSWindow(contentRect:NSRect(origin:.zero,size:Dashboard.size),styleMask:[.titled,.miniaturizable,.closable,.resizable,.fullSizeContentView],backing:.buffered,defer:false)
        window.title = "Silvex"
        window.titlebarAppearsTransparent = true
        window.titleVisibility = .hidden
        // An empty toolbar moves the window buttons inside the sidebar's round corner.
        window.toolbar = NSToolbar(identifier:"Silvex")
        window.toolbarStyle = .unified
        window.titlebarSeparatorStyle = .none
        window.appearance = NSAppearance(named:.darkAqua)
        window.backgroundColor = NSColor(srgbRed:26/255,green:26/255,blue:25/255,alpha:1)
        window.isReleasedWhenClosed = false
        window.contentMinSize = Dashboard.smallest
        window.collectionBehavior = .fullScreenPrimary
        window.isMovableByWindowBackground = true
        window.contentView = screen
        window.center()
        if !store.isPreview { window.setFrameAutosaveName("Silvex") }
        waitSubscription = store.$waiting.removeDuplicates().sink { [weak self] show in
            self?.showWaitPanel(show)
        }
        setupSubscription = store.$showSetupPanel.removeDuplicates().sink { [weak self] show in
            self?.showSetupProgress(show)
        }
        NotificationCenter.default.addObserver(self,selector:#selector(didMinimize(_:)),
                                                name:NSWindow.didMiniaturizeNotification,object:window)
        buildMenu()
        languageSubscription = store.$language.dropFirst().receive(on:DispatchQueue.main).sink { [weak self] _ in self?.buildMenu() }
        NotificationCenter.default.addObserver(self,selector:#selector(didChangeVisibility(_:)),
                                                name:NSWindow.didChangeOcclusionStateNotification,object:window)
        NSEvent.addLocalMonitorForEvents(matching:.keyDown) { [weak self] event in
            guard let self, event.window == self.window, NSApp.modalWindow == nil,
                  self.store.page == .play, !self.store.locked,
                  event.modifierFlags.intersection([.command,.option,.control,.shift]).isEmpty,
                  let digit = Int(event.charactersIgnoringModifiers ?? ""), (0...Preset.visible.count).contains(digit),
                  self.store.game?.supportsTuning != false else { return event }
            if digit == 0 { self.store.library.automatic = true } else { self.store.chooseProfile(Preset.visible[digit-1]) }
            return nil
        }
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps:true)
    }
    private func buildMenu() {
        let menu = NSMenu()
        let appMenu = NSMenu()
        appMenu.addItem(withTitle:tr("About Silvex"),action:#selector(NSApplication.orderFrontStandardAboutPanel(_:)),keyEquivalent:"")
        appMenu.addItem(withTitle:tr("See Releases…"),action:#selector(openReleases),keyEquivalent:"").target = self
        appMenu.addItem(withTitle:tr("Get Help on Telegram…"),action:#selector(openHelp),keyEquivalent:"").target = self
        appMenu.addItem(withTitle:tr("Buy Me a Coffee…"),action:#selector(openCoffee),keyEquivalent:"").target = self
        appMenu.addItem(.separator())
        appMenu.addItem(withTitle:tr("Hide Silvex"),action:#selector(NSApplication.hide(_:)),keyEquivalent:"h")
        appMenu.addItem(withTitle:tr("Quit Silvex"),action:#selector(NSApplication.terminate(_:)),keyEquivalent:"q")
        menu.addItem(withTitle:"", action:nil, keyEquivalent:"").submenu = appMenu
        let edit = NSMenu(title:tr("Edit"))
        for (title,selector,key) in [("Cut","cut:","x"),("Copy","copy:","c"),("Paste","paste:","v"),("Select All","selectAll:","a")] {
            edit.addItem(withTitle:tr(title),action:NSSelectorFromString(selector),keyEquivalent:key)
        }
        menu.addItem(withTitle:"", action:nil, keyEquivalent:"").submenu = edit
        let file = NSMenu(title:tr("Window"))
        file.addItem(withTitle:tr("Minimize"),action:#selector(NSWindow.performMiniaturize(_:)),keyEquivalent:"m")
        file.addItem(withTitle:tr("Zoom"),action:#selector(NSWindow.performZoom(_:)),keyEquivalent:"")
        file.addItem(withTitle:tr("Enter Full Screen"),action:#selector(NSWindow.toggleFullScreen(_:)),keyEquivalent:"f").keyEquivalentModifierMask = [.command,.control]
        file.addItem(withTitle:tr("Close"),action:#selector(NSWindow.performClose(_:)),keyEquivalent:"w")
        menu.addItem(withTitle:"", action:nil, keyEquivalent:"").submenu = file
        NSApp.mainMenu = menu
    }
    func applicationShouldHandleReopen(_ sender:NSApplication,hasVisibleWindows flag:Bool) -> Bool {
        window?.makeKeyAndOrderFront(nil)
        return true
    }
    func applicationDidBecomeActive(_ notification:Notification) { store?.checkSteps() }
    func applicationShouldTerminateAfterLastWindowClosed(_ sender:NSApplication) -> Bool { store?.locked == false }
    func applicationShouldTerminate(_ sender:NSApplication) -> NSApplication.TerminateReply {
        if store?.locked == true {
            window.makeKeyAndOrderFront(nil)
            store.problem = store.stopper == nil ? "Silvex is still busy. Try again in a moment." :
                "Stop \(store.preparing ? "preparing shaders" : "the game or setup") first, then quit Silvex. You can also minimize the window."
            return .terminateCancel
        }
        return .terminateNow
    }
    // Renders only example data, never a user's library or monitor readings.
    static func artwork(_ dir: URL) throws {
        let fm = FileManager.default
        let iconset = dir.appendingPathComponent("Silvex.iconset")
        try fm.createDirectory(at:iconset,withIntermediateDirectories:true)
        func write<V:View>(_ view: V, scale:CGFloat, file:URL) throws {
            let renderer = ImageRenderer(content:view)
            renderer.scale = scale
            guard let image = renderer.cgImage,
                  let data = NSBitmapImageRep(cgImage:image).representation(using:.png,properties:[:]) else {
                throw Problem("Unable to render \(file.lastPathComponent)")
            }
            try data.write(to:file,options:.atomic)
        }
        for size in [16,32,128,256,512] {
            for scale in [1,2] {
                let side=CGFloat(size)
                let icon = SilvexMark().frame(width:side*0.82,height:side*0.82).frame(width:side,height:side)
                let name = "icon_\(size)x\(size)" + (scale == 2 ? "@2x" : "") + ".png"
                try write(icon,scale:CGFloat(scale),file:iconset.appendingPathComponent(name))
            }
        }
    }
}
