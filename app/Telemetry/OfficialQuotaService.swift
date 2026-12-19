import Foundation

/// Official Gemini Quota Snapshot parsed strictly from Antigravity's documented `agy usage --json` CLI.
struct OfficialGeminiQuota: Equatable, Codable {
    var fiveHourRemainingPct: Int
    var fiveHourResetISO: String?
    var weeklyRemainingPct: Int?
    var weeklyResetISO: String?
    var fetchedAt: Date

    func fiveHourResetCountdown(now: Date = Date()) -> String? {
        Self.formatResetCountdown(isoString: fiveHourResetISO, now: now)
    }

    func weeklyResetCountdown(now: Date = Date()) -> String? {
        Self.formatResetCountdown(isoString: weeklyResetISO, now: now)
    }

    func hasExpiredResetWindow(now: Date = Date()) -> Bool {
        if let raw5 = fiveHourResetISO, let d5 = TranscriptMetricsService.parseISO8601Date(raw5), d5 <= now {
            return true
        }
        if let rawW = weeklyResetISO, let dW = TranscriptMetricsService.parseISO8601Date(rawW), dW <= now {
            return true
        }
        return false
    }

    static func formatResetCountdown(isoString: String?, now: Date = Date()) -> String? {
        guard let raw = isoString, !raw.isEmpty,
              let target = TranscriptMetricsService.parseISO8601Date(raw) else { return nil }

        let diff = Int(target.timeIntervalSince(now))
        if diff <= 0 { return "即将回满" }
        let days = diff / 86400
        let hours = (diff % 86400) / 3600
        let mins = max(1, (diff % 3600) / 60)

        if days > 0 {
            return hours > 0 ? "\(days)天\(hours)小时后回满" : "\(days)天后回满"
        } else if hours > 0 {
            return "\(hours)小时\(mins)分后回满"
        } else {
            return "\(mins)分钟后回满"
        }
    }
}

/// Zero-Polling Official Gemini Quota Reader:
/// - Invokes documented `agy usage --json` asynchronously on a background utility queue
///   ONLY on app launch, host reconnect/focus when missing or expired, `SessionStart`/`Stop` hooks
///   (throttled to at most once every 60s), or manual user `[刷新]`.
/// - Persists the latest valid snapshot to `~/.gemini/config/prism-pet-quota-cache.json` so cold startups
///   immediately show live countdowns from the preserved `reset_time` ISO while the background fetch completes.
final class OfficialQuotaService {
    private static let cacheURL: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/config/prism-pet-quota-cache.json")
    }()

    private let lock = NSLock()
    private let workQueue = DispatchQueue(label: "io.local.prismpet.quota", qos: .utility)
    private let cooldownSec: TimeInterval = 60.0
    private let failureBackoffSec: TimeInterval = 12.0
    private var lastSuccessAt: Date = .distantPast
    private var lastFailureAt: Date = .distantPast
    private var isFetching: Bool = false
    private var _latestQuota: OfficialGeminiQuota? = nil

    var latestQuota: OfficialGeminiQuota? {
        lock.lock()
        defer { lock.unlock() }
        return _latestQuota
    }

    var shouldRefreshOnFocus: Bool {
        lock.lock()
        defer { lock.unlock() }
        guard let q = _latestQuota else { return true }
        return q.hasExpiredResetWindow()
    }

    init() {
        if let data = try? Data(contentsOf: Self.cacheURL),
           let cached = try? JSONDecoder().decode(OfficialGeminiQuota.self, from: data),
           !cached.hasExpiredResetWindow() {
            self._latestQuota = cached
        }
    }

    private static let candidatePaths: [String] = {
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        return [
            "\(home)/.local/bin/agy",
            "/opt/homebrew/bin/agy",
            "/usr/local/bin/agy",
            "/Applications/Antigravity.app/Contents/Resources/app/bin/agy",
            "\(home)/Applications/Antigravity.app/Contents/Resources/app/bin/agy",
        ]
    }()

    private static func resolveAgyBinary() -> URL? {
        for p in candidatePaths where FileManager.default.isExecutableFile(atPath: p) {
            return URL(fileURLWithPath: p)
        }
        return nil
    }

    func refreshIfNeeded(force: Bool = false, onUpdated: @escaping (OfficialGeminiQuota) -> Void) {
        workQueue.async { [weak self] in
            guard let self else { return }
            let now = Date()

            self.lock.lock()
            if self.isFetching {
                self.lock.unlock()
                return
            }
            let expiredWindow = self._latestQuota?.hasExpiredResetWindow(now: now) ?? false
            if !force && !expiredWindow && now.timeIntervalSince(self.lastSuccessAt) < self.cooldownSec {
                self.lock.unlock()
                return
            }
            if !force && now.timeIntervalSince(self.lastFailureAt) < self.failureBackoffSec {
                self.lock.unlock()
                return
            }
            self.isFetching = true
            self.lock.unlock()

            defer {
                self.lock.lock()
                self.isFetching = false
                self.lock.unlock()
            }

            guard let binURL = Self.resolveAgyBinary(),
                  let parsed = Self.runAgyUsageJSON(binaryURL: binURL) else {
                self.lock.lock()
                self.lastFailureAt = Date()
                self.lock.unlock()
                return
            }

            self.lock.lock()
            self._latestQuota = parsed
            self.lastSuccessAt = Date()
            self.lock.unlock()

            Self.persistCache(parsed)
            DispatchQueue.main.async {
                onUpdated(parsed)
            }
        }
    }

    private static func persistCache(_ quota: OfficialGeminiQuota) {
        let url = Self.cacheURL
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(quota) {
            try? data.write(to: url, options: .atomic)
        }
    }

    static func runAgyUsageJSON(binaryURL: URL) -> OfficialGeminiQuota? {
        let proc = Process()
        proc.executableURL = binaryURL
        proc.arguments = ["usage", "--json"]

        var env = ProcessInfo.processInfo.environment
        let home = FileManager.default.homeDirectoryForCurrentUser.path
        let extraPath = "\(home)/.local/bin:/opt/homebrew/bin:/usr/local/bin:/usr/bin:/bin"
        env["PATH"] = extraPath + ":" + (env["PATH"] ?? "")
        proc.environment = env

        let outPipe = Pipe()
        proc.standardOutput = outPipe
        proc.standardError = FileHandle.nullDevice

        let exitSem = DispatchSemaphore(value: 0)
        proc.terminationHandler = { _ in
            exitSem.signal()
        }

        do {
            try proc.run()
        } catch {
            proc.terminationHandler = nil
            return nil
        }

        // Drain stdout concurrently to prevent 64KB OS pipe buffer deadlocks and zero-sleep wait.
        // Note: `agy usage --json` is a ~278MB binary + remote RPC (~6.4s cold wall-clock), so allow 15s headroom!
        var outData = Data()
        let readGroup = DispatchGroup()
        readGroup.enter()
        DispatchQueue.global(qos: .utility).async {
            outData = outPipe.fileHandleForReading.readDataToEndOfFile()
            readGroup.leave()
        }

        if exitSem.wait(timeout: .now() + 15.0) == .timedOut {
            proc.terminationHandler = nil
            if proc.isRunning {
                proc.terminate()
            }
            _ = readGroup.wait(timeout: .now() + 0.5)
            return nil
        }

        readGroup.wait()
        proc.terminationHandler = nil
        guard proc.terminationStatus == 0 else { return nil }

        return parseUsageJSONData(outData)
    }

    static func parseUsageJSONData(_ data: Data) -> OfficialGeminiQuota? {
        guard !data.isEmpty,
              let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return nil
        }

        // Primary path: structured `command.data.groups` for "Gemini Models"
        if let cmd = root["command"] as? [String: Any],
           let cmdData = cmd["data"] as? [String: Any],
           let groups = cmdData["groups"] as? [[String: Any]] {
            for g in groups {
                let gName = ((g["name"] as? String) ?? "").lowercased()
                guard gName.contains("gemini") else { continue }
                guard let buckets = g["buckets"] as? [[String: Any]] else { continue }

                var fivePct: Int? = nil
                var fiveReset: String? = nil
                var weekPct: Int? = nil
                var weekReset: String? = nil

                for b in buckets {
                    let bid = ((b["id"] as? String) ?? "").lowercased()
                    let win = ((b["window"] as? String) ?? "").lowercased()
                    let frac = (b["remaining_fraction"] as? NSNumber)?.doubleValue
                    let reset = b["reset_time"] as? String

                    if bid.contains("5h") || win == "5h" {
                        if let f = frac {
                            fivePct = max(0, min(100, Int(round(f * 100.0))))
                        }
                        if let r = reset, !r.isEmpty { fiveReset = r }
                    } else if bid.contains("weekly") || win == "weekly" {
                        if let f = frac {
                            weekPct = max(0, min(100, Int(round(f * 100.0))))
                        }
                        if let r = reset, !r.isEmpty { weekReset = r }
                    }
                }

                if let fp = fivePct ?? weekPct {
                    return OfficialGeminiQuota(
                        fiveHourRemainingPct: fp,
                        fiveHourResetISO: fiveReset,
                        weeklyRemainingPct: weekPct,
                        weeklyResetISO: weekReset,
                        fetchedAt: Date()
                    )
                }
            }
        }

        // Fallback path: TSV `response` lines ("Gemini Models\tFive Hour Limit Remaining\t91%\t...")
        if let resp = root["response"] as? String {
            var fivePct: Int? = nil
            var fiveReset: String? = nil
            var weekPct: Int? = nil
            var weekReset: String? = nil

            for line in resp.split(whereSeparator: \.isNewline) {
                let cols = line.split(separator: "\t", omittingEmptySubsequences: false).map(String.init)
                guard cols.count >= 3, cols[0].lowercased().contains("gemini") else { continue }
                let label = cols[1].lowercased()
                let numStr = cols[2].replacingOccurrences(of: "%", with: "").trimmingCharacters(in: .whitespaces)
                guard let pct = Int(numStr) else { continue }
                let reset = cols.count >= 4 && !cols[3].isEmpty ? cols[3] : nil
                if label.contains("five hour") || label.contains("5") {
                    fivePct = max(0, min(100, pct))
                    fiveReset = reset
                } else if label.contains("weekly") {
                    weekPct = max(0, min(100, pct))
                    weekReset = reset
                }
            }
            if let fp = fivePct ?? weekPct {
                return OfficialGeminiQuota(
                    fiveHourRemainingPct: fp,
                    fiveHourResetISO: fiveReset,
                    weeklyRemainingPct: weekPct,
                    weeklyResetISO: weekReset,
                    fetchedAt: Date()
                )
            }
        }

        return nil
    }
}
