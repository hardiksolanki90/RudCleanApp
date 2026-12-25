import CryptoKit
import Foundation

struct Item: Identifiable, Hashable {
    let url: URL
    let size: Int64
    var isDir = false
    var note: String? = nil
    var title: String? = nil
    var id: URL { url }
    var name: String { title ?? url.lastPathComponent }
}

struct ItemGroup: Identifiable {
    let name: String
    let items: [Item]
    var preselect = true
    /// Duplicates: tick every copy except the first.
    var keepFirst = false
    var id: String { name + (items.first?.url.path ?? "") }
    var size: Int64 { items.reduce(0) { $0 + $1.size } }
    var defaultSelection: [URL] {
        keepFirst ? items.dropFirst().map(\.url) : preselect ? items.map(\.url) : []
    }
}

struct AppInfo: Identifiable, Hashable {
    let url: URL
    let name: String
    let bundleID: String
    var version = ""
    var build = ""
    var feed: URL?
    var isAppStore = false
    var lastUsed: Date?
    var id: URL { url }
}

func fmt(_ n: Int64) -> String { ByteCountFormatter.string(fromByteCount: n, countStyle: .file) }

func total(_ items: [Item]) -> Int64 { items.reduce(0) { $0 + $1.size } }

func tildePath(_ url: URL) -> String {
    let p = url.path, h = Disk.home.path
    return p.hasPrefix(h) ? "~" + p.dropFirst(h.count) : p
}

func daysAgo(_ d: Date) -> Int { Int(Date().timeIntervalSince(d) / 86_400) }

enum Disk {
    static let fm = FileManager.default
    static let home = fm.homeDirectoryForCurrentUser
    static let library = home.appendingPathComponent("Library")
    static let keys: Set<URLResourceKey> = [
        .totalFileAllocatedSizeKey, .fileAllocatedSizeKey, .fileSizeKey, .isDirectoryKey, .isSymbolicLinkKey,
        .contentModificationDateKey, .addedToDirectoryDateKey,
    ]

    static func allocated(_ v: URLResourceValues?) -> Int64 {
        Int64(v?.totalFileAllocatedSize ?? v?.fileAllocatedSize ?? 0)
    }

    /// On-disk size of a file or folder. Unreadable parts count as 0.
    // ponytail: hard links and APFS clones are counted once per path, so totals can overstate shared data.
    static func size(_ url: URL) -> Int64 {
        guard let v = try? url.resourceValues(forKeys: keys), v.isSymbolicLink != true else { return 0 }
        guard v.isDirectory == true else { return allocated(v) }
        var sum: Int64 = 0
        let e = fm.enumerator(at: url, includingPropertiesForKeys: Array(keys), options: [], errorHandler: { _, _ in true })
        while let f = e?.nextObject() as? URL {
            let r = try? f.resourceValues(forKeys: keys)
            if r?.isDirectory != true { sum += allocated(r) }
        }
        return sum
    }

    /// Sizes of many paths, measured in parallel.
    static func sizes(_ urls: [URL]) -> [Int64] {
        var out = [Int64](repeating: 0, count: urls.count)
        out.withUnsafeMutableBufferPointer { buf in
            DispatchQueue.concurrentPerform(iterations: urls.count) { buf[$0] = size(urls[$0]) }
        }
        return out
    }

    static func list(_ dir: URL) -> [URL] {
        (try? fm.contentsOfDirectory(at: dir, includingPropertiesForKeys: Array(keys))) ?? []
    }

    /// Direct children of a folder with their sizes, biggest first.
    static func children(of dir: URL) -> [Item] {
        let kids = list(dir)
        let measured = sizes(kids)
        return kids.indices.map { i in
            let v = try? kids[i].resourceValues(forKeys: keys)
            return Item(url: kids[i], size: measured[i], isDir: v?.isDirectory == true && v?.isSymbolicLink != true)
        }.sorted { $0.size > $1.size }
    }

    /// Free and total space on the startup disk. Free counts purgeable space macOS can reclaim.
    static func space() -> (free: Int64, total: Int64) {
        let v = try? URL(fileURLWithPath: "/").resourceValues(forKeys: [.volumeAvailableCapacityForImportantUsageKey, .volumeTotalCapacityKey])
        return (v?.volumeAvailableCapacityForImportantUsage ?? 0, Int64(v?.volumeTotalCapacity ?? 0))
    }

    // MARK: Cleanup

    struct JunkCategory {
        enum Mode { case children, whole, installers, appCaches, tempCaches }
        let name: String
        let paths: [String]
        var mode = Mode.children
        var preselect = true
    }

    static let installerExtensions: Set<String> = ["dmg", "pkg", "mpkg", "iso", "xip"]

    /// What CleanMyMac's SystemJunk, MailJunk, UnusedDiskImages, AIToolScanning and LocalModelScanning cover,
    /// limited to the user's own folders (no root helper).
    static let junkCategories: [JunkCategory] = [
        .init(name: "User caches", paths: ["Library/Caches"]),
        .init(name: "App caches", paths: [], mode: .appCaches),
        .init(name: "macOS temporary caches", paths: [], mode: .tempCaches, preselect: false),
        .init(name: "User logs", paths: ["Library/Logs"]),
        .init(name: "Xcode junk", paths: [
            "Library/Developer/Xcode/DerivedData", "Library/Developer/Xcode/iOS DeviceSupport",
            "Library/Developer/Xcode/watchOS DeviceSupport", "Library/Developer/CoreSimulator/Caches",
        ]),
        .init(name: "Developer caches", paths: [".npm/_cacache", ".gradle/caches", ".pnpm-store", ".cargo/registry/cache", "go/pkg/mod/cache"], mode: .whole),
        .init(name: "iOS software updates", paths: ["Library/iTunes/iPhone Software Updates", "Library/iTunes/iPad Software Updates"]),
        .init(name: "Mail attachments", paths: ["Library/Containers/com.apple.mail/Data/Library/Mail Downloads"], preselect: false),
        .init(name: "Unused installers", paths: ["Downloads", "Desktop"], mode: .installers, preselect: false),
        .init(name: "Local AI models", paths: [".ollama/models", ".cache/huggingface/hub", ".lmstudio/models"], preselect: false),
        .init(name: "iOS device backups", paths: ["Library/Application Support/MobileSync/Backup"], preselect: false),
    ]

    static let cacheFolderNames: Set<String> = ["Cache", "Code Cache", "GPUCache", "DawnCache", "ShaderCache", "CacheStorage"]

    /// Cache folders that live outside ~/Library/Caches: Electron/Chromium apps (up to four levels down in
    /// Application Support), sandboxed app containers and ~/.cache. macOS lists Containers only with Full Disk Access.
    static func appCaches(support: URL = library.appendingPathComponent("Application Support"),
                          containers: URL = library.appendingPathComponent("Containers"),
                          dotCache: URL = home.appendingPathComponent(".cache")) -> [Item] {
        var found: [(url: URL, title: String)] = []
        let depth = support.resolvingSymlinksInPath().pathComponents.count
        let e = fm.enumerator(at: support, includingPropertiesForKeys: [.isDirectoryKey], options: [.skipsPackageDescendants],
                              errorHandler: { _, _ in true })
        while let u = e?.nextObject() as? URL {
            let match = cacheFolderNames.contains(u.lastPathComponent) && (try? u.resourceValues(forKeys: [.isDirectoryKey]).isDirectory) == true
            if match { found.append((u, u.resolvingSymlinksInPath().pathComponents.dropFirst(depth).joined(separator: "/"))) }
            if match || (e?.level ?? 0) >= 4 { e?.skipDescendants() }
        }
        for c in list(containers) {
            let caches = c.appendingPathComponent("Data/Library/Caches")
            if fm.fileExists(atPath: caches.path) { found.append((caches, c.lastPathComponent + "/Caches")) }
        }
        // Hugging Face models are listed under "Local AI models".
        for k in list(dotCache) where k.lastPathComponent != "huggingface" { found.append((k, ".cache/" + k.lastPathComponent)) }
        return zip(found, sizes(found.map(\.url))).map { Item(url: $0.url, size: $1, isDir: true, title: $0.title) }
    }

    static func scan(_ c: JunkCategory) -> ItemGroup? {
        let me = Bundle.main.bundleIdentifier
        var items: [Item] = []
        if c.mode == .appCaches { items = appCaches() }
        if c.mode == .tempCaches {
            // /var/folders/xx/yyyy/T is the temp folder; its sibling C holds the per-user caches.
            items = children(of: URL(fileURLWithPath: NSTemporaryDirectory()).deletingLastPathComponent().appendingPathComponent("C"))
        }
        for p in c.paths {
            let url = home.appendingPathComponent(p)
            guard fm.fileExists(atPath: url.path) else { continue }
            switch c.mode {
            case .children:
                items += children(of: url)
            case .whole:
                items.append(Item(url: url, size: size(url), isDir: true))
            case .installers:
                let found = list(url).filter { installerExtensions.contains($0.pathExtension.lowercased()) }
                items += zip(found, sizes(found)).map { Item(url: $0, size: $1) }
            case .appCaches, .tempCaches:
                break
            }
        }
        items = items.filter { $0.size > 0 && $0.name != me }.sorted { $0.size > $1.size }
        return items.isEmpty ? nil : ItemGroup(name: c.name, items: items, preselect: c.preselect)
    }

    static func junk() -> [ItemGroup] { junkCategories.compactMap(scan) }

    // MARK: My Clutter

    static let clutterRoots = ["Desktop", "Documents", "Downloads", "Movies", "Music", "Pictures"].map { home.appendingPathComponent($0) }

    private static func files(in roots: [URL], _ visit: (URL, URLResourceValues) -> Void) {
        for root in roots {
            let e = fm.enumerator(at: root, includingPropertiesForKeys: Array(keys),
                                  options: [.skipsPackageDescendants, .skipsHiddenFiles], errorHandler: { _, _ in true })
            while let f = e?.nextObject() as? URL {
                guard let v = try? f.resourceValues(forKeys: keys), v.isDirectory != true, v.isSymbolicLink != true else { continue }
                visit(f, v)
            }
        }
    }

    /// Files at least `minSize` bytes, optionally untouched for `olderThan` days, biggest first.
    // ponytail: skips inside packages (.app, Photos Library); Space Lens shows those.
    static func largeFiles(in roots: [URL], atLeast minSize: Int64, olderThan days: Int? = nil, limit: Int = 300) -> [Item] {
        var found: [Item] = []
        files(in: roots) { f, v in
            let s = allocated(v)
            guard s >= minSize else { return }
            let modified = v.contentModificationDate ?? .distantPast
            if let days, daysAgo(modified) < days { return }
            found.append(Item(url: f, size: s, note: "Modified \(daysAgo(modified)) days ago"))
        }
        return Array(found.sorted { $0.size > $1.size }.prefix(limit))
    }

    static func largeFiles(in root: URL, atLeast minSize: Int64) -> [Item] { largeFiles(in: [root], atLeast: minSize) }

    /// Files in Downloads added more than `days` ago.
    static func oldDownloads(days: Int = 30) -> [Item] {
        let kids = list(home.appendingPathComponent("Downloads"))
        let old = kids.filter { url in
            let v = try? url.resourceValues(forKeys: keys)
            return daysAgo(v?.addedToDirectoryDate ?? v?.contentModificationDate ?? Date()) >= days
        }
        return zip(old, sizes(old)).map { url, s in
            let v = try? url.resourceValues(forKeys: keys)
            return Item(url: url, size: s, note: "Added \(daysAgo(v?.addedToDirectoryDate ?? .distantPast)) days ago")
        }.sorted { $0.size > $1.size }
    }

    /// Identical files (same size, same SHA-256) under the user's main folders.
    // ponytail: hashes whole files, slow on huge video libraries; hash the first MB first if that bites.
    static func duplicates(minSize: Int64 = 1_000_000) -> [ItemGroup] {
        var bySize: [Int64: [URL]] = [:]
        files(in: clutterRoots) { f, v in
            let s = Int64(v.fileSize ?? 0)
            if s >= minSize { bySize[s, default: []].append(f) }
        }
        var groups: [ItemGroup] = []
        for (s, urls) in bySize where urls.count > 1 {
            var byHash: [String: [URL]] = [:]
            for u in urls { if let h = sha256(u) { byHash[h, default: []].append(u) } }
            for same in byHash.values where same.count > 1 {
                let sorted = same.sorted { $0.path.count < $1.path.count }
                groups.append(ItemGroup(name: "\(sorted[0].lastPathComponent) · \(same.count) copies",
                                        items: sorted.map { Item(url: $0, size: s) }, keepFirst: true))
            }
        }
        return groups.sorted { $0.size > $1.size }
    }

    static func sha256(_ url: URL) -> String? {
        guard let h = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? h.close() }
        var hasher = SHA256()
        while let chunk = try? h.read(upToCount: 1 << 20), !chunk.isEmpty { hasher.update(data: chunk) }
        return hasher.finalize().map { String(format: "%02x", $0) }.joined()
    }

    // MARK: Cloud Cleanup

    /// iCloud Drive plus every File Provider folder (Dropbox, Google Drive, OneDrive, Box).
    static func cloudRoots() -> [(name: String, url: URL)] {
        var roots = [(name: "iCloud Drive", url: library.appendingPathComponent("Mobile Documents"))]
        for dir in list(library.appendingPathComponent("CloudStorage")) {
            let name = dir.lastPathComponent.split(separator: "-").first.map(String.init) ?? dir.lastPathComponent
            roots.append((name: name, url: dir))
        }
        return roots.filter { fm.fileExists(atPath: $0.url.path) }
    }

    /// Cloud files that also have a local copy on this Mac, at least `minSize` on disk.
    static func cloudFiles(minSize: Int64 = 10_000_000) -> [ItemGroup] {
        cloudRoots().compactMap { root in
            var items: [Item] = []
            let e = fm.enumerator(at: root.url, includingPropertiesForKeys: Array(keys), options: [.skipsPackageDescendants], errorHandler: { _, _ in true })
            while let f = e?.nextObject() as? URL {
                guard let v = try? f.resourceValues(forKeys: keys), v.isDirectory != true else { continue }
                let s = allocated(v)
                if s >= minSize { items.append(Item(url: f, size: s)) }
            }
            return items.isEmpty ? nil : ItemGroup(name: root.name, items: items.sorted { $0.size > $1.size }, preselect: false)
        }
    }

    /// Removes local copies but keeps the files in the cloud.
    static func evict(_ urls: [URL]) -> (moved: Set<URL>, error: String?) {
        var done = Set<URL>(), err: String?
        for u in urls {
            do { try fm.evictUbiquitousItem(at: u); done.insert(u) } catch { err = error.localizedDescription }
        }
        return (done, err)
    }

    // MARK: Applications

    private static func appBundles(in roots: [URL]) -> [URL] {
        roots.flatMap { root in
            list(root).flatMap { url -> [URL] in
                if url.pathExtension == "app" { return [url] }
                // one level of vendor folders, e.g. /Applications/Utilities
                return list(url).filter { $0.pathExtension == "app" }
            }
        }
    }

    static func info(for url: URL) -> AppInfo? {
        guard let b = Bundle(url: url), let id = b.bundleIdentifier else { return nil }
        let d = b.infoDictionary ?? [:]
        return AppInfo(
            url: url, name: url.deletingPathExtension().lastPathComponent, bundleID: id,
            version: d["CFBundleShortVersionString"] as? String ?? "",
            build: d["CFBundleVersion"] as? String ?? "",
            feed: (d["SUFeedURL"] as? String).flatMap(URL.init(string:)),
            isAppStore: fm.fileExists(atPath: url.appendingPathComponent("Contents/_MASReceipt/receipt").path),
            lastUsed: NSMetadataItem(url: url)?.value(forAttribute: "kMDItemLastUsedDate") as? Date
        )
    }

    /// Every app in /Applications and ~/Applications (one level of subfolders included), Apple's App Store apps too.
    /// Links are skipped: /Applications/Safari.app points into the sealed system volume and can't be removed.
    static func apps() -> [AppInfo] {
        appBundles(in: [URL(fileURLWithPath: "/Applications"), home.appendingPathComponent("Applications")])
            .filter { (try? $0.resourceValues(forKeys: [.isSymbolicLinkKey]).isSymbolicLink) != true }
            .compactMap(info(for:))
            .sorted { $0.name.localizedCaseInsensitiveCompare($1.name) == .orderedAscending }
    }

    static let leftoverPlaces = [
        "Application Support", "Application Scripts", "Caches", "Containers", "Cookies", "Group Containers",
        "HTTPStorages", "LaunchAgents", "Logs", "Preferences", "Saved Application State", "WebKit",
    ]

    /// True when a Library entry belongs to the app: its bundle ID as a whole dotted part, or its exact name.
    static func isLeftover(_ filename: String, bundleID: String, appName: String) -> Bool {
        let n = filename.lowercased(), b = bundleID.lowercased()
        return n == b || n.hasPrefix(b + ".") || n.hasSuffix("." + b) || n.contains("." + b + ".")
            || n == appName.lowercased()
    }

    static func leftovers(for app: AppInfo) -> [Item] {
        leftoverPlaces.flatMap { place -> [Item] in
            list(library.appendingPathComponent(place))
                .filter { isLeftover($0.lastPathComponent, bundleID: app.bundleID, appName: app.name) }
                .map { Item(url: $0, size: size($0)) }
        }
    }

    /// The reverse-DNS ID inside a Library entry name, without a team-ID prefix or file extension.
    static func reverseDNS(_ name: String) -> String? {
        var parts = name.lowercased().split(separator: ".").map(String.init)
        if let f = parts.first, f.count == 10, f.allSatisfy({ $0.isNumber || ("a"..."z").contains($0) }),
           f.contains(where: \.isNumber) { parts.removeFirst() }
        if let l = parts.last, ["plist", "savedstate", "binarycookies"].contains(l) { parts.removeLast() }
        let tlds: Set<String> = ["com", "org", "net", "io", "de", "co", "app", "dev", "me", "us", "uk", "fr", "jp", "ch", "nl", "se", "ru", "cn"]
        guard parts.count >= 3, tlds.contains(parts[0]) else { return nil }
        return parts.joined(separator: ".")
    }

    /// True when no installed app shares the ID's vendor.product prefix.
    static func isOrphan(_ id: String, installed: [String]) -> Bool {
        if id.hasPrefix("com.apple.") { return false }
        let key = id.split(separator: ".").prefix(3).joined(separator: ".")
        return !installed.contains { i in
            id == i || id.hasPrefix(i + ".") || i.hasPrefix(id + ".") || i.split(separator: ".").prefix(3).joined(separator: ".") == key
        }
    }

    /// Library entries left by apps that are no longer installed. A heuristic: always review before removing.
    static func orphanLeftovers(running: [String] = []) -> [Item] {
        let roots = ["/Applications", "/System/Applications", home.appendingPathComponent("Applications").path].map(URL.init(fileURLWithPath:))
        let installed = appBundles(in: roots).compactMap { Bundle(url: $0)?.bundleIdentifier?.lowercased() } + running.map { $0.lowercased() }
        return leftoverPlaces.flatMap { place -> [Item] in
            list(library.appendingPathComponent(place)).compactMap { url in
                guard let id = reverseDNS(url.lastPathComponent), isOrphan(id, installed: installed) else { return nil }
                return Item(url: url, size: size(url), note: place)
            }
        }
        .filter { $0.size > 0 }
        .sorted { $0.size > $1.size }
    }
}

// MARK: My Activity

struct Activity: Codable, Identifiable {
    var id = UUID()
    var date = Date()
    let module: String
    let summary: String
    let bytes: Int64
    let count: Int
}

enum ActivityLog {
    static let url = Disk.library.appendingPathComponent("Application Support/RudCleanApp/activity.json")

    static func load() -> [Activity] {
        guard let data = try? Data(contentsOf: url) else { return [] }
        return (try? JSONDecoder().decode([Activity].self, from: data)) ?? []
    }

    static func save(_ all: [Activity]) {
        try? Disk.fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? JSONEncoder().encode(all).write(to: url, options: .atomic)
    }
}
