// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

struct HomePage: View {
    @ObservedObject var store: Store
    private var playTitle: String {
        if store.installing { return store.setupProgress.title }
        if store.locked { return store.busy }
        if store.game == nil { return "Add a Game" }
        if store.needsMetalUpdate || store.timingRequired { return "Update and Play" }
        return store.needsEngine ? "Set Up and Play" : "Play"
    }
    private var summary: String {
        let config = store.library.graphics
        let size = config.output.dimensions.replacingOccurrences(of:"x",with:" × ")
        return "\(size), rendered at \(config.render). \(config.fg ? "\(config.frames)x frame generation." : "No generated frames.")"
    }
    private var presets: some View {
        GlassPicker(choices:Preset.visible.map { ($0.id,$0.name) },
                    selected:Binding(get:{ Preset.visible.first { store.library.graphics == store.profile($0) }?.id },
                                     set:{ if let id = $0 { store.chooseProfile(.find(id)) } }),
                    height:44,width:138,size:15,hint:{ "Press \(Preset.find($0).position). \(Preset.find($0).hint)" }).disabled(store.locked)
    }
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            Spacer()
            Text(store.readyLabel).font(.system(size:15,weight:.medium)).foregroundStyle(Color.soft).lineLimit(1)
            Text((store.game?.homeTitle ?? "Bring your own game") + "\u{2009}")
                .font(.system(size:store.game == nil ? 72:104,weight:.bold)).tracking(-3).lineLimit(1).minimumScaleFactor(0.4)
            HStack(spacing:14) {
                Button { store.launch() } label: {
                    Label(playTitle,systemImage:store.locked ? "hourglass" : store.game == nil ? "plus":"play.fill")
                }.buttonStyle(GlassStyle(blue:true,size:.large))
                    .disabled(store.locked).keyboardShortcut(.return,modifiers:.command)
                if store.game != nil {
                    Menu {
                        ForEach(store.library.games) { game in
                            Button { store.select(game) } label: { if game.id == store.game?.id { Label(game.homeTitle,systemImage:"checkmark") } else { Text(game.homeTitle) } }
                        }
                        Divider()
                        Button("Add a Game…") { store.add() }
                        Button("Manage…") { store.page = .setup }
                    } label: { Image(systemName:"ellipsis") }
                        .menuStyle(.button).buttonStyle(GlassStyle(size:.large,round:true)).menuIndicator(.hidden).disabled(store.locked).help("Games")
                    if store.game?.supportsTuning != false {
                        Toggle("Full screen",isOn:Binding(get:{store.library.options.fullscreen == true},set:{store.library.options.fullscreen = $0}))
                            .toggleStyle(.switch).font(.system(size:14,weight:.medium)).padding(.leading,10).disabled(store.locked)
                    }
                } else {
                    if store.needsEngine {
                        Button("Get the Engine") { store.page = .setup }.buttonStyle(GlassStyle(size:.large)).disabled(store.locked)
                    }
                    Text(store.needsEngine ? "You need both to play." : "Choose its folder or main .exe.").font(.system(size:14)).foregroundStyle(Color.soft).padding(.leading,6)
                }
            }.padding(.top,16)
            Spacer()
            presets
            Text(summary).font(.system(size:14,weight:.medium)).monospacedDigit().padding(.top,16).padding(.leading,6)
            HStack(spacing:16) {
                Text(store.library.graphics == store.profile(store.preset) ? store.preset.hint : "These are your own settings. Pick a preset to replace them.").foregroundStyle(Color.soft)
                if store.needsAudioUpdate || store.needsSmoothUpdate || store.needsPerformanceUpdate || store.outdated {
                    Button("Update the engine") { store.page = .setup }.buttonStyle(.link)
                }
            }.font(.system(size:13)).padding(.top,4).padding(.leading,6)
        }.padding(.horizontal,56).padding(.bottom,18).frame(maxWidth:.infinity,maxHeight:.infinity,alignment:.leading)
    }
}
