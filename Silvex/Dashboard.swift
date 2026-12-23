// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import Combine

struct Dashboard: View {
    static let size = CGSize(width:1120,height:720)
    static let version = Bundle.main.object(forInfoDictionaryKey:"CFBundleShortVersionString") as? String ?? ""
    static let build = Bundle.main.object(forInfoDictionaryKey:"CFBundleVersion") as? String ?? ""
    @ObservedObject var store: Store
    private let clock = Timer.publish(every:2,on:.main,in:.common).autoconnect()
    var body: some View {
        VStack(spacing:0) {
            ZStack {
                navigation
                HStack {
                    Spacer()
                    Button { Links.open(Links.coffee) } label: { Label("Buy me a coffee",systemImage:"cup.and.saucer.fill") }
                        .glassButton().help("buymeacoffee.com/zidhuxd")
                }
            }.padding(.horizontal,20).padding(.top,12)
            Group {
                switch store.page {
                case .play: HomePage(store:store)
                case .graphics: GraphicsPanel(store:store)
                case .controls: ControlsPage(store:store)
                case .shaders: ShaderDashboard(store:store)
                case .setup:
                    if store.installing { SetupLiveView(store:store) } else { SetupPage(store:store) }
                }
            }.frame(maxWidth:.infinity,maxHeight:.infinity)
            footer
        }
        .frame(width:Self.size.width,height:Self.size.height)
        .foregroundStyle(Color.paper)
        .background(Color.ground.ignoresSafeArea())
        .environment(\.colorScheme,.dark)
        .tint(Color.signal)
        .onReceive(clock) { _ in store.refresh() }
        .alert("Silvex",isPresented:Binding(get:{store.problem != nil},set:{if !$0 { store.problem=nil }})) {
            Button("OK",role:.cancel) {}
        } message: { Text(store.problem ?? "") }
    }
    private var navigation: some View {
        GlassPicker(choices:Page.allCases.map { ($0,$0.rawValue) },selected:Binding(get:{store.page},set:{ page in
            guard let page else { return }
            store.page = page
            if page == .shaders { store.scanCache() }
        }),height:34,size:14)
    }
    private var footer: some View {
        HStack(spacing:22) {
            if let sample = store.sample {
                Text(String(format:"%.0f FPS rendered",sample.real)).help("Frames the game itself renders each second")
                Text(String(format:"%.0f FPS on screen",sample.total)).help("Frames shown, including generated ones")
            }
            if let gpu = store.gpu { Text("GPU \(gpu)%") }
            if let ram = store.ram { Text(String(format:"%.1f of %d GB memory",ram,Hardware.memory)) }
            Spacer()
            Button { Links.open(Links.maker) } label: { MakerLogo().frame(height:26).opacity(0.92).contentShape(Rectangle()) }
                .buttonStyle(.plain).help("Made by ZidhuXD")
        }.font(.system(size:12,weight:.medium)).monospacedDigit().foregroundStyle(Color.soft)
            .padding(.horizontal,28).frame(height:56)
    }
}
