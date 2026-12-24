// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

struct ControlsPage: View {
    @ObservedObject var store: Store
    @LocalState private var controller = true
    private func keys(_ title:String,_ items:[(String,String)]) -> some View {
        VStack(alignment:.leading,spacing:8) {
            Text(tr:title).font(.system(size:17,weight:.semibold)).padding(.bottom,3)
            ForEach(items.indices,id:\.self) { i in
                HStack {
                    Text(tr:items[i].0).foregroundStyle(Color.soft).lineLimit(1)
                    Spacer(minLength:6)
                    if items[i].1.contains("click") || items[i].1 == "Mouse" || items[i].1.contains("on,") || items[i].1 == "Arrow keys" { Text(tr:items[i].1).fontWeight(.medium) } else { Keycaps(items[i].1) }
                }.font(.system(size:13))
            }
        }.frame(maxWidth:.infinity)
    }
    var body: some View {
        PageView(title:"Controls",detail:"\(store.modernEngine ? "Fn F6" : "Fn F8") frees the pointer. Fn F10 opens the in-game settings.") {
            GlassPicker($controller,[(true,"Controller"),(false,"Keyboard and Mouse")])
        } content: {
            if controller { ControllerPanel(store:store) } else {
                if store.modernEngine {
                    HStack(alignment:.top,spacing:34) {
                        keys("On foot",[("Move","W A S D"),("Sprint, jump","Shift, Space"),("Crouch, cover","Ctrl, Q"),("Aim, fire","Right, left click"),("Interact","E"),("Weapon wheel","Tab")])
                        keys("Driving",[("Get in or out","F"),("Gas","W"),("Brake, reverse","S"),("Steer","A, D"),("Handbrake","Space"),("Horn, radio","N, Z")])
                        keys("Phone and menus",[("Move, phone","Arrow keys"),("Accept","Return"),("Back","Backspace"),("Pause, view","Esc, M"),("Change keys","Fn F10")])
                    }.padding(.top,22)
                } else {
                    HStack(alignment:.top,spacing:34) {
                        keys("On foot",[("Move","W A S D"),("Sprint, jump","Shift, Space"),("Look","Mouse"),("Aim","Right click"),("Fire","Left click"),("Weapon wheel","Tab")])
                        keys("Driving",[("Get in or out","F"),("Gas","W"),("Brake, reverse","S"),("Steer","A, D"),("Horn","E"),("Driving keys","H on, G switch")])
                        keys("Button prompts",[("A, B","Return, B"),("X, Y","X, Y"),("LT, RT","U, O"),("LB, RB","Tab, Q"),("D-pad","Arrow keys"),("View, Menu","V, Esc")])
                    }.padding(.top,22)
                }
                Heading("Mouse and steering","computermouse.fill")
                Group {
                    Row(title:"Mouse input") { Toggle(tr("Mouse input"),isOn:$store.library.options.mouse).toggleStyle(.switch) }
                    Row(title:"Mouse sensitivity") {
                        Slider(value:$store.library.options.sensitivity,in:0.25...3).frame(width:240)
                        Text(tr:String(format:"%.2f×",store.library.options.sensitivity)).font(.system(size:13)).monospacedDigit().foregroundStyle(Color.soft).frame(width:44,alignment:.trailing)
                    }.disabled(!store.library.options.mouse)
                    Row(title:"Smooth steering") { Toggle(tr("Smooth steering"),isOn:$store.library.options.smoothing).toggleStyle(.switch) }
                    Button(tr("Reset Mouse and Steering")) {
                        store.library.options.sensitivity = 1; store.library.options.smoothing = true; store.library.options.mouse = true
                    }.glassButton().padding(.top,12)
                }.disabled(store.locked)
                Note(store.modernEngine ? "Keys you change in the game are kept for the next start." : store.enhanced && store.library.input.keys != InputSettings.keyboard ? "These are the default keys. Controller, Remap shows yours."
                     : "If W walks when you want to drive, tap G.")
            }
        }
    }
}
