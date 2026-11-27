import Foundation
import Darwin

setvbuf(stdout, nil, _IOLBF, 0)

let blockFile = "/Library/Application Support/AppBlock/block.json"

struct Block: Codable {
    let apps: [String]
    var remaining: Double      // seconds of blocking left
    var lastSaved: Double      // wall-clock Unix time of last save
    var session: String?       // boot session ID at last save
    var lastMono: Double?      // monotonic clock reading at last save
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

    if let block = current {
        if block.remaining <= 0 {
            try? FileManager.default.removeItem(atPath: blockFile)
            current = nil
            print("Block ended")
        } else {
            for pid in runningPIDs() {
                if let p = path(of: pid),
                   block.apps.contains(where: { p.hasPrefix($0 + "/") }) {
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