// SPDX-License-Identifier: GPL-3.0-or-later
import AppKit

/// An app with a window that is open next to Silvex, and the memory it uses together with its helpers.
struct OpenApp: Identifiable, Equatable {
    let id: pid_t
    let name: String
    let bytes: UInt64
    let browser: Bool
    static func size(_ bytes: UInt64) -> String {
        bytes >= 1 << 30 ? String(format:"%.1f GB",Double(bytes)/1_073_741_824) : "\(bytes >> 20) MB"
    }
}

enum OpenApps {
    /// Smaller apps are not worth a question.
    static let least: UInt64 = 300 << 20
    private static let browsers = ["com.apple.safari","com.google.chrome","com.brave.browser","org.mozilla","com.microsoft.edgemac","company.thebrowser",
                                   "com.operasoftware","com.vivaldi","org.chromium","app.zen-browser","com.kagi","com.duckduckgo","org.torproject"]
    static func isBrowser(_ bundle: String?) -> Bool {
        guard let bundle = bundle?.lowercased() else { return false }
        return browsers.contains { bundle.hasPrefix($0) }
    }
    /// Which of these to show: the large ones, largest first.
    static func pick(_ apps: [OpenApp]) -> [OpenApp] {
        apps.filter { $0.bytes >= least }.sorted { $0.bytes > $1.bytes }
    }
    static func running() -> [OpenApp] {
        let apps = NSWorkspace.shared.runningApplications.filter {
            $0.activationPolicy == .regular && !$0.isTerminated && $0.processIdentifier != getpid() && $0.bundleIdentifier != "com.apple.finder" &&
                $0.bundleIdentifier != Bundle.main.bundleIdentifier
        }
        guard !apps.isEmpty else { return [] }
        let use = memory(of:Set(apps.map(\.processIdentifier)))
        return pick(apps.map { OpenApp(id:$0.processIdentifier,name:$0.localizedName ?? "App",bytes:use[$0.processIdentifier] ?? 0,browser:isBrowser($0.bundleIdentifier)) })
    }
    /// Browser tabs are processes of their own. macOS knows which app each one works for.
    private static let owner: (pid_t) -> pid_t = {
        typealias Call = @convention(c) (pid_t) -> pid_t
        guard let symbol = dlsym(UnsafeMutableRawPointer(bitPattern:-2),"responsibility_get_pid_responsible_for_pid") else { return { $0 } }
        let call = unsafeBitCast(symbol,to:Call.self)
        return { call($0) }
    }()
    static func memory(of apps: Set<pid_t>) -> [pid_t:UInt64] {
        var pids = [pid_t](repeating:0,count:Int(max(0,proc_listallpids(nil,0))) + 64)
        let count = proc_listallpids(&pids,Int32(pids.count * MemoryLayout<pid_t>.stride))
        var total = [pid_t:UInt64]()
        for pid in pids.prefix(Int(max(0,count))) where pid > 0 {
            let app = apps.contains(pid) ? pid : owner(pid)
            guard apps.contains(app) else { continue }
            var info = rusage_info_v4()
            let result = withUnsafeMutablePointer(to:&info) {
                $0.withMemoryRebound(to:rusage_info_t?.self,capacity:1) { proc_pid_rusage(pid,RUSAGE_INFO_V4,$0) }
            }
            if result == 0 { total[app,default:0] += info.ri_phys_footprint }
        }
        return total
    }
    /// Asks an app to quit as its own Quit command does, so it can still offer to save. Never by force.
    static func quit(_ apps: [OpenApp]) {
        for app in apps { NSRunningApplication(processIdentifier:app.id)?.terminate() }
    }
    static func stillOpen(_ apps: [OpenApp]) -> [OpenApp] {
        apps.filter { NSRunningApplication(processIdentifier:$0.id)?.isTerminated == false }
    }
}
