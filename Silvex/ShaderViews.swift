// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

struct ShaderPanel: View {
    @ObservedObject var store: Store
    var body: some View {
        let progress = store.shaders
        VStack(alignment:.leading,spacing:13) {
            HStack {
                Text(tr:store.shaderTitle).font(.headline)
                Spacer()
                Button(tr("Skip")) { store.waiting = false }.glassButton()
            }
            if let value = progress.fraction { ProgressView(value:value) } else { ProgressView().progressViewStyle(.linear) }
            HStack {
                if let sample = progress.latest {
                    Text(tr:"\(sample.left.formatted()) left")
                    Spacer()
                    Text(tr:progress.remaining)
                } else {
                    Text(tr:store.launchNote).lineLimit(2).fixedSize(horizontal:false,vertical:true)
                    Spacer(minLength:4)
                    Text(tr:SetupProgress.clock(store.launchSeconds))
                }
            }.font(.system(size:13)).monospacedDigit().foregroundStyle(Color.soft)
        }.padding(20).frame(width:398,height:137).glassPanel(26)
            .environment(\.colorScheme,.dark).tint(Color.signal)
    }
}

struct ShaderDashboard: View {
    @ObservedObject var store: Store
    private var info: String {
        if store.preparing { return "You can use your Mac meanwhile, though it is slower. A MacBook Air gets warm: let it cool before you play." }
        if store.missing { return "No recent queue readings. Check the in-game counter or the bridge setup guide." }
        if !store.tracking { return "Start a game in Silvex to see the current shader queue." }
        if store.shaders.settled { return "The current queue is clear. New scenes can add more shaders." }
        if store.shaders.latest == nil { return store.launchNote + " " + SetupProgress.clock(store.launchSeconds) }
        return "The estimate follows recent compilation speed. New scenes can add more work."
    }
    private var cacheNote: String {
        if store.game == nil { return "Select a game in your library first." }
        if !store.cacheError.isEmpty { return store.cacheError }
        if let cache = store.cache { return "\(cache.files.formatted()) shaders, \(cache.size)" }
        return store.scanning ? "Measuring cache…" : "No Metal cache found for this installation."
    }
    /// Every shader the game lists, made once and without the game.
    @ViewBuilder private var ahead: some View {
        let step = store.preparation
        Heading("Before you play","bolt.fill")
        Row(title:"Prepare all shaders",detail:store.preparing
                ? step.map { ($0.building ? "Building for the graphics chip" : "Translating") + ", \($0.done.formatted()) of \($0.total.formatted())" } ?? "Starting"
                : store.prepared ? "Done. An update of the game, the engine or macOS starts it over"
                : "Makes every shader the game lists, so that new places stutter less. The game does not open. Takes 10 to 20 minutes and up to 3\u{00A0}GB, once") {
            if store.preparing {
                Text(step?.percent ?? "–").font(.system(size:15,weight:.semibold)).monospacedDigit()
                Button(tr(store.stopping ? "Stopping…" : "Stop")) { store.stop() }.glassButton().disabled(store.stopping)
            } else {
                Button(tr(store.prepared ? "Prepared" : "Prepare")) { store.prepareShaders() }.glassButton(blue:!store.prepared).disabled(store.locked || store.prepared)
            }
        }
        if store.preparing { ProgressView(value:step?.fraction).progressViewStyle(.linear).padding(.top,12) }
    }
    var body: some View {
        let q = store.shaders
        PageView(title:"Shaders",detail:"New games compile these on first run. Playing gets smoother once they finish.") {
            if store.waiting { Button(tr("Skip Waiting")) { store.waiting = false }.glassButton() }
            if store.tracking { Button(tr("Stop Game")) { store.stop() }.glassButton().disabled(store.stopping) }
        } content: {
            if store.tracking && q.latest != nil { HStack {
                Figure(name:store.shaderTitle.lowercased(),value:q.percent)
                Figure(name:"built this session",value:q.latest.map { String($0.built) } ?? "–")
                Figure(name:"left",value:q.latest.map { String($0.left) } ?? "–")
                Figure(name:"time left",value:q.remaining)
            }.padding(.top,18) }
            if !store.tracking, let cache = store.cache, cache.files > 0 { HStack {
                Figure(name:"shaders saved",value:cache.files.formatted())
                Figure(name:"on this Mac",value:cache.size)
                Figure(name:"built again only after an update",value:"Ready")
            }.padding(.top,18) }
            if store.tracking && !store.missing { ProgressView(value:q.fraction).progressViewStyle(.linear).padding(.top,16) }
            Note(info)
            if store.canPrepare { ahead }
            Heading("Options","slider.horizontal.3")
            Row(title:"Wait for shaders",detail:"Shows a small panel until the queue is empty. You can skip it") {
                Toggle(tr("Wait"),isOn:Binding(get:{store.library.waitsForQueue},set:{store.library.waitForShaders=$0})).toggleStyle(.switch).disabled(store.locked)
            }
            Row(title:"Saved shaders",detail:cacheNote) {
                Button(tr("Refresh")) { store.scanCache() }.glassButton().disabled(store.scanning || store.library.cacheRoot == nil)
                Button(tr("Back Up…")) { store.backupShaders() }.glassButton().disabled(store.locked || (store.cache?.files ?? 0) == 0)
            }
            Note("Close the game before backing up. Keep shader files private.")
        }
    }
}
