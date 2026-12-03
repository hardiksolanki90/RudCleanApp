import AppKit
import SwiftUI

/// The idle → scanning → results → done flow every module shares.
struct ScanPage<Results: View>: View {
    let tool: Tool
    let phase: Phase
    var busyText = "Scanning…"
    let done: (title: String, detail: String)
    var doneButton = "Rescan"
    let scan: () -> Void
    @ViewBuilder let results: () -> Results

    var body: some View {
        VStack(spacing: 20) {
            switch phase {
            case .idle:
                Hero(tool: tool)
                RoundButton(title: "Scan", tint: tool.accent, action: scan)
            case .busy:
                Working(text: busyText)
            case .results:
                results()
            case .done:
                Done(tool: tool, title: done.title, detail: done.detail)
                RoundButton(title: doneButton, tint: tool.accent, action: scan)
            }
        }
        .pagePadding()
    }
}

struct Tabs: View {
    let titles: [String]
    @Binding var tab: Int
    var body: some View {
        Picker("", selection: $tab) {
            ForEach(titles.indices, id: \.self) { Text(titles[$0]).tag($0) }
        }
        .pickerStyle(.segmented)
        .labelsHidden()
        .frame(maxWidth: 680)
    }
}

struct Empty: View {
    let text: String
    var body: some View {
        Text(text).foregroundStyle(.white.opacity(0.7))
            .frame(maxWidth: .infinity, maxHeight: .infinity)
            .glassCard()
    }
}

// MARK: Item modules (Cleanup, My Clutter, Cloud Cleanup)

struct ItemSection {
    let title: String
    let scan: @Sendable () -> [ItemGroup]
}

struct ItemModule: View {
    let tool: Tool
    let sections: [ItemSection]
    var actionTitle = "Clean"
    /// Cloud Cleanup: remove local copies instead of trashing.
    var evict = false
    var caveat: String? = nil

    @State private var phase = Phase.idle
    @State private var tab = 0
    @State private var results: [[ItemGroup]] = []
    @State private var selection = Set<URL>()
    @State private var confirm = false
    @State private var done = (title: "", detail: "")

    private var all: [Item] { results.flatMap { $0.flatMap(\.items) } }
    private var chosen: [Item] { all.filter { selection.contains($0.url) } }
    private var current: [ItemGroup] { results.indices.contains(tab) ? results[tab] : [] }

    var body: some View {
        ScanPage(tool: tool, phase: phase, done: done, scan: { Task { await scan() } }) {
            Summary(value: fmt(total(all)), caption: "found · \(chosen.count) item(s), \(fmt(total(chosen))) selected")
            if sections.count > 1 {
                Tabs(titles: sections.indices.map { i in
                    "\(sections[i].title) · \(fmt(results.indices.contains(i) ? results[i].reduce(0) { $0 + $1.size } : 0))"
                }, tab: $tab)
            }
            if current.isEmpty { Empty(text: "Nothing found here.") } else { GroupList(groups: current, selection: $selection) }
            if let caveat { Caveat(text: caveat) }
            RoundButton(title: actionTitle, tint: tool.accent, disabled: chosen.isEmpty) { confirm = true }
        }
        .modifier(ConfirmModifier(shown: $confirm, items: chosen, evict: evict) { Task { await act() } })
    }

    func scan() async {
        phase = .busy
        let s = sections
        results = await Task.detached { s.map { $0.scan() } }.value
        selection = Set(results.flatMap { $0.flatMap(\.defaultSelection) })
        tab = 0
        phase = .results
    }

    func act() async {
        let items = chosen
        phase = .busy
        if evict {
            let r = await Task.detached { Disk.evict(items.map(\.url)) }.value
            let moved = items.filter { r.moved.contains($0.url) }
            ActivityStore.shared.add(tool, "Removed \(moved.count) local cloud copies", bytes: total(moved), count: moved.count)
            done = ("\(fmt(total(moved))) freed",
                    r.error.map { "Some files were skipped: \($0)" } ?? "The files are still in the cloud and download again when you open them.")
        } else {
            done = await trash(items, from: tool)
        }
        phase = .done
    }
}

private struct ConfirmModifier: ViewModifier {
    @Binding var shown: Bool
    let items: [Item]
    let evict: Bool
    let action: () -> Void

    func body(content: Content) -> some View {
        if evict {
            content.confirm($shown, "Remove the local copies of \(items.count) file(s), \(fmt(total(items)))?", button: "Remove local copies",
                            message: "The files stay in the cloud and download again when you open them.", action: action)
        } else {
            content.confirmTrash($shown, items, action: action)
        }
    }
}

struct CleanupView: View {
    var body: some View {
        ItemModule(tool: .cleanup, sections: [ItemSection(title: "Junk") { Disk.junk() }],
                   caveat: "Ticked groups are safe to remove. Mail attachments, installers, AI models and iOS backups start unticked.")
    }
}

struct ClutterView: View {
    var body: some View {
        ItemModule(tool: .clutter, sections: [
            ItemSection(title: "Duplicates") { Disk.duplicates() },
            ItemSection(title: "Large and old") {
                let items = Disk.largeFiles(in: Disk.clutterRoots, atLeast: 100_000_000, olderThan: 180)
                return items.isEmpty ? [] : [ItemGroup(name: "Over 100 MB, untouched for 6 months", items: items, preselect: false)]
            },
            ItemSection(title: "Old downloads") {
                let items = Disk.oldDownloads()
                return items.isEmpty ? [] : [ItemGroup(name: "In Downloads for over 30 days", items: items, preselect: false)]
            },
        ], actionTitle: "Remove",
        caveat: "Duplicates keep the first copy unticked. Similar-photo matching isn't included.")
    }
}

struct CloudView: View {
    var body: some View {
        ItemModule(tool: .cloud, sections: [ItemSection(title: "Local copies") { Disk.cloudFiles() }],
                   actionTitle: "Free up", evict: true,
                   caveat: "Removes only the copy on this Mac. Deleting files from your cloud accounts needs their sign-in, which RudCleanApp doesn't do.")
    }
}

// MARK: Smart Care

struct SmartCareView: View {
    @Binding var current: Tool
    private let tool = Tool.smartCare
    @State private var phase = Phase.idle
    @State private var junk: [ItemGroup]?
    @State private var issues: Int?
    @State private var agents: Int?
    @State private var memory: (used: Int64, total: Int64)?
    @State private var updates: Int?
    @State private var clutter: [Item]?
    @State private var confirm = false
    @State private var done = (title: "", detail: "")

    private var junkItems: [Item] {
        let urls = Set(junk?.flatMap(\.defaultSelection) ?? [])
        return junk?.flatMap(\.items).filter { urls.contains($0.url) } ?? []
    }
    private var scanning: Bool { junk == nil || issues == nil || agents == nil || updates == nil || clutter == nil }

    var body: some View {
        ScanPage(tool: tool, phase: phase, busyText: "Cleaning…", done: done, scan: start) {
            Summary(value: scanning ? "Scanning your Mac…" : "\(fmt(total(junkItems))) to clean",
                    caption: scanning ? "Quick Scan, System Tune-up and Security Check are running"
                                      : "Run cleans the junk. Everything else is for you to review.")
            Spacer(minLength: 0)
            HStack(spacing: 12) {
                SmartCard(tool: .cleanup, value: junk.map { _ in fmt(total(junkItems)) }, caption: "of safe junk") { current = .cleanup }
                SmartCard(tool: .protection, value: issues.map { $0 == 0 ? "All good" : "\($0) to check" }, caption: "security items") { current = .protection }
                SmartCard(tool: .performance, value: agents.map { "\($0) agents" },
                          caption: memory.map { "run in the background · \(Int(Double($0.used) / Double(max($0.total, 1)) * 100))% memory used" } ?? "") { current = .performance }
                SmartCard(tool: .applications, value: updates.map { $0 == 0 ? "Up to date" : "\($0) updates" }, caption: "for your apps") { current = .applications }
                SmartCard(tool: .clutter, value: clutter.map { "\($0.count) files" }, caption: "large or old · \(fmt(total(clutter ?? [])))") { current = .clutter }
            }
            .animation(.easeOut(duration: 0.3), value: [junk != nil, issues != nil, agents != nil, updates != nil, clutter != nil])
            Spacer(minLength: 0)
            RoundButton(title: "Run", tint: tool.accent, disabled: scanning || junkItems.isEmpty) { confirm = true }
        }
        .confirmTrash($confirm, junkItems) {
            Task {
                phase = .busy
                done = await trash(junkItems, from: .smartCare)
                done.detail += " Security, apps and clutter were left for you to review."
                phase = .done
            }
        }
    }

    /// Every check runs at once; each card fills in when its check finishes.
    func start() {
        junk = nil; issues = nil; agents = nil; memory = nil; updates = nil; clutter = nil
        phase = .results
        Task { junk = await Task.detached { Disk.junk() }.value }
        Task {
            issues = await Task.detached {
                Guard.checks().filter { !$0.ok }.count + Agents.items().filter { $0.risk != nil }.count
            }.value
        }
        Task {
            memory = Stats.memory()
            agents = await Task.detached { Agents.items().filter { !$0.disabled }.count }.value
        }
        Task { updates = await Updater.check(Disk.apps()).count }
        Task {
            clutter = await Task.detached {
                Disk.largeFiles(in: Disk.clutterRoots, atLeast: 500_000_000) + Disk.oldDownloads(days: 90)
            }.value
        }
    }
}

struct SmartCard: View {
    let tool: Tool
    let value: String?
    let caption: String
    let review: () -> Void

    var body: some View {
        VStack(spacing: 10) {
            Badge(icon: tool.icon, tint: tool.accent, size: 52)
                .shadow(color: tool.accent.opacity(0.5), radius: 12)
            Text(tool.rawValue).font(.headline)
            if let value {
                Text(value).font(.system(size: 21, weight: .bold, design: .rounded)).lineLimit(1).minimumScaleFactor(0.6)
                Text(caption).font(.callout).foregroundStyle(.white.opacity(0.7))
                    .multilineTextAlignment(.center).fixedSize(horizontal: false, vertical: true)
                Spacer(minLength: 0)
                Button("Review", action: review).buttonStyle(.bordered)
            } else {
                Spacer(minLength: 0)
                ProgressView().controlSize(.small)
                Text("Checking…").font(.callout).foregroundStyle(.white.opacity(0.6))
                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, minHeight: 250, maxHeight: 270)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.14)))
    }
}

// MARK: Protection

struct BrowserData {
    let group: ItemGroup
    let bundleIDs: [String]

    /// macOS hides other apps' data (Firefox, Safari history, removal anywhere) until the user grants Full Disk Access.
    static var hasFullDiskAccess: Bool {
        (try? FileHandle(forReadingFrom: Disk.library.appendingPathComponent("Application Support/com.apple.TCC/TCC.db"))) != nil
    }

    /// History and cookie files of installed browsers, plus macOS recent-item lists. All start unticked.
    static func scan() -> [BrowserData] {
        let lib = Disk.library
        func chromium(_ name: String, _ id: String, _ base: String) -> BrowserData? {
            let root = lib.appendingPathComponent(base)
            // macOS blocks listing other apps' folders without Full Disk Access, but checking known paths works.
            let profiles = (["Default"] + (1...30).map { "Profile \($0)" }).map(root.appendingPathComponent)
            var items: [Item] = []
            for p in profiles {
                for (file, note) in [("History", "History"), ("History-journal", "History"), ("Cookies", "Cookies"),
                                     ("Cookies-journal", "Cookies"), ("Network/Cookies", "Cookies"), ("Network/Cookies-journal", "Cookies")] {
                    let u = p.appendingPathComponent(file)
                    if Disk.fm.fileExists(atPath: u.path) {
                        items.append(Item(url: u, size: Disk.size(u), note: "\(note) · \(p.lastPathComponent)"))
                    }
                }
            }
            return items.isEmpty ? nil : BrowserData(group: ItemGroup(name: name, items: items, preselect: false), bundleIDs: [id])
        }
        func files(_ name: String, _ ids: [String], _ pairs: [(URL, String)]) -> BrowserData? {
            let items = pairs.filter { Disk.fm.fileExists(atPath: $0.0.path) }.map { Item(url: $0.0, size: Disk.size($0.0), note: $0.1) }
            return items.isEmpty ? nil : BrowserData(group: ItemGroup(name: name, items: items, preselect: false), bundleIDs: ids)
        }
        let firefox = Disk.list(lib.appendingPathComponent("Application Support/Firefox/Profiles")).flatMap { p in
            ["cookies.sqlite", "cookies.sqlite-wal", "formhistory.sqlite"].map { (p.appendingPathComponent($0), $0.hasPrefix("cookies") ? "Cookies" : "Form history") }
        }
        let safari = [("Safari/History.db", "History"), ("Safari/History.db-wal", "History"), ("Safari/History.db-shm", "History"),
                      ("Containers/com.apple.Safari/Data/Library/Cookies/Cookies.binarycookies", "Cookies")].map { (lib.appendingPathComponent($0.0), $0.1) }
        let recents = Disk.list(lib.appendingPathComponent("Application Support/com.apple.sharedfilelist"))
            .filter { $0.lastPathComponent.contains("Recent") }.map { ($0, "Recent items list") }
        return [
            files("Safari", ["com.apple.Safari"], safari),
            chromium("Google Chrome", "com.google.Chrome", "Application Support/Google/Chrome"),
            chromium("Brave", "com.brave.Browser", "Application Support/BraveSoftware/Brave-Browser"),
            chromium("Microsoft Edge", "com.microsoft.edgemac", "Application Support/Microsoft Edge"),
            chromium("Arc", "company.thebrowser.Browser", "Application Support/Arc/User Data"),
            chromium("Vivaldi", "com.vivaldi.Vivaldi", "Application Support/Vivaldi"),
            files("Firefox", ["org.mozilla.firefox"], firefox),
            files("Recent items", [], recents),
        ].compactMap { $0 }
    }
}

struct ProtectionView: View {
    private let tool = Tool.protection
    @State private var phase = Phase.idle
    @State private var tab = 0
    @State private var checks: [Check] = []
    @State private var risky: [LaunchItem] = []
    @State private var brokenApps: [(app: AppInfo, signer: String)] = []
    @State private var privacy: [BrowserData] = []
    @State private var fullDisk = true
    @State private var selection = Set<URL>()
    @State private var confirm = false
    @State private var blocker: String?
    @State private var done = (title: "", detail: "")

    private var chosen: [Item] { privacy.flatMap(\.group.items).filter { selection.contains($0.url) } }
    private var problems: Int { checks.filter { !$0.ok }.count + risky.count + brokenApps.count }

    var body: some View {
        ScanPage(tool: tool, phase: phase, done: done, scan: { Task { await scan() } }) {
            Summary(value: problems == 0 ? "No problems found" : "\(problems) to check",
                    caption: "\(checks.filter(\.ok).count) of \(checks.count) protections on · \(risky.count) suspicious background item(s)")
            Tabs(titles: ["Security check", "Background items", "Privacy"], tab: $tab)
            switch tab {
            case 0: securityList
            case 1: riskyList
            default:
                if !fullDisk {
                    HStack {
                        Caveat(text: "macOS hides browser data from other apps. Turn on RudCleanApp under Full Disk Access, then scan again.")
                        Button("Open Full Disk Access") { openSettings("x-apple.systempreferences:com.apple.preference.security?Privacy_AllFiles") }
                    }
                }
                if privacy.isEmpty { Empty(text: "No browser data found.") } else { GroupList(groups: privacy.map(\.group), selection: $selection) }
            }
            if tab == 2 {
                RoundButton(title: "Remove", tint: tool.accent, disabled: chosen.isEmpty) { tryRemove() }
            } else {
                Caveat(text: "RudCleanApp has no malware signature database. It checks macOS's own protections (including Apple's XProtect scanner), background items and app signatures.")
            }
        }
        .confirmTrash($confirm, chosen) {
            Task {
                phase = .busy
                done = await trash(chosen, from: tool)
                phase = .done
            }
        }
        .alert("Quit the browser first", isPresented: Binding(get: { blocker != nil }, set: { if !$0 { blocker = nil } })) {
            Button("OK") {}
        } message: {
            Text("\(blocker ?? "") is open. Its history and cookies are in use until you quit it.")
        }
    }

    private var securityList: some View {
        List {
            Section("macOS protections") {
                ForEach(checks) { c in
                    HStack(spacing: 12) {
                        Image(systemName: c.ok ? "checkmark.shield.fill" : "exclamationmark.shield.fill")
                            .font(.title2).foregroundStyle(c.ok ? .green : .orange)
                        VStack(alignment: .leading) {
                            Text(c.name).font(.headline)
                            Text(c.detail).foregroundStyle(.secondary)
                        }
                        Spacer()
                        if !c.ok, let s = c.settings { Button("Open Settings") { openSettings(s) } }
                    }
                    .padding(.vertical, 4)
                }
            }
            Section("Apps with a broken or missing signature") {
                if brokenApps.isEmpty { Text("Every app's signature checks out.").foregroundStyle(.secondary) }
                ForEach(brokenApps, id: \.app.id) { b in
                    HStack {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: b.app.url.path)).resizable().frame(width: 22, height: 22)
                        Text(b.app.name)
                        Spacer()
                        Text(b.signer).foregroundStyle(.orange)
                        Button("Reveal") { reveal(b.app.url) }
                    }
                }
            }
        }
        .glassCard()
    }

    private var riskyList: some View {
        List {
            if risky.isEmpty { Text("No suspicious background items. See every item under Performance.").foregroundStyle(.secondary) }
            ForEach(risky) { item in
                VStack(alignment: .leading, spacing: 3) {
                    HStack {
                        Text(item.label).font(.headline)
                        Spacer()
                        Button("Reveal plist") { reveal(item.plist) }
                    }
                    Text(item.program.map { tildePath(URL(fileURLWithPath: $0)) } ?? "No program").font(.callout).foregroundStyle(.secondary)
                    Text("\(item.risk ?? "") · \(item.domain.rawValue)").font(.callout).foregroundStyle(.orange)
                }
                .padding(.vertical, 4)
            }
        }
        .glassCard()
    }

    func scan() async {
        phase = .busy
        let me = Bundle.main.bundleIdentifier
        async let c = Task.detached { Guard.checks() }.value
        async let r = Task.detached { Agents.items().filter { $0.risk != nil } }.value
        async let b = Task.detached {
            Disk.apps().filter { $0.bundleID != me }.map { (app: $0, signer: Guard.signer(of: $0.url.path)) }
                .filter { $0.signer == "Unsigned or broken" }
        }.value
        async let p = Task.detached { BrowserData.scan() }.value
        (checks, risky, brokenApps, privacy) = await (c, r, b, p)
        fullDisk = BrowserData.hasFullDiskAccess
        selection = []
        phase = .results
    }

    private func tryRemove() {
        let chosenURLs = Set(chosen.map(\.url))
        let running = Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier))
        if let open = privacy.first(where: { d in d.group.items.contains { chosenURLs.contains($0.url) } && d.bundleIDs.contains(where: running.contains) }) {
            blocker = open.group.name
        } else {
            confirm = true
        }
    }
}

// MARK: Performance

struct PerformanceView: View {
    private let tool = Tool.performance
    @State private var phase = Phase.idle
    @State private var tab = 0
    @State private var chores = Set(Maintenance.chores.filter { $0.id != "spotlight" })
    @State private var agents: [LaunchItem] = []
    @State private var heavy: [(app: NSRunningApplication, cpu: Double, memory: Int64)] = []
    @State private var note: String?
    @State private var done = (title: "", detail: "")

    var body: some View {
        ScanPage(tool: tool, phase: phase, busyText: "Working…", done: done, scan: { Task { await scan() } }) {
            Summary(value: "\(agents.filter { !$0.disabled }.count) background agents",
                    caption: "\(heavy.count) apps open · \(fmt(heavy.reduce(0) { $0 + $1.memory })) of memory in use by them")
            Tabs(titles: ["Maintenance", "Background items", "Heavy consumers"], tab: $tab)
            switch tab {
            case 0: choreList
            case 1: agentList
            default: heavyList
            }
            if let note { Caveat(text: note) }
            if tab == 0 {
                RoundButton(title: "Run", tint: tool.accent, disabled: chores.isEmpty) { Task { await runChores() } }
            }
        }
    }

    private var choreList: some View {
        List(Maintenance.chores) { c in
            Toggle(isOn: Binding(get: { chores.contains(c) }, set: { if $0 { chores.insert(c) } else { chores.remove(c) } })) {
                HStack(spacing: 12) {
                    Badge(icon: c.icon, tint: tool.accent, size: 32)
                    VStack(alignment: .leading) {
                        Text(c.name).font(.headline)
                        Text(c.detail).foregroundStyle(.secondary)
                    }
                    Spacer()
                    if c.admin { Text("Asks for your password").font(.caption).foregroundStyle(.secondary) }
                }
                .padding(.vertical, 3)
            }
            .toggleStyle(.checkbox)
        }
        .glassCard()
    }

    private var agentList: some View {
        List {
            ForEach([LaunchItem.Domain.user, .agents, .daemons], id: \.self) { domain in
                Section(domain.rawValue) {
                    ForEach(agents.filter { $0.domain == domain }) { item in
                        HStack(spacing: 12) {
                            VStack(alignment: .leading, spacing: 2) {
                                Text(item.label).font(.headline)
                                Text(item.program.map { tildePath(URL(fileURLWithPath: $0)) } ?? "No program").font(.callout).foregroundStyle(.secondary).lineLimit(1)
                                Text(item.risk ?? item.signer).font(.caption).foregroundStyle(item.risk == nil ? Color.secondary : .orange)
                            }
                            Spacer()
                            Button("Reveal") { reveal(item.plist) }
                            Toggle("", isOn: Binding(get: { !item.disabled }, set: { on in toggle(item, on) }))
                                .toggleStyle(.switch).labelsHidden()
                        }
                        .padding(.vertical, 3)
                    }
                }
            }
            Section {
                Button("Open Login Items in System Settings") { openSettings("x-apple.systempreferences:com.apple.LoginItems-Settings.extension") }
            } footer: {
                Text("Apps that open at login are managed by macOS in System Settings.")
            }
        }
        .glassCard()
    }

    private var heavyList: some View {
        List(heavy, id: \.app.processIdentifier) { h in
            HStack(spacing: 12) {
                if let icon = h.app.icon { Image(nsImage: icon).resizable().frame(width: 24, height: 24) }
                Text(h.app.localizedName ?? "App")
                Spacer()
                Text("\(Int(h.cpu))% CPU").monospacedDigit().foregroundStyle(.secondary).frame(width: 90, alignment: .trailing)
                Text(fmt(h.memory)).monospacedDigit().frame(width: 90, alignment: .trailing)
                Button("Quit") { h.app.terminate(); Task { await loadHeavy() } }
            }
            .padding(.vertical, 2)
        }
        .glassCard()
    }

    func scan() async {
        phase = .busy
        agents = await Task.detached { Agents.items() }.value
        await loadHeavy()
        note = nil
        phase = .results
    }

    func loadHeavy() async {
        let stats = await Task.detached { Stats.processes() }.value
        heavy = NSWorkspace.shared.runningApplications
            .filter { $0.activationPolicy == .regular && $0.bundleIdentifier != Bundle.main.bundleIdentifier }
            .map { (app: $0, cpu: stats[$0.processIdentifier]?.cpu ?? 0, memory: stats[$0.processIdentifier]?.memory ?? 0) }
            .sorted { $0.memory > $1.memory }
    }

    private func toggle(_ item: LaunchItem, _ on: Bool) {
        Task {
            note = await Task.detached { Agents.setEnabled(item, on) }.value
            agents = await Task.detached { Agents.items() }.value
        }
    }

    func runChores() async {
        let picked = Maintenance.chores.filter { chores.contains($0) }
        phase = .busy
        let error = await Task.detached { Maintenance.perform(picked) }.value
        ActivityStore.shared.add(tool, "Ran \(picked.map(\.name).joined(separator: ", "))", bytes: 0, count: error == nil ? picked.count : 0)
        done = error == nil ? ("Maintenance complete", "\(picked.count) task(s) ran.") : ("Some tasks didn't run", error ?? "")
        phase = .done
    }
}

// MARK: Applications

struct ApplicationsView: View {
    private let tool = Tool.applications
    @State private var phase = Phase.idle
    @State private var tab = 0
    @State private var apps: [(app: AppInfo, size: Int64)] = []
    @State private var updates: [AppUpdate] = []
    @State private var orphans: [Item] = []
    @State private var picked: AppInfo.ID?
    @State private var files: [Item] = []
    @State private var selection = Set<URL>()
    @State private var loadingFiles = false
    @State private var confirm = false
    @State private var done = (title: "", detail: "")

    private var app: AppInfo? { apps.first { $0.app.id == picked }?.app }
    private var running: Set<String> { Set(NSWorkspace.shared.runningApplications.compactMap(\.bundleIdentifier)) }
    private var unused: [Item] {
        apps.filter { a in a.app.lastUsed.map { daysAgo($0) >= 90 } ?? false }
            .map { Item(url: $0.app.url, size: $0.size, note: "Last opened \(daysAgo($0.app.lastUsed!)) days ago") }
    }
    private var pool: [Item] {
        switch tab {
        case 0: files
        case 2: unused
        default: orphans
        }
    }
    private var chosen: [Item] { pool.filter { selection.contains($0.url) } }
    private var blocked: Bool { tab == 0 && app.map { running.contains($0.bundleID) } ?? false }

    var body: some View {
        ScanPage(tool: tool, phase: phase, busyText: "Checking your apps…", done: done, doneButton: "Back",
                 scan: { Task { await scan() } }) {
            Summary(value: "\(apps.count) apps", caption: "\(fmt(apps.reduce(0) { $0 + $1.size })) installed · \(updates.count) update(s) available")
            Tabs(titles: ["Uninstaller", "Updater · \(updates.count)", "Unused · \(unused.count)", "Leftovers · \(orphans.count)"], tab: $tab)
            switch tab {
            case 0: uninstaller
            case 1: updater
            case 2: unused.isEmpty ? AnyView(Empty(text: "No apps unused for 90 days.")) :
                AnyView(GroupList(groups: [ItemGroup(name: "Not opened in 90 days", items: unused, preselect: false)], selection: $selection))
            default: orphans.isEmpty ? AnyView(Empty(text: "No leftovers from removed apps.")) :
                AnyView(GroupList(groups: [ItemGroup(name: "From apps that are no longer installed", items: orphans, preselect: false)], selection: $selection))
            }
            if tab == 1 {
                Caveat(text: "RudCleanApp can't install updates itself. App Store apps open in the App Store; others open so their own updater can run.")
            } else if tab == 3 {
                Caveat(text: "Matched by name only. Some items belong to helpers or updaters still in use, so review before removing.")
            }
            if tab != 1 {
                RoundButton(title: tab == 3 ? "Remove" : "Uninstall", tint: tool.accent, disabled: chosen.isEmpty || blocked || loadingFiles) { confirm = true }
                if blocked { Text("Quit \(app?.name ?? "the app") first.").font(.callout).foregroundStyle(.white.opacity(0.7)) }
            }
        }
        .task(id: picked) { await loadFiles() }
        .onChange(of: tab) { if tab != 0 { selection = [] } }
        .confirmTrash($confirm, chosen) { Task { await remove() } }
    }

    private var uninstaller: some View {
        HStack(spacing: 0) {
            List(apps, id: \.app.id, selection: $picked) { a in
                HStack(spacing: 10) {
                    Image(nsImage: NSWorkspace.shared.icon(forFile: a.app.url.path)).resizable().frame(width: 24, height: 24)
                    Text(a.app.name).lineLimit(1)
                    Spacer()
                    Text(fmt(a.size)).monospacedDigit().foregroundStyle(.secondary)
                }
                .padding(.vertical, 2)
            }
            .scrollContentBackground(.hidden)
            .frame(width: 320)
            Divider()
            Group {
                if app == nil {
                    Text("Pick an app to see everything it installed.").foregroundStyle(.secondary).frame(maxWidth: .infinity, maxHeight: .infinity)
                } else if loadingFiles {
                    ProgressView().frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List { ForEach(files) { ItemRow(item: $0, selection: $selection, showPath: true) } }.scrollContentBackground(.hidden)
                }
            }
        }
        .glassCard()
    }

    private var updater: some View {
        Group {
            if updates.isEmpty {
                Empty(text: "Every app that can be checked is up to date.")
            } else {
                List(updates) { u in
                    HStack(spacing: 12) {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: u.app.url.path)).resizable().frame(width: 28, height: 28)
                        VStack(alignment: .leading) {
                            Text(u.app.name).font(.headline)
                            Text("\(u.app.version) → \(u.latest) · \(u.app.isAppStore ? "App Store" : "Developer's website")").foregroundStyle(.secondary)
                        }
                        Spacer()
                        Button(u.app.isAppStore ? "Open App Store" : "Open app") {
                            if let s = u.storeURL { NSWorkspace.shared.open(s) } else { NSWorkspace.shared.open(u.app.url) }
                        }
                    }
                    .padding(.vertical, 3)
                }
                .glassCard()
            }
        }
    }

    func scan() async {
        phase = .busy
        let list = await Task.detached { Disk.apps() }.value
        let sizes = await Task.detached { Disk.sizes(list.map(\.url)) }.value
        apps = Array(zip(list, sizes)).map { (app: $0.0, size: $0.1) }.sorted { $0.size > $1.size }
        updates = await Updater.check(list)
        let ids = Array(running)
        orphans = await Task.detached { Disk.orphanLeftovers(running: ids) }.value
        picked = nil
        selection = []
        phase = .results
    }

    func loadFiles() async {
        guard tab == 0 else { return }
        files = []
        guard let a = app else { return }
        loadingFiles = true
        let found = await Task.detached { [Item(url: a.url, size: Disk.size(a.url))] + Disk.leftovers(for: a) }.value
        guard !Task.isCancelled else { return }
        files = found
        selection = Set(found.map(\.url))
        loadingFiles = false
    }

    func remove() async {
        var items = chosen
        if tab == 2 {
            // Unused apps go with their leftovers, like the Uninstaller.
            let picks = apps.map(\.app).filter { a in items.contains { $0.url == a.url } }
            items += await Task.detached { picks.flatMap { Disk.leftovers(for: $0) } }.value
        }
        phase = .busy
        done = await trash(items, from: tool)
        picked = nil
        phase = .done
    }
}

// MARK: Space Lens

struct SpaceLensView: View {
    private let tool = Tool.lens
    @State private var folder: URL?
    @State private var items: [Item] = []
    @State private var busy = false

    private var sum: Int64 { total(items) }
    private var largest: Int64 { max(items.first?.size ?? 1, 1) }

    var body: some View {
        VStack(spacing: 20) {
            if let folder {
                HStack {
                    Button { self.folder = folder.deletingLastPathComponent() } label: { Image(systemName: "chevron.left") }
                        .disabled(folder.path == "/")
                    Text(tildePath(folder)).font(.headline).lineLimit(1).truncationMode(.middle)
                    Spacer()
                    Button("Choose Folder…", action: choose)
                }
                .buttonStyle(.bordered)
                if busy {
                    Working(text: "Measuring \(folder.lastPathComponent)…")
                } else {
                    Summary(value: fmt(sum), caption: "in \(items.count) items")
                    List(items) { item in
                        Button { if item.isDir { self.folder = item.url } } label: {
                            LensRow(item: item, accent: tool.accent, fraction: Double(item.size) / Double(largest),
                                    share: sum > 0 ? Double(item.size) / Double(sum) : 0)
                        }
                        .buttonStyle(.plain)
                        .contextMenu { Button("Reveal in Finder") { reveal(item.url) } }
                    }
                    .glassCard()
                }
            } else {
                Hero(tool: tool)
                HStack(spacing: 28) {
                    RoundButton(title: "Scan", tint: tool.accent) { folder = Disk.home }
                    Button("Choose Folder…", action: choose).buttonStyle(.bordered)
                }
            }
        }
        .pagePadding()
        .task(id: folder) {
            guard let f = folder else { return }
            busy = true
            let found = await Task.detached { Disk.children(of: f) }.value
            guard !Task.isCancelled else { return }
            items = found
            busy = false
        }
    }

    func choose() {
        let panel = NSOpenPanel()
        panel.canChooseDirectories = true
        panel.canChooseFiles = false
        panel.directoryURL = folder ?? Disk.home
        if panel.runModal() == .OK, let url = panel.url { folder = url }
    }
}

struct LensRow: View {
    let item: Item
    let accent: Color
    let fraction: Double
    let share: Double

    var body: some View {
        HStack(spacing: 12) {
            Image(systemName: item.isDir ? "folder.fill" : "doc.fill")
                .foregroundStyle(item.isDir ? accent : Color.secondary)
                .frame(width: 18)
            Text(item.name).lineLimit(1).truncationMode(.middle).frame(width: 240, alignment: .leading)
            GeometryReader { g in
                ZStack(alignment: .leading) {
                    Capsule().fill(.white.opacity(0.08))
                    Capsule().fill(LinearGradient(colors: [accent, accent.opacity(0.55)], startPoint: .leading, endPoint: .trailing))
                        .frame(width: max(3, g.size.width * fraction))
                }
            }
            .frame(height: 10)
            Text(fmt(item.size)).monospacedDigit().frame(width: 80, alignment: .trailing)
            Text(share.formatted(.percent.precision(.fractionLength(0))))
                .monospacedDigit().foregroundStyle(.secondary).frame(width: 44, alignment: .trailing)
            Image(systemName: "chevron.right").foregroundStyle(.secondary).opacity(item.isDir ? 1 : 0)
        }
        .padding(.vertical, 4)
        .contentShape(Rectangle())
    }
}
