// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

struct PerformanceView: View {
    @ObservedObject var store:Store
    private var current:Graphics { store.library.graphics }
    private var latest:RunReport? { store.runs.first }
    private var live:Bool { store.tracking && (store.measuring || !store.benchmark.complete) }
    private var rendered:Double? {
        if store.measuring && store.benchmark.seconds > 0 { return store.benchmark.rendered }
        return live ? store.sample?.real : latest?.fps
    }
    private var shown:Double? {
        if store.measuring && store.benchmark.seconds > 0 { return store.benchmark.displayed }
        return live ? store.sample?.total : latest?.displayed
    }
    private func number(_ value:Double?) -> String { value.map { String(format:"%.1f",$0) } ?? "–" }
    private var note:String {
        if store.measuring {
            if !store.benchmark.started { return "Waiting for the shaders to finish. Go back to the game." }
            return "Keep playing the same route. \(SetupProgress.clock(Int(store.benchmark.seconds))) of \(SetupProgress.clock(store.benchmark.length.rawValue))"
        }
        if store.missing { return "Shader data is unavailable. Check the engine in Setup." }
        if live { return store.sample == nil ? "Waiting for the first frames." : "Start the test, then go back to the game and play a route you can repeat." }
        if let last = latest { return last.observation }
        return "Play first, then start a test here and go back to the game."
    }
    private func outcome(_ run:RunReport) -> String {
        run.hot ? "Mac was hot" : run.memory ? "Low memory" : run.generated || run.profile.fg ? "Generated frames" : run.cleanTarget ? "Reached 35" : "Below 35"
    }
    private func offer(_ title:String,_ detail:String,_ config:Graphics) -> some View {
        Row(title:title,detail:detail) {
            Button(tr(current == config ? "In Use" : "Use")) { store.applyPerformance(config) }.glassButton()
                .disabled(store.locked || !store.canTune || current == config)
        }
    }
    var body:some View {
        PageView(title:"Benchmark",detail:"Counts the frames your Mac really renders. Results vary by scene and heat.") {
            Button(tr("Back to Graphics")) { store.performanceOpen = false }.glassButton()
            if store.tracking {
                Button(tr(store.measuring ? "Cancel Test" : "Start Test")) { if store.measuring { store.cancelMeasurement() } else { store.startMeasurement() } }
                    .glassButton().disabled(!store.measuring && (store.sample?.time == nil || store.missing))
            } else {
                Button(tr(store.timingRequired ? "Update and Play" : "Play")) { store.launch() }.glassButton(blue:true).disabled(store.game == nil || store.locked)
            }
        } content: {
            if rendered != nil || shown != nil { HStack {
                Figure(name:"rendered FPS",value:number(rendered))
                Figure(name:"FPS on screen",value:number(shown))
                Figure(name:"1% low",value:number(live ? nil:latest?.low))
            }.padding(.top,18) }
            if store.measuring { ProgressView(value:min(1,store.benchmark.seconds/Double(store.benchmark.length.rawValue))).padding(.top,16) }
            Note(note)
            Row(title:"Length") {
                GlassPicker($store.testLength,TestLength.allCases.map { ($0,$0.title) }).disabled(store.measuring)
            }.padding(.top,12)
            Heading("Suggestions","lightbulb.fill")
            if store.modernEngine { offer("Maximum FPS","A 720p picture, a lighter world and quicker made frames. The softest picture and the smoothest play",.fastest) }
            offer("Native 40","Frame generation off and lighter traffic, for the lowest input delay",store.speedProfile)
            if let next = store.suggestion { offer("Try next: \(next.base.name)",next.shortLabel,next) }
            if let last = store.game?.beforeOptimization, last != current {
                Row(title:"Previous graphics",detail:last.shortLabel) { Button(tr("Undo")) { store.undoPerformance() }.glassButton().disabled(store.locked) }
            }
            Heading("Recent tests","chart.bar.fill")
            if store.runs.isEmpty { Note("Nothing yet. Compare three runs on the same route.") }
            ForEach(store.runs.prefix(6)) { run in
                Row(title:run.profile.shortLabel,detail:outcome(run) + (run.gpu.map { ", GPU \($0)%" } ?? "")) {
                    Text(tr:"\(number(run.fps)) FPS").font(.system(size:15,weight:.semibold)).monospacedDigit()
                    Text(tr:"1% low \(number(run.low))").font(.system(size:12)).monospacedDigit().foregroundStyle(Color.soft).frame(width:90,alignment:.trailing)
                }
            }
        }
    }
}
