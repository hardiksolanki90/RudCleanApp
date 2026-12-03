import AppKit
import Charts
import ServiceManagement
import SwiftUI

// MARK: My Tools

struct ToolsView: View {
    private let tool = Tool.tools
    @State private var running: String?
    @State private var note: String?
    @State private var confirmEmpty = false

    private let columns = [GridItem(.adaptive(minimum: 200), spacing: 16)]

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            Text(tool.rawValue).font(.system(size: 44, weight: .regular))
            Text(tool.tagline).font(.title3).foregroundStyle(.white.opacity(0.7))
            // ponytail: no ScrollView (it rendered empty); 9 tiles fit the 1180x760 minimum window.
            LazyVGrid(columns: columns, spacing: 16) {
                    ForEach(Maintenance.chores) { c in
                        tile(icon: c.icon, name: c.name, detail: c.detail, admin: c.admin) {
                            await perform(c.name) { Maintenance.perform([c]) }
                        }
                    }
                    tile(icon: "trash.slash.fill", name: "Empty Trash", detail: "Deletes everything in the Trash for good.", admin: false) {
                        confirmEmpty = true
                    }
                    tile(icon: "waveform.path.ecg", name: "Activity Monitor", detail: "See every process macOS is running.", admin: false) {
                        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Activity Monitor.app"))
                    }
                    tile(icon: "externaldrive.badge.checkmark", name: "Check disk", detail: "Opens Disk Utility to run First Aid.", admin: false) {
                        NSWorkspace.shared.open(URL(fileURLWithPath: "/System/Applications/Utilities/Disk Utility.app"))
                    }
            }
            Spacer(minLength: 0)
            if let note { Caveat(text: note) }
        }
        .pagePadding()
        .confirm($confirmEmpty, "Empty the Trash?", button: "Empty Trash",
                 message: "Everything in the Trash is deleted for good. This can't be undone.") {
            Task { await perform("Empty Trash") { emptyTrash() } }
        }
    }

    private func tile(icon: String, name: String, detail: String, admin: Bool, action: @escaping () async -> Void) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            HStack {
                Badge(icon: icon, tint: tool.accent, size: 34)
                Spacer()
                if admin { Image(systemName: "lock.fill").foregroundStyle(.white.opacity(0.5)).help("Asks for your password") }
            }
            Text(name).font(.headline)
            Text(detail).font(.callout).foregroundStyle(.white.opacity(0.7)).lineLimit(2, reservesSpace: true)
            Button(running == name ? "Running…" : "Run") { Task { await action() } }
                .buttonStyle(.bordered).disabled(running != nil)
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .topLeading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
        .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.14)))
    }

    private func perform(_ name: String, _ work: @escaping @Sendable () -> String?) async {
        running = name
        let error = await Task.detached { work() }.value
        running = nil
        note = error.map { "\(name) didn't finish: \($0)" } ?? "\(name) done."
        if error == nil { ActivityStore.shared.add(tool, name, bytes: 0, count: 1) }
    }
}

/// Asks Finder to empty the Trash. macOS asks once for permission to control Finder.
func emptyTrash() -> String? {
    var err: NSDictionary?
    NSAppleScript(source: "tell application \"Finder\" to empty trash")?.executeAndReturnError(&err)
    return err?[NSAppleScript.errorMessage] as? String
}

// MARK: My Activity

struct ActivityView: View {
    private let tool = Tool.activity
    private var store: ActivityStore { .shared }
    @State private var confirmClear = false

    private var freed: Int64 { store.entries.reduce(0) { $0 + $1.bytes } }

    /// Space freed per day over the last 30 days.
    private var daily: [(day: Date, bytes: Int64)] {
        let cal = Calendar.current
        let cutoff = cal.date(byAdding: .day, value: -30, to: Date())!
        let byDay = Dictionary(grouping: store.entries.filter { $0.date >= cutoff }) { cal.startOfDay(for: $0.date) }
        return byDay.map { (day: $0.key, bytes: $0.value.reduce(0) { $0 + $1.bytes }) }.sorted { $0.day < $1.day }
    }

    var body: some View {
        VStack(alignment: .leading, spacing: 18) {
            HStack(alignment: .firstTextBaseline) {
                Text(tool.rawValue).font(.system(size: 44, weight: .regular))
                Spacer()
                if !store.entries.isEmpty { Button("Clear history") { confirmClear = true }.buttonStyle(.bordered) }
            }
            HStack(spacing: 16) {
                stat(fmt(freed), "freed in total")
                stat("\(store.entries.count)", "cleanups and tasks")
                stat(store.entries.first.map { $0.date.formatted(.relative(presentation: .named)) } ?? "Never", "last activity")
            }
            if store.entries.isEmpty {
                Empty(text: "Nothing yet. Run a scan and your cleanups show up here.")
            } else {
                Chart(daily, id: \.day) { d in
                    BarMark(x: .value("Day", d.day, unit: .day), y: .value("Freed (MB)", Double(d.bytes) / 1_000_000))
                        .foregroundStyle(tool.accent.gradient)
                        .cornerRadius(4)
                }
                .chartYAxisLabel("MB freed")
                .frame(height: 160)
                .padding(16)
                .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
                List(store.entries) { e in
                    HStack {
                        VStack(alignment: .leading) {
                            Text(e.summary).font(.headline)
                            Text("\(e.module) · \(e.date.formatted(date: .abbreviated, time: .shortened))").foregroundStyle(.secondary)
                        }
                        Spacer()
                        if e.bytes > 0 { Text(fmt(e.bytes)).monospacedDigit() }
                    }
                    .padding(.vertical, 2)
                }
                .glassCard()
            }
        }
        .pagePadding()
        .confirm($confirmClear, "Clear the activity history?", button: "Clear history",
                 message: "Only the history is removed. Nothing you cleaned comes back.") {
            store.entries = []
            ActivityLog.save([])
        }
    }

    private func stat(_ value: String, _ caption: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            Text(value).font(.system(size: 28, weight: .semibold, design: .rounded))
            Text(caption).foregroundStyle(.white.opacity(0.7))
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
    }
}

// MARK: Menu bar monitor

struct MenuMonitor: View {
    @Environment(\.openWindow) private var openWindow
    @State private var cpu = 0.0
    @State private var memory: (used: Int64, total: Int64) = (0, 1)
    @State private var disk: (free: Int64, total: Int64) = (0, 1)
    @State private var battery: Int?
    @State private var atLogin = SMAppService.mainApp.status == .enabled
    @State private var note: String?
    private let timer = Timer.publish(every: 2, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Image(systemName: "r.circle.fill").foregroundStyle(Tool.smartCare.accent)
                Text("RudCleanApp").font(.headline)
                Spacer()
                Button("Open RudCleanApp") {
                    openWindow(id: "main")
                    NSApp.activate(ignoringOtherApps: true)
                }
            }
            meter("CPU", cpu, "\(Int(cpu * 100))%")
            meter("Memory", Double(memory.used) / Double(max(memory.total, 1)), "\(fmt(memory.used)) of \(fmt(memory.total))")
            meter("Disk", 1 - Double(disk.free) / Double(max(disk.total, 1)), "\(fmt(disk.free)) free")
            if let battery { meter("Battery", Double(battery) / 100, "\(battery)%") }
            Divider()
            Button("Free up RAM…") {
                Task { note = await Task.detached { runAsAdmin("/usr/sbin/purge") }.value ?? "Memory freed." }
            }
            Toggle("Open RudCleanApp at login", isOn: Binding(get: { atLogin }, set: setLogin))
            if let note { Text(note).font(.caption).foregroundStyle(.secondary) }
            Divider()
            Button("Quit RudCleanApp") { NSApp.terminate(nil) }
        }
        .padding(16)
        .frame(width: 300)
        .onAppear(perform: refresh)
        .onReceive(timer) { _ in refresh() }
    }

    private func meter(_ name: String, _ value: Double, _ text: String) -> some View {
        VStack(alignment: .leading, spacing: 4) {
            HStack {
                Text(name)
                Spacer()
                Text(text).monospacedDigit().foregroundStyle(.secondary)
            }
            ProgressView(value: min(max(value, 0), 1)).tint(value > 0.85 ? .orange : Tool.smartCare.accent)
        }
    }

    private func refresh() {
        cpu = Stats.cpu()
        memory = Stats.memory()
        disk = Disk.space()
        battery = Stats.battery()
    }

    private func setLogin(_ on: Bool) {
        do {
            if on { try SMAppService.mainApp.register() } else { try SMAppService.mainApp.unregister() }
            atLogin = on
            note = nil
        } catch {
            note = error.localizedDescription
        }
    }
}
