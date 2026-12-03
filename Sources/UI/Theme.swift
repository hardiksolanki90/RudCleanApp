import AppKit
import SwiftUI

// MARK: Modules

struct Feature: Hashable {
    let icon: String
    let title: String
}

enum Tool: String, CaseIterable, Identifiable {
    case smartCare = "Smart Care", cleanup = "Cleanup", protection = "Protection", performance = "Performance",
         applications = "Applications", clutter = "My Clutter", lens = "Space Lens", cloud = "Cloud Cleanup",
         tools = "My Tools", activity = "My Activity"

    var id: Self { self }
    static let main: [Tool] = [.smartCare, .cleanup, .protection, .performance, .applications, .clutter, .lens, .cloud]
    static let extras: [Tool] = [.tools, .activity]

    var icon: String {
        switch self {
        case .smartCare: "desktopcomputer"
        case .cleanup: "bubbles.and.sparkles.fill"
        case .protection: "hand.raised.fill"
        case .performance: "bolt.fill"
        case .applications: "square.grid.3x3.fill"
        case .clutter: "folder.fill"
        case .lens: "circle.hexagongrid.fill"
        case .cloud: "icloud.fill"
        case .tools: "wrench.and.screwdriver.fill"
        case .activity: "chart.line.uptrend.xyaxis"
        }
    }

    private static func rgb(_ r: Double, _ g: Double, _ b: Double) -> Color { Color(red: r, green: g, blue: b) }

    /// Background gradient, top to bottom.
    var colors: [Color] {
        switch self {
        case .smartCare: [Self.rgb(0.20, 0.05, 0.42), Self.rgb(0.56, 0.10, 0.62)]
        case .cleanup: [Self.rgb(0.02, 0.22, 0.24), Self.rgb(0.05, 0.42, 0.36)]
        case .protection: [Self.rgb(0.28, 0.04, 0.14), Self.rgb(0.62, 0.10, 0.26)]
        case .performance: [Self.rgb(0.30, 0.10, 0.04), Self.rgb(0.70, 0.32, 0.06)]
        case .applications: [Self.rgb(0.04, 0.10, 0.36), Self.rgb(0.12, 0.30, 0.72)]
        case .clutter: [Self.rgb(0.04, 0.20, 0.30), Self.rgb(0.06, 0.45, 0.56)]
        case .lens: [Self.rgb(0.10, 0.06, 0.34), Self.rgb(0.34, 0.18, 0.70)]
        case .cloud: [Self.rgb(0.04, 0.16, 0.36), Self.rgb(0.10, 0.48, 0.78)]
        case .tools: [Self.rgb(0.12, 0.10, 0.24), Self.rgb(0.32, 0.26, 0.52)]
        case .activity: [Self.rgb(0.06, 0.10, 0.26), Self.rgb(0.18, 0.28, 0.58)]
        }
    }

    var accent: Color {
        switch self {
        case .smartCare: Self.rgb(0.95, 0.30, 0.85)
        case .cleanup: Self.rgb(0.22, 0.88, 0.70)
        case .protection: Self.rgb(1.00, 0.36, 0.50)
        case .performance: Self.rgb(1.00, 0.62, 0.20)
        case .applications: Self.rgb(0.38, 0.62, 1.00)
        case .clutter: Self.rgb(0.25, 0.85, 0.95)
        case .lens: Self.rgb(0.70, 0.52, 1.00)
        case .cloud: Self.rgb(0.40, 0.78, 1.00)
        case .tools: Self.rgb(0.70, 0.62, 1.00)
        case .activity: Self.rgb(0.45, 0.65, 1.00)
        }
    }

    var tagline: String {
        switch self {
        case .smartCare: "Quick maintenance that takes care of the essentials."
        case .cleanup: "Clear caches, logs, leftovers and other junk that piles up over time."
        case .protection: "Check your Mac's defences, background items and browsing traces."
        case .performance: "Keep your Mac fast with maintenance tasks and control over what runs."
        case .applications: "Uninstall apps completely, keep them up to date, clear what's left behind."
        case .clutter: "Find duplicates, big old files and forgotten downloads."
        case .lens: "See what's taking up space, folder by folder."
        case .cloud: "Free up space taken by cloud files that are also stored on this Mac."
        case .tools: "One-click fixes for everyday Mac hiccups."
        case .activity: "Everything RudCleanApp has cleaned, and how much space it freed."
        }
    }

    var features: [Feature] {
        switch self {
        case .smartCare: [.init(icon: "clock.fill", title: "Quick Scan"), .init(icon: "gearshape.fill", title: "System Tune-up"),
                          .init(icon: "checkmark.shield.fill", title: "Security Check")]
        case .cleanup: [.init(icon: "trash.fill", title: "System junk"), .init(icon: "hammer.fill", title: "Developer caches"),
                        .init(icon: "paperclip", title: "Mail attachments and installers")]
        case .protection: [.init(icon: "lock.shield.fill", title: "Security check"), .init(icon: "list.bullet.rectangle.fill", title: "Background items"),
                           .init(icon: "eye.slash.fill", title: "Browser privacy")]
        case .performance: [.init(icon: "wrench.adjustable.fill", title: "Maintenance tasks"), .init(icon: "power", title: "Background agents"),
                            .init(icon: "gauge.with.dots.needle.67percent", title: "Heavy consumers")]
        case .applications: [.init(icon: "xmark.bin.fill", title: "Uninstaller"), .init(icon: "arrow.down.circle.fill", title: "Updater"),
                             .init(icon: "clock.arrow.circlepath", title: "Unused apps and leftovers")]
        case .clutter: [.init(icon: "doc.on.doc.fill", title: "Duplicates"), .init(icon: "externaldrive.fill", title: "Large and old files"),
                        .init(icon: "arrow.down.circle.fill", title: "Old downloads")]
        case .lens: [.init(icon: "chart.bar.fill", title: "Folder sizes"), .init(icon: "folder.fill", title: "Drill into any folder"),
                     .init(icon: "magnifyingglass", title: "Reveal in Finder")]
        case .cloud: [.init(icon: "icloud.fill", title: "iCloud Drive"), .init(icon: "externaldrive.fill.badge.icloud", title: "Dropbox, Google Drive, OneDrive"),
                      .init(icon: "icloud.and.arrow.up.fill", title: "Files stay safe in the cloud")]
        case .tools: [.init(icon: "memorychip.fill", title: "Free up RAM"), .init(icon: "network", title: "Flush DNS"),
                      .init(icon: "trash.slash.fill", title: "Empty Trash")]
        case .activity: [.init(icon: "chart.bar.fill", title: "Space freed"), .init(icon: "list.bullet", title: "Cleanup history"),
                         .init(icon: "lock.fill", title: "Stays on this Mac")]
        }
    }
}

enum Phase { case idle, busy, results, done }

// MARK: Activity store

@Observable @MainActor
final class ActivityStore {
    static let shared = ActivityStore()
    var entries = ActivityLog.load()

    func add(_ module: Tool, _ summary: String, bytes: Int64, count: Int) {
        guard count > 0 else { return }
        entries.insert(Activity(module: module.rawValue, summary: summary, bytes: bytes, count: count), at: 0)
        ActivityLog.save(entries)
    }
}

/// Moves files to the Trash (recoverable) and logs it. macOS asks for an admin password when a file needs it.
@MainActor
func trash(_ items: [Item], from module: Tool) async -> (title: String, detail: String) {
    let r: (moved: Set<URL>, error: String?) = await withCheckedContinuation { c in
        NSWorkspace.shared.recycle(items.map(\.url)) { done, err in
            c.resume(returning: (Set(done.keys), err?.localizedDescription))
        }
    }
    let moved = items.filter { r.moved.contains($0.url) }
    ActivityStore.shared.add(module, "Moved \(moved.count) item(s) to the Trash", bytes: total(moved), count: moved.count)
    let detail = r.error.map { "Some items were skipped: \($0)" } ?? "Empty the Trash to free the space for good."
    return ("\(fmt(total(moved))) moved to the Trash", detail)
}

func reveal(_ url: URL) { NSWorkspace.shared.activateFileViewerSelecting([url]) }

func openSettings(_ link: String) { if let u = URL(string: link) { NSWorkspace.shared.open(u) } }

// MARK: Backdrop and sidebar

struct Backdrop: View {
    let tool: Tool
    var body: some View {
        ZStack {
            LinearGradient(colors: tool.colors, startPoint: .top, endPoint: .bottom)
            RadialGradient(colors: [tool.accent.opacity(0.30), .clear], center: UnitPoint(x: 0.42, y: 0.5), startRadius: 0, endRadius: 520)
            Stars()
        }
        .ignoresSafeArea()
    }
}

/// A fixed sprinkle of small dots, like the night-sky backgrounds in CleanMyMac.
struct Stars: View {
    var body: some View {
        Canvas { ctx, size in
            var seed: UInt64 = 0x9E37_79B9
            func next() -> Double {
                seed = seed &* 6_364_136_223_846_793_005 &+ 1_442_695_040_888_963_407
                return Double(seed >> 33) / Double(1 << 31)
            }
            for _ in 0..<46 {
                let x = next() * size.width, y = next() * size.height * 0.7, r = 1.2 + next() * 2.4
                ctx.fill(Path(ellipseIn: CGRect(x: x, y: y, width: r, height: r)), with: .color(.white.opacity(0.25 + next() * 0.5)))
            }
        }
        .allowsHitTesting(false)
    }
}

struct Sidebar: View {
    @Binding var tool: Tool

    var body: some View {
        VStack(alignment: .leading, spacing: 6) {
            Spacer().frame(height: 40)
            ForEach(Tool.main) { row($0) }
            Spacer()
            ForEach(Tool.extras) { row($0) }
        }
        .padding(.horizontal, 14)
        .padding(.bottom, 18)
        .frame(width: 236)
        .background(Color.black.opacity(0.16))
    }

    private func row(_ t: Tool) -> some View {
        Button { tool = t } label: {
            HStack(spacing: 14) {
                Image(systemName: t.icon)
                    .font(.system(size: 17, weight: .semibold))
                    .foregroundStyle(LinearGradient(colors: [.white, .white.opacity(0.7)], startPoint: .top, endPoint: .bottom))
                    .frame(width: 26)
                Text(t.rawValue).font(.system(size: 15, weight: .medium))
                Spacer()
            }
            .padding(.horizontal, 14)
            .frame(height: 44)
            .background {
                if tool == t {
                    RoundedRectangle(cornerRadius: 12)
                        .fill(LinearGradient(colors: [.white.opacity(0.22), .white.opacity(0.10)], startPoint: .top, endPoint: .bottom))
                        .overlay(RoundedRectangle(cornerRadius: 12).stroke(.white.opacity(0.22)))
                }
            }
            .contentShape(Rectangle())
        }
        .buttonStyle(.plain)
    }
}

// MARK: Hero (start screen)

struct Hero: View {
    let tool: Tool
    var body: some View {
        HStack(spacing: 56) {
            Illustration(tool: tool).frame(width: 380, height: 380)
            VStack(alignment: .leading, spacing: 16) {
                Text(tool.rawValue).font(.system(size: 54, weight: .regular))
                Text(tool.tagline).font(.system(size: 19)).foregroundStyle(.white.opacity(0.7))
                    .fixedSize(horizontal: false, vertical: true)
                VStack(alignment: .leading, spacing: 18) {
                    ForEach(tool.features, id: \.self) { f in
                        HStack(spacing: 16) {
                            Badge(icon: f.icon, tint: tool.accent)
                            Text(f.title).font(.system(size: 18, weight: .semibold))
                        }
                    }
                }
                .padding(.top, 22)
            }
            .frame(maxWidth: 420, alignment: .leading)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct Badge: View {
    let icon: String
    let tint: Color
    var size: CGFloat = 40
    var body: some View {
        Image(systemName: icon)
            .font(.system(size: size * 0.45, weight: .semibold))
            .foregroundStyle(.white)
            .frame(width: size, height: size)
            .background(LinearGradient(colors: [tint, tint.opacity(0.6)], startPoint: .top, endPoint: .bottom),
                        in: RoundedRectangle(cornerRadius: size * 0.28))
            .overlay(RoundedRectangle(cornerRadius: size * 0.28).stroke(.white.opacity(0.3)))
    }
}

/// RudCleanApp's own artwork: a tilted glass tile with the module icon and floating feature bubbles.
struct Illustration: View {
    let tool: Tool
    @State private var float = false
    private let offsets: [CGSize] = [CGSize(width: -150, height: 105), CGSize(width: 150, height: -110), CGSize(width: 140, height: 120)]

    var body: some View {
        ZStack {
            Circle().fill(tool.accent.opacity(0.45)).frame(width: 300, height: 300).blur(radius: 80)
            ZStack {
                RoundedRectangle(cornerRadius: 58, style: .continuous)
                    .fill(LinearGradient(colors: [tool.accent, tool.colors[0]], startPoint: .topLeading, endPoint: .bottomTrailing))
                RoundedRectangle(cornerRadius: 58, style: .continuous)
                    .fill(LinearGradient(colors: [.white.opacity(0.35), .clear], startPoint: .top, endPoint: .center))
                RoundedRectangle(cornerRadius: 58, style: .continuous)
                    .stroke(LinearGradient(colors: [.white.opacity(0.7), .white.opacity(0.05)], startPoint: .top, endPoint: .bottom), lineWidth: 1.5)
                Image(systemName: tool.icon)
                    .font(.system(size: 100, weight: .semibold))
                    .foregroundStyle(.white)
                    .shadow(color: .black.opacity(0.25), radius: 10, y: 6)
            }
            .frame(width: 230, height: 230)
            .rotation3DEffect(.degrees(14), axis: (x: 1, y: -1, z: 0))
            .shadow(color: tool.accent.opacity(0.6), radius: 40, y: 24)
            ForEach(Array(tool.features.enumerated()), id: \.offset) { i, f in
                Image(systemName: f.icon)
                    .font(.system(size: 24, weight: .semibold))
                    .foregroundStyle(.white)
                    .frame(width: 60, height: 60)
                    .background(.ultraThinMaterial, in: Circle())
                    .overlay(Circle().stroke(.white.opacity(0.35)))
                    .shadow(color: tool.accent.opacity(0.5), radius: 14)
                    .offset(offsets[i % offsets.count])
                    .offset(y: float ? -7 : 7)
                    .animation(.easeInOut(duration: 2.2 + Double(i) * 0.5).repeatForever(autoreverses: true), value: float)
            }
        }
        .onAppear { float = true }
    }
}

// MARK: Building blocks

struct RoundButton: View {
    let title: String
    let tint: Color
    var disabled = false
    let action: () -> Void
    @State private var hover = false

    var body: some View {
        Button(action: action) {
            Text(title)
                .font(.system(size: 20, weight: .medium))
                .foregroundStyle(.white)
                .frame(width: 112, height: 112)
                .background(Circle().fill(LinearGradient(colors: [tint, tint.opacity(0.55)], startPoint: .top, endPoint: .bottom)))
                .overlay(Circle().stroke(.white.opacity(0.45), lineWidth: 1.5))
                .overlay(Circle().stroke(tint.opacity(0.35), lineWidth: 8).padding(-11))
                .shadow(color: tint.opacity(hover ? 0.95 : 0.6), radius: hover ? 34 : 22)
                .scaleEffect(hover && !disabled ? 1.05 : 1)
                .contentShape(Circle())
        }
        .buttonStyle(.plain)
        .disabled(disabled)
        .opacity(disabled ? 0.4 : 1)
        .onHover { hover = $0 }
        .animation(.easeOut(duration: 0.15), value: hover)
    }
}

struct Working: View {
    let text: String
    var body: some View {
        VStack(spacing: 18) {
            ProgressView().controlSize(.large)
            Text(text).font(.title3).foregroundStyle(.white.opacity(0.8))
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

struct Summary: View {
    let value: String
    let caption: String
    var body: some View {
        VStack(spacing: 4) {
            Text(value).font(.system(size: 40, weight: .semibold, design: .rounded))
            Text(caption).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center)
        }
    }
}

struct Done: View {
    let tool: Tool
    let title: String
    let detail: String
    var body: some View {
        VStack(spacing: 14) {
            Image(systemName: "checkmark.circle.fill")
                .font(.system(size: 96))
                .foregroundStyle(.white, tool.accent)
                .shadow(color: tool.accent.opacity(0.7), radius: 30)
            Text(title).font(.system(size: 30, weight: .semibold))
            Text(detail).foregroundStyle(.white.opacity(0.75)).multilineTextAlignment(.center).frame(maxWidth: 480)
        }
        .frame(maxWidth: .infinity, maxHeight: .infinity)
    }
}

/// Note shown under a module's results to say plainly what RudCleanApp can and can't do there.
struct Caveat: View {
    let text: String
    var body: some View {
        Label(text, systemImage: "info.circle")
            .font(.callout).foregroundStyle(.white.opacity(0.65))
            .frame(maxWidth: .infinity, alignment: .leading)
    }
}

extension View {
    func glassCard() -> some View {
        self
            .scrollContentBackground(.hidden)
            .background(.ultraThinMaterial, in: RoundedRectangle(cornerRadius: 18))
            .clipShape(RoundedRectangle(cornerRadius: 18))
            .overlay(RoundedRectangle(cornerRadius: 18).stroke(.white.opacity(0.14)))
    }

    func pagePadding() -> some View {
        self.padding(.horizontal, 40).padding(.top, 46).padding(.bottom, 32)
            .frame(maxWidth: .infinity, maxHeight: .infinity)
    }

    func confirm(_ shown: Binding<Bool>, _ title: String, button: String, message: String,
                 action: @escaping () -> Void) -> some View {
        confirmationDialog(title, isPresented: shown) {
            Button(button, role: .destructive, action: action)
        } message: {
            Text(message)
        }
    }

    func confirmTrash(_ shown: Binding<Bool>, _ items: [Item], action: @escaping () -> Void) -> some View {
        confirm(shown, "Move \(items.count) item(s), \(fmt(total(items))), to the Trash?", button: "Move to Trash",
                message: "You can put them back from the Trash until you empty it.", action: action)
    }
}

struct ItemRow: View {
    let item: Item
    @Binding var selection: Set<URL>
    var showPath = false

    var body: some View {
        Toggle(isOn: Binding(
            get: { selection.contains(item.url) },
            set: { on in if on { selection.insert(item.url) } else { selection.remove(item.url) } }
        )) {
            HStack {
                VStack(alignment: .leading, spacing: 1) {
                    Text(item.name).lineLimit(1)
                    if showPath || item.note != nil {
                        Text([showPath ? tildePath(item.url.deletingLastPathComponent()) : nil, item.note].compactMap { $0 }.joined(separator: " · "))
                            .font(.caption).foregroundStyle(.secondary)
                            .lineLimit(1).truncationMode(.middle)
                    }
                }
                Spacer()
                Text(fmt(item.size)).monospacedDigit().foregroundStyle(.secondary)
            }
            .padding(.vertical, 2)
        }
        .toggleStyle(.checkbox)
        .contextMenu { Button("Reveal in Finder") { reveal(item.url) } }
    }
}

/// Grouped list of items with checkboxes and a tick-all toggle per group.
struct GroupList: View {
    let groups: [ItemGroup]
    @Binding var selection: Set<URL>
    var showPath = true

    var body: some View {
        List {
            ForEach(groups) { g in
                Section {
                    ForEach(g.items) { ItemRow(item: $0, selection: $selection, showPath: showPath) }
                } header: {
                    HStack {
                        Text(g.name).font(.headline)
                        Text(fmt(g.size)).foregroundStyle(.secondary)
                        Spacer()
                        Button(allOn(g) ? "Untick all" : "Tick all") { toggle(g) }.buttonStyle(.link)
                    }
                }
            }
        }
        .glassCard()
    }

    private func allOn(_ g: ItemGroup) -> Bool { g.items.allSatisfy { selection.contains($0.url) } }
    private func toggle(_ g: ItemGroup) {
        let urls = g.items.map(\.url)
        if allOn(g) { selection.subtract(urls) } else { selection.formUnion(urls) }
    }
}
