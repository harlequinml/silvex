// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import Combine

struct Dashboard: View {
    static let size = CGSize(width:1200,height:780)
    static let smallest = CGSize(width:1060,height:720)
    static let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""
    static let build = Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? ""
    @ObservedObject var store: Store
    private let clock = Timer.publish(every:2,tolerance:0.5,on:.main,in:.common).autoconnect()
    @ViewBuilder private var pages: some View {
        // Behind the sidebar as well, so its glass has something to bend.
        if store.page == .play { Backdrop(store:store).transition(.opacity) }
        Group {
            switch store.page {
            case .play: HomePage(store:store)
            case .graphics: GraphicsPanel(store:store)
            case .controls: ControlsPage(store:store)
            case .shaders: ShaderDashboard(store:store)
            case .setup:
                if store.installing { SetupLiveView(store:store) } else { SetupPage(store:store) }
            }
        }.frame(maxWidth:.infinity,maxHeight:.infinity).padding(.leading,Sidebar.width+10)
        Sidebar(store:store).padding(10)
    }
    var body: some View {
        ZStack(alignment:.leading) {
            if store.resting { Color.clear } else { pages }
        }
        .id(store.language)
        .environment(\.layoutDirection,store.language.rightToLeft ? .rightToLeft : .leftToRight)
        .ignoresSafeArea()
        .frame(minWidth:Self.smallest.width,maxWidth:.infinity,minHeight:Self.smallest.height,maxHeight:.infinity)
        .foregroundStyle(Color.paper)
        .background(Color.ground.ignoresSafeArea())
        .environment(\.colorScheme,.dark)
        .tint(Color.signal)
        .onAppear { store.loadScene() }
        .onReceive(clock) { _ in store.refresh() }
        .sheet(isPresented:Binding(get:{!store.openApps.isEmpty},set:{ if !$0 { store.closeApps(.cancel) } })) { OpenAppsPanel(store:store).interactiveDismissDisabled(store.quitting) }
        .alert("Silvex",isPresented:Binding(get:{store.problem != nil},set:{if !$0 { store.problem=nil }})) {
            Button(tr("OK"),role:.cancel) {}
        } message: { Text(tr:store.problem ?? "") }
    }
}

/// The player's own last session. Until there is one, the Silvex strip, larger than the window.
struct Backdrop: View {
    @ObservedObject var store:Store
    var body:some View {
        GeometryReader { box in
            if let scene = store.scene {
                Image(nsImage:scene).resizable().interpolation(.high).aspectRatio(contentMode:.fill)
                    .frame(width:box.size.width,height:box.size.height).clipped()
                    .overlay(LinearGradient(stops:[.init(color:.black.opacity(0.18),location:0),.init(color:.black.opacity(0.10),location:0.35),.init(color:Color.ground.opacity(0.92),location:0.84),.init(color:Color.ground,location:1)],startPoint:.top,endPoint:.bottom))
            } else {
                SilvexStrip().frame(width:box.size.height*0.98,height:box.size.height*0.98)
                    .position(x:box.size.width*0.80,y:box.size.height*0.33)
                    .frame(width:box.size.width,height:box.size.height).clipped()
            }
        }.ignoresSafeArea().accessibilityHidden(true)
    }
}
