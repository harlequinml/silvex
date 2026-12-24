// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

struct SetupPage: View {
    @ObservedObject var store: Store
    private func entry<Content:View>(_ title:String,_ detail:String,@ViewBuilder actions:()->Content) -> some View {
        let controls = actions()
        return Row(title:title,detail:detail) { controls.glassButton() }.help(tr(detail))
    }
    var body: some View {
        let linked = store.game?.linked == true
        let saves = store.game?.saves ?? ""
        let modern = store.modernEngine
        return PageView(title:"Setup",detail:linked ? "This game uses its own launcher." : store.needsEngine ? "Silvex needs the WinMac engine to run games. Follow the steps to get it." : "Updates keep your games and saves.") {
            Text(tr:store.diskSpace).font(.system(size:13)).foregroundStyle(Color.soft)
        } content: {
            Heading("Language","globe")
            Row(title:"Language",detail:"For Silvex itself. Your game keeps its own language.") { LanguageMenu(store:store) }
            if store.needsEngine { EngineSteps(store:store) } else {
                Heading("Engine","cpu.fill")
                if let item = store.requirement, !linked {
                    entry(item.title,item == .toolkit ? (store.toolkit?.lastPathComponent ?? item.help) : item.help) {
                        Button(tr(item == .tools || item == .rosetta ? "Install" : "Open Page")) { store.openRequirement(item) }
                        if item == .toolkit { Button(tr("Choose .dmg")) { store.chooseToolkit() } }
                        Button(tr(store.pendingGame == nil ? "Retry" : "Retry & Play")) { store.install(play:store.pendingGame != nil && store.pendingGame == store.game?.id) }
                            .disabled(item == .toolkit && store.toolkit == nil)
                    }.disabled(store.locked)
                }
                entry("Engine",linked ? "Existing launcher, with restricted file access and no network" :
                        (store.engineUnfinished ? "Setup did not finish. Finish it to play. It takes about a minute." : store.needsPerformanceUpdate ? "Optional update for 1% lows and 30 / 40 FPS pacing." : store.needsAudioUpdate ? "Update available for smoother audio." : store.needsSmoothUpdate ? "Update available for 60 Hz frame generation." : store.needsSteadyUpdate ? "Update available for steadier frames and less memory." : store.engineUpdate != nil ? "A newer build is ready, with better water. It takes about a minute." : store.outdated ? "A new engine is ready: the game's full picture, 2x to 4x frame generation and any frame rate." : store.library.engine)) {
                    if !linked {
                        if store.requirement == nil {
                            if store.engineUnfinished {
                                Button(tr("Finish Setup")) { store.install(play:false) }
                            } else if store.outdated || store.engineUpdate != nil {
                                Button(tr("Update Engine")) { store.install(play:false) }
                            } else if store.managed {
                                Button(tr(store.needsMetalUpdate || store.needsPerformanceUpdate || store.needsAudioUpdate || store.needsSmoothUpdate || store.needsSteadyUpdate || !store.enhanced ? "Update WinMac" : "Repair")) { store.install(play:false) }
                            }
                        }
                        Button(tr("Choose Folder")) { store.chooseEngine() }
                    }
                    if !store.needsMetalUpdate { Button(tr("Check Setup")) { store.launch(check:true) } }
                }.disabled(store.locked)
                Heading("Game and saves","externaldrive.fill")
            }
            entry(store.game?.name ?? "Local game",linked ? "Linked game from an unverified source" :
                (store.game?.path ?? "Choose your own game folder or .exe.")) {
                if linked {
                    Text(tr:"Ask first").font(.system(size:12)).foregroundStyle(Color.soft); Toggle(tr("Ask before play"),isOn:Binding(
                        get:{ store.game?.directPlay != true },
                        set:{ store.setAskBeforePlay($0) }
                    )).toggleStyle(.switch).padding(.trailing,10)
                        .help(tr("Ask for confirmation on the first launch of this linked game each session."))
                }
                if store.game != nil { Button(tr("Rename")) { store.rename() } }
                if store.game != nil && !linked { Button(tr("Locate…")) { store.locate() }; Button(tr("Remove")) { store.remove() } }
                Button(tr("Add Game")) { store.add() }
            }.disabled(store.locked)
            entry("Saves",store.game == nil ? "You do not need any saves to play." : modern ? (store.hasSaves ? "Kept by Silvex for every game." : "None yet. The game makes its first save as you play.") : saves.isEmpty ? "You can play without choosing one. It is only for backups." : saves) {
                if modern ? store.game != nil : !saves.isEmpty {
                    Text(tr:"Back up before playing").font(.system(size:12)).foregroundStyle(Color.soft); Toggle(tr("Before play"),isOn:Binding(get:{store.game?.automaticBackup == true},
                         set:{flag in store.library.edit { $0.automaticBackup = flag }})).toggleStyle(.switch)
                        .help(tr("Keeps the ten newest copies on this Mac, each one checked. Older ones go to the Trash. Originals are left in place."))
                    Button(tr("Show backups")) {
                        let folder = Library.directory.appendingPathComponent("Backups")
                        NSWorkspace.shared.open(FileManager.default.fileExists(atPath:folder.path) ? folder : Library.directory)
                    }
                }
                if modern { Button(tr("Show in Finder")) { store.showSaves() } } else { Button(tr("Choose Saves")) { store.chooseSaves() }.disabled(store.game == nil) }
                Button(tr("Back Up…")) { store.backup() }.disabled(!store.hasSaves)
            }.disabled(store.locked)
            Heading("About","info.circle.fill")
            entry("Silvex \(Dashboard.version)","Build \(Dashboard.build). New versions are listed on GitHub.") {
                Button(tr("See Releases")) { Links.open(Links.releases) }
            }
            entry("Setup guide","Requirements, game compatibility and troubleshooting.") {
                Button(tr("Open Guide")) { Links.open(Links.guide) }
            }
            entry("Help","Ask questions in the Silvex group on Telegram.") {
                Button { Links.open(Links.help) } label: { HStack(spacing:6) { TelegramMark(size:15); Text(tr:"Get Help") } }
            }
            Note(linked ? "The linked launcher keeps its original safeguards." :
                 "Only play games you own and trust. Wine can read the files on your Mac.")
        }
    }
}

/// A first-time user's path to the engine: what is missing, then the download.
private struct EngineSteps: View {
    @ObservedObject var store: Store
    private let clock = Timer.publish(every:4,on:.main,in:.common).autoconnect()
    private func step<Content:View>(_ number:Int,done:Bool,_ title:String,_ detail:String,@ViewBuilder actions:()->Content) -> some View {
        let controls = actions()
        return HStack(spacing:14) {
            Image(systemName:done ? "checkmark.circle.fill" : "\(number).circle").font(.system(size:22))
                .foregroundStyle(done ? Color.signal : Color.soft).accessibilityLabel(tr(done ? "Done" : "Step \(number)"))
            Row(title:title,detail:detail) { controls }
        }
    }
    var body: some View {
        let ready = store.absent?.isEmpty == true
        let steps = Installer.steps(packed:store.packed)
        let need = store.packed ? "about a minute and 2 GB." : "about an hour and 15 GB."
        Heading("Get the engine","cpu.fill")
        ForEach(Array(steps.enumerated()),id:\.element) { index,item in
            let done = store.absent.map { !$0.contains(item) } ?? false
            step(index+1,done:done,item.name,store.absent == nil ? "Checking…" : done ? (item == .toolkit ? store.toolkit?.lastPathComponent ?? "Ready" : "Ready") : item.help) {
                if store.absent != nil, !done {
                    Button(tr(item == .tools || item == .rosetta ? "Install" : "Open Page")) { store.openRequirement(item) }.glassButton()
                    if item == .toolkit { Button(tr("Choose .dmg")) { store.chooseToolkit() }.glassButton() }
                }
            }
        }
        step(steps.count+1,done:false,store.packed ? "Install WinMac" : "Download WinMac",
             !ready ? "Finish the steps above first. Then this takes \(need)" :
                store.packed ? "It is already inside Silvex. Takes \(need)" : "Downloads the source and builds it here. Takes \(need)") {
            Button(tr(store.packed ? "Install Engine" : "Download Engine")) { store.install(play:false) }.buttonStyle(GlassStyle(blue:true)).disabled(!ready)
        }.disabled(store.locked)
        Row(title:"Already have WinMac?",detail:"Choose the patched WinMac-16GB folder on this Mac.") {
            Button(tr("Choose Folder")) { store.chooseEngine() }.glassButton()
        }.padding(.leading,40).disabled(store.locked)
        Heading("Your game","externaldrive.fill")
            .onAppear { store.checkSteps() }
            .onReceive(clock) { _ in store.checkSteps() }
    }
}

/// The list of languages in Setup.
struct LanguageMenu: View {
    @ObservedObject var store:Store
    var body:some View {
        Menu {
            ForEach(Language.allCases,id:\.self) { item in
                Toggle(isOn:Binding(get:{ store.language == item },set:{ _ in store.choose(item) })) {
                    Text(verbatim:item == .english ? item.name : "\(item.name)  (\(item.englishName))")
                }
            }
        } label: {
            HStack(spacing:8) {
                Image(systemName:"globe").foregroundStyle(Color.accentBlue)
                Text(verbatim:store.language.name)
                Image(systemName:"chevron.down").font(.system(size:10,weight:.bold)).foregroundStyle(Color.soft)
            }
        }.menuStyle(.button).buttonStyle(GlassStyle()).menuIndicator(.hidden).accessibilityLabel(tr("Language")).accessibilityValue(store.language.name)
    }
}
