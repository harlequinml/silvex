// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

private struct LiveMeter: View {
    let progress: SetupProgress
    var body: some View {
        Group {
            if let portion = progress.fraction { ProgressView(value:portion) }
            else if progress.paused { ProgressView(value:0) }
            else { ProgressView().progressViewStyle(.linear) }
        }.accessibilityLabel(tr(progress.title)).accessibilityValue(tr(progress.detail))
    }
}

private struct Stages: View {
    let phase: SetupPhase
    let packed: Bool
    var body: some View {
        HStack(spacing:0) {
            ForEach(SetupPhase.shown(packed:packed),id:\.rawValue) { item in
                let done = item.rawValue < phase.rawValue
                HStack(spacing:6) {
                    Image(systemName:done ? "checkmark.circle.fill" : item == phase ? "circle.dotted.circle.fill" : "circle")
                        .foregroundStyle(done || item == phase ? AnyShapeStyle(Color.signal) : AnyShapeStyle(.tertiary))
                    Text(tr:item.name(packed:packed)).foregroundStyle(item == phase ? Color.paper:Color.soft)
                }.font(.system(size:13,weight:item == phase ? .semibold:.regular)).frame(maxWidth:.infinity,alignment:.leading)
                    .accessibilityElement(children:.ignore).accessibilityLabel(tr(item.name(packed:packed))).accessibilityValue(tr(done ? "Done" : item == phase ? "Current step":"Upcoming"))
            }
        }
    }
}

struct SetupLiveView: View {
    @ObservedObject var store:Store
    var body:some View {
        let s = store.setupProgress
        PageView(title:s.title,detail:s.detail) {
            Button(tr(store.showSetupPanel ? "Hide Small Window" : "Show Small Window")) { store.showSetupPanel.toggle() }.glassButton()
            if store.autoPlay { Button(tr("Don't Open the Game")) { store.skipAutoPlay() }.glassButton() }
            Button(tr(store.stopping ? "Stopping…" : "Stop Setup")) { store.stop() }.glassButton().disabled(store.stopping)
        } content: {
            HStack {
                if let percent = s.percent { Figure(name:s.packed ? "done" : "of this step",value:percent) }
                Figure(name:"elapsed",value:SetupProgress.clock(s.elapsed))
                if let estimate = s.estimate { Figure(name:"left to compile, about",value:SetupProgress.clock(estimate)) }
            }.padding(.top,22)
            LiveMeter(progress:s).padding(.vertical,22)
            Stages(phase:s.phase,packed:s.packed)
            Note(store.autoPlay ? "Your game opens when setup finishes. Your game files stay where they are." : "You can keep using your Mac. Your game files stay where they are.")
            Text(tr:s.advice).font(.system(size:12)).foregroundStyle(s.paused ? AnyShapeStyle(.orange) : AnyShapeStyle(Color.soft)).padding(.top,6)
        }
    }
}

struct SetupMiniView: View {
    @ObservedObject var store:Store
    var body: some View {
        let s = store.setupProgress
        VStack(alignment:.leading,spacing:14) {
            HStack {
                Text(tr:"Setting up Silvex").font(.system(size:13,weight:.medium)).foregroundStyle(Color.soft)
                Spacer()
                Button { store.showSetupPanel = false } label: { Image(systemName:"xmark.circle.fill").font(.system(size:17)).foregroundStyle(Color.soft) }
                    .buttonStyle(.plain).help(tr("Hide this. Setup continues.")).accessibilityLabel(tr("Hide progress"))
            }
            HStack(alignment:.firstTextBaseline) {
                Text(tr:s.title).font(.system(size:21,weight:.semibold)).lineLimit(1).minimumScaleFactor(0.75)
                Spacer()
                if let percent = s.percent { Text(tr:percent).font(.system(size:21,weight:.semibold)).monospacedDigit() }
            }
            LiveMeter(progress:s)
            HStack {
                Text(tr:s.total > 0 || s.packed ? s.detail : "Step \(s.phase.rawValue+1) of \(SetupPhase.allCases.count)")
                Spacer()
                Text(tr:SetupProgress.clock(s.elapsed))
            }.monospacedDigit().font(.system(size:12)).foregroundStyle(Color.soft)
        }.padding(22).frame(width:398,height:208).glassPanel(30)
            .environment(\.colorScheme,.dark).tint(Color.signal)
    }
}
