import AppKit
import CoreGraphics

enum HostAppKind: String, CaseIterable, Equatable, Hashable {
    case antigravity = "antigravity"
    case dsh = "dsh"
    case trae = "trae"

    var displayName: String {
        switch self {
        case .antigravity: return "Antigravity"
        case .dsh: return "DeepSeek Harness"
        case .trae: return "TRAE"
        }
    }

    var candidateAppPaths: [String] {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        switch self {
        case .antigravity:
            return ["/Applications/Antigravity.app", "\(home)/Applications/Antigravity.app"]
        case .dsh:
            return ["/Applications/DeepSeek Harness.app", "\(home)/Applications/DeepSeek Harness.app"]
        case .trae:
            return [
                "/Applications/Trae CN.app",
                "\(home)/Applications/Trae CN.app",
                "/Applications/Trae.app",
                "\(home)/Applications/Trae.app",
            ]
        }
    }

    var portFileURLs: [URL] {
        let base = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support")
        switch self {
        case .antigravity:
            return [base.appendingPathComponent("Antigravity/DevToolsActivePort")]
        case .dsh:
            return [
                base.appendingPathComponent("@deepseek-ai/dsh-desktop/DevToolsActivePort"),
                base.appendingPathComponent("DeepSeek Harness/DevToolsActivePort"),
            ]
        case .trae:
            return [
                base.appendingPathComponent("Trae CN/DevToolsActivePort"),
                base.appendingPathComponent("Trae/DevToolsActivePort"),
            ]
        }
    }

    var isInstalled: Bool {
        candidateAppPaths.contains { FileManager.default.fileExists(atPath: $0) }
    }

    func matches(_ app: NSRunningApplication) -> Bool {
        let bid = (app.bundleIdentifier ?? "").lowercased()
        let name = (app.localizedName ?? "").lowercased()
        let path = (app.bundleURL?.path ?? "").lowercased()
        if bid == "io.local.prismpet" || bid == "io.local.prismpet.launcher" { return false }
        switch self {
        case .antigravity:
            return name.contains("antigravity") || bid.contains("antigravity") || path.hasSuffix("/antigravity.app")
        case .dsh:
            return bid == "com.deepseek.dsh" || name.contains("deepseek harness") || path.hasSuffix("/deepseek harness.app")
        case .trae:
            return bid == "cn.trae.app" || bid == "com.trae.app"
                || path.hasSuffix("/trae cn.app") || path.hasSuffix("/trae.app")
                || name == "trae cn" || name == "trae"
        }
    }
}

struct HostWindowState: Equatable {
    var frontmostHost: HostAppKind? = nil
    var isAntigravityFrontmost: Bool = false
    var isScreenAsleep: Bool = false
    var isScreenMirrored: Bool = false
}

/// 100% Event-Driven tracker for Antigravity's frontmost state, screen sleep, & HDMI/AirPlay mirroring.
/// Zero timers, zero polling, zero WindowServer IPC wakeups (0.0% idle CPU!), with 25ms coalescing
/// across `didDeactivate` / `didActivate` transitions to prevent transient focus-flip flicker.
final class WindowTracker {
    private(set) var state = HostWindowState()
    var onStateChange: ((HostWindowState) -> Void)?
    var onAntigravityLaunched: (() -> Void)?
    var onHostDidLaunchImmediately: ((HostAppKind, NSRunningApplication) -> Void)?

    private var observers: [NSObjectProtocol] = []
    private var coalesceWork: DispatchWorkItem?
    private var launchWork: DispatchWorkItem?

    func start() {
        let ws = NSWorkspace.shared.notificationCenter

        observers.append(ws.addObserver(forName: NSWorkspace.didActivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            self?.scheduleCoalescedRefresh()
        })
        observers.append(ws.addObserver(forName: NSWorkspace.didDeactivateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            self?.scheduleCoalescedRefresh()
        })
        observers.append(ws.addObserver(forName: NSWorkspace.didLaunchApplicationNotification, object: nil, queue: .main) { [weak self] note in
            if let app = note.userInfo?[NSWorkspace.applicationUserInfoKey] as? NSRunningApplication,
               app.activationPolicy == .regular,
               let kind = HostAppKind.allCases.first(where: { $0.matches(app) }) {
                self?.onHostDidLaunchImmediately?(kind, app)
                self?.launchWork?.cancel()
                let lw = DispatchWorkItem { [weak self] in
                    self?.onAntigravityLaunched?()
                    self?.refreshState()
                }
                self?.launchWork = lw
                DispatchQueue.main.asyncAfter(deadline: .now() + 2.5, execute: lw)
            }
        })
        observers.append(ws.addObserver(forName: NSWorkspace.didTerminateApplicationNotification, object: nil, queue: .main) { [weak self] _ in
            self?.scheduleCoalescedRefresh()
        })
        observers.append(ws.addObserver(forName: NSWorkspace.screensDidSleepNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.coalesceWork?.cancel()
            self.state.isScreenAsleep = true
            self.onStateChange?(self.state)
        })
        observers.append(ws.addObserver(forName: NSWorkspace.screensDidWakeNotification, object: nil, queue: .main) { [weak self] _ in
            guard let self else { return }
            self.coalesceWork?.cancel()
            self.state.isScreenAsleep = false
            self.refreshState()
        })

        let nc = NotificationCenter.default
        observers.append(nc.addObserver(forName: NSApplication.didChangeScreenParametersNotification, object: nil, queue: .main) { [weak self] _ in
            self?.scheduleCoalescedRefresh()
        })

        refreshState()
    }

    func stop() {
        coalesceWork?.cancel()
        coalesceWork = nil
        launchWork?.cancel()
        launchWork = nil
        let ws = NSWorkspace.shared.notificationCenter
        let nc = NotificationCenter.default
        for obs in observers {
            ws.removeObserver(obs)
            nc.removeObserver(obs)
        }
        observers.removeAll()
    }

    private func scheduleCoalescedRefresh() {
        coalesceWork?.cancel()
        let work = DispatchWorkItem { [weak self] in
            self?.refreshState()
        }
        coalesceWork = work
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.025, execute: work)
    }

    func refreshState() {
        coalesceWork?.cancel()
        coalesceWork = nil
        let front = NSWorkspace.shared.frontmostApplication
        let host = front.flatMap { app in HostAppKind.allCases.first { $0.matches(app) } }
        let mirrored = !state.isScreenAsleep && (CGDisplayIsInMirrorSet(CGMainDisplayID()) != 0)

        let newState = HostWindowState(
            frontmostHost: host,
            isAntigravityFrontmost: host != nil,
            isScreenAsleep: state.isScreenAsleep,
            isScreenMirrored: mirrored
        )

        if newState != state {
            state = newState
            onStateChange?(newState)
        }
    }

    private static func isAntigravityApp(_ app: NSRunningApplication) -> Bool {
        HostAppKind.allCases.contains { $0.matches(app) }
    }
}
