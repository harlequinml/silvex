// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

/// Shown after Play while other large apps are open.
struct OpenAppsPanel: View {
    @ObservedObject var store: Store
    private var chosen:[OpenApp] { store.openApps.filter { store.appsToQuit.contains($0.id) } }
    private func icon(_ app:OpenApp) -> NSImage? { store.isPreview ? nil : NSRunningApplication(processIdentifier:app.id)?.icon }
    private func row(_ app:OpenApp) -> some View {
        Toggle(isOn:Binding(get:{store.appsToQuit.contains(app.id)},set:{ if $0 { store.appsToQuit.insert(app.id) } else { store.appsToQuit.remove(app.id) } })) {
            HStack(spacing:11) {
                if let image = icon(app) { Image(nsImage:image).resizable().frame(width:30,height:30) }
                else { Image(systemName:app.browser ? "globe" : "app.fill").font(.system(size:20)).foregroundStyle(Color.accentBlue).frame(width:30,height:30) }
                Text(verbatim:app.name).font(.system(size:14,weight:.medium)).lineLimit(1)
                Spacer(minLength:12)
                Text(tr:OpenApp.size(app.bytes)).font(.system(size:13)).monospacedDigit().foregroundStyle(Color.soft)
            }.padding(.leading,6).contentShape(Rectangle())
        }.toggleStyle(.checkbox).padding(.vertical,7)
    }
    var body: some View {
        let total = store.openApps.reduce(0) { $0 + $1.bytes }
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:14) {
                Image(systemName:"memorychip").font(.system(size:26,weight:.medium)).foregroundStyle(Color.accentBlue)
                Text(tr:"Close other apps first?").font(.system(size:22,weight:.bold))
            }
            Text(tr:"\(store.openApps.count == 1 ? "This app is" : "These apps are") using \(OpenApp.size(total)) of memory. The game needs about 11 GB, and this Mac has \(Hardware.memory) GB. With fewer apps open, it runs smoother and the sound breaks up less.")
                .font(.system(size:13)).foregroundStyle(Color.soft).fixedSize(horizontal:false,vertical:true).padding(.top,10).padding(.bottom,12)
            Hairline()
            ScrollView {
                VStack(spacing:0) { ForEach(store.openApps) { app in row(app); Hairline().opacity(0.7) } }
            }.frame(height:min(270,CGFloat(store.openApps.count)*45)).disabled(store.quitting)
            Text(tr:store.quitNote.isEmpty ? "Each app can still ask you to save your work." : store.quitNote).font(.system(size:12))
                .foregroundStyle(store.quitNote.isEmpty ? Color.soft : Color.paper).fixedSize(horizontal:false,vertical:true).padding(.top,12)
            Toggle(tr("Show this before I play"),isOn:Binding(get:{store.library.options.appWarning != false},set:{store.library.options.appWarning = $0 ? nil : false}))
                .toggleStyle(.checkbox).font(.system(size:12)).padding(.top,10)
            HStack(spacing:10) {
                Button(tr("Cancel")) { store.closeApps(.cancel) }.glassButton().keyboardShortcut(.cancelAction)
                Spacer(minLength:0)
                if chosen.isEmpty {
                    Button(tr("Play Anyway")) { store.closeApps(.play) }.glassButton(blue:true).keyboardShortcut(.defaultAction)
                } else {
                    Button(tr("Play Anyway")) { store.closeApps(.play) }.glassButton()
                    Button(tr(store.quitting ? "Closing…" : chosen.count == 1 ? "Quit \(chosen[0].name) and Play" : "Quit \(chosen.count) Apps and Play")) { store.closeApps(.quit) }
                        .glassButton(blue:true).keyboardShortcut(.defaultAction)
                }
            }.disabled(store.quitting).padding(.top,20)
        }.padding(26).frame(width:500).background(Color.ground).foregroundStyle(Color.paper).environment(\.colorScheme,.dark).tint(Color.signal)
    }
}
