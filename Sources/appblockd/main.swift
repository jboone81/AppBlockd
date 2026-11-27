import Foundation
import Darwin

setvbuf(stdout, nil, _IOLBF, 0)

let dir = "/Library/Application Support/AppBlock"
let blockFile = dir + "/block.json"
let requestFile = dir + "/request.json"

struct Block: Codable {
    var apps: [String]
    var remaining: Double      // seconds of blocking left
    var lastSaved: Double      // wall-clock Unix time of last save
    var session: String?       // boot session ID at last save
    var lastMono: Double?      // monotonic clock reading at last save
}

// Requests from the app. Can only ADD apps or ADD time.
struct Request: Codable {
    var addApps: [String]?
    var addSeconds: Double?
}

// Monotonic clock: only moves forward, ignores date/time changes
func monoNow() -> Double {
    Double(clock_gettime_nsec_np(CLOCK_MONOTONIC)) / 1_000_000_000
}

// Unique ID for the current boot, changes every restart
func bootSession() -> String {
    var size = 0
    sysctlbyname("kern.bootsessionuuid", nil, &size, nil, 0)
    var buf = [CChar](repeating: 0, count: size)
    sysctlbyname("kern.bootsessionuuid", &buf, &size, nil, 0)
    return String(cString: buf)
}

func loadBlock() -> Block? {
    guard let data = FileManager.default.contents(atPath: blockFile) else { return nil }
    return try? JSONDecoder().decode(Block.self, from: data)
}

func saveBlock(_ b: Block) {
    var b = b
    b.lastSaved = Date().timeIntervalSince1970
    b.session = bootSession()
    b.lastMono = monoNow()
    if let data = try? JSONEncoder().encode(b) {
        try? data.write(to: URL(fileURLWithPath: blockFile), options: .atomic)
    }
}

// Reads and deletes request.json (if any)
func loadRequest() -> Request? {
    guard let data = FileManager.default.contents(atPath: requestFile) else { return nil }
    try? FileManager.default.removeItem(atPath: requestFile)
    return try? JSONDecoder().decode(Request.self, from: data)
}

func runningPIDs() -> [pid_t] {
    let n = proc_listallpids(nil, 0)
    var pids = [pid_t](repeating: 0, count: Int(n) * 2)
    let count = proc_listallpids(&pids, Int32(pids.count * MemoryLayout<pid_t>.size))
    return Array(pids.prefix(Int(count)))
}

func path(of pid: pid_t) -> String? {
    var buf = [CChar](repeating: 0, count: Int(MAXPATHLEN) * 4)
    return proc_pidpath(pid, &buf, UInt32(buf.count)) > 0 ? String(cString: buf) : nil
}

// The outermost .app bundle a process belongs to.
// e.g. ".../Discord.app/Contents/Frameworks/Discord Helper.app/Contents/MacOS/Discord Helper"
//   -> ".../Discord.app"
func outermostBundle(of exe: String) -> String? {
    guard let r = exe.range(of: ".app/") else { return nil }
    return String(exe[..<r.lowerBound]) + ".app"
}

// Bundle IDs (e.g. "com.hnc.Discord") read from each app's Info.plist, cached by path
var bundleIDCache: [String: String] = [:]
func bundleID(of bundlePath: String) -> String? {
    if let cached = bundleIDCache[bundlePath] { return cached }
    let plist = NSDictionary(contentsOfFile: bundlePath + "/Contents/Info.plist")
    guard let id = plist?["CFBundleIdentifier"] as? String else { return nil }
    bundleIDCache[bundlePath] = id
    return id
}

// Should this process be killed? Matches by bundle ID, so apps that relaunch
// themselves from another folder (like Discord) are still caught.
func isBlocked(_ exe: String, apps: [String], ids: Set<String>) -> Bool {
    if apps.contains(where: { exe.hasPrefix($0 + "/") }) { return true }
    guard let bundle = outermostBundle(of: exe), let id = bundleID(of: bundle) else { return false }
    return ids.contains(id)
}

var loggedIDs: Set<String> = []

let thisSession = bootSession()
var current: Block? = nil
var lastTick = monoNow()
var ticksSinceSave = 0

print("appblockd running")

while true {
    let now = monoNow()
    let elapsed = now - lastTick
    lastTick = now

    if var block = current {
        // Count down using the monotonic clock
        block.remaining -= elapsed
        current = block
    } else if var block = loadBlock() {
        // Picked up a block from disk: new block, daemon restart, or reboot
        let gap: Double
        if block.session == thisSession, let m = block.lastMono {
            gap = now - m                                        // same boot: trust monotonic clock
        } else {
            gap = Date().timeIntervalSince1970 - block.lastSaved // after reboot: credit time Mac was off
        }
        block.remaining -= max(0, gap)
        current = block
        print("Loaded block: \(Int(block.remaining))s remaining")
    }

    // Apply requests from the app. Only ever makes the block stricter.
    if let req = loadRequest(), var block = current {
        for app in req.addApps ?? [] where !block.apps.contains(app) {
            block.apps.append(app)
        }
        block.remaining += max(0, req.addSeconds ?? 0)
        current = block
        saveBlock(block)
        ticksSinceSave = 0
        print("Applied request: \(block.apps.count) apps, \(Int(block.remaining))s remaining")
    }

    if let block = current {
        if block.remaining <= 0 {
            try? FileManager.default.removeItem(atPath: blockFile)
            current = nil
            print("Block ended")
        } else {
            let ids = Set(block.apps.compactMap { bundleID(of: $0) })
            if ids != loggedIDs {
                print("Blocking bundle IDs: \(ids.sorted().joined(separator: ", "))")
                loggedIDs = ids
            }
            for pid in runningPIDs() {
                if let p = path(of: pid), isBlocked(p, apps: block.apps, ids: ids) {
                    kill(pid, SIGKILL)
                    print("Killed \(p)")
                }
            }
            // Save every 5s, or immediately if someone deleted the file
            ticksSinceSave += 1
            if ticksSinceSave >= 5 || !FileManager.default.fileExists(atPath: blockFile) {
                saveBlock(block)
                ticksSinceSave = 0
            }
        }
    }
    sleep(1)
}
