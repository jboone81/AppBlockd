import Darwin
import Foundation

setvbuf(stdout, nil, _IOLBF, 0)   // ← add this line

let blockFile = "/Library/Application Support/AppBlock/block.json"

struct Block: Codable {
    let apps: [String]  // e.g. "/System/Applications/Calculator.app"
    let endTime: Double  // Unix timestamp (seconds)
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

print("appblockd running")

while true {
    if let data = FileManager.default.contents(atPath: blockFile),
        let block = try? JSONDecoder().decode(Block.self, from: data)
    {
        if Date().timeIntervalSince1970 >= block.endTime {
            try? FileManager.default.removeItem(atPath: blockFile)
            print("Block ended")
        } else {
            for pid in runningPIDs() {
                if let p = path(of: pid),
                    block.apps.contains(where: { p.hasPrefix($0 + "/") })
                {
                    kill(pid, SIGKILL)
                    print("Killed \(p)")
                }
            }
        }
    }
    sleep(1)
}
