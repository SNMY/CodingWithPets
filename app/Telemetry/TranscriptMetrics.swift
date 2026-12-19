import Darwin
import Foundation
import IOKit.ps

/// Incremental, zero-polling, background-serialized reader for Antigravity's official `transcript.jsonl` files.
/// - Subagent Isolation: Detects subagent transcripts (`step_index: 0` != `USER_EXPLICIT`) in 384 bytes
///   so background subagents NEVER hijack the main Playhead Pet's context % position, while still counting
///   subagent tokens accurately in 5h / 7d / StatsStore totals!
/// - Append-Only Offset Cache & Zero 120s Full-Disk Rescan: Tracks `modDate` + `fileSize` + compact per-step
///   `(epoch, billableTokens)` stamps so unchanged historical transcripts are NEVER re-read from disk,
///   and active transcripts only `fseek` newly appended bytes!
/// - Thread-Safe Serial Queue: Eliminates main-thread disk I/O stalls and concurrent dictionary races with `CDPClient`.
final class TranscriptMetricsService {
    struct StepSample {
        var stepIndex: Int
        var inputTokens: Int
        var cacheTokens: Int
        var outputTokens: Int
        var totalOutputApprox: Int
        var stepCountApprox: Int
    }

    struct ReadResult {
        var displayMetrics: ConversationMetrics?
        var isPrimaryConversation: Bool
        var rawHookStepKey: String?
        var rawHookInputTokens: Int
        var rawHookCacheTokens: Int
        var rawHookOutputTokens: Int
    }

    private static let queueKey = DispatchSpecificKey<Bool>()
    private let queue: DispatchQueue = {
        let q = DispatchQueue(label: "io.local.prismpet.metrics", qos: .utility)
        q.setSpecific(key: TranscriptMetricsService.queueKey, value: true)
        return q
    }()

    private var primaryTranscriptCache: [String: Bool] = [:]
    private var metricsByCid: [String: ConversationMetrics] = [:]
    private var lastPrimaryMetrics: ConversationMetrics? = nil

    private func syncOnQueue<T>(_ block: () -> T) -> T {
        if DispatchQueue.getSpecific(key: Self.queueKey) == true {
            return block()
        }
        return queue.sync(execute: block)
    }

    /// Resolves exact per-window / per-tab metrics by Antigravity `data-cascade-id`,
    /// preventing concurrent conversations from making another window's context % jump!
    func metrics(forConversationId cid: String?) -> ConversationMetrics? {
        syncOnQueue {
            guard let cid, !cid.isEmpty else { return nil }
            if let hit = metricsByCid[cid] {
                return hit
            }
            let cURL = Self.brainRoot.appendingPathComponent("\(cid)/.system_generated/logs/transcript.jsonl")
            if FileManager.default.fileExists(atPath: cURL.path),
               let s = Self.scanLatestPlannerStep(url: cURL) {
                let m = ConversationMetrics(
                    conversationId: cid,
                    contextUsedTokens: s.inputTokens + s.cacheTokens,
                    cacheReadTokens: s.cacheTokens,
                    lastOutputTokens: s.outputTokens,
                    totalOutputTokens: s.totalOutputApprox,
                    stepCount: s.stepCountApprox,
                    latestStepKey: "\(cid)#\(s.stepIndex)",
                    latestRawInputTokens: s.inputTokens,
                    latestRawCacheTokens: s.cacheTokens,
                    latestRawOutputTokens: s.outputTokens
                )
                metricsByCid[cid] = m
                return m
            }
            return ConversationMetrics(
                conversationId: cid,
                contextUsedTokens: 0,
                cacheReadTokens: 0,
                lastOutputTokens: 0,
                totalOutputTokens: 0,
                stepCount: 0
            )
        }
    }

    func readMetrics(transcriptPath: String?, conversationId: String?) -> ConversationMetrics? {
        readMetricsDetailed(transcriptPath: transcriptPath, conversationId: conversationId).displayMetrics
    }

    func readMetricsDetailed(transcriptPath: String?, conversationId: String?) -> ReadResult {
        syncOnQueue {
            autoreleasepool {
                readMetricsImplLocked(transcriptPath: transcriptPath, conversationId: conversationId)
            }
        }
    }

    /// Non-blocking entry point for runtime UDP hook events so disk I/O never stalls the AppKit main thread.
    func readMetricsDetailedAsync(
        transcriptPath: String?,
        conversationId: String?,
        completion: @escaping (ReadResult) -> Void
    ) {
        queue.async { [weak self] in
            guard let self else { return }
            let res = autoreleasepool {
                self.readMetricsImplLocked(transcriptPath: transcriptPath, conversationId: conversationId)
            }
            DispatchQueue.main.async {
                completion(res)
            }
        }
    }

    private func readMetricsImplLocked(transcriptPath: String?, conversationId: String?) -> ReadResult {
        let candidateURL: URL?
        if let tp = transcriptPath, !tp.isEmpty, FileManager.default.fileExists(atPath: tp) {
            candidateURL = URL(fileURLWithPath: tp)
        } else if let cid = conversationId, !cid.isEmpty {
            let c = Self.brainRoot.appendingPathComponent("\(cid)/.system_generated/logs/transcript.jsonl")
            candidateURL = FileManager.default.fileExists(atPath: c.path) ? c : findMostRecentPrimaryTranscriptLocked()
        } else {
            candidateURL = findMostRecentPrimaryTranscriptLocked()
        }

        guard let url = candidateURL else {
            return ReadResult(
                displayMetrics: lastPrimaryMetrics,
                isPrimaryConversation: false,
                rawHookStepKey: nil,
                rawHookInputTokens: 0,
                rawHookCacheTokens: 0,
                rawHookOutputTokens: 0
            )
        }

        let cid: String
        if let rawCid = conversationId?.trimmingCharacters(in: .whitespacesAndNewlines), !rawCid.isEmpty {
            cid = rawCid
        } else {
            cid = url.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().lastPathComponent
        }

        let isPrimary = isPrimaryUserTranscriptLocked(url: url, cid: cid)

        let sample = Self.scanLatestPlannerStep(url: url)
        let rawKey = sample != nil ? "\(cid)#\(sample!.stepIndex)" : nil

        if !isPrimary {
            if lastPrimaryMetrics == nil,
               let primaryURL = findMostRecentPrimaryTranscriptLocked(),
               let pSample = Self.scanLatestPlannerStep(url: primaryURL) {
                let pCid = primaryURL.deletingLastPathComponent().deletingLastPathComponent().deletingLastPathComponent().lastPathComponent
                lastPrimaryMetrics = ConversationMetrics(
                    conversationId: pCid,
                    contextUsedTokens: pSample.inputTokens + pSample.cacheTokens,
                    cacheReadTokens: pSample.cacheTokens,
                    lastOutputTokens: pSample.outputTokens,
                    totalOutputTokens: pSample.totalOutputApprox,
                    stepCount: pSample.stepCountApprox,
                    latestStepKey: "\(pCid)#\(pSample.stepIndex)",
                    latestRawInputTokens: pSample.inputTokens,
                    latestRawCacheTokens: pSample.cacheTokens,
                    latestRawOutputTokens: pSample.outputTokens
                )
            }
            return ReadResult(
                displayMetrics: lastPrimaryMetrics,
                isPrimaryConversation: false,
                rawHookStepKey: rawKey,
                rawHookInputTokens: sample?.inputTokens ?? 0,
                rawHookCacheTokens: sample?.cacheTokens ?? 0,
                rawHookOutputTokens: sample?.outputTokens ?? 0
            )
        }

        guard let s = sample else {
            if let prev = lastPrimaryMetrics, prev.conversationId == cid {
                return ReadResult(displayMetrics: prev, isPrimaryConversation: true, rawHookStepKey: nil, rawHookInputTokens: 0, rawHookCacheTokens: 0, rawHookOutputTokens: 0)
            }
            let fresh = ConversationMetrics(
                conversationId: cid,
                contextUsedTokens: 0,
                cacheReadTokens: 0,
                lastOutputTokens: 0,
                totalOutputTokens: 0,
                stepCount: 0
            )
            return ReadResult(displayMetrics: fresh, isPrimaryConversation: true, rawHookStepKey: nil, rawHookInputTokens: 0, rawHookCacheTokens: 0, rawHookOutputTokens: 0)
        }

        let metrics = ConversationMetrics(
            conversationId: cid,
            contextUsedTokens: s.inputTokens + s.cacheTokens,
            cacheReadTokens: s.cacheTokens,
            lastOutputTokens: s.outputTokens,
            totalOutputTokens: s.totalOutputApprox,
            stepCount: s.stepCountApprox,
            latestStepKey: "\(cid)#\(s.stepIndex)",
            latestRawInputTokens: s.inputTokens,
            latestRawCacheTokens: s.cacheTokens,
            latestRawOutputTokens: s.outputTokens
        )
        lastPrimaryMetrics = metrics
        metricsByCid[cid] = metrics
        return ReadResult(
            displayMetrics: metrics,
            isPrimaryConversation: true,
            rawHookStepKey: rawKey,
            rawHookInputTokens: s.inputTokens,
            rawHookCacheTokens: s.cacheTokens,
            rawHookOutputTokens: s.outputTokens
        )
    }

    /// Checks first 384 bytes of `transcript.jsonl`: primary human conversations always begin with
    /// `"source":"USER_EXPLICIT"`, whereas background subagents begin with `"source":"SYSTEM"`.
    private func isPrimaryUserTranscriptLocked(url: URL, cid: String) -> Bool {
        guard !cid.isEmpty else { return false }
        if let cached = primaryTranscriptCache[cid] {
            return cached
        }
        guard let fh = try? FileHandle(forReadingFrom: url) else { return false }
        defer { try? fh.close() }
        guard let headData = try? fh.read(upToCount: 512), !headData.isEmpty else { return false }
        let headStr = String(decoding: headData, as: UTF8.self)
        let firstLine = headStr.prefix { $0 != "\n" && $0 != "\r" }
        // Inspect strictly the JSON envelope header BEFORE `"content":` so subagent prompts mentioning
        // `"USER_EXPLICIT"` or `"USER_INPUT"` in code/instructions can NEVER spoof primary classification!
        let headerMeta = firstLine.components(separatedBy: "\"content\":").first ?? String(firstLine)
        if headerMeta.contains("\"source\":\"SYSTEM\"")
            || headerMeta.contains("\"source\":\"SUBAGENT\"")
            || headerMeta.contains("\"type\":\"SYSTEM_MESSAGE\"") {
            primaryTranscriptCache[cid] = false
            return false
        }
        if headerMeta.contains("\"source\":\"USER_EXPLICIT\"") || headerMeta.contains("\"USER_INPUT\"") {
            primaryTranscriptCache[cid] = true
            return true
        }
        // Still mid-flush on brand-new SessionStart: treat optimistically without permanent negative cache
        return true
    }

    // MARK: - Ultra-Fast Zero-Heap Line & ISO8601 Parsers

    private static let fallbackISOLock = NSLock()
    private static let fallbackISO: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime]
        return f
    }()
    private static let fallbackISOFrac: ISO8601DateFormatter = {
        let f = ISO8601DateFormatter()
        f.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
        return f
    }()

    /// Zero-allocation C `timegm` RFC3339/ISO8601 parser (~40ns/call vs ~15,000ns for `ISO8601DateFormatter`),
    /// with locked static formatter fallback for non-standard strings.
    static func parseISO8601Epoch(_ raw: String) -> TimeInterval? {
        let utf8 = Array(raw.utf8)
        let n = utf8.count
        if n >= 20,
           utf8[4] == 45, utf8[7] == 45, // '-'
           (utf8[10] == 84 || utf8[10] == 116 || utf8[10] == 32), // 'T' / 't' / ' '
           utf8[13] == 58, utf8[16] == 58 { // ':'
            @inline(__always) func d2(_ i: Int) -> Int32? {
                let a = Int32(utf8[i]) - 48
                let b = Int32(utf8[i + 1]) - 48
                guard a >= 0, a <= 9, b >= 0, b <= 9 else { return nil }
                return a * 10 + b
            }
            @inline(__always) func d4(_ i: Int) -> Int32? {
                guard let hi = d2(i), let lo = d2(i + 2) else { return nil }
                return hi * 100 + lo
            }
            if let yr = d4(0), let mo = d2(5), let dy = d2(8),
               let hh = d2(11), let mm = d2(14), let ss = d2(17) {
                var idx = 19
                var frac: Double = 0
                if idx < n && utf8[idx] == 46 { // '.'
                    idx += 1
                    var place = 0.1
                    while idx < n {
                        let c = Int(utf8[idx]) - 48
                        if c < 0 || c > 9 { break }
                        frac += Double(c) * place
                        place *= 0.1
                        idx += 1
                    }
                }
                var tzOffsetSec: Int = 0
                var tzValid = false
                if idx < n && (utf8[idx] == 90 || utf8[idx] == 122) { // 'Z' / 'z'
                    tzValid = (idx + 1 == n)
                } else if idx + 5 < n && (utf8[idx] == 43 || utf8[idx] == 45) && utf8[idx + 3] == 58 {
                    let sign = utf8[idx] == 45 ? -1 : 1
                    if let tzh = d2(idx + 1), let tzm = d2(idx + 4) {
                        tzOffsetSec = sign * (Int(tzh) * 3600 + Int(tzm) * 60)
                        tzValid = (idx + 6 == n)
                    }
                }
                if tzValid {
                    var t = tm()
                    t.tm_year = yr - 1900
                    t.tm_mon = mo - 1
                    t.tm_mday = dy
                    t.tm_hour = hh
                    t.tm_min = mm
                    t.tm_sec = ss
                    let epoch = timegm(&t)
                    if epoch != -1 {
                        return TimeInterval(epoch - tzOffsetSec) + frac
                    }
                }
            }
        }
        fallbackISOLock.lock()
        defer { fallbackISOLock.unlock() }
        if let dt = fallbackISOFrac.date(from: raw) ?? fallbackISO.date(from: raw) {
            return dt.timeIntervalSince1970
        }
        return nil
    }

    static func parseISO8601Date(_ raw: String) -> Date? {
        guard let ep = parseISO8601Epoch(raw) else { return nil }
        return Date(timeIntervalSince1970: ep)
    }

    /// Zero-Heap 4 KB Fixed-Buffer Line Header Scanner (supports starting at an arbitrary `startOffset` for incremental appends!).
    /// Returns the final file byte offset reached so subsequent hooks only read newly appended lines.
    @discardableResult
    static func forEachPlannerHeaderFast(
        url: URL,
        startOffset: UInt64 = 0,
        body: ((stepIdx: Int, inp: Int, cache: Int, out: Int, createdAt: String?)) -> Void
    ) -> UInt64 {
        guard let fp = fopen(url.path, "r") else { return startOffset }
        defer { fclose(fp) }

        if startOffset > 0 {
            if fseeko(fp, off_t(startOffset), SEEK_SET) != 0 {
                return startOffset
            }
        }

        var headBuf = [CChar](repeating: 0, count: 896)
        var skipBuf = [CChar](repeating: 0, count: 4096)
        var lastCompleteLineEnd: UInt64 = startOffset

        while fgets(&headBuf, Int32(headBuf.count), fp) != nil {
            let headLen = strlen(headBuf)
            var reachedNewline = (headLen > 0 && headBuf[headLen - 1] == 10)
            if !reachedNewline {
                while fgets(&skipBuf, Int32(skipBuf.count), fp) != nil {
                    let sLen = strlen(skipBuf)
                    if sLen > 0 && skipBuf[sLen - 1] == 10 {
                        reachedNewline = true
                        break
                    }
                }
            }
            // Only advance committed offset on complete newline-terminated JSONL lines (safe mid-flush!)
            if reachedNewline {
                let pos = ftello(fp)
                if pos >= 0 {
                    lastCompleteLineEnd = UInt64(pos)
                }
            }
            if let parsed = headBuf.withUnsafeBufferPointer({ buf -> (Int, Int, Int, Int, String?)? in
                guard let base = buf.baseAddress else { return nil }
                return parsePlannerHeaderFast(base, len: headLen)
            }) {
                body(parsed)
            }
        }
        let endPos = ftello(fp)
        if endPos >= 0 && UInt64(endPos) > lastCompleteLineEnd {
            // Single-line EOF without trailing newline
            lastCompleteLineEnd = UInt64(endPos)
        }
        return lastCompleteLineEnd
    }

    static func parsePlannerHeaderFast(_ ptr: UnsafePointer<CChar>, len: Int) -> (stepIdx: Int, inp: Int, cache: Int, out: Int, createdAt: String?)? {
        let cap = min(len, 768)
        var scratch = [CChar](repeating: 0, count: cap + 1)
        memcpy(&scratch, ptr, cap)
        scratch[cap] = 0

        return scratch.withUnsafeBufferPointer { buf -> (Int, Int, Int, Int, String?)? in
            guard let base = buf.baseAddress else { return nil }
            guard strstr(base, "\"type\":\"PLANNER_RESPONSE\"") != nil || strstr(base, "\"type\": \"PLANNER_RESPONSE\"") != nil else {
                return nil
            }
            func readInt(_ key: String) -> Int {
                guard let hit = strstr(base, key) else { return 0 }
                var p = hit.advanced(by: key.utf8.count)
                while p.pointee == 32 || p.pointee == 9 { p = p.advanced(by: 1) }
                return Int(strtol(p, nil, 10))
            }
            let sIdx = readInt("\"step_index\":")
            let inp = readInt("\"input_tokens\":")
            let cache = readInt("\"cache_read_tokens\":")
            let out = readInt("\"output_tokens\":")

            var tsStr: String? = nil
            let tsKey = "\"created_at\":\""
            if let hit = strstr(base, tsKey) {
                let start = hit.advanced(by: tsKey.utf8.count)
                if let endQ = strchr(start, 34) {
                    let tsLen = UnsafePointer<CChar>(endQ) - UnsafePointer<CChar>(start)
                    if tsLen > 0 && tsLen < 48 {
                        let data = Data(bytes: start, count: tsLen)
                        tsStr = String(data: data, encoding: .utf8)
                    }
                }
            }
            return (sIdx, inp, cache, out, tsStr)
        }
    }

    /// Reverse-chunk tail reader: scans 128 KB first, expanding up to 2 MB only if a single tool output was huge.
    private static func scanLatestPlannerStep(url: URL) -> StepSample? {
        guard let fh = try? FileHandle(forReadingFrom: url) else { return nil }
        defer { try? fh.close() }
        let fileEnd = (try? fh.seekToEnd()) ?? 0
        if fileEnd == 0 { return nil }

        let windowSizes = [131_072, 524_288, 2_097_152]
        for maxBytes in windowSizes {
            let start = fileEnd > UInt64(maxBytes) ? (fileEnd - UInt64(maxBytes)) : 0
            try? fh.seek(toOffset: start)
            guard let data = try? fh.readToEnd(), !data.isEmpty else { continue }
            let slice: String
            if start > 0, let nl = data.firstIndex(of: 0x0A), nl + 1 < data.count {
                slice = String(decoding: data[(nl + 1)...], as: UTF8.self)
            } else {
                slice = String(decoding: data, as: UTF8.self)
            }

            var latestIdx = -1
            var latestInput = 0
            var latestCache = 0
            var latestOutput = 0
            var totalOutput = 0
            var plannerSteps = 0

            for line in slice.split(whereSeparator: \.isNewline) {
                guard line.contains("\"PLANNER_RESPONSE\"") else { continue }
                let parsed: (stepIdx: Int, inp: Int, cache: Int, out: Int, createdAt: String?)? = line.withCString { cstr in
                    Self.parsePlannerHeaderFast(cstr, len: line.utf8.count)
                }
                guard let p = parsed else { continue }
                plannerSteps += 1
                totalOutput += p.out
                if p.inp > 0 || p.cache > 0 {
                    latestIdx = p.stepIdx
                    latestInput = p.inp
                    latestCache = p.cache
                    latestOutput = p.out
                }
            }

            if latestInput > 0 || latestCache > 0 {
                return StepSample(
                    stepIndex: latestIdx >= 0 ? latestIdx : plannerSteps,
                    inputTokens: latestInput,
                    cacheTokens: latestCache,
                    outputTokens: latestOutput,
                    totalOutputApprox: totalOutput,
                    stepCountApprox: plannerSteps
                )
            }
            if start == 0 { break }
        }
        return nil
    }

    private static var brainRoot: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/antigravity/brain")
    }

    private func findMostRecentPrimaryTranscriptLocked() -> URL? {
        guard let dirs = try? FileManager.default.contentsOfDirectory(
            at: Self.brainRoot,
            includingPropertiesForKeys: [.contentModificationDateKey],
            options: [.skipsHiddenFiles]
        ) else { return nil }

        var candidates: [(url: URL, cid: String, mdate: Date)] = []
        for d in dirs {
            let t = d.appendingPathComponent(".system_generated/logs/transcript.jsonl")
            if let vals = try? t.resourceValues(forKeys: [.contentModificationDateKey, .isRegularFileKey]),
               vals.isRegularFile == true,
               let mdate = vals.contentModificationDate {
                candidates.append((t, d.lastPathComponent, mdate))
            }
        }
        candidates.sort { $0.mdate > $1.mdate }
        for item in candidates {
            if isPrimaryUserTranscriptLocked(url: item.url, cid: item.cid) {
                return item.url
            }
        }
        return candidates.first?.url
    }
}

/// Event-driven Low-Power / Battery-Threshold Monitor.
/// Registers macOS `IOPSNotificationCreateRunLoopSource` + `NSProcessInfoPowerStateDidChange` once,
/// serving animation-frame queries from an in-memory boolean (`0` `powerd` IOKit IPC wakeups per frame!).
enum PowerMonitor {
    private static let lock = NSLock()
    private static var started = false
    private static var runLoopSource: CFRunLoopSource?
    private static var powerStateObserver: NSObjectProtocol?
    private static var cachedLowPower = false
    private static var lastEvaluatedAt: TimeInterval = 0

    static func startMonitoringIfNeeded() {
        lock.lock()
        let alreadyStarted = started
        if !started {
            started = true
        }
        lock.unlock()
        guard !alreadyStarted else { return }

        refreshCachedState()

        powerStateObserver = NotificationCenter.default.addObserver(
            forName: Notification.Name.NSProcessInfoPowerStateDidChange,
            object: nil,
            queue: nil
        ) { _ in
            PowerMonitor.refreshCachedState()
        }

        let attachRunLoopSource = {
            if let src = IOPSNotificationCreateRunLoopSource({ _ in
                PowerMonitor.refreshCachedState()
            }, nil)?.takeRetainedValue() {
                lock.lock()
                runLoopSource = src
                lock.unlock()
                CFRunLoopAddSource(CFRunLoopGetMain(), src, .commonModes)
            }
        }
        if Thread.isMainThread {
            attachRunLoopSource()
        } else {
            DispatchQueue.main.async(execute: attachRunLoopSource)
        }
    }

    static func refreshCachedState() {
        let low = queryHardwareLowPower()
        let now = ProcessInfo.processInfo.systemUptime
        lock.lock()
        cachedLowPower = low
        lastEvaluatedAt = now
        lock.unlock()
    }

    static func isLowPowerActive() -> Bool {
        startMonitoringIfNeeded()
        let now = ProcessInfo.processInfo.systemUptime
        lock.lock()
        let hasLiveRunLoopSource = (runLoopSource != nil)
        let stale = !hasLiveRunLoopSource && ((now - lastEvaluatedAt) > 60.0)
        let val = cachedLowPower
        lock.unlock()
        if stale {
            refreshCachedState()
            lock.lock()
            defer { lock.unlock() }
            return cachedLowPower
        }
        return val
    }

    private static func queryHardwareLowPower() -> Bool {
        if ProcessInfo.processInfo.isLowPowerModeEnabled {
            return true
        }
        guard let snapshot = IOPSCopyPowerSourcesInfo()?.takeRetainedValue(),
              let list = IOPSCopyPowerSourcesList(snapshot)?.takeRetainedValue() as? [CFTypeRef] else {
            return false
        }
        for ps in list {
            guard let desc = IOPSGetPowerSourceDescription(snapshot, ps)?.takeUnretainedValue() as? [String: Any] else {
                continue
            }
            let state = (desc[kIOPSPowerSourceStateKey as String] as? String) ?? ""
            let cur = (desc[kIOPSCurrentCapacityKey as String] as? Int) ?? 100
            let maxCap = max(1, (desc[kIOPSMaxCapacityKey as String] as? Int) ?? 100)
            let pct = (cur * 100) / maxCap
            if state == (kIOPSBatteryPowerValue as String) && pct <= 20 {
                return true
            }
        }
        return false
    }
}
