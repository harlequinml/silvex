// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SwiftUI

typealias LocalState<Value> = SwiftUI.State<Value>

// Flat charcoal, and one kind of button: round liquid glass with a bright rim. Blue glass is the main action.
// The same recipe as Media Licker (licker.zidhuxd.com).
/// Telegram's round mark: a white paper plane on its blue.
struct TelegramMark: View {
    var size:CGFloat = 17
    var body: some View {
        Circle().fill(LinearGradient(colors:[Color(rgb:0x2AABEE),Color(rgb:0x229ED9)],startPoint:.top,endPoint:.bottom))
            .overlay(Image(systemName:"paperplane.fill").font(.system(size:size*0.52,weight:.semibold)).foregroundStyle(.white).offset(x:-size*0.04,y:size*0.03))
            .frame(width:size,height:size).accessibilityHidden(true)
    }
}

extension Color {
    init(rgb: UInt32) {
        self.init(.sRGB, red: Double((rgb>>16)&255)/255, green: Double((rgb>>8)&255)/255,
                  blue: Double(rgb&255)/255, opacity:1)
    }
    static let ground = Color(rgb:0x1A1A19)
    static let well = Color(rgb:0x121211)
    static let paper = Color(rgb:0xF5F3EC)
    static let soft = Color(rgb:0xB4B1A7)
    static let signal = Color(rgb:0x5670FF)
    static let accentBlue = Color(rgb:0x8B9DFF) // signal, light enough for small symbols on charcoal
}

struct GlassFill<S:InsettableShape>: View {
    let shape:S
    var blue = false
    var lit = false
    var body:some View {
        ZStack {
            if blue {
                shape.fill(EllipticalGradient(stops:[.init(color:Color(rgb:lit ? 0x6984FF:0x506EFF),location:0),.init(color:Color(rgb:lit ? 0x374EE4:0x2A3ED2),location:0.5),
                                                     .init(color:Color(rgb:lit ? 0x1E2AA0:0x18228C),location:1)],
                                              center:UnitPoint(x:0.5,y:1.15),startRadiusFraction:0,endRadiusFraction:1.25))
            } else {
                shape.fill(LinearGradient(colors:[.white.opacity(lit ? 0.20:0.13),.white.opacity(lit ? 0.07:0.04)],startPoint:.top,endPoint:.bottom))
            }
            shape.fill(LinearGradient(stops:[.init(color:.white.opacity(blue ? 0.38:0.22),location:0),.init(color:.white.opacity(0.02),location:0.5),
                                             .init(color:.clear,location:0.51)],startPoint:.top,endPoint:.bottom))
            shape.strokeBorder(LinearGradient(stops:[.init(color:.white.opacity(blue ? 0.62:0.46),location:0),.init(color:blue ? Color(rgb:0x96AAFF).opacity(0.42):.white.opacity(0.16),location:0.35),
                                                     .init(color:blue ? Color(rgb:0x96AAFF).opacity(0.42):.white.opacity(0.14),location:1)],startPoint:.top,endPoint:.bottom))
        }.compositingGroup().shadow(color:.black.opacity(0.42),radius:9,y:6)
    }
}

struct GlassStyle: ButtonStyle {
    enum Size { case regular, large }
    var blue = false
    var size = Size.regular
    var round = false
    func makeBody(configuration:Configuration) -> some View { Face(configuration:configuration,blue:blue,size:size,round:round) }
    private struct Face: View {
        let configuration:Configuration
        let blue:Bool
        let size:Size
        let round:Bool
        @LocalState private var hover = false
        @Environment(\.isEnabled) private var enabled
        @Environment(\.accessibilityReduceMotion) private var still
        var body:some View {
            let height:CGFloat = size == .large ? 56:34
            configuration.label.font(.system(size:size == .large ? 18:13,weight:.semibold)).lineLimit(1)
                .foregroundStyle(blue ? .white : Color.paper)
                .padding(.horizontal,round ? 0 : size == .large ? 34:16).frame(width:round ? height:nil,height:height)
                .background(GlassFill(shape:Capsule(),blue:blue,lit:hover && enabled))
                .contentShape(Capsule()).fixedSize()
                .opacity(enabled ? 1:0.42).scaleEffect(configuration.isPressed && !still ? 0.97:1)
                .animation(still ? nil:.snappy(duration:0.18),value:configuration.isPressed)
                .animation(still ? nil:.easeOut(duration:0.18),value:hover)
                .onHover { hover = $0 }
        }
    }
}

struct GlassPicker<Value:Hashable>: View {
    let choices:[(Value,String)]
    @Binding var selected:Value?
    var height:CGFloat = 32
    var width:CGFloat? = nil
    var size:CGFloat = 13
    var hint:(Value) -> String = { _ in "" }
    @Namespace private var slot
    @Environment(\.isEnabled) private var enabled
    @Environment(\.accessibilityReduceMotion) private var still
    var body:some View {
        HStack(spacing:2) {
            ForEach(choices,id:\.0) { choice in
                let on = selected == choice.0
                Button { selected = choice.0 } label: {
                    Text(tr:choice.1).font(.system(size:size,weight:.semibold)).lineLimit(1).foregroundStyle(on ? Color.paper:Color.soft)
                        .padding(.horizontal,width == nil ? 16:0).frame(width:width,height:height)
                        .background { if on { GlassFill(shape:Capsule()).matchedGeometryEffect(id:"on",in:slot) } }.contentShape(Capsule())
                }.buttonStyle(.plain).help(tr(hint(choice.0))).accessibilityAddTraits(on ? .isSelected:[])
            }
        }.padding(4).background(Color.well,in:Capsule()).overlay(Capsule().strokeBorder(Color.paper.opacity(0.10)))
            .fixedSize().opacity(enabled ? 1:0.42).animation(still ? nil:.smooth(duration:0.26),value:selected)
    }
}

extension GlassPicker {
    init(_ selected:Binding<Value>,_ choices:[(Value,String)],height:CGFloat = 26) {
        self.init(choices:choices,selected:Binding(get:{selected.wrappedValue},set:{ if let value = $0 { selected.wrappedValue = value } }),height:height)
    }
}

extension View {
    func glassButton(blue:Bool = false) -> some View { buttonStyle(GlassStyle(blue:blue)) }
    @ViewBuilder func glassPanel(_ radius:CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius:radius,style:.continuous)
        background(Color.ground,in:shape).background(GlassFill(shape:shape)).foregroundStyle(Color.paper)
    }
    /// The system's own Liquid Glass, which bends what is behind it. Before macOS 26, a blurred panel with the same rim.
    @ViewBuilder func liquidGlass(_ radius:CGFloat) -> some View {
        let shape = RoundedRectangle(cornerRadius:radius,style:.continuous)
        if #available(macOS 26, *) {
            glassEffect(.regular.tint(Color.well.opacity(0.35)),in:shape)
        } else {
            background(.ultraThinMaterial,in:shape).overlay(shape.strokeBorder(.white.opacity(0.16)))
        }
    }
}

struct PageView<Actions:View,Content:View>: View {
    let title:String
    let detail:String
    @ViewBuilder var actions:Actions
    @ViewBuilder var content:Content
    var body:some View {
        VStack(spacing:0) {
            HStack(alignment:.center,spacing:10) {
                VStack(alignment:.leading,spacing:3) {
                    Text(tr:title).font(.system(size:28,weight:.bold))
                    Text(tr:detail).font(.system(size:13)).foregroundStyle(Color.soft).lineLimit(2).fixedSize(horizontal:false,vertical:true)
                }
                Spacer(minLength:20)
                actions
            }.padding(.top,52).padding(.bottom,18)
            Hairline()
            ScrollView {
                VStack(alignment:.leading,spacing:0) { content }.padding(.top,6).padding(.bottom,36).padding(.trailing,14)
            }.padding(.trailing,-14)
        }.frame(maxWidth:900).frame(maxWidth:.infinity).padding(.horizontal,36)
    }
}

struct Hairline: View {
    var body:some View { Rectangle().fill(Color.paper.opacity(0.09)).frame(height:1) }
}

struct Heading: View {
    let title:String
    var symbol:String? = nil
    init(_ title:String,_ symbol:String? = nil) { self.title = title; self.symbol = symbol }
    var body:some View {
        HStack(spacing:9) {
            if let symbol { Image(systemName:symbol).font(.system(size:14,weight:.semibold)).foregroundStyle(Color.accentBlue).frame(width:20) }
            Text(tr:title).font(.system(size:17,weight:.semibold))
        }.padding(.top,26).padding(.bottom,6).accessibilityAddTraits(.isHeader)
    }
}

/// One setting. `reset` shows a way back when the value differs from what Silvex or the preset would use.
struct Row<Control:View>: View {
    let title:String
    var detail:String? = nil
    var reset:(() -> Void)? = nil
    @ViewBuilder var control:Control
    var body:some View {
        VStack(spacing:0) {
            HStack(alignment:.center,spacing:18) {
                VStack(alignment:.leading,spacing:3) {
                    Text(tr:title).font(.system(size:14,weight:.medium))
                    if let detail { Text(tr:detail).font(.system(size:12)).foregroundStyle(Color.soft).lineLimit(2).truncationMode(.middle).fixedSize(horizontal:false,vertical:true) }
                }
                Spacer(minLength:12)
                HStack(spacing:8) {
                    if let reset {
                        Button(action:reset) { Image(systemName:"arrow.uturn.backward").font(.system(size:11,weight:.bold)).foregroundStyle(Color.accentBlue).frame(width:24,height:24).contentShape(Rectangle()) }
                            .buttonStyle(.plain).help(tr("Changed by you. Click to undo.")).accessibilityLabel(tr("Undo your change to \(title)"))
                    }
                    control
                }.labelsHidden().fixedSize()
            }.padding(.vertical,10).frame(minHeight:50)
            Hairline().opacity(0.7)
        }
    }
}

struct Figure: View {
    let name:String
    let value:String
    var size:CGFloat = 34
    var body:some View {
        VStack(alignment:.leading,spacing:2) {
            Text(tr:value).font(.system(size:size,weight:.semibold)).monospacedDigit().lineLimit(1).minimumScaleFactor(0.6)
            Text(tr:name).font(.system(size:12)).foregroundStyle(Color.soft).lineLimit(1)
        }.frame(maxWidth:.infinity,alignment:.leading).accessibilityElement(children:.combine)
    }
}

struct Note: View {
    let text:String
    init(_ text:String) { self.text = text }
    var body:some View { Text(tr:text).font(.system(size:12)).foregroundStyle(Color.soft).fixedSize(horizontal:false,vertical:true).padding(.top,14) }
}

/// Keys as they look on the keyboard. "W A S D" is four keys, "Shift, Space" is two.
struct Keycaps: View {
    let text:String
    init(_ text:String) { self.text = text }
    private var keys:[String] {
        text.components(separatedBy:", ").flatMap { part -> [String] in
            let words = part.split(separator:" ").map(String.init)
            return words.allSatisfy { $0.count == 1 } || words.first == "Fn" ? words : [part]
        }
    }
    var body:some View {
        HStack(spacing:4) {
            ForEach(keys.indices,id:\.self) { i in
                let shape = RoundedRectangle(cornerRadius:6,style:.continuous)
                Text(verbatim:keys[i]).font(.system(size:12,weight:.medium)).lineLimit(1).padding(.horizontal,7).frame(minWidth:26,minHeight:24)
                    .background(Color.paper.opacity(0.09),in:shape).overlay(alignment:.bottom) { shape.strokeBorder(Color.paper.opacity(0.16)) }
            }
        }.fixedSize().environment(\.layoutDirection,.leftToRight).accessibilityElement(children:.ignore).accessibilityLabel(tr(text))
    }
}

// The maker's signature.
struct MakerLogo: View {
    private static let image = Bundle.main.url(forResource:"ZidhuXD",withExtension:"png",subdirectory:"Assets").flatMap { NSImage(contentsOf:$0) }
    var body: some View {
        if let image = Self.image {
            Image(nsImage:image).resizable().interpolation(.high).aspectRatio(contentMode:.fit).accessibilityLabel(tr("ZidhuXD"))
        }
    }
}
