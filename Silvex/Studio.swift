// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

struct Adjustment: View {
    let name:String
    var detail:String? = nil
    @Binding var value:Int
    let range:ClosedRange<Int>
    let step:Int
    var reset:(() -> Void)? = nil
    var body: some View {
        Row(title:name,detail:detail,reset:reset) {
            Slider(value:Binding(get:{Double(min(range.upperBound,max(range.lowerBound,value)))},
                                 set:{value = min(range.upperBound,max(range.lowerBound,Int(($0/Double(step)).rounded())*step))}),
                   in:Double(range.lowerBound)...Double(range.upperBound)).frame(width:180).accessibilityLabel(tr(name))
            Text(tr:"\(value)%").font(.system(size:13)).monospacedDigit().foregroundStyle(Color.soft).frame(width:44,alignment:.trailing)
        }
    }
}

struct GraphicsPanel: View {
    @ObservedObject var store:Store
    var body:some View {
        if store.performanceOpen { PerformanceView(store:store) } else { settings }
    }
    private var tune:Binding<Graphics> { $store.library.graphics }
    /// A way back to the preset's own value, when the player changed it.
    private func undo(_ changed:Bool,_ back:@escaping (inout Graphics) -> Void) -> (() -> Void)? {
        guard changed, !store.locked, store.canTune else { return nil }
        return { var next = store.library.graphics; back(&next); store.library.graphics = next }
    }
    private var worldLevel:Binding<Int?> {
        Binding(get:{
            let g = store.library.graphics
            if g.viewDistance != nil || g.traffic != nil || g.crowds != nil { return nil }
            return g.lightWorld == true ? 1 : g.extraDetail == true ? 2 : 0
        },set:{ level in
            var g = store.library.graphics
            g.lightWorld = level == 1 ? true:nil
            g.extraDetail = level == 2 ? true:nil
            g.viewDistance = nil; g.traffic = nil; g.crowds = nil
            store.library.graphics = g
        })
    }
    private var why:String {
        let g = store.library.graphics
        guard store.library.automatic else { return "You chose this. Pick Automatic to let Silvex decide again." }
        let cooling = Hardware.fanless ? "no fan" : "a fan"
        return "Silvex chose \(g.base.name) for \(Hardware.chip), \(Hardware.memory) GB and \(cooling). Change anything below to override it."
    }
    /// A switch for something that is on, or off, unless the player says otherwise.
    private func option(_ title:String,_ detail:String,_ path:WritableKeyPath<Graphics,Bool?>,usual:Bool = true) -> some View {
        Row(title:title,detail:detail,reset:undo(store.library.graphics[keyPath:path] ?? usual != usual) { $0[keyPath:path] = nil }) {
            Toggle(tr(title),isOn:Binding(get:{store.library.graphics[keyPath:path] ?? usual},set:{store.library.graphics[keyPath:path] = $0 == usual ? nil : $0})).toggleStyle(.switch)
        }
    }
    @ViewBuilder private var fixes:some View {
        Heading("Picture fixes","wand.and.stars")
        option("Steady edges","Stops railings, wires and window bars from blinking",\.steadyEdges,usual:false)
        option("Smooth light and shade","Clears dots on walls and grain in the shade under cars",\.smoothLight,usual:false)
        option("Smooth glass","Softens blocky reflections on car windows",\.smoothGlass,usual:false)
        Heading("Screen effects","camera.filters")
        option("Background blur","The soft background in cutscenes and when you aim",\.screenBlur)
        option("Dark corners","The darker edges the game draws around the picture",\.darkCorners)
        option("Heat haze","The shimmer over hot roads",\.heatHaze)
    }
    @ViewBuilder private var picture:some View {
        let config = store.library.graphics
        let base = store.profile(config.base)
        Heading("Picture","sparkles.tv")
        Row(title:"Resolution",detail:"What MetalFX builds from each frame",reset:undo(config.output != base.output) { $0.output = base.output }) {
            GlassPicker(tune.output,Output.allCases.map { ($0,$0.name) })
        }
        Adjustment(name:"Render scale",detail:config.percent == config.most ? "The most the game can render":"Higher is sharper and slower",value:Binding(get:{config.percent},set:{store.library.graphics.scale=$0}),
                   range:40...config.most,step:config.most % 5 == 0 ? 5:1,reset:undo(config.percent != base.percent) { $0.scale = base.scale })
        Adjustment(name:"Sharpness",value:Binding(
            get:{store.game?.linked == true && config.sharpness == nil && config.base.id == 5 ? 50 : config.sharpen},
            set:{store.library.graphics.sharpness=$0}),range:0...100,step:5,reset:undo(config.sharpen != base.sharpen) { $0.sharpness = base.sharpness }).disabled(!config.base.temporal)
        Row(title:"Sharp full screen",detail:"Fits the picture to every pixel of your display",reset:undo(config.sharpScreen == false) { $0.sharpScreen = nil }) {
            Toggle(tr("Sharp full screen"),isOn:Binding(get:{config.sharpScreen != false},set:{store.library.graphics.sharpScreen = $0 ? nil : false}))
                .toggleStyle(.switch).disabled(!Graphics.modern)
        }
    }
    @ViewBuilder private var water:some View {
        let config = store.library.graphics
        Heading("Water","water.waves")
        Row(title:"Water detail",detail:["The game's own water for Series S","Larger waves and a finer surface","The most waves and the finest surface. Slowest near the sea"][config.waterLevel],
            reset:undo(config.water != nil) { $0.water = nil }) {
            GlassPicker(Binding(get:{config.waterLevel},set:{store.library.graphics.water = $0}),[(0,"Standard"),(1,"High"),(2,"Ultra")])
        }.disabled(!store.modernEngine)
    }
    @ViewBuilder private var world:some View {
        let config = store.library.graphics
        Heading("World","building.2.fill")
        Row(title:"World detail",detail:worldLevel.wrappedValue == nil ? "Your own mix" : "Sets the three below together",
            reset:undo(worldLevel.wrappedValue != 0) { $0.lightWorld = nil; $0.extraDetail = nil; $0.viewDistance = nil; $0.traffic = nil; $0.crowds = nil }) {
            GlassPicker(choices:[(1,"Light"),(0,"Standard"),(2,"Full")],selected:worldLevel,height:26).disabled(store.game?.linked == true)
        }
        if store.modernEngine {
            Adjustment(name:"View distance",detail:"How far away buildings and trees keep their detail",value:Binding(get:{config.viewPercent},set:{store.library.graphics.viewDistance=$0}),
                       range:20...150,step:5,reset:undo(config.viewDistance != nil) { $0.viewDistance = nil })
            Adjustment(name:"Traffic",value:Binding(get:{config.trafficPercent},set:{store.library.graphics.traffic=$0}),
                       range:0...150,step:5,reset:undo(config.traffic != nil) { $0.traffic = nil })
            Adjustment(name:"Crowds",value:Binding(get:{config.crowdPercent},set:{store.library.graphics.crowds=$0}),
                       range:0...150,step:5,reset:undo(config.crowds != nil) { $0.crowds = nil })
            option("Richer trees and grass","Fuller plants that cast softer shadows. Slower in parks and swamps",\.richPlants,usual:false)
            option("Richer light and surfaces","Longer shadows, better light and deeper brick and road. Slower everywhere",\.richLight,usual:false)
        }
    }
    @ViewBuilder private var motion:some View {
        let config = store.library.graphics
        let base = store.profile(config.base)
        Heading("Motion","forward.frame.fill")
        Row(title:"Frame rate",detail:config.pacing == 0 && config.resolvedRate() != nil && store.modernEngine ? "Auto holds this Mac to \(config.resolvedRate()!) in the game world, so heat does not slow it down" : "The most frames the game renders each second",
            reset:undo(config.pacing != base.pacing) { $0.presentHz = base.presentHz }) {
            GlassPicker(Binding(get:{config.pacing},set:{store.library.graphics.presentHz = $0 == 0 ? nil : $0}),
                        [(0,"Auto")] + Graphics.rates.map { ($0,"\($0)") })
        }
        Row(title:"Frame generation",detail:!Graphics.modern ? "Needs macOS 26 or newer" : config.motion,
            reset:undo(config.frames != base.frames) { $0.generate(base.frames) }) {
            GlassPicker(Binding(get:{config.frames},set:{store.library.graphics.generate($0)}),[(1,"Off"),(2,"2x"),(3,"3x"),(4,"4x")])
                .disabled(!config.base.temporal || !Graphics.modern)
        }
        if store.modernEngine && Graphics.modern {
            Row(title:"How frames are made",detail:!FrameMethod.own ? "This Mac uses MetalFX. The other methods need an M5 or newer" : config.frames > 2 ? "3x and 4x always follow the game's own movement" : config.making.detail,
                reset:undo(config.method != nil) { $0.method = nil }) {
                GlassPicker(Binding(get:{FrameMethod.own ? config.making : .metalfx},set:{store.library.graphics.method = $0 == .flow ? nil : $0}),
                            FrameMethod.allCases.map { ($0,$0.name) })
                    .disabled(!FrameMethod.own || config.frames != 2)
            }
        }
    }
    @ViewBuilder private var speed:some View {
        Heading("Speed","bolt.fill")
        option("Engine shortcuts","The same picture and sound for less work. Turn it off to compare, or if something looks or sounds wrong",\.shortcuts)
        option("Frames first","What every frame waits for runs ahead of the game's background work. Meant for Macs with four fast cores",\.threadOrder,usual:Hardware.fastCores <= 4)
    }
    @ViewBuilder private var window:some View {
        Heading("While you play","macwindow")
        Group {
            if store.game?.supportsTuning != false {
                Row(title:"Full screen") { Toggle(tr("Full screen"),isOn:Binding(get:{store.library.options.fullscreen == true},set:{store.library.options.fullscreen=$0})).toggleStyle(.switch) }
            }
            Row(title:"Show frame rate",detail:store.modernEngine ? "Frames on screen, CPU and GPU, in the corner of the game" : nil) { Toggle(tr("Show frame rate"),isOn:$store.library.options.hud).toggleStyle(.switch) }
            Row(title:"Ask about open apps",detail:"Before you play, offers to quit apps that use a lot of memory") {
                Toggle(tr("Ask about open apps"),isOn:Binding(get:{store.library.options.appWarning != false},set:{store.library.options.appWarning = $0 ? nil : false})).toggleStyle(.switch)
            }
            if store.modernEngine {
                Row(title:"Picture on the Play page",detail:"A frame from your last session. It stays on this Mac") {
                    Toggle(tr("Picture on the Play page"),isOn:Binding(get:{store.library.hidesScene != true},set:{store.setScene(kept:$0)})).toggleStyle(.switch)
                }
            }
        }.disabled(store.locked)
    }
    private var settings: some View {
        PageView(title:"Graphics",detail:"Changes apply the next time you play.") {
            if store.game?.previous != nil { Button(tr("Restore Last Run")) { store.restoreProfile() }.glassButton().disabled(store.locked) }
            Button(tr("Benchmark")) { store.performanceOpen = true }.glassButton()
        } content: {
            VStack(alignment:.leading,spacing:10) {
                ModePicker(store:store)
                Text(tr:!store.canTune && store.game != nil ? "This linked game uses its own presets." : why).font(.system(size:12)).foregroundStyle(Color.soft).padding(.leading,4)
            }.padding(.top,16)
            Inspector(config:store.library.graphics,modern:store.modernEngine).padding(.top,18)
            Group { picture; if store.modernEngine { fixes }; water; world; motion; if store.modernEngine { speed } }.disabled(store.locked || !store.canTune)
            window
        }
    }
}

/// How one frame reaches the display, drawn to scale from the settings below it.
struct Inspector: View {
    let config:Graphics
    let modern:Bool
    private var screen:CGSize {
        guard let screen = NSScreen.main else { return CGSize(width:2560,height:1600) }
        return CGSize(width:screen.frame.width*screen.backingScaleFactor,height:screen.frame.height*screen.backingScaleFactor)
    }
    private static func pixels(_ text:String) -> CGSize {
        let part = text.split(whereSeparator:{ !$0.isNumber }).compactMap { Double($0) }
        return part.count == 2 ? CGSize(width:part[0],height:part[1]) : CGSize(width:1920,height:1080)
    }
    private var sizes:some View {
        let small = Self.pixels(config.render), full = Self.pixels(config.output.dimensions)
        let fit = min(screen.width/full.width,screen.height/full.height)
        let last = CGSize(width:full.width*fit,height:full.height*fit)
        let unit = 236/max(last.width,1)
        func frame(_ size:CGSize,_ color:Color,_ line:CGFloat) -> some View {
            RoundedRectangle(cornerRadius:5,style:.continuous).strokeBorder(color,lineWidth:line).background(color.opacity(0.10),in:RoundedRectangle(cornerRadius:5,style:.continuous))
                .frame(width:size.width*unit,height:size.height*unit)
        }
        return HStack(spacing:22) {
            ZStack(alignment:.bottomLeading) {
                frame(last,Color.paper.opacity(0.35),1)
                frame(full,Color.accentBlue.opacity(0.75),1.5)
                frame(small,Color.signal,2).background(Color.signal.opacity(0.35),in:RoundedRectangle(cornerRadius:5,style:.continuous))
            }.accessibilityHidden(true)
            VStack(alignment:.leading,spacing:11) {
                legend(Color.signal,"Rendered by the game",config.render)
                legend(Color.accentBlue.opacity(0.75),"Built by MetalFX",config.output.dimensions.replacingOccurrences(of:"x",with:" × "))
                legend(Color.paper.opacity(0.35),config.sharpScreen != false && Graphics.modern && modern ? "Sharpened for your display" : "Stretched by macOS","\(Int(last.width)) × \(Int(last.height))")
            }
        }
    }
    private func legend(_ color:Color,_ name:String,_ value:String) -> some View {
        HStack(alignment:.firstTextBaseline,spacing:9) {
            RoundedRectangle(cornerRadius:3).fill(color).frame(width:10,height:10)
            VStack(alignment:.leading,spacing:1) {
                Text(tr:value).font(.system(size:14,weight:.semibold)).monospacedDigit()
                Text(tr:name).font(.system(size:11)).foregroundStyle(Color.soft)
            }
        }.accessibilityElement(children:.combine)
    }
    private var frames:some View {
        let rate = config.resolvedRate() ?? 30
        return VStack(alignment:.leading,spacing:9) {
            Text(tr:config.fg ? "Up to \(rate*config.frames) FPS" : "Up to \(rate) FPS").font(.system(size:20,weight:.semibold)).monospacedDigit()
            HStack(spacing:4) {
                ForEach(0..<12,id:\.self) { i in
                    let real = i % max(1,config.frames) == 0
                    RoundedRectangle(cornerRadius:3).fill(real ? Color.signal:Color.accentBlue.opacity(0.28)).frame(width:11,height:30)
                }
            }.accessibilityHidden(true)
            Text(tr:config.fg ? "\(rate) rendered, the rest made by MetalFX" : "Every frame is rendered by the game").font(.system(size:11)).foregroundStyle(Color.soft).fixedSize(horizontal:false,vertical:true)
        }.frame(width:190,alignment:.leading)
    }
    var body:some View {
        HStack(spacing:24) {
            sizes
            Spacer(minLength:0)
            Rectangle().fill(Color.paper.opacity(0.12)).frame(width:1,height:110)
            frames
        }.padding(20).liquidGlass(22)
    }
}
