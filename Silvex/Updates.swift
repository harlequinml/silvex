// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

enum Links {
    static let project = URL(string:"https://github.com/zidhuship/silvex")!
    static let guide = URL(string:"https://github.com/zidhuship/silvex#set-up")!
    static let releases = URL(string:"https://github.com/zidhuship/silvex/releases")!
    static let help = URL(string:"https://t.me/+HoHORj9xV2QzY2E9")!
    static let coffee = URL(string:"https://buymeacoffee.com/zidhuxd")!
    static let maker = URL(string:"https://zidhuxd.com")!
    static func open(_ url:URL) { NSWorkspace.shared.open(url) }
}
