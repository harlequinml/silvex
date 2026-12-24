// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

struct Sidebar: View {
    static let width:CGFloat = 222
    @ObservedObject var store:Store
    @Namespace private var slot
    @Environment(\.accessibilityReduceMotion) private var still
    private func open(_ page:Page) {
        store.page = page
        if page == .shaders { store.scanCache() }
    }
    private func badge(_ page:Page) -> Bool {
        page == .setup && (store.needsEngine || store.engineUnfinished || store.outdated || store.engineUpdate != nil || store.requirement != nil)
    }
    private var pages:some View {
        VStack(spacing:3) {
            ForEach(Page.allCases,id:\.self) { page in
                let on = store.page == page
                Button { open(page) } label: {
                    HStack(spacing:11) {
                        Image(systemName:page.icon).font(.system(size:14,weight:.semibold)).foregroundStyle(on ? .white : Color.accentBlue).frame(width:20)
                        Text(tr:page.rawValue).font(.system(size:14,weight:on ? .semibold:.medium)).foregroundStyle(on ? .white : Color.paper)
                        Spacer()
                        if badge(page) { Circle().fill(Color.signal).frame(width:8,height:8).accessibilityLabel(tr("Needs attention")) }
                    }.padding(.horizontal,12).frame(height:36)
                        .background { if on { GlassFill(shape:Capsule(),blue:true).matchedGeometryEffect(id:"page",in:slot) } }.contentShape(Capsule())
                }.buttonStyle(.plain).keyboardShortcut(KeyEquivalent(Character(String(Page.allCases.firstIndex(of:page)!+1))),modifiers:.command)
                    .accessibilityAddTraits(on ? .isSelected:[])
            }
        }.animation(still ? nil:.smooth(duration:0.24),value:store.page)
    }
    private var games:some View {
        VStack(alignment:.leading,spacing:2) {
            Text(tr:"Games").font(.system(size:12,weight:.semibold)).foregroundStyle(Color.soft).padding(.leading,12).padding(.bottom,4)
            ForEach(store.library.games.prefix(5)) { game in
                let on = game.id == store.game?.id
                Button { store.select(game); open(.play) } label: {
                    HStack(spacing:11) {
                        Image(systemName:on ? "checkmark.circle.fill":"circle").font(.system(size:13)).foregroundStyle(on ? Color.accentBlue:Color.soft.opacity(0.6)).frame(width:20)
                        Text(verbatim:game.shownTitle).font(.system(size:13,weight:.medium)).lineLimit(1)
                        Spacer()
                    }.padding(.horizontal,12).frame(height:30).contentShape(Rectangle())
                }.buttonStyle(.plain).disabled(store.locked).accessibilityAddTraits(on ? .isSelected:[])
            }
            Button { store.add() } label: {
                HStack(spacing:11) {
                    Image(systemName:"plus").font(.system(size:12,weight:.bold)).foregroundStyle(Color.soft).frame(width:20)
                    Text(tr:"Add a Game…").font(.system(size:13)).foregroundStyle(Color.soft)
                    Spacer()
                }.padding(.horizontal,12).frame(height:30).contentShape(Rectangle())
            }.buttonStyle(.plain).disabled(store.locked)
        }
    }
    private func meter(_ name:String,_ value:String,_ part:Double,warn:Bool = false) -> some View {
        VStack(spacing:5) {
            HStack {
                Text(tr:name).foregroundStyle(Color.soft)
                Spacer()
                Text(tr:value).fontWeight(.medium).monospacedDigit()
            }.font(.system(size:11))
            GeometryReader { box in
                Capsule().fill(Color.paper.opacity(0.12))
                Capsule().fill(warn ? Color.orange:Color.signal).frame(width:max(4,box.size.width*min(1,max(0,part))))
            }.frame(height:4)
        }.accessibilityElement(children:.ignore).accessibilityLabel(tr(name)).accessibilityValue(tr(value))
    }
    private var mac:some View {
        let (word,part):(String,Double) = switch store.heat {
        case .nominal: ("Cool",0.2)
        case .fair: ("Warm",0.5)
        case .serious: ("Hot",0.8)
        case .critical: ("Too hot",1)
        @unknown default: ("–",0)
        }
        return VStack(spacing:11) {
            meter("Graphics",store.gpu.map { "\($0)%" } ?? "–",Double(store.gpu ?? 0)/100)
            meter("Memory",store.ram.map { String(format:"%.1f of %d GB",$0,Hardware.memory) } ?? "–",(store.ram ?? 0)/Double(max(1,Hardware.memory)))
            meter("Heat",word,part,warn:store.heat == .serious || store.heat == .critical)
        }.padding(.horizontal,12)
    }
    var body:some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:9) {
                SilvexMark().frame(width:26,height:26)
                Text(tr:"Silvex").font(.system(size:17,weight:.bold))
            }.padding(.leading,12).padding(.top,54).padding(.bottom,18)
            pages
            games.padding(.top,24)
            Spacer(minLength:16)
            mac
            Button { Links.open(Links.help) } label: { HStack(spacing:7) { TelegramMark(); Text(tr:"Get help") }.frame(maxWidth:.infinity) }
                .glassButton().help(tr("Ask in the Silvex group on Telegram")).frame(maxWidth:.infinity).padding(.top,20)
            Button { Links.open(Links.coffee) } label: { Label(tr("Buy me a coffee"),systemImage:"cup.and.saucer.fill").frame(maxWidth:.infinity) }
                .glassButton().help(tr("buymeacoffee.com/zidhuxd")).frame(maxWidth:.infinity).padding(.top,8)
            Button { Links.open(Links.maker) } label: { MakerLogo().frame(height:22).opacity(0.85).contentShape(Rectangle()) }
                .buttonStyle(.plain).help(tr("Made by ZidhuXD")).frame(maxWidth:.infinity).padding(.top,14).padding(.bottom,16)
        }.padding(.horizontal,10).frame(width:Self.width).frame(maxHeight:.infinity).liquidGlass(24)
    }
}
