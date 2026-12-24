// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI
import GameController
import Combine

// Observe only while this view is visible. Wine owns the gameplay input path.
@MainActor final class PadMonitor: ObservableObject {
    @Published var connected = [String]()
    @Published var active = ""
    func scan() {
        let pads = GCController.controllers()
        let names = pads.map { pad -> String in
            let name = pad.vendorName ?? pad.productCategory
            return pad.extendedGamepad == nil ? name + " · limited" : name
        }
        if names != connected { connected = names }
        let inputs = pads.compactMap(\.extendedGamepad).flatMap { pad -> [String] in
            let buttons:[(String,GCControllerButtonInput)] = [
                ("A / Cross",pad.buttonA), ("B / Circle",pad.buttonB), ("X / Square",pad.buttonX),
                ("Y / Triangle",pad.buttonY), ("LB",pad.leftShoulder), ("RB",pad.rightShoulder),
                ("LT",pad.leftTrigger), ("RT",pad.rightTrigger), ("Menu",pad.buttonMenu)]
            var pressed = buttons.filter { $0.1.isPressed }.map { $0.0 }
            for (label,axis) in [("L",pad.leftThumbstick),("R",pad.rightThumbstick),("D-pad",pad.dpad)] {
                if abs(axis.xAxis.value) > 0.15 || abs(axis.yAxis.value) > 0.15 { pressed.append(label) }
            }
            return pressed
        }.joined(separator:"  ·  ")
        if inputs != active { active = inputs }
    }
}

struct ControllerPanel: View {
    @ObservedObject var store:Store
    @StateObject private var monitor = PadMonitor()
    @LocalState private var showingMap = false
    private let pulse = Timer.publish(every:0.1,on:.main,in:.common).autoconnect()
    var body: some View {
        VStack(alignment:.leading,spacing:0) {
            HStack(spacing:18) {
                Image(systemName:"gamecontroller.fill").font(.system(size:44)).foregroundStyle(monitor.connected.isEmpty ? AnyShapeStyle(Color.soft) : AnyShapeStyle(Color.signal))
                VStack(alignment:.leading,spacing:4) {
                    Text(tr:monitor.connected.isEmpty ? "Connect a controller" : monitor.connected.joined(separator:", ")).font(.system(size:20,weight:.semibold)).lineLimit(1)
                    Text(tr:monitor.connected.isEmpty ? "Pair DualSense, DualShock or Xbox over Bluetooth, or plug it in."
                         : monitor.active.isEmpty ? "Press a button to test it." : monitor.active).font(.system(size:13)).foregroundStyle(Color.soft).lineLimit(1)
                }
                Spacer()
                Button(tr("Open Bluetooth")) {
                    if let url = URL(string:"x-apple.systempreferences:com.apple.BluetoothSettings") { NSWorkspace.shared.open(url) }
                }.glassButton()
            }.padding(.top,22)
            Group {
                Heading("Input","gamecontroller.fill")
                Row(title:"Use controllers") { Toggle(tr("Use controllers"),isOn:$store.library.input.enabled).toggleStyle(.switch) }
                if !store.modernEngine { Row(title:"Combine with the keyboard",detail:"Try this if the game ignores a connected controller") { Toggle(tr("Combine"),isOn:$store.library.input.unified).toggleStyle(.switch) } }
                Row(title:"Rumble",detail:"Where the controller supports it") { Toggle(tr("Rumble"),isOn:$store.library.input.rumble).toggleStyle(.switch) }.disabled(!store.library.input.enabled)
                Heading("Sticks","l.joystick.fill")
                Adjustment(name:"Dead zone",value:$store.library.input.zone,range:0...40,step:1)
                if !store.modernEngine { Adjustment(name:"Right stick speed",value:$store.library.input.gain,range:50...200,step:5).disabled(!store.enhanced) }
                Button(tr(store.modernEngine ? "Remap Buttons…" : "Remap Buttons and Keys…")) { showingMap = true }.glassButton().disabled(!store.enhanced).padding(.top,12)
            }.disabled(store.locked || !store.canTune)
            Note(store.modernEngine ? "Changes apply the next time you play. Stick speed and curves are in the game: press Fn F10." : store.enhanced ? "Changes apply the next time you play." : store.game?.linked == true ? "The linked game manages its own input."
                 : "Add a game and update the engine in Setup to remap buttons.")
        }.onAppear { monitor.scan() }.onReceive(pulse) { _ in if NSApp.isActive && !store.locked { monitor.scan() } }
            .sheet(isPresented:$showingMap) { RemapPanel(store:store) }
    }
}

struct RemapPanel:View {
    @Environment(\.dismiss) var dismiss
    @ObservedObject var store:Store
    @LocalState private var pad = true
    private let keyboardActions = ["Forward / Gas","Left","Back / Brake","Right","Enter / Exit","Drive / Walk","Drive only","Cover","Interact / Horn","Aim","Fire","Camera","Reload","Stick","Pause","Look up","Look left","Look down","Look right","B prompt","X prompt","Y prompt"]
    private let padActions = ["A  ·  Cross","B  ·  Circle","X  ·  Square","Y  ·  Triangle","LB  ·  L1","RB  ·  R1"]
    var body:some View {
        let alphabet = pad ? InputSettings.pad : InputSettings.keyboard
        let actions = pad ? padActions : keyboardActions
        let route = pad ? $store.library.input.buttons : $store.library.input.keys
        VStack(alignment:.leading,spacing:18) {
            HStack {
                Text(tr:"Button mapping").font(.title2.bold())
                Spacer()
                if !store.modernEngine {
                    Picker("Device",selection:$pad) {
                        Text(tr:"Gamepad").tag(true)
                        Text(tr:"Keyboard").tag(false)
                    }.pickerStyle(.segmented).labelsHidden().frame(width:215)
                }
            }
            Text(tr:"Pick a physical button for each action. Occupied buttons swap places. Changes apply next launch.")
                .foregroundStyle(Color.soft)
            LazyVGrid(columns:[GridItem(.flexible(),spacing:30),GridItem(.flexible())],spacing:8) {
                ForEach(actions.indices,id:\.self) { index in
                    HStack {
                        Text(tr:actions[index])
                        Spacer()
                        Picker(actions[index],selection:Binding(get:{
                            Array(InputSettings.validated(route.wrappedValue,alphabet))[index]
                        },set:{ value in
                            route.wrappedValue = InputSettings.swapping(route.wrappedValue,in:alphabet,index:index,key:value)
                        })) {
                            ForEach(Array(alphabet),id:\.self) { item in
                                Text(tr:pad && item == "L" ? "LB" : pad && item == "R" ? "RB" : String(item)).tag(item)
                            }
                        }.labelsHidden().frame(width:75)
                    }
                }
            }.id(pad)
            HStack {
                Button(tr("Restore defaults")) { route.wrappedValue = alphabet }
                Spacer()
                Button(tr("Done")) { dismiss() }.keyboardShortcut(.defaultAction)
            }
        }.padding(24).frame(width:580).preferredColorScheme(.dark)
    }
}
