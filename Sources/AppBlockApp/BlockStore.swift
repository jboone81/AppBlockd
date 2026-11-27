import Foundation
import AppKit
import UniformTypeIdentifiers

let blockDir = "/Library/Application Support/AppBlock"
let blockPath = blockDir + "/block.json"
let requestPath = blockDir + "/request.json"

struct BlockFile: Codable {
    var apps: [String]
    var remaining: Double
    var lastSaved: Double
}

struct BlockRequest: Codable {
    var addApps: [String]?
    var addSeconds: Double?
}

final class BlockStore: ObservableObject {
    // Current block (read from block.json)
    @Published var isActive = false
    @Published var activeApps: [String] = []
    @Published var secondsLeft: Double = 0

    // Settings for the next block (saved between launches)
    @Published var draftApps: [String] {
        didSet { UserDefaults.standard.set(draftApps, forKey: "blocklist") }
    }
    @Published var durationMinutes: Double {
        didSet { UserDefaults.standard.set(durationMinutes, forKey: "duration") }
    }

    @Published var errorMessage: String?

    init() {
        draftApps = UserDefaults.standard.stringArray(forKey: "blocklist") ?? []
        let saved = UserDefaults.standard.double(forKey: "duration")
        durationMinutes = saved > 0 ? saved : 60
        refresh()
    }

    func refresh() {
        guard let data = FileManager.default.contents(atPath: blockPath),
              let file = try? JSONDecoder().decode(BlockFile.self, from: data) else {
            isActive = false
            activeApps = []
            secondsLeft = 0
            return
        }
        let sinceSave = max(0, Date().timeIntervalSince1970 - file.lastSaved)
        secondsLeft = max(0, file.remaining - sinceSave)
        activeApps = file.apps
        isActive = true
    }

    func startBlock() {
        guard !draftApps.isEmpty else { return }
        let file = BlockFile(apps: draftApps,
                             remaining: durationMinutes * 60,
                             lastSaved: Date().timeIntervalSince1970)
        if writeAsRoot(file, to: blockPath) { refresh() }
    }

    func addApps(_ apps: [String]) {
        let new = apps.filter { !activeApps.contains($0) }
        guard !new.isEmpty else { return }
        _ = writeAsRoot(BlockRequest(addApps: new, addSeconds: nil), to: requestPath)
    }

    func extend(minutes: Double) {
        _ = writeAsRoot(BlockRequest(addApps: nil, addSeconds: minutes * 60), to: requestPath)
    }

    // Writes JSON to a root-owned file, using the macOS admin password prompt
    private func writeAsRoot<T: Encodable>(_ value: T, to dest: String) -> Bool {
        guard let data = try? JSONEncoder().encode(value) else { return false }
        let tmp = NSTemporaryDirectory() + "appblock-\(UUID().uuidString).json"
        guard (try? data.write(to: URL(fileURLWithPath: tmp))) != nil else { return false }
        defer { try? FileManager.default.removeItem(atPath: tmp) }

        let shell = "mkdir -p '\(blockDir)' && cp '\(tmp)' '\(dest)' && chmod 644 '\(dest)'"
        let script = "do shell script \"\(shell)\" with administrator privileges"
        var error: NSDictionary?
        NSAppleScript(source: script)?.executeAndReturnError(&error)

        if let error = error {
            let code = error[NSAppleScript.errorNumber] as? Int ?? 0
            if code != -128 {   // -128 = user clicked Cancel
                errorMessage = error[NSAppleScript.errorMessage] as? String ?? "Unknown error"
            }
            return false
        }
        return true
    }
}

// MARK: - Helpers

func pickApps() -> [String] {
    let panel = NSOpenPanel()
    panel.allowedContentTypes = [.application]
    panel.allowsMultipleSelection = true
    panel.directoryURL = URL(fileURLWithPath: "/Applications")
    panel.prompt = "Add"
    return panel.runModal() == .OK ? panel.urls.map { $0.path } : []
}

func appName(_ path: String) -> String {
    URL(fileURLWithPath: path).deletingPathExtension().lastPathComponent
}

func formatDuration(_ minutes: Double) -> String {
    let total = Int(minutes), h = total / 60, m = total % 60
    var parts: [String] = []
    if h > 0 { parts.append("\(h) hour" + (h == 1 ? "" : "s")) }
    if m > 0 { parts.append("\(m) minute" + (m == 1 ? "" : "s")) }
    return parts.isEmpty ? "0 minutes" : parts.joined(separator: " ")
}

func formatCountdown(_ seconds: Double) -> String {
    let t = Int(seconds.rounded(.up))
    return String(format: "%02d:%02d:%02d", t / 3600, (t % 3600) / 60, t % 60)
}

func blockingSummary(_ apps: [String], prefix: String) -> String {
    guard !apps.isEmpty else { return "No apps in blocklist" }
    let names = apps.prefix(2).map(appName)
    let others = apps.count - names.count
    var text = "\(prefix) " + names.joined(separator: ", ")
    if others > 0 { text += " and \(others) other" + (others == 1 ? "" : "s") }
    return text
}
