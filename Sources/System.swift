import Foundation
import IOKit.ps
import Security

/// Runs a program and returns its combined output. Never goes through a shell.
@discardableResult
func run(_ path: String, _ args: [String]) -> String {
    let p = Process()
    p.executableURL = URL(fileURLWithPath: path)
    p.arguments = args
    let pipe = Pipe()
    p.standardOutput = pipe
    p.standardError = pipe
    do { try p.run() } catch { return "" }
    let data = pipe.fileHandleForReading.readDataToEndOfFile()
    p.waitUntilExit()
    return String(decoding: data, as: UTF8.self).trimmingCharacters(in: .whitespacesAndNewlines)
}

/// Runs a shell command as root. macOS shows its own password dialog; RudCleanApp never sees the password.
/// Returns an error message, or nil on success.
func runAsAdmin(_ command: String) -> String? {
    let escaped = command.replacingOccurrences(of: "\\", with: "\\\\").replacingOccurrences(of: "\"", with: "\\\"")
    var err: NSDictionary?
    NSAppleScript(source: "do shell script \"\(escaped)\" with administrator privileges")?.executeAndReturnError(&err)
    return err?[NSAppleScript.errorMessage] as? String
}

// MARK: Protection

struct Check: Identifiable {
    let name: String
    let ok: Bool
    let detail: String
    var settings: String? = nil
    var id: String { name }
}

enum Guard {
    /// macOS's own protections. RudCleanApp has no malware signature database of its own.
    static func checks() -> [Check] {
        let sip = run("/usr/bin/csrutil", ["status"]).contains("enabled")
        let gatekeeper = run("/usr/sbin/spctl", ["--status"]).contains("enabled")
        let fileVault = run("/usr/bin/fdesetup", ["status"]).contains("On")
        let firewall = run("/usr/libexec/ApplicationFirewall/socketfilterfw", ["--getglobalstate"]).contains("enabled")
        let critical = run("/usr/bin/defaults", ["read", "/Library/Preferences/com.apple.SoftwareUpdate", "CriticalUpdateInstall"])
        let xprotect = run("/usr/bin/defaults", ["read", "/Library/Apple/System/Library/CoreServices/XProtect.bundle/Contents/Info", "CFBundleShortVersionString"])
        let security = "x-apple.systempreferences:com.apple.preference.security"
        return [
            Check(name: "System Integrity Protection", ok: sip,
                  detail: sip ? "On. System files are protected from changes." : "Off. Turn it back on from macOS Recovery."),
            Check(name: "Gatekeeper", ok: gatekeeper,
                  detail: gatekeeper ? "On. Only trusted apps open without a warning." : "Off. Any downloaded app can run.",
                  settings: security + "?General"),
            Check(name: "FileVault", ok: fileVault,
                  detail: fileVault ? "On. Your disk is encrypted." : "Off. Anyone with your Mac can read the disk.",
                  settings: security + "?FileVault"),
            Check(name: "Firewall", ok: firewall,
                  detail: firewall ? "On. Unwanted incoming connections are blocked." : "Off. Recommended on public Wi-Fi.",
                  settings: "x-apple.systempreferences:com.apple.Network-Settings.extension?Firewall"),
            Check(name: "Automatic security updates", ok: critical != "0",
                  detail: critical != "0" ? "On. XProtect and security fixes install automatically." : "Off. Security fixes wait for you.",
                  settings: "x-apple.systempreferences:com.apple.Software-Update-Settings.extension"),
            Check(name: "XProtect malware definitions", ok: !xprotect.isEmpty && !xprotect.contains("does not exist"),
                  detail: xprotect.isEmpty ? "Not found." : "Apple's built-in scanner, version \(xprotect)."),
        ]
    }

    /// Who signed the code at `path`: "Apple", "Developer ID <team>", "Ad-hoc signed", "Unsigned or broken", or "Missing".
    static func signer(of path: String) -> String {
        guard Disk.fm.fileExists(atPath: path) else { return "Missing" }
        var code: SecStaticCode?
        guard SecStaticCodeCreateWithPath(URL(fileURLWithPath: path) as CFURL, [], &code) == errSecSuccess, let code else {
            return "Unsigned or broken"
        }
        guard SecStaticCodeCheckValidity(code, SecCSFlags(rawValue: kSecCSDoNotValidateResources), nil) == errSecSuccess else {
            return "Unsigned or broken"
        }
        var info: CFDictionary?
        SecCodeCopySigningInformation(code, SecCSFlags(rawValue: kSecCSSigningInformation), &info)
        let d = info as? [String: Any] ?? [:]
        if let team = d[kSecCodeInfoTeamIdentifier as String] as? String { return "Developer ID \(team)" }
        if let flags = d[kSecCodeInfoFlags as String] as? UInt32, flags & 0x2 != 0 { return "Ad-hoc signed" }
        return "Apple"
    }
}

// MARK: Background items

struct LaunchItem: Identifiable {
    enum Domain: String { case user = "Your agents", agents = "All users' agents", daemons = "System daemons" }
    let plist: URL
    let label: String
    let program: String?
    let domain: Domain
    var signer = ""
    var disabled = false
    var id: URL { plist }

    /// Why this item deserves a look, or nil.
    var risk: String? {
        guard let program else { return nil }
        if signer == "Missing" { return "Its program is gone, so it's a leftover" }
        if signer == "Unsigned or broken" { return "Its program is unsigned or its signature is broken" }
        if program.contains("/tmp/") || program.contains("/.") { return "Runs from a hidden or temporary folder" }
        return nil
    }
}

enum Agents {
    static let uid = getuid()

    /// Labels are fed to launchctl, so only plain reverse-DNS characters are accepted.
    static func safeLabel(_ s: String) -> Bool {
        !s.isEmpty && s.unicodeScalars.allSatisfy { CharacterSet.alphanumerics.contains($0) || ".-_".unicodeScalars.contains($0) }
    }

    static func items() -> [LaunchItem] {
        let dirs: [(URL, LaunchItem.Domain)] = [
            (Disk.library.appendingPathComponent("LaunchAgents"), .user),
            (URL(fileURLWithPath: "/Library/LaunchAgents"), .agents),
            (URL(fileURLWithPath: "/Library/LaunchDaemons"), .daemons),
        ]
        let userDisabled = run("/bin/launchctl", ["print-disabled", "gui/\(uid)"])
        return dirs.flatMap { dir, domain in
            Disk.list(dir).filter { $0.pathExtension == "plist" }.compactMap { plist -> LaunchItem? in
                guard let d = NSDictionary(contentsOf: plist) as? [String: Any], let label = d["Label"] as? String else { return nil }
                let program = d["Program"] as? String ?? (d["ProgramArguments"] as? [String])?.first
                var item = LaunchItem(plist: plist, label: label, program: program, domain: domain)
                item.signer = program.map(Guard.signer(of:)) ?? "Unknown"
                item.disabled = userDisabled.contains("\"\(label)\" => disabled") || userDisabled.contains("\"\(label)\" => true")
                return item
            }
        }
    }

    /// Turns an item off or on so it stays that way after a restart. Daemons ask for an admin password.
    static func setEnabled(_ item: LaunchItem, _ on: Bool) -> String? {
        guard safeLabel(item.label), safeLabel(item.plist.deletingPathExtension().lastPathComponent) else {
            return "This item's name has unexpected characters, so RudCleanApp won't touch it."
        }
        if item.domain == .daemons {
            let target = "system/\(item.label)"
            return runAsAdmin(on ? "launchctl enable \(target); launchctl bootstrap system '\(item.plist.path)'"
                                 : "launchctl bootout \(target); launchctl disable \(target)")
        }
        let target = "gui/\(uid)/\(item.label)"
        if on {
            run("/bin/launchctl", ["enable", target])
            run("/bin/launchctl", ["bootstrap", "gui/\(uid)", item.plist.path])
        } else {
            run("/bin/launchctl", ["bootout", target])
            run("/bin/launchctl", ["disable", target])
        }
        return nil
    }
}

// MARK: Maintenance

struct Chore: Identifiable, Hashable {
    let id: String
    let name: String
    let detail: String
    let icon: String
    let command: String
    let admin: Bool
}

enum Maintenance {
    static let chores: [Chore] = [
        Chore(id: "ram", name: "Free up RAM", detail: "Clears inactive memory so apps get more room.",
              icon: "memorychip", command: "/usr/sbin/purge", admin: true),
        Chore(id: "dns", name: "Flush DNS cache", detail: "Fixes sites that won't load after a network change.",
              icon: "network", command: "/usr/bin/dscacheutil -flushcache; /usr/bin/killall -HUP mDNSResponder", admin: true),
        Chore(id: "scripts", name: "Run maintenance scripts", detail: "Runs macOS's daily, weekly and monthly housekeeping.",
              icon: "gearshape.2", command: "/usr/sbin/periodic daily weekly monthly", admin: true),
        Chore(id: "snapshots", name: "Thin Time Machine snapshots", detail: "Frees space held by local snapshots.",
              icon: "clock.arrow.circlepath", command: "/usr/bin/tmutil thinlocalsnapshots / 999999999999 4", admin: true),
        Chore(id: "spotlight", name: "Reindex Spotlight", detail: "Rebuilds search when it misses files. Runs in the background.",
              icon: "magnifyingglass", command: "/usr/bin/mdutil -E /", admin: true),
        Chore(id: "launchservices", name: "Rebuild Launch Services", detail: "Fixes duplicate apps in Open With menus.",
              icon: "arrow.triangle.2.circlepath",
              command: "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister -kill -r -domain local -domain system -domain user",
              admin: false),
    ]

    /// Runs the chores; all admin ones share a single password prompt. Returns an error message or nil.
    static func perform(_ chores: [Chore]) -> String? {
        for c in chores where !c.admin { run("/bin/sh", ["-c", c.command]) }
        let admin = chores.filter(\.admin).map(\.command).joined(separator: "; ")
        return admin.isEmpty ? nil : runAsAdmin(admin)
    }
}

// MARK: Updater

struct AppUpdate: Identifiable {
    let app: AppInfo
    let latest: String
    var storeURL: URL?
    var id: URL { app.url }
}

enum Updater {
    static func isNewer(_ a: String, than b: String) -> Bool {
        !a.isEmpty && !b.isEmpty && a.compare(b, options: .numeric) == .orderedDescending
    }

    /// Newest short version and build number in a Sparkle appcast.
    static func newest(inAppcast data: Data) -> (short: String?, build: String?) {
        let p = AppcastParser()
        let x = XMLParser(data: data)
        x.delegate = p
        x.parse()
        let newest = { (v: [String]) in v.max { isNewer($1, than: $0) } }
        return (newest(p.shorts), newest(p.builds))
    }

    /// Checks App Store apps with Apple's lookup API and others with their Sparkle feed.
    static func check(_ apps: [AppInfo]) async -> [AppUpdate] {
        await withTaskGroup(of: AppUpdate?.self) { group in
            for a in apps where a.isAppStore || a.feed != nil { group.addTask { await check(a) } }
            var out: [AppUpdate] = []
            for await u in group { if let u { out.append(u) } }
            return out.sorted { $0.app.name < $1.app.name }
        }
    }

    static func check(_ a: AppInfo) async -> AppUpdate? {
        if a.isAppStore {
            var c = URLComponents(string: "https://itunes.apple.com/lookup")!
            c.queryItems = [URLQueryItem(name: "bundleId", value: a.bundleID),
                            URLQueryItem(name: "country", value: Locale.current.region?.identifier ?? "us")]
            guard let data = await fetch(c.url!),
                  let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
                  let r = (json["results"] as? [[String: Any]])?.first,
                  let v = r["version"] as? String, isNewer(v, than: a.version) else { return nil }
            return AppUpdate(app: a, latest: v, storeURL: (r["trackViewUrl"] as? String).flatMap(URL.init(string:)))
        }
        guard let feed = a.feed, feed.scheme == "https", let data = await fetch(feed) else { return nil }
        let n = newest(inAppcast: data)
        if let s = n.short, isNewer(s, than: a.version) { return AppUpdate(app: a, latest: s) }
        if n.short == nil, let b = n.build, isNewer(b, than: a.build) { return AppUpdate(app: a, latest: b) }
        return nil
    }

    static func fetch(_ url: URL) async -> Data? {
        try? await URLSession.shared.data(for: URLRequest(url: url, timeoutInterval: 10)).0
    }
}

final class AppcastParser: NSObject, XMLParserDelegate {
    var shorts: [String] = []
    var builds: [String] = []
    private var text = ""

    func parser(_ parser: XMLParser, didStartElement name: String, namespaceURI: String?,
                qualifiedName: String?, attributes: [String: String] = [:]) {
        text = ""
        if let s = attributes["sparkle:shortVersionString"] { shorts.append(s) }
        if let b = attributes["sparkle:version"] { builds.append(b) }
    }

    func parser(_ parser: XMLParser, foundCharacters string: String) { text += string }

    func parser(_ parser: XMLParser, didEndElement name: String, namespaceURI: String?, qualifiedName: String?) {
        let t = text.trimmingCharacters(in: .whitespacesAndNewlines)
        if name == "sparkle:shortVersionString", !t.isEmpty { shorts.append(t) }
        if name == "sparkle:version", !t.isEmpty { builds.append(t) }
    }
}

// MARK: Live stats (menu bar)

enum Stats {
    /// Memory used the way Activity Monitor counts it: app memory + wired + compressed.
    static func memory() -> (used: Int64, total: Int64) {
        let total = Int64(ProcessInfo.processInfo.physicalMemory)
        var s = vm_statistics64()
        var count = mach_msg_type_number_t(MemoryLayout<vm_statistics64>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &s) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics64(mach_host_self(), HOST_VM_INFO64, $0, &count) }
        }
        guard r == KERN_SUCCESS else { return (0, total) }
        let page = Int64(vm_kernel_page_size)
        let app = Int64(s.internal_page_count) - Int64(s.purgeable_count)
        return ((app + Int64(s.wire_count) + Int64(s.compressor_page_count)) * page, total)
    }

    private static var lastTicks: [UInt32] = []

    /// Share of CPU time busy since the previous call, 0...1.
    static func cpu() -> Double {
        var info = host_cpu_load_info()
        var count = mach_msg_type_number_t(MemoryLayout<host_cpu_load_info>.size / MemoryLayout<integer_t>.size)
        let r = withUnsafeMutablePointer(to: &info) {
            $0.withMemoryRebound(to: integer_t.self, capacity: Int(count)) { host_statistics(mach_host_self(), HOST_CPU_LOAD_INFO, $0, &count) }
        }
        guard r == KERN_SUCCESS else { return 0 }
        let t = [info.cpu_ticks.0, info.cpu_ticks.1, info.cpu_ticks.2, info.cpu_ticks.3] // user, system, idle, nice
        defer { lastTicks = t }
        guard lastTicks.count == 4 else { return 0 }
        let d = zip(t, lastTicks).map { Double($0 &- $1) }
        let all = d.reduce(0, +)
        return all > 0 ? (d[0] + d[1] + d[3]) / all : 0
    }

    /// Battery percentage, or nil on a Mac without a battery.
    static func battery() -> Int? {
        guard let info = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(info)?.takeRetainedValue() as? [CFTypeRef] else { return nil }
        for ps in list {
            if let d = IOPSGetPowerSourceDescription(info, ps)?.takeUnretainedValue() as? [String: Any],
               let cap = d[kIOPSCurrentCapacityKey] as? Int { return cap }
        }
        return nil
    }

    /// CPU % and resident memory per process ID, from ps.
    static func processes() -> [Int32: (cpu: Double, memory: Int64)] {
        var out: [Int32: (cpu: Double, memory: Int64)] = [:]
        for line in run("/bin/ps", ["-Ao", "pid=,pcpu=,rss="]).split(separator: "\n") {
            let f = line.split(separator: " ", omittingEmptySubsequences: true)
            guard f.count == 3, let pid = Int32(f[0]), let cpu = Double(f[1]), let rss = Int64(f[2]) else { continue }
            out[pid] = (cpu, rss * 1024)
        }
        return out
    }
}
