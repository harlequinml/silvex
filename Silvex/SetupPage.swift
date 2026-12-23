// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

struct SetupPage: View {
    @ObservedObject var store: Store
    private func entry<Content:View>(_ title:String,_ detail:String,@ViewBuilder actions:()->Content) -> some View {
        let controls = actions()
        return Row(title:title,detail:detail) { controls.glassButton() }.help(detail)
    }
    var body: some View {
        let linked = store.game?.linked == true
        let saves = store.game?.saves ?? ""
        return PageView(title:"Setup",detail:linked ? "This game uses its own launcher." : "The first build needs 15 GB free. Updates keep your games and saves.") {
            Text(store.diskSpace).font(.system(size:13)).foregroundStyle(Color.soft)
        } content: {
            entry("Engine",linked ? "Existing launcher · restricted file access · network blocked" :
                    (store.library.engine.isEmpty ? "Install a separate copy or point to a patched build." : store.needsPerformanceUpdate ? "Optional update for 1% lows and 30 / 40 FPS pacing." : store.needsAudioUpdate ? "Update available for smoother audio." : store.needsSmoothUpdate ? "Update available for 60 Hz frame generation." : store.library.engine)) {
                if !linked {
                    if store.requirement == nil {
                        if store.needsEngine || store.managed {
                            Button(store.needsEngine ? "Install" : (store.needsMetalUpdate || store.needsPerformanceUpdate || store.needsAudioUpdate || store.needsSmoothUpdate || !store.enhanced ? "Update WinMac" : "Repair")) { store.install(play:false) }
                        }
                    }
                    Button("Choose Folder") { store.chooseEngine() }
                }
                if !store.needsEngine && !store.needsMetalUpdate { Button("Check Setup") { store.launch(check:true) } }
            }.disabled(store.locked)
            entry(store.game?.name ?? "Local game",linked ? "Linked game · source unverified" :
                (store.game?.path ?? "Choose your own game folder or .exe.")) {
                if linked {
                    Text("Ask first").font(.system(size:12)).foregroundStyle(Color.soft); Toggle("Ask before play",isOn:Binding(
                        get:{ store.game?.directPlay != true },
                        set:{ store.setAskBeforePlay($0) }
                    )).toggleStyle(.switch).padding(.trailing,10)
                        .help("Ask for confirmation on the first launch of this linked game each session.")
                }
                if store.game != nil { Button("Rename") { store.rename() } }
                if store.game != nil && !linked { Button("Locate…") { store.locate() }; Button("Remove") { store.remove() } }
                Button("Add Game") { store.add() }
            }.disabled(store.locked)
            entry("Save backup",saves.isEmpty ? "Choose only the save folder for the selected game." : saves) {
                if !saves.isEmpty {
                    Text("Before playing").font(.system(size:12)).foregroundStyle(Color.soft); Toggle("Before play",isOn:Binding(get:{store.game?.automaticBackup == true},
                         set:{flag in store.library.edit { $0.automaticBackup = flag }})).toggleStyle(.switch)
                        .help("Save up to ten verified local copies. Originals are left in place.")
                    Button("Show backups") {
                        let folder = Library.directory.appendingPathComponent("Backups")
                        NSWorkspace.shared.open(FileManager.default.fileExists(atPath:folder.path) ? folder : Library.directory)
                    }
                }
                Button("Choose Saves") { store.chooseSaves() }.disabled(store.game == nil)
                Button("Back Up…") { store.backup() }.disabled(saves.isEmpty)
            }.disabled(store.locked)
            entry("Silvex \(Dashboard.version)","Build \(Dashboard.build). New versions are listed on GitHub.") {
                Button("See Releases") { Links.open(Links.releases) }
            }
            if let item = store.requirement, !linked {
                entry(item.title,item == .toolkit ? (store.toolkit?.lastPathComponent ?? "Download the .dmg from Apple, then choose it here.") : "Finish installation, then retry here.") {
                    Button(item == .tools ? "Install tools" : (item == .brew ? "Get .pkg  ↗" : "Apple  ↗")) { store.openRequirement(item) }
                    if item == .toolkit { Button("Choose .dmg") { store.chooseToolkit() } }
                    Button(store.pendingGame == nil ? "Retry" : "Retry & Play") { store.install(play:store.pendingGame != nil && store.pendingGame == store.game?.id) }
                        .disabled(item == .toolkit && store.toolkit == nil)
                }.disabled(store.locked)
            } else {
                entry("Setup guide","Requirements, game compatibility and troubleshooting.") {
                    Button("Open Guide") { Links.open(Links.guide) }
                }
            }
            Note(linked ? "The linked launcher keeps its original safeguards." :
                 "Only play games you own and trust. Wine can read the files on your Mac.")
        }
    }
}
