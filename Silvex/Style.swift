// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit
import SwiftUI

typealias LocalState<Value> = SwiftUI.State<Value>

// Flat charcoal, and one kind of button: round liquid glass with a bright rim. Blue glass is the main action.
// The same recipe as Media Licker (licker.zidhuxd.com).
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
                    Text(choice.1).font(.system(size:size,weight:.semibold)).lineLimit(1).foregroundStyle(on ? Color.paper:Color.soft)
                        .padding(.horizontal,width == nil ? 16:0).frame(width:width,height:height)
                        .background { if on { GlassFill(shape:Capsule()).matchedGeometryEffect(id:"on",in:slot) } }.contentShape(Capsule())
                }.buttonStyle(.plain).help(hint(choice.0)).accessibilityAddTraits(on ? .isSelected:[])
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
}

struct PageView<Actions:View,Content:View>: View {
    let title:String
    let detail:String
    @ViewBuilder var actions:Actions
    @ViewBuilder var content:Content
    var body:some View {
        ScrollView {
            VStack(alignment:.leading,spacing:0) {
                HStack(alignment:.center,spacing:10) {
                    VStack(alignment:.leading,spacing:4) {
                        Text(title).font(.system(size:34,weight:.bold))
                        Text(detail).font(.system(size:14)).foregroundStyle(Color.soft)
                    }
                    Spacer(minLength:20)
                    actions
                }.padding(.bottom,14)
                content
            }.frame(maxWidth:780).frame(maxWidth:.infinity).padding(.top,28).padding(.bottom,36)
        }.scrollIndicators(.never)
            .mask(LinearGradient(stops:[.init(color:.clear,location:0),.init(color:.black,location:0.03),.init(color:.black,location:0.94),.init(color:.clear,location:1)],startPoint:.top,endPoint:.bottom))
    }
}

struct Heading: View {
    let title:String
    init(_ title:String) { self.title = title }
    var body:some View { Text(title).font(.system(size:20,weight:.semibold)).padding(.top,26).padding(.bottom,4) }
}

struct Row<Control:View>: View {
    let title:String
    var detail:String? = nil
    @ViewBuilder var control:Control
    var body:some View {
        HStack(alignment:.center,spacing:18) {
            VStack(alignment:.leading,spacing:3) {
                Text(title).font(.system(size:14,weight:.medium))
                if let detail { Text(detail).font(.system(size:12)).foregroundStyle(Color.soft).lineLimit(2).truncationMode(.middle).fixedSize(horizontal:false,vertical:true) }
            }
            Spacer(minLength:12)
            HStack(spacing:8) { control }.labelsHidden().fixedSize()
        }.padding(.vertical,9).frame(minHeight:46)
    }
}

struct Figure: View {
    let name:String
    let value:String
    var body:some View {
        VStack(alignment:.leading,spacing:2) {
            Text(value).font(.system(size:36,weight:.semibold)).monospacedDigit()
            Text(name).font(.system(size:12)).foregroundStyle(Color.soft)
        }.frame(maxWidth:.infinity,alignment:.leading)
    }
}

struct Note: View {
    let text:String
    init(_ text:String) { self.text = text }
    var body:some View { Text(text).font(.system(size:12)).foregroundStyle(Color.soft).fixedSize(horizontal:false,vertical:true).padding(.top,14) }
}

// The maker's signature.
struct MakerLogo: View {
    private static let image = Bundle.main.url(forResource:"ZidhuXD",withExtension:"png",subdirectory:"Assets").flatMap { NSImage(contentsOf:$0) }
    var body: some View {
        if let image = Self.image {
            Image(nsImage:image).resizable().interpolation(.high).aspectRatio(contentMode:.fit).accessibilityLabel("ZidhuXD")
        }
    }
}
