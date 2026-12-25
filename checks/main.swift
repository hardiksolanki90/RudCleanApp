// Self-check for Core.swift and System.swift: build.sh compiles and runs this before building the app.
import Foundation

let fm = FileManager.default
let tmp = fm.temporaryDirectory.appendingPathComponent("rudcleanapp-check-\(UUID().uuidString)")
try fm.createDirectory(at: tmp.appendingPathComponent("big/inner"), withIntermediateDirectories: true)
try Data(repeating: 1, count: 2_000_000).write(to: tmp.appendingPathComponent("big/inner/a.bin"))
try Data(repeating: 1, count: 10_000).write(to: tmp.appendingPathComponent("small.txt"))
defer { try? fm.removeItem(at: tmp) }

// Sizes and listing
let kids = Disk.children(of: tmp)
precondition(kids.map(\.name) == ["big", "small.txt"], "children sorted biggest first: \(kids.map(\.name))")
precondition(kids[0].isDir && !kids[1].isDir, "isDir flags")
precondition(kids[0].size >= 2_000_000, "folder size counts nested file")
precondition(Disk.size(tmp) == kids[0].size + kids[1].size, "total equals sum of children")
precondition(Disk.largeFiles(in: tmp, atLeast: 1_000_000).map(\.name) == ["a.bin"], "large files filter")
precondition(Disk.largeFiles(in: [tmp], atLeast: 1_000_000, olderThan: 30).isEmpty, "fresh files are not old")

// App cache discovery: finds Electron caches up to four levels deep, skips deeper ones, other folders and Hugging Face
let support = tmp.appendingPathComponent("support"), dot = tmp.appendingPathComponent("dot")
for d in ["ClickUp/Cache", "Cursor/WebStorage/4/CacheStorage", "Teams/Service Worker/CacheStorage", "A/B/C/D/Cache", "Notes/Data", "Foo/Cache/Cache"] {
    try fm.createDirectory(at: support.appendingPathComponent(d), withIntermediateDirectories: true)
    try Data(repeating: 1, count: 100).write(to: support.appendingPathComponent(d + "/x"))
}
for d in ["huggingface", "pip"] { try fm.createDirectory(at: dot.appendingPathComponent(d), withIntermediateDirectories: true) }
let caches = Disk.appCaches(support: support, containers: tmp.appendingPathComponent("none"), dotCache: dot).map(\.name).sorted()
precondition(caches == [".cache/pip", "ClickUp/Cache", "Cursor/WebStorage/4/CacheStorage", "Foo/Cache", "Teams/Service Worker/CacheStorage"], "app caches: \(caches)")

// Duplicate detection groups identical content only
let dupes = tmp.appendingPathComponent("dupes")
try fm.createDirectory(at: dupes, withIntermediateDirectories: true)
try Data(repeating: 7, count: 1_500_000).write(to: dupes.appendingPathComponent("one.bin"))
try Data(repeating: 7, count: 1_500_000).write(to: dupes.appendingPathComponent("two.bin"))
try Data(repeating: 8, count: 1_500_000).write(to: dupes.appendingPathComponent("other.bin"))
precondition(Disk.sha256(dupes.appendingPathComponent("one.bin")) == Disk.sha256(dupes.appendingPathComponent("two.bin")), "same hash")
precondition(Disk.sha256(dupes.appendingPathComponent("one.bin")) != Disk.sha256(dupes.appendingPathComponent("other.bin")), "different hash")
let g = ItemGroup(name: "x", items: [Item(url: dupes.appendingPathComponent("one.bin"), size: 1), Item(url: dupes.appendingPathComponent("two.bin"), size: 1)], keepFirst: true)
precondition(g.defaultSelection == [dupes.appendingPathComponent("two.bin")], "duplicates keep the first copy")
precondition(ItemGroup(name: "y", items: g.items, preselect: false).defaultSelection.isEmpty, "unticked group")

// Leftover matching for an installed app
let id = "com.macpaw.CleanMyMac5"
for n in [id, "\(id).plist", "S8EX82NJP6.\(id)", "S8EX82NJP6.\(id).CLI", "\(id).binarycookies", "CleanMyMac_5"] {
    precondition(Disk.isLeftover(n, bundleID: id, appName: "CleanMyMac_5"), "should match \(n)")
}
for n in ["com.macpaw.CleanMyMac50", "com.macpaw.CleanMyMac", "xcom.macpaw.CleanMyMac5", "CleanMyMac"] {
    precondition(!Disk.isLeftover(n, bundleID: id, appName: "CleanMyMac_5"), "should not match \(n)")
}

// Orphan detection for uninstalled apps
precondition(Disk.reverseDNS("S8EX82NJP6.com.macpaw.CleanMyMac5.CLI") == "com.macpaw.cleanmymac5.cli", "team prefix stripped")
precondition(Disk.reverseDNS("com.foo.Bar.plist") == "com.foo.bar", "extension stripped")
precondition(Disk.reverseDNS("Google") == nil && Disk.reverseDNS("com.foo") == nil, "not reverse DNS")
precondition(Disk.isOrphan("com.gone.app", installed: ["com.google.chrome"]), "uninstalled app is orphan")
precondition(!Disk.isOrphan("com.google.chrome.helper", installed: ["com.google.chrome"]), "helper of installed app")
precondition(!Disk.isOrphan("com.apple.safari", installed: []), "Apple items never orphans")

// Updater version logic and appcast parsing
precondition(Updater.isNewer("1.10", than: "1.9") && !Updater.isNewer("1.9", than: "1.10"), "numeric compare")
precondition(!Updater.isNewer("", than: "1.0"), "empty is never newer")
let feed = """
<rss xmlns:sparkle="http://www.andymatuschak.org/xml-namespaces/sparkle"><channel>
<item><enclosure url="a" sparkle:version="120" sparkle:shortVersionString="1.2.0"/></item>
<item><sparkle:version>130</sparkle:version><sparkle:shortVersionString>1.3.1</sparkle:shortVersionString></item>
</channel></rss>
"""
let newest = Updater.newest(inAppcast: Data(feed.utf8))
precondition(newest.short == "1.3.1" && newest.build == "130", "appcast newest: \(newest)")

// Agents refuse labels that could inject shell syntax
precondition(Agents.safeLabel("com.example.agent-1_x"), "plain label ok")
precondition(!Agents.safeLabel("x; rm -rf ~") && !Agents.safeLabel("a'b") && !Agents.safeLabel(""), "unsafe labels refused")

// System readings
let space = Disk.space()
precondition(space.free > 0 && space.total >= space.free, "disk space: \(space)")
let mem = Stats.memory()
precondition(mem.used > 0 && mem.used <= mem.total, "memory: \(mem)")
precondition(Guard.signer(of: "/bin/ls") == "Apple", "Apple binary signer: \(Guard.signer(of: "/bin/ls"))")
precondition(Guard.signer(of: "/nope") == "Missing", "missing program")
precondition(Guard.checks().count == 6, "six security checks")

// Activity log round-trip
let a = Activity(module: "Test", summary: "x", bytes: 5, count: 1)
let decoded = try JSONDecoder().decode([Activity].self, from: JSONEncoder().encode([a]))
precondition(decoded.first?.id == a.id && decoded.first?.bytes == 5, "activity codable")

precondition(tildePath(Disk.home.appendingPathComponent("Downloads")) == "~/Downloads", "tilde path")
print("all checks passed")
