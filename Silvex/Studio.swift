// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

struct Adjustment: View {
    let name:String
    var detail:String? = nil
    @Binding var value:Int
    let range:ClosedRange<Int>
    let step:Int
    var body: some View {
        Row(title:name,detail:detail) {
            Slider(value:Binding(get:{Double(min(range.upperBound,max(range.lowerBound,value)))},
                                 set:{value = min(range.upperBound,max(range.lowerBound,Int(($0/Double(step)).rounded())*step))}),
                   in:Double(range.lowerBound)...Double(range.upperBound)).frame(width:240).accessibilityLabel(name)
            Text("\(value)%").font(.system(size:13)).monospacedDigit().foregroundStyle(Color.soft).frame(width:44,alignment:.trailing)
        }
    }
}

struct GraphicsPanel: View {
    @ObservedObject var store:Store
    var body:some View {
        if store.performanceOpen { PerformanceView(store:store) } else { settings }
    }
    private var settings: some View {
        let config = store.library.graphics
        let suggested = store.library.suggestedGraphics
        return PageView(title:"Graphics",detail:"For \(Hardware.chip) with \(Hardware.memory) GB. Changes apply the next time you play.") {
            if store.game?.previous != nil { Button("Restore Last Run") { store.restoreProfile() }.glassButton().disabled(store.locked) }
            Button("Benchmark") { store.performanceOpen = true }.glassButton()
            Button("Use \(suggested.base.name)") { store.library.graphics = suggested }.glassButton().disabled(store.locked || store.game == nil)
        } content: {
            Group {
                Heading("Picture")
                Row(title:"Resolution",detail:"Rendered at \(config.render), then enlarged by MetalFX") {
                    GlassPicker($store.library.graphics.output,Output.allCases.map { ($0,$0.name) })
                }
                Adjustment(name:"Render scale",detail:"Higher is sharper and slower",value:Binding(get:{config.percent},set:{store.library.graphics.scale=$0}),range:min(config.percent,40)...100,step:5)
                Adjustment(name:"Sharpness",value:Binding(
                    get:{store.game?.linked == true && config.sharpness == nil && config.base.id == 5 ? 50 : config.sharpen},
                    set:{store.library.graphics.sharpness=$0}),range:0...100,step:5).disabled(!config.base.temporal)
                Row(title:"Sharp full screen",detail:"MetalFX fits the picture to every pixel of your display") {
                    Toggle("Sharp full screen",isOn:Binding(get:{config.sharpScreen != false},set:{store.library.graphics.sharpScreen = $0 ? nil : false}))
                        .toggleStyle(.switch).disabled(!Graphics.modern)
                }
                Row(title:"Extra detail",detail:"The game's own light and shadows, with a longer view") {
                    Toggle("Extra detail",isOn:Binding(get:{config.extraDetail == true},set:{store.library.graphics.extraDetail=$0; if $0 { store.library.graphics.lightWorld=nil }})).toggleStyle(.switch)
                }
                Heading("Motion")
                Row(title:"Frame rate",detail:"The most frames the game renders each second. Lower runs cooler") {
                    GlassPicker(Binding(get:{config.pacing},set:{store.library.graphics.presentHz = $0 == 0 ? nil : $0}),
                                [(0,"Auto")] + Graphics.rates.map { ($0,"\($0)") })
                }
                Row(title:"Frame generation",detail:!Graphics.modern ? "Needs macOS 26 or newer" : config.motion) {
                    GlassPicker(Binding(get:{config.frames},set:{store.library.graphics.generate($0)}),[(1,"Off"),(2,"2x"),(3,"3x"),(4,"4x")])
                        .disabled(!config.base.temporal || !Graphics.modern)
                }
                Row(title:"Lighter traffic and crowds",detail:"Fewer cars and people, and a shorter view, in busy areas") {
                    Toggle("Lighter traffic",isOn:Binding(get:{config.lightWorld == true},set:{store.library.graphics.lightWorld=$0; if $0 { store.library.graphics.extraDetail = nil }}))
                        .toggleStyle(.switch).disabled(store.game?.linked == true)
                }
            }.disabled(store.locked || !store.canTune)
            Heading("While you play")
            Group {
                if store.game?.supportsTuning != false {
                    Row(title:"Full screen") { Toggle("Full screen",isOn:Binding(get:{store.library.options.fullscreen == true},set:{store.library.options.fullscreen=$0})).toggleStyle(.switch) }
                }
                Row(title:"Show frame rate") { Toggle("Show frame rate",isOn:$store.library.options.hud).toggleStyle(.switch) }
            }.disabled(store.locked)
            HStack(spacing:12) {
                Button("Reset \(config.base.name)") { store.chooseProfile(config.base.id == 2 ? .find(1) : config.base) }.glassButton().disabled(store.locked || !store.canTune)
                if !store.canTune { Text(store.game == nil ? "Add a game first." : "This linked game uses its own presets.").font(.system(size:12)).foregroundStyle(Color.soft) }
            }.padding(.top,20)
        }
    }
}
