import SwiftUI
import AppKit

// MARK: - Main window

struct ContentView: View {
    @StateObject private var store = BlockStore()
    @State private var showBlocklist = false
    @State private var confirmStart = false
    private let tick = Timer.publish(every: 1, on: .main, in: .common).autoconnect()

    var body: some View {
        VStack(spacing: 0) {
            VStack(spacing: 14) {
                StopSign(size: 72)
                    .padding(.top, 20)
                if store.isActive {
                    activeBody
                } else if store.helperStatus != .installed {
                    helperBody
                } else {
                    setupBody
                }
            }
            .padding(.horizontal, 24)
            .padding(.bottom, 18)
            .frame(maxWidth: .infinity)

            Divider()

            // Bottom bar
            HStack {
                Text(store.isActive
                     ? blockingSummary(store.activeApps, prefix: "Blocking")
                     : blockingSummary(store.draftApps, prefix: "Blocklist:"))
                    .font(.callout)
                    .lineLimit(1)
                Spacer()
                Button(store.isActive ? "View Blocklist" : "Edit Blocklist") {
                    showBlocklist = true
                }
                .controlSize(.small)
            }
            .padding(.horizontal, 14)
            .padding(.vertical, 8)
        }
        .frame(width: 430)
        .onReceive(tick) { _ in store.refresh() }
        .sheet(isPresented: $showBlocklist) { BlocklistView(store: store) }
        .alert("Start block?", isPresented: $confirmStart) {
            Button("Cancel", role: .cancel) {}
            Button("Start Block", role: .destructive) { store.startBlock() }
        } message: {
            Text("These apps will be blocked for \(formatDuration(store.durationMinutes)). You won't be able to stop the block early.")
        }
        .alert("Something went wrong",
               isPresented: Binding(get: { store.errorMessage != nil },
                                    set: { if !$0 { store.errorMessage = nil } })) {
            Button("OK") {}
        } message: {
            Text(store.errorMessage ?? "")
        }
    }

    // While a block is running
    private var activeBody: some View {
        VStack(spacing: 14) {
            Text(formatCountdown(store.secondsLeft))
                .font(.system(size: 48, weight: .regular, design: .rounded))
                .monospacedDigit()
            HStack(spacing: 10) {
                Button("Add to Blocklist") { store.addApps(pickApps()) }
                Menu("Extend Block Timer") {
                    ForEach([15, 30, 60, 120], id: \.self) { m in
                        Button(formatDuration(Double(m))) { store.extend(minutes: Double(m)) }
                    }
                }
                .fixedSize()
            }
            .controlSize(.small)
        }
    }

    // First launch (or app update): install the background helper
    private var helperBody: some View {
        VStack(spacing: 10) {
            Text(store.helperStatus == .outdated ? "Update the AppBlock helper" : "Install the AppBlock helper")
                .font(.title3)
            Text("The helper runs in the background and enforces blocks, even if you quit AppBlock or restart your Mac. You'll be asked for your admin password.")
                .font(.callout)
                .foregroundColor(.secondary)
                .multilineTextAlignment(.center)
                .fixedSize(horizontal: false, vertical: true)
            Button(store.helperStatus == .outdated ? "Update Helper" : "Install Helper") {
                store.installHelper()
            }
            .keyboardShortcut(.defaultAction)
        }
    }

    // No block running: pick a duration and start
    private var setupBody: some View {
        VStack(spacing: 10) {
            Slider(value: $store.durationMinutes, in: 15...1440, step: 15)
            Text(formatDuration(store.durationMinutes))
                .font(.title3)
            Button("Start Block") { confirmStart = true }
                .keyboardShortcut(.defaultAction)
                .disabled(store.draftApps.isEmpty)
        }
    }
}

// MARK: - Blocklist sheet

struct BlocklistView: View {
    @ObservedObject var store: BlockStore
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        let apps = store.isActive ? store.activeApps : store.draftApps
        VStack(alignment: .leading, spacing: 12) {
            Text(store.isActive ? "Blocked Apps" : "Edit Blocklist")
                .font(.headline)

            List {
                ForEach(apps, id: \.self) { path in
                    HStack {
                        Image(nsImage: NSWorkspace.shared.icon(forFile: path))
                            .resizable()
                            .frame(width: 20, height: 20)
                        Text(appName(path))
                        Spacer()
                        if !store.isActive {
                            Button {
                                store.draftApps.removeAll { $0 == path }
                            } label: {
                                Image(systemName: "minus.circle.fill")
                                    .foregroundColor(.secondary)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
            }
            .frame(minHeight: 200)

            HStack {
                if store.isActive {
                    Text("Apps can't be removed while a block is running.")
                        .font(.caption)
                        .foregroundColor(.secondary)
                } else {
                    Button("Add Apps…") {
                        for p in pickApps() where !store.draftApps.contains(p) {
                            store.draftApps.append(p)
                        }
                    }
                }
                Spacer()
                Button("Done") { dismiss() }
                    .keyboardShortcut(.defaultAction)
            }
        }
        .padding(16)
        .frame(width: 360)
    }
}

// MARK: - Stop sign

struct Octagon: Shape {
    func path(in rect: CGRect) -> Path {
        let c = CGPoint(x: rect.midX, y: rect.midY)
        let r = min(rect.width, rect.height) / 2
        var p = Path()
        for i in 0..<8 {
            let angle = (Double(i) * 45 + 22.5) * .pi / 180   // flat top and bottom
            let pt = CGPoint(x: c.x + r * cos(angle), y: c.y + r * sin(angle))
            if i == 0 { p.move(to: pt) } else { p.addLine(to: pt) }
        }
        p.closeSubpath()
        return p
    }
}

struct StopSign: View {
    var size: CGFloat = 72

    var body: some View {
        ZStack {
            Octagon().fill(Color.white)
            Octagon()
                .fill(Color(red: 0.80, green: 0.07, blue: 0.10))
                .padding(size * 0.05)
            Text("STOP")
                .font(.system(size: size * 0.26, weight: .heavy))
                .foregroundColor(.white)
        }
        .frame(width: size, height: size)
        .shadow(color: .black.opacity(0.3), radius: 2, y: 1)
    }
}
