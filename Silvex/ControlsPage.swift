// SPDX-License-Identifier: GPL-3.0-or-later
import SwiftUI

struct ControlsPage: View {
    @ObservedObject var store: Store
    @LocalState private var controller = true
    private func keys(_ title:String,_ items:[(String,String)]) -> some View {
        VStack(alignment:.leading,spacing:11) {
            Text(title).font(.system(size:17,weight:.semibold)).padding(.bottom,3)
            ForEach(items.indices,id:\.self) { i in
                HStack {
                    Text(items[i].0).foregroundStyle(Color.soft)
                    Spacer()
                    Text(items[i].1).fontWeight(.medium)
                }.font(.system(size:13))
            }
        }.frame(maxWidth:.infinity)
    }
    var body: some View {
        PageView(title:"Controls",detail:"Fn F8 frees the pointer. Fn F10 opens the in-game settings.") {
            GlassPicker($controller,[(true,"Controller"),(false,"Keyboard and Mouse")])
        } content: {
            if controller { ControllerPanel(store:store) } else {
                HStack(alignment:.top,spacing:44) {
                    keys("On foot",[("Move","W A S D"),("Sprint, jump","Shift, Space"),("Look","Mouse"),("Aim","Right click"),("Fire","Left click"),("Weapon wheel","Tab")])
                    keys("Driving",[("Get in or out","F"),("Gas","W"),("Brake, reverse","S"),("Steer","A, D"),("Horn","E"),("Driving keys","H on, G switch")])
                    keys("Button prompts",[("A, B","Return, B"),("X, Y","X, Y"),("LT, RT","U, O"),("LB, RB","Tab, Q"),("D-pad","Arrow keys"),("View, Menu","V, Esc")])
                }.padding(.top,22)
                Heading("Mouse and steering")
                Group {
                    Row(title:"Mouse input") { Toggle("Mouse input",isOn:$store.library.options.mouse).toggleStyle(.switch) }
                    Row(title:"Mouse sensitivity") {
                        Slider(value:$store.library.options.sensitivity,in:0.25...3).frame(width:240)
                        Text(String(format:"%.2f×",store.library.options.sensitivity)).font(.system(size:13)).monospacedDigit().foregroundStyle(Color.soft).frame(width:44,alignment:.trailing)
                    }.disabled(!store.library.options.mouse)
                    Row(title:"Smooth steering") { Toggle("Smooth steering",isOn:$store.library.options.smoothing).toggleStyle(.switch) }
                    Button("Reset Mouse and Steering") {
                        store.library.options.sensitivity = 1; store.library.options.smoothing = true; store.library.options.mouse = true
                    }.glassButton().padding(.top,12)
                }.disabled(store.locked)
                Note(store.enhanced && store.library.input.keys != InputSettings.keyboard ? "These are the default keys. Controller, Remap shows yours."
                     : "If W walks when you want to drive, tap G.")
            }
        }
    }
}
