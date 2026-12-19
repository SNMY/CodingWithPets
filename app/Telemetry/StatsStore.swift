import Foundation

/// Zero-Polling, Piggyback-Flushed 5-Dimension Companion & Productivity Ledger (`~/.gemini/config/prism-pet-stats.json`).
/// Tracks:
///   - `keystrokes`: physical key presses in Antigravity composer (0 text read!)
///   - `typedChars`: net printable character strokes
///   - `inputTokens` / `cacheTokens` / `outputTokens` / `turns`: deduplicated official LLM turn metrics
///   - `activeSeconds`: 5-minute sliding active coding heartbeat (0 background stopwatch timers!)
/// Dimensions: Hourly (last 72h), Daily (up to 10 years, <28KB/yr), Weekly, Monthly, Yearly!
struct StatsBucket: Codable, Equatable {
    var keystrokes: Int = 0
    var typedChars: Int = 0
    var inputTokens: Int = 0
    var cacheTokens: Int = 0
    var outputTokens: Int = 0
    var activeSeconds: Int = 0
    var turns: Int = 0

    var billableTokens: Int { inputTokens + outputTokens }
    var totalContextTokens: Int { inputTokens + cacheTokens + outputTokens }

    mutating func add(_ other: StatsBucket) {
        keystrokes += other.keystrokes
        typedChars += other.typedChars
        inputTokens += other.inputTokens
        cacheTokens += other.cacheTokens
        outputTokens += other.outputTokens
        activeSeconds += other.activeSeconds
        turns += other.turns
    }
}

final class StatsStore {
    private struct LedgerFile: Codable {
        static let currentSchemaVersion = 2
        static let prismPetReleaseBaselineDay = "2026-12-08"

        var schemaVersion: Int = currentSchemaVersion
        var installedDay: String = ""
        var hourly: [String: StatsBucket] = [:] // "yyyy-MM-dd-HH"
        var daily: [String: StatsBucket] = [:]  // "yyyy-MM-dd"
        var lastCountedStepKey: String = ""
        var lastStepByConv: [String: String] = [:]
        var historicalSeeded: Bool = true

        init() {}

        init(from decoder: Decoder) throws {
            let c = try decoder.container(keyedBy: CodingKeys.self)
            schemaVersion = (try? c.decode(Int.self, forKey: .schemaVersion)) ?? 1
            installedDay = (try? c.decode(String.self, forKey: .installedDay)) ?? ""
            hourly = (try? c.decode([String: StatsBucket].self, forKey: .hourly)) ?? [:]
            daily = (try? c.decode([String: StatsBucket].self, forKey: .daily)) ?? [:]
            lastCountedStepKey = (try? c.decode(String.self, forKey: .lastCountedStepKey)) ?? ""
            lastStepByConv = (try? c.decode([String: String].self, forKey: .lastStepByConv)) ?? [:]
            historicalSeeded = (try? c.decode(Bool.self, forKey: .historicalSeeded)) ?? true
            if !lastCountedStepKey.isEmpty, let cid = lastCountedStepKey.split(separator: "#").first {
                let k = String(cid)
                if lastStepByConv[k] == nil {
                    lastStepByConv[k] = lastCountedStepKey
                }
            }
        }
    }

    private static let defaultStoreURL: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/config/prism-pet-stats.json")
    }()

    private static let heartbeatWindowSec: TimeInterval = 300.0 // 5-min active coding focus window

    private let storeURL: URL
    private let lock = NSLock()
    private var ledger: LedgerFile
    private var lastActivityAt: Date? = nil
    private var lastUITurnAt: Date? = nil
    private var pendingUITurnCredit: Int = 0
    private var lastSavedAt: Date = .distantPast
    private var isDirty: Bool = false
    private var revision: UInt64 = 1
    private var cachedSummaryKey: String = ""
    private var cachedSummaryDict: [String: Any]? = nil
    private let cal = Calendar.current

    init(customStoreURL: URL? = nil, seedHistory: Bool = false) {
        let resolvedURL = customStoreURL ?? Self.defaultStoreURL
        self.storeURL = resolvedURL
        var loadedFromDisk = false
        if let data = try? Data(contentsOf: resolvedURL),
           let loaded = try? JSONDecoder().decode(LedgerFile.self, from: data) {
            self.ledger = loaded
            loadedFromDisk = true
        } else {
            self.ledger = LedgerFile()
        }
        _ = seedHistory // Historical brain/ backfilling is permanently disabled so companion days start strictly at install!
        let today = dayKey(for: Date())
        let didMigrate = migrateLegacySeededLedgerIfNeeded(todayKey: today)
        if didMigrate && loadedFromDisk {
            Self.writeLedgerSync(self.ledger, to: resolvedURL)
        }
    }

    /// Cleans pre-install days that legacy v1 `seedHistoricalTranscriptsOnce()` backfilled from `~/.gemini/antigravity/brain/`.
    /// Preserves every day with real `keystrokes > 0` and any day on/after the earliest real typed day (and >= release baseline).
    private func migrateLegacySeededLedgerIfNeeded(todayKey: String) -> Bool {
        var changed = false
        if ledger.schemaVersion < LedgerFile.currentSchemaVersion {
            let earliestTypedDay = ledger.daily
                .filter { $0.value.keystrokes > 0 }
                .keys
                .min()
            let cutoffDay: String
            if let earliest = earliestTypedDay {
                cutoffDay = max(earliest, LedgerFile.prismPetReleaseBaselineDay)
            } else {
                cutoffDay = LedgerFile.prismPetReleaseBaselineDay
            }

            var removedDays: Set<String> = []
            for (dKey, b) in ledger.daily {
                let isLikelyBackfilled = (b.keystrokes == 0 && b.activeSeconds > 0 && dKey < cutoffDay)
                if isLikelyBackfilled {
                    removedDays.insert(dKey)
                }
            }
            for dk in removedDays {
                ledger.daily.removeValue(forKey: dk)
            }
            if !removedDays.isEmpty {
                for hk in ledger.hourly.keys where removedDays.contains(String(hk.prefix(10))) {
                    ledger.hourly.removeValue(forKey: hk)
                }
            }
            ledger.schemaVersion = LedgerFile.currentSchemaVersion
            ledger.historicalSeeded = true
            changed = true
        }
        if ledger.installedDay.isEmpty {
            ledger.installedDay = ledger.daily.keys.min() ?? todayKey
            changed = true
        }
        if changed {
            revision &+= 1
        }
        return changed
    }

    // MARK: - Event-Driven Recording (Zero Polling!)

    func recordUITurn(enabled: Bool) {
        guard enabled else { return }
        lock.lock()
        let now = Date()
        if let prev = lastUITurnAt, now.timeIntervalSince(prev) < 0.5 {
            lock.unlock()
            return
        }
        lastUITurnAt = now
        pendingUITurnCredit = min(5, pendingUITurnCredit + 1)

        let activeAdd = consumeHeartbeatSeconds(now: now)
        let hKey = hourKey(for: now)
        let dKey = dayKey(for: now)

        ledger.hourly[hKey, default: StatsBucket()].turns += 1
        ledger.hourly[hKey, default: StatsBucket()].activeSeconds += activeAdd

        ledger.daily[dKey, default: StatsBucket()].turns += 1
        ledger.daily[dKey, default: StatsBucket()].activeSeconds += activeAdd

        isDirty = true
        revision &+= 1
        let shouldFlush = now.timeIntervalSince(lastSavedAt) >= 45.0
        if shouldFlush {
            pruneOldHourly(now: now)
            isDirty = false
            lastSavedAt = now
        }
        let snapshotToSave: LedgerFile? = shouldFlush ? ledger : nil
        lock.unlock()
        if let snap = snapshotToSave {
            Self.writeLedgerAsync(snap, to: storeURL)
        }
    }

    func recordTypingBatch(keystrokes: Int, typedChars: Int, enabled: Bool) {
        guard enabled, (keystrokes > 0 || typedChars > 0) else { return }
        lock.lock()
        let now = Date()
        let activeAdd = consumeHeartbeatSeconds(now: now)
        let hKey = hourKey(for: now)
        let dKey = dayKey(for: now)

        ledger.hourly[hKey, default: StatsBucket()].keystrokes += max(0, keystrokes)
        ledger.hourly[hKey, default: StatsBucket()].typedChars += max(0, typedChars)
        ledger.hourly[hKey, default: StatsBucket()].activeSeconds += activeAdd

        ledger.daily[dKey, default: StatsBucket()].keystrokes += max(0, keystrokes)
        ledger.daily[dKey, default: StatsBucket()].typedChars += max(0, typedChars)
        ledger.daily[dKey, default: StatsBucket()].activeSeconds += activeAdd

        isDirty = true
        revision &+= 1
        let shouldFlush = now.timeIntervalSince(lastSavedAt) >= 45.0
        if shouldFlush {
            pruneOldHourly(now: now)
        }
        let snapshotToSave: LedgerFile? = shouldFlush ? ledger : nil
        if shouldFlush {
            isDirty = false
            lastSavedAt = now
        }
        lock.unlock()
        if let snap = snapshotToSave {
            Self.writeLedgerAsync(snap, to: storeURL)
        }
    }

    func recordHookActivity(stepKey: String?, inputTokens: Int, cacheTokens: Int, outputTokens: Int, enabled: Bool) {
        guard enabled else { return }
        lock.lock()
        let now = Date()
        let activeAdd = consumeHeartbeatSeconds(now: now)
        let hKey = hourKey(for: now)
        let dKey = dayKey(for: now)

        if activeAdd > 0 {
            ledger.hourly[hKey, default: StatsBucket()].activeSeconds += activeAdd
            ledger.daily[dKey, default: StatsBucket()].activeSeconds += activeAdd
            isDirty = true
            revision &+= 1
        }

        if let sk = stepKey, !sk.isEmpty, (inputTokens > 0 || outputTokens > 0) {
            let convKey = String(sk.split(separator: "#").first ?? Substring(sk))
            let prevForConv = ledger.lastStepByConv[convKey]
            let isDuplicate = (prevForConv == sk) || (prevForConv == nil && sk == ledger.lastCountedStepKey)
            if !isDuplicate {
                ledger.lastCountedStepKey = sk
                ledger.lastStepByConv[convKey] = sk
                if ledger.lastStepByConv.count > 96, let arbitraryKey = ledger.lastStepByConv.keys.first(where: { $0 != convKey }) {
                    ledger.lastStepByConv.removeValue(forKey: arbitraryKey)
                }
                ledger.hourly[hKey, default: StatsBucket()].inputTokens += inputTokens
                ledger.hourly[hKey, default: StatsBucket()].cacheTokens += cacheTokens
                ledger.hourly[hKey, default: StatsBucket()].outputTokens += outputTokens

                ledger.daily[dKey, default: StatsBucket()].inputTokens += inputTokens
                ledger.daily[dKey, default: StatsBucket()].cacheTokens += cacheTokens
                ledger.daily[dKey, default: StatsBucket()].outputTokens += outputTokens

                let consumeUI = (pendingUITurnCredit > 0)
                    && (lastUITurnAt.map { now.timeIntervalSince($0) <= 30.0 } ?? false)
                if consumeUI {
                    pendingUITurnCredit -= 1
                } else {
                    ledger.hourly[hKey, default: StatsBucket()].turns += 1
                    ledger.daily[dKey, default: StatsBucket()].turns += 1
                }
                isDirty = true
                revision &+= 1
            }
        }

        let shouldFlush = isDirty && now.timeIntervalSince(lastSavedAt) >= 45.0
        if shouldFlush {
            pruneOldHourly(now: now)
            isDirty = false
            lastSavedAt = now
        }
        let snapshotToSave: LedgerFile? = shouldFlush ? ledger : nil
        lock.unlock()
        if let snap = snapshotToSave {
            Self.writeLedgerAsync(snap, to: storeURL)
        }
    }

    private func consumeHeartbeatSeconds(now: Date) -> Int {
        defer { lastActivityAt = now }
        guard let prev = lastActivityAt else { return 12 } // initial focus activation credit
        let gap = now.timeIntervalSince(prev)
        if gap > 0 && gap <= Self.heartbeatWindowSec {
            return Int(round(gap))
        }
        return 10
    }

    func saveNow() {
        lock.lock()
        let snap = ledger
        isDirty = false
        lastSavedAt = Date()
        lock.unlock()
        Self.writeLedgerSync(snap, to: storeURL)
    }

    private static func writeLedgerSync(_ snap: LedgerFile, to url: URL) {
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        if let data = try? JSONEncoder().encode(snap) {
            try? data.write(to: url, options: .atomic)
        }
    }

    private static func writeLedgerAsync(_ snap: LedgerFile, to url: URL) {
        DispatchQueue.global(qos: .utility).async {
            writeLedgerSync(snap, to: url)
        }
    }

    private func pruneOldHourly(now: Date) {
        let cutoff = now.addingTimeInterval(-72 * 3600)
        let minKey = hourKey(for: cutoff)
        for k in ledger.hourly.keys where k < minKey {
            ledger.hourly.removeValue(forKey: k)
        }
    }

    // MARK: - 5-Dimension Summary Export (Hour / Day / Week / Month / Year)

    func summaryDictionary() -> [String: Any] {
        lock.lock()
        defer { lock.unlock() }
        let now = Date()
        let curHourStr = hourKey(for: now)
        let cacheKey = "\(revision)|\(curHourStr)"
        if cacheKey == cachedSummaryKey, let hit = cachedSummaryDict {
            return hit
        }

        let todayPrefix = dayKey(for: now)
        let monthPrefix = String(todayPrefix.prefix(7)) // "yyyy-MM"
        let yearPrefix = String(todayPrefix.prefix(4))  // "yyyy"

        // Start of last 7 days (rolling week)
        let weekStartStr = dayKey(for: cal.date(byAdding: .day, value: -6, to: now) ?? now)

        let curHourBucket = ledger.hourly[curHourStr] ?? StatsBucket()
        let todayBucket = ledger.daily[todayPrefix] ?? StatsBucket()
        var weekBucket = StatsBucket()
        var monthBucket = StatsBucket()
        var yearBucket = StatsBucket()
        var allTimeBucket = StatsBucket()
        var activeDaysYear = 0
        var activeDaysAllTime = 0
        var maxDailyActiveSec = 0

        for (dKey, b) in ledger.daily {
            allTimeBucket.add(b)
            if b.activeSeconds > maxDailyActiveSec {
                maxDailyActiveSec = b.activeSeconds
            }
            if b.activeSeconds > 0 || b.turns > 0 || b.keystrokes > 0 {
                activeDaysAllTime += 1
            }
            if dKey >= weekStartStr && dKey <= todayPrefix {
                weekBucket.add(b)
            }
            if dKey.hasPrefix(monthPrefix) {
                monthBucket.add(b)
            }
            if dKey.hasPrefix(yearPrefix) {
                yearBucket.add(b)
                if b.activeSeconds > 0 || b.turns > 0 || b.keystrokes > 0 {
                    activeDaysYear += 1
                }
            }
        }

        var todayHasLateNight = false
        let curHourInt = cal.component(.hour, from: now)
        let isLateNightNow = (curHourInt >= 23 || curHourInt <= 4)
        if isLateNightNow {
            todayHasLateNight = true
        } else {
            for hr in [0, 1, 2, 3, 4, 23] {
                let hk = String(format: "%@-%02d", todayPrefix, hr)
                if let hb = ledger.hourly[hk], (hb.turns > 0 || hb.keystrokes > 0) {
                    todayHasLateNight = true
                    break
                }
            }
        }

        // Today 24-hour distribution (00..23) for sparkline chart!
        var hours24: [[String: Any]] = []
        for hr in 0..<24 {
            let hk = String(format: "%@-%02d", todayPrefix, hr)
            let hb = ledger.hourly[hk] ?? StatsBucket()
            hours24.append([
                "h": hr,
                "tok": hb.billableTokens,
                "keys": hb.keystrokes,
                "min": Int(round(Double(hb.activeSeconds) / 60.0)),
            ])
        }

        // Last 7 days daily trend bars
        var days7: [[String: Any]] = []
        for offset in stride(from: 6, through: 0, by: -1) {
            let dt = cal.date(byAdding: .day, value: -offset, to: now) ?? now
            let dk = dayKey(for: dt)
            let db = ledger.daily[dk] ?? StatsBucket()
            let shortLabel = String(dk.suffix(5)) // "MM-dd"
            days7.append([
                "d": shortLabel,
                "tok": db.billableTokens,
                "keys": db.keystrokes,
                "min": Int(round(Double(db.activeSeconds) / 60.0)),
            ])
        }

        // Daily Refreshing 5-Tier Growth Progression (resets every day at 00:00 local time; zero background timers!)
        // Balanced AND rule: active focus time is REQUIRED, plus EITHER keystrokes OR dialogue turns.
        var unlocked: [String] = ["clover"] // Lv1 起步默认点亮
        let ribbonUnlocked = todayBucket.activeSeconds >= 900 && (todayBucket.keystrokes >= 150 || todayBucket.turns >= 6)
        let noteUnlocked = todayBucket.activeSeconds >= 3_600 && (todayBucket.keystrokes >= 500 || todayBucket.turns >= 18)
        let bloomUnlocked = todayBucket.activeSeconds >= 7_200 && (todayBucket.keystrokes >= 1_200 || todayBucket.turns >= 32)
        let crownUnlocked = todayBucket.activeSeconds >= 12_600 && (todayBucket.keystrokes >= 2_200 || todayBucket.turns >= 50)
        let moonUnlocked = todayHasLateNight || todayBucket.activeSeconds >= 10_800

        if ribbonUnlocked { unlocked.append("ribbon") }
        if noteUnlocked { unlocked.append("note") }
        if bloomUnlocked { unlocked.append("bloom") }
        if crownUnlocked { unlocked.append("crown") }
        if moonUnlocked { unlocked.append("moon") }

        let dailyAutoAccessory: String
        if isLateNightNow {
            dailyAutoAccessory = "moon"
        } else if crownUnlocked {
            dailyAutoAccessory = "crown"
        } else if bloomUnlocked {
            dailyAutoAccessory = "bloom"
        } else if noteUnlocked {
            dailyAutoAccessory = "note"
        } else if ribbonUnlocked {
            dailyAutoAccessory = "ribbon"
        } else {
            dailyAutoAccessory = "clover"
        }
        let highestAccessory = dailyAutoAccessory

        // Compute consecutive active focus days (Streak) from existing daily ledger buckets (0 timers).
        var streakDays = 0
        for offset in 0..<365 {
            guard let dt = cal.date(byAdding: .day, value: -offset, to: now) else { break }
            let dk = dayKey(for: dt)
            let db = ledger.daily[dk] ?? StatsBucket()
            let active = db.activeSeconds > 0 || db.turns > 0 || db.keystrokes > 0
            if active {
                streakDays += 1
            } else if offset == 0 {
                // Today just started; still check whether yesterday keeps the streak alive.
                continue
            } else {
                break
            }
        }
        streakDays = max(1, streakDays)

        let pctOf: (Int, Int) -> Int = { cur, req in min(100, Int(Double(cur) * 100.0 / Double(max(1, req)))) }
        let ribbonProg = min(pctOf(todayBucket.activeSeconds, 900), max(pctOf(todayBucket.keystrokes, 150), pctOf(todayBucket.turns, 6)))
        let noteProg = min(pctOf(todayBucket.activeSeconds, 3_600), max(pctOf(todayBucket.keystrokes, 500), pctOf(todayBucket.turns, 18)))
        let bloomProg = min(pctOf(todayBucket.activeSeconds, 7_200), max(pctOf(todayBucket.keystrokes, 1_200), pctOf(todayBucket.turns, 32)))
        let crownProg = min(pctOf(todayBucket.activeSeconds, 12_600), max(pctOf(todayBucket.keystrokes, 2_200), pctOf(todayBucket.turns, 50)))

        let milestones: [[String: Any]] = [
            [
                "id": "clover", "icon": "🌱", "name": "萌芽 / 开卷",
                "desc": "每日 0 点刷新 · 陪伴起步", "unlocked": true, "progress": 100
            ],
            [
                "id": "ribbon", "icon": "🍀", "name": "长叶 / 叠册",
                "desc": "专注满 15 分钟 且（敲键 150 次 或 6 轮对话）", "unlocked": ribbonUnlocked,
                "progress": ribbonProg
            ],
            [
                "id": "note", "icon": "🌷", "name": "含苞 / 书签",
                "desc": "专注满 1 小时 且（敲键 500 次 或 18 轮对话）", "unlocked": noteUnlocked,
                "progress": noteProg
            ],
            [
                "id": "bloom", "icon": "🌸", "name": "开花 / 笃学",
                "desc": "专注满 2 小时 且（敲键 1,200 次 或 32 轮对话）", "unlocked": bloomUnlocked,
                "progress": bloomProg
            ],
            [
                "id": "crown", "icon": "💐", "name": "繁花 / 书山",
                "desc": "专注满 3.5 小时 且（敲键 2,200 次 或 50 轮对话）· 皇冠加冕", "unlocked": crownUnlocked,
                "progress": crownProg
            ],
        ]

        let result: [String: Any] = [
            "hour": Self.bucketDict(curHourBucket),
            "day": Self.bucketDict(todayBucket),
            "week": Self.bucketDict(weekBucket),
            "month": Self.bucketDict(monthBucket),
            "year": Self.bucketDict(yearBucket),
            "activeDaysYear": max(1, activeDaysYear),
            "activeDaysAllTime": max(1, activeDaysAllTime),
            "installedDay": ledger.installedDay,
            "streakDays": streakDays,
            "unlockedAccessories": unlocked,
            "dailyAutoAccessory": dailyAutoAccessory,
            "highestAccessory": highestAccessory,
            "milestones": milestones,
            "hours24": hours24,
            "days7": days7,
        ]
        cachedSummaryKey = cacheKey
        cachedSummaryDict = result
        return result
    }

    private static func bucketDict(_ b: StatsBucket) -> [String: Any] {
        [
            "keys": b.keystrokes,
            "chars": b.typedChars,
            "billableTok": ConversationMetrics.formatTokens(b.billableTokens),
            "outTok": ConversationMetrics.formatTokens(b.outputTokens),
            "cacheTok": ConversationMetrics.formatTokens(b.cacheTokens),
            "rawTok": b.billableTokens,
            "hasLocalTokenData": (b.billableTokens > 0 || b.cacheTokens > 0),
            "turns": b.turns,
            "duration": formatDuration(b.activeSeconds),
            "activeSec": b.activeSeconds,
        ]
    }

    static func formatDuration(_ sec: Int) -> String {
        if sec < 60 { return "\(sec)秒" }
        let mins = sec / 60
        if mins < 60 { return "\(mins)分钟" }
        let hrs = mins / 60
        let remM = mins % 60
        return remM > 0 ? "\(hrs)h \(remM)m" : "\(hrs)小时"
    }

    private func dayKey(for date: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1)
    }

    private func hourKey(for date: Date) -> String {
        let c = cal.dateComponents([.year, .month, .day, .hour], from: date)
        return String(format: "%04d-%02d-%02d-%02d", c.year ?? 2026, c.month ?? 1, c.day ?? 1, c.hour ?? 0)
    }
}
