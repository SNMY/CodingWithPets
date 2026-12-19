import AppKit
import Foundation

/// Event-driven, zero-polling multi-target CDP client bridging Swift Core <-> Modular In-Dialog Web Runtime.
/// - Fast-Path Push: Reuses persistent open WebSockets without `/json/list` HTTP round-trips or disk reads on hooks!
/// - Stale Port Guard: Memoizes dead `DevToolsActivePort` `mtime` so standalone mode costs 0 failed TCP syscalls.
/// - Asset Cache: Caches `prism-frontend.js` & `prism-lite.css` in memory by file `mtime` and loads only when needed.
final class CDPClient {
    struct PendingMood {
        let mood: PetMood
        let bubbleText: String?
        let targetConversationId: String?
    }

    private struct CachedTextAsset {
        let modDate: Date?
        let content: String
    }

    private static let expectedRuntimeVersion = "7.11.0"

    private final class PageSession {
        let wsURL: URL
        let bindingName: String
        let urlSession: URLSession
        let socket: URLSessionWebSocketTask
        var lastSentSpriteKey: String = ""
        var lastSentCSSLoaded: Bool = false
        var needsBootstrapJS: Bool = true
        var bootstrapInFlight: Bool = false
        var lastHandledSeq: Int = -1
        var activeCascadeId: String? = nil

        init(wsURL: URL, bindingName: String) {
            self.wsURL = wsURL
            self.bindingName = bindingName
            let sess = URLSession(configuration: .ephemeral)
            self.urlSession = sess
            let sock = sess.webSocketTask(with: wsURL)
            sock.maximumMessageSize = 16 * 1024 * 1024
            self.socket = sock
        }

        func close() {
            socket.cancel(with: .normalClosure, reason: nil)
            urlSession.invalidateAndCancel()
        }
    }

    private static let hostAppStorageURL: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent("Library/Application Support/Antigravity/app_storage.json")
    }()

    let host: HostAppKind
    private let bus: EventBus
    private let frontendJSURL: URL
    private let cssURL: URL
    private let publishBridgeEvents: Bool
    var onConnectionChanged: ((Bool, String) -> Void)?
    private let ioQueue: DispatchQueue

    private var pageSessions: [URL: PageSession] = [:]
    private var ignoredNonWorkbenchURLs: Set<URL> = []
    private var nextId: Int = 1
    private var nextSessionSeq: Int = 1
    private var cachedFrontendJS: CachedTextAsset? = nil
    private var cachedThemeCSS: CachedTextAsset? = nil
    private var cachedSendShortcut: (modDate: Date?, value: String)? = nil
    private var lastFailedPortMTime: Date? = nil
    private var lastDiscoveryAt: Date = .distantPast
    private var didPublishStandaloneStatus: Bool = false

    private(set) var isConnected: Bool = false

    init(
        host: HostAppKind = .antigravity,
        bus: EventBus,
        frontendJSURL: URL,
        cssURL: URL,
        publishBridgeEvents: Bool = true
    ) {
        self.host = host
        self.bus = bus
        self.frontendJSURL = frontendJSURL
        self.cssURL = cssURL
        self.publishBridgeEvents = publishBridgeEvents
        self.ioQueue = DispatchQueue(label: "io.local.prismpet.cdp.\(host.rawValue)", qos: .userInitiated)
    }

    private func emitBridgeState(connected: Bool, statusText: String) {
        if publishBridgeEvents {
            bus.publish(.bridgeStateChanged(connected: connected, statusText: statusText))
        }
        if let cb = onConnectionChanged {
            DispatchQueue.main.async { cb(connected, statusText) }
        }
    }

    func disconnect() {
        ioQueue.async { [weak self] in
            guard let self else { return }
            self.disconnectLocked()
        }
    }

    /// Evaluates `teardownAll()` across all connected Antigravity windows so uninstalling immediately
    /// restores the stock host UI without requiring an editor restart, then closes all CDP sockets.
    func teardownRemoteUIAndDisconnect(completion: @escaping () -> Void) {
        ioQueue.async { [weak self] in
            guard let self else {
                DispatchQueue.main.async(execute: completion)
                return
            }
            if self.pageSessions.isEmpty {
                self.disconnectLocked()
                DispatchQueue.main.async(execute: completion)
                return
            }
            let js = "if(window.__PrismPetRuntime&&typeof window.__PrismPetRuntime.teardownAll==='function'){window.__PrismPetRuntime.teardownAll();}delete window.__PRISMPET_RUNTIME_VER;'teardown_ok';"
            let group = DispatchGroup()
            for sess in self.pageSessions.values {
                group.enter()
                self.sendCDPLocked(sock: sess.socket, method: "Runtime.evaluate", params: [
                    "expression": js,
                    "returnByValue": true,
                ]) { _ in
                    group.leave()
                }
            }
            let lock = NSLock()
            var finished = false
            let finalizeOnce: () -> Void = { [weak self] in
                lock.lock()
                let already = finished
                finished = true
                lock.unlock()
                guard !already else { return }
                self?.ioQueue.async {
                    self?.disconnectLocked()
                    DispatchQueue.main.async(execute: completion)
                }
            }
            group.notify(queue: self.ioQueue) {
                finalizeOnce()
            }
            self.ioQueue.asyncAfter(deadline: .now() + 0.45) {
                finalizeOnce()
            }
        }
    }

    private func disconnectLocked() {
        for sess in pageSessions.values {
            sess.close()
        }
        pageSessions.removeAll()
        ignoredNonWorkbenchURLs.removeAll()
        if isConnected {
            isConnected = false
            didPublishStandaloneStatus = false
            emitBridgeState(connected: false, statusText: "未连接")
        }
    }

    func syncAll(
        config: PetConfig,
        metrics: ConversationMetrics?,
        metricsResolver: ((String?) -> ConversationMetrics?)? = nil,
        officialQuota: OfficialGeminiQuota? = nil,
        statsSummary: [String: Any]? = nil,
        hostState: HostWindowState = HostWindowState(),
        systemIsDark: Bool = true,
        availableUpdateVersion: String? = nil,
        discoverTargets: Bool = false,
        forceFullPayload: Bool = false,
        pendingMood: PendingMood? = nil,
        onCompleted: (() -> Void)? = nil
    ) {
        ioQueue.async { [weak self] in
            autoreleasepool {
                self?.syncAllLocked(
                    config: config,
                    metrics: metrics,
                    metricsResolver: metricsResolver,
                    officialQuota: officialQuota,
                    statsSummary: statsSummary,
                    hostState: hostState,
                    systemIsDark: systemIsDark,
                    availableUpdateVersion: availableUpdateVersion,
                    discoverTargets: discoverTargets,
                    forceFullPayload: forceFullPayload,
                    pendingMood: pendingMood
                )
            }
            if let onCompleted {
                DispatchQueue.main.async(execute: onCompleted)
            }
        }
    }

    private func syncAllLocked(
        config: PetConfig,
        metrics: ConversationMetrics?,
        metricsResolver: ((String?) -> ConversationMetrics?)?,
        officialQuota: OfficialGeminiQuota?,
        statsSummary: [String: Any]?,
        hostState: HostWindowState,
        systemIsDark: Bool,
        availableUpdateVersion: String?,
        discoverTargets: Bool,
        forceFullPayload: Bool,
        pendingMood: PendingMood?
    ) {
        let now = Date()
        let shouldProbeTargets = pageSessions.isEmpty
            || forceFullPayload
            || (discoverTargets && now.timeIntervalSince(lastDiscoveryAt) >= 8.0)

        var targetURLs: [URL]
        if shouldProbeTargets {
            guard let (port, portMTime) = readActivePort() else {
                handleUnavailableBridgeLocked()
                return
            }
            if !forceFullPayload,
               pageSessions.isEmpty,
               let failedMTime = lastFailedPortMTime,
               let curMTime = portMTime,
               failedMTime == curMTime {
                handleUnavailableBridgeLocked()
                return
            }
            lastDiscoveryAt = now
            guard let wsList = Self.fetchPageWebSockets(port: port) else {
                lastFailedPortMTime = portMTime
                handleUnavailableBridgeLocked()
                return
            }
            guard !wsList.isEmpty else {
                // Port is alive (HTTP /json/list succeeded), host is still creating its first window.
                // Never memoize `lastFailedPortMTime` here so the next focus/retry attaches immediately!
                handleUnavailableBridgeLocked()
                return
            }
            lastFailedPortMTime = nil

            let filteredWSList = wsList.filter { !self.ignoredNonWorkbenchURLs.contains($0) }
            guard !filteredWSList.isEmpty else {
                handleUnavailableBridgeLocked()
                return
            }
            let activeSet = Set(filteredWSList)
            self.ignoredNonWorkbenchURLs = self.ignoredNonWorkbenchURLs.intersection(Set(wsList))
            for (url, oldSess) in self.pageSessions where !activeSet.contains(url) {
                oldSess.close()
                self.pageSessions.removeValue(forKey: url)
            }
            for wsURL in filteredWSList where self.pageSessions[wsURL] == nil {
                self.attachPageSessionLocked(wsURL: wsURL)
            }
            targetURLs = filteredWSList
        } else {
            // Connected fast-path: 0 disk reads, 0 HTTP `/json/list` requests, 0 semaphore waits!
            targetURLs = Array(self.pageSessions.keys)
        }

        if !self.isConnected && !self.pageSessions.isEmpty {
            self.isConnected = true
            self.didPublishStandaloneStatus = false
            self.emitBridgeState(connected: true, statusText: "框内进度条 & 设置面板已同步")
        }

        let squadKey = config.activeSquadKeys.joined(separator: "+")
        let styleKey: String
        if config.detailTier != .hd {
            styleKey = config.detailTier.rawValue
        } else {
            styleKey = "hd_\(config.artStyle.rawValue)"
        }
        let customStamp = config.activeCustomIds.map { HDSpriteLoader.customSkinModificationStamp(skinId: $0) }.joined(separator: ",")
        let spriteScope = "\(squadKey)_\(styleKey)_\(customStamp)"

        let anyNeedsBootstrap = targetURLs.contains { self.pageSessions[$0]?.needsBootstrapJS == true }
        let runtimeSrc: String? = anyNeedsBootstrap ? loadCachedAssetLocked(url: frontendJSURL, cache: &cachedFrontendJS) : nil

        let anyNeedsCSS = (host == .antigravity) && (forceFullPayload || anyNeedsBootstrap || targetURLs.contains { self.pageSessions[$0]?.lastSentCSSLoaded == false })
        let cssSrc: String? = anyNeedsCSS ? loadCachedAssetLocked(url: cssURL, cache: &cachedThemeCSS) : nil

        // Hoist invariant state dictionary & Base64 sprite pack computation ONCE outside per-window loop!
        let baseStateDict = self.buildBaseSyncStateDict(
            config: config,
            officialQuota: officialQuota,
            statsSummary: statsSummary,
            hostState: hostState,
            systemIsDark: systemIsDark,
            availableUpdateVersion: availableUpdateVersion
        )
        var sharedSquadSprites: [String: [String: String]]? = nil
        var sharedMilestoneProps: [String: [String: String]]? = nil

        for wsURL in targetURLs {
            autoreleasepool {
                guard let pageSess = self.pageSessions[wsURL] else { return }
                let includeFull = forceFullPayload || pageSess.needsBootstrapJS
                let needSprites = includeFull || (spriteScope != pageSess.lastSentSpriteKey)
                let needCSS = includeFull || !pageSess.lastSentCSSLoaded

                let spritePacks: [String: [String: String]]?
                let propPacks: [String: [String: String]]?
                if needSprites {
                    if sharedSquadSprites == nil {
                        sharedSquadSprites = SpriteCoordinator.shared.squadDataURIPacks(
                            speciesList: config.activeSquad,
                            customPetIds: config.activeCustomIds,
                            tier: config.detailTier,
                            artStyle: config.artStyle
                        )
                    }
                    if sharedMilestoneProps == nil && config.detailTier == .hd {
                        sharedMilestoneProps = SpriteCoordinator.shared.allMilestonePropDataURIs()
                    }
                    spritePacks = sharedSquadSprites
                    propPacks = (config.detailTier == .hd) ? sharedMilestoneProps : [:]
                } else {
                    spritePacks = nil
                    propPacks = nil
                }

                let sessMetrics: ConversationMetrics?
                if let activeCid = pageSess.activeCascadeId, !activeCid.isEmpty {
                    sessMetrics = metricsResolver?(activeCid)
                } else {
                    sessMetrics = nil
                }
                let stateJSON = Self.serializeWindowSyncStateJSON(
                    baseDict: baseStateDict,
                    metrics: sessMetrics,
                    activeCascadeId: pageSess.activeCascadeId,
                    squadSprites: spritePacks,
                    milestoneProps: propPacks,
                    cssText: needCSS ? cssSrc : nil
                )

                var moodSuffix = ""
                if let pm = pendingMood {
                    let matchesTarget: Bool
                    if let target = pm.targetConversationId, !target.isEmpty,
                       let active = pageSess.activeCascadeId, !active.isEmpty,
                       active != target {
                        matchesTarget = false
                    } else {
                        matchesTarget = true
                    }
                    if matchesTarget {
                        let mStr = Self.jsonStr(pm.mood.rawValue)
                        let bStr = Self.jsonStr(pm.bubbleText ?? "")
                        moodSuffix = "\nif(typeof window.__prismPetMood==='function'){window.__prismPetMood(\(mStr),\(bStr));}"
                    }
                }

                let bindAssign = "window.__prismPetBridgeName = \(Self.jsonStr(pageSess.bindingName));\n"
                let workbenchGuard: String
                if host == .dsh {
                    workbenchGuard = "(document.readyState !== 'complete' || document.title === '' || document.title.indexOf('DeepSeek') >= 0 || Boolean(document.querySelector('[data-composer-card]')))"
                } else if host == .trae {
                    workbenchGuard = "(document.readyState !== 'complete' || document.title === '' || location.pathname.indexOf('workbench') >= 0 || document.title.indexOf('TRAE') >= 0 || document.title.indexOf('Trae') >= 0 || Boolean(document.querySelector('.chat-input-v2-editor-part, .chat-input-v2-container, .monaco-workbench')))"
                } else {
                    workbenchGuard = "(document.readyState !== 'complete' || location.pathname.indexOf('workbench') >= 0 || document.title.indexOf('Antigravity') >= 0 || Boolean(document.querySelector('[data-testid=\"agent-input-box\"], .surface-composer-card, .monaco-workbench, [data-cascade-id], .agy-sheet')))"
                }
                let expr: String
                let isBootstrapping: Bool
                if pageSess.needsBootstrapJS, !pageSess.bootstrapInFlight, let runtimeSrc {
                    let bootBody = bindAssign + runtimeSrc + "\nwindow.__prismPetSync(\(stateJSON));" + moodSuffix + "\n'ok';"
                    expr = "if (!\(workbenchGuard)) { 'PP_NOT_WORKBENCH'; } else { \(bootBody) }"
                    pageSess.bootstrapInFlight = true
                    isBootstrapping = true
                } else {
                    isBootstrapping = false
                    expr = bindAssign + """
                    !\(workbenchGuard)
                      ? 'PP_NOT_WORKBENCH'
                      : ((window.__PRISMPET_RUNTIME_VER === \(Self.jsonStr(Self.expectedRuntimeVersion)) && typeof window.__prismPetSync === 'function')
                          ? (window.__prismPetSync(\(stateJSON))\(moodSuffix.isEmpty ? "" : ", (function(){\(moodSuffix)})(), 'ok'"))
                          : 'PP_MISSING_RUNTIME');
                    """
                }

                let attachCSS = (needCSS && cssSrc != nil)
                self.sendCDPLocked(sock: pageSess.socket, method: "Runtime.evaluate", params: [
                    "expression": expr,
                    "returnByValue": true,
                ]) { [weak self, weak pageSess] sendErr in
                    guard let self, let pageSess else { return }
                    self.ioQueue.async {
                        if isBootstrapping {
                            pageSess.bootstrapInFlight = false
                            if sendErr == nil {
                                pageSess.needsBootstrapJS = false
                            }
                        }
                        if sendErr == nil {
                            pageSess.lastSentSpriteKey = spriteScope
                            if attachCSS {
                                pageSess.lastSentCSSLoaded = true
                            }
                        } else {
                            pageSess.lastSentSpriteKey = ""
                            if isBootstrapping {
                                pageSess.needsBootstrapJS = true
                            }
                        }
                    }
                }
            }
        }
    }

    private func handleUnavailableBridgeLocked() {
        if self.isConnected {
            self.disconnectLocked()
        } else if !self.didPublishStandaloneStatus {
            self.didPublishStandaloneStatus = true
            self.emitBridgeState(
                connected: false,
                statusText: "桌面独立态（点击菜单栏或启动台 PrismPet 即可激活框内舞台）"
            )
        }
    }

    private func loadCachedAssetLocked(url: URL, cache: inout CachedTextAsset?) -> String? {
        let mdate = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        if let hit = cache, hit.modDate == mdate {
            return hit.content
        }
        guard let str = try? String(contentsOf: url, encoding: .utf8) else {
            return cache?.content
        }
        cache = CachedTextAsset(modDate: mdate, content: str)
        return str
    }

    func pushCustomImportPreview(frames: [String: String], error: String?) {
        ioQueue.async { [weak self] in
            guard let self, self.isConnected else { return }
            var payload: [String: Any] = ["frames": frames]
            if let error, !error.isEmpty { payload["error"] = error }
            guard let data = try? JSONSerialization.data(withJSONObject: payload),
                  let json = String(data: data, encoding: .utf8) else { return }
            let js = "if(window.__PrismPetRuntime&&typeof window.__PrismPetRuntime.onCustomImportPreview==='function'){window.__PrismPetRuntime.onCustomImportPreview(\(json));}"
            for pageSess in self.pageSessions.values {
                self.sendCDPLocked(sock: pageSess.socket, method: "Runtime.evaluate", params: [
                    "expression": js,
                    "returnByValue": true,
                ])
            }
        }
    }

    func pushMoodToDialog(mood: PetMood, bubbleText: String?, targetConversationId: String? = nil) {
        ioQueue.async { [weak self] in
            guard let self, self.isConnected else { return }
            let mStr = Self.jsonStr(mood.rawValue)
            let bStr = Self.jsonStr(bubbleText ?? "")
            let js = "if(typeof window.__prismPetMood==='function'){window.__prismPetMood(\(mStr),\(bStr));}"
            for pageSess in self.pageSessions.values {
                if let target = targetConversationId, !target.isEmpty,
                   let active = pageSess.activeCascadeId, !active.isEmpty,
                   active != target {
                    continue
                }
                self.sendCDPLocked(sock: pageSess.socket, method: "Runtime.evaluate", params: [
                    "expression": js,
                    "returnByValue": true,
                ])
            }
        }
    }

    // MARK: - Persistent Per-Page Socket Lifecycle

    private func attachPageSessionLocked(wsURL: URL) {
        let pid = ProcessInfo.processInfo.processIdentifier
        let seq = nextSessionSeq
        nextSessionSeq &+= 1
        let bindName = "__ppBridge_\(pid)_\(seq)"

        let pageSess = PageSession(wsURL: wsURL, bindingName: bindName)
        pageSessions[wsURL] = pageSess
        pageSess.socket.resume()

        sendCDPLocked(sock: pageSess.socket, method: "Runtime.enable", params: [:])
        sendCDPLocked(sock: pageSess.socket, method: "Runtime.addBinding", params: ["name": bindName])

        receiveLoop(pageSess: pageSess)
    }

    private func sendCDPLocked(
        sock: URLSessionWebSocketTask,
        method: String,
        params: [String: Any],
        onSent: ((Error?) -> Void)? = nil
    ) {
        nextId &+= 1
        let msg: [String: Any] = ["id": nextId, "method": method, "params": params]
        guard let data = try? JSONSerialization.data(withJSONObject: msg),
              let str = String(data: data, encoding: .utf8) else { return }
        sock.send(.string(str)) { err in
            onSent?(err)
        }
    }

    private func receiveLoop(pageSess: PageSession) {
        pageSess.socket.receive { [weak self] result in
            guard let self else { return }
            self.ioQueue.async { [weak self] in
                guard let self else { return }
                switch result {
                case .success(let message):
                    if case .string(let text) = message {
                        self.handleInboundCDPLocked(text, from: pageSess)
                    }
                    if self.pageSessions[pageSess.wsURL] === pageSess {
                        self.receiveLoop(pageSess: pageSess)
                    }
                case .failure:
                    if self.pageSessions[pageSess.wsURL] === pageSess {
                        pageSess.close()
                        self.pageSessions.removeValue(forKey: pageSess.wsURL)
                        if self.pageSessions.isEmpty && self.isConnected {
                            self.isConnected = false
                            self.didPublishStandaloneStatus = false
                            self.emitBridgeState(connected: false, statusText: "连接断开（桌面宠已接管）")
                        }
                    }
                }
            }
        }
    }

    private func handleInboundCDPLocked(_ text: String, from pageSess: PageSession) {
        // Fast pre-filter avoiding JSON parse on unrelated Runtime events
        let maybeMissing = text.contains("PP_MISSING_RUNTIME")
            || text.contains("PP_NOT_WORKBENCH")
            || text.contains("Runtime.executionContextCleared")
            || text.contains("exceptionDetails")
        let maybeIPC = text.contains(pageSess.bindingName) || text.contains("__PRISMPET_IPC__")
        guard maybeMissing || maybeIPC else { return }

        guard let data = text.data(using: .utf8),
              let obj = try? JSONSerialization.jsonObject(with: data) as? [String: Any] else {
            return
        }

        let method = obj["method"] as? String
        let evalResult = obj["result"] as? [String: Any]
        let evalStringValue = (evalResult?["result"] as? [String: Any])?["value"] as? String
        if evalStringValue == "PP_NOT_WORKBENCH" {
            if self.ignoredNonWorkbenchURLs.count >= 32 {
                self.ignoredNonWorkbenchURLs.removeAll()
            }
            self.ignoredNonWorkbenchURLs.insert(pageSess.wsURL)
            if self.pageSessions[pageSess.wsURL] === pageSess {
                pageSess.close()
                self.pageSessions.removeValue(forKey: pageSess.wsURL)
                if self.pageSessions.isEmpty && self.isConnected {
                    self.isConnected = false
                    self.didPublishStandaloneStatus = false
                    self.handleUnavailableBridgeLocked()
                }
            }
            return
        }

        let hasEvalException = evalResult?["exceptionDetails"] != nil
        if method == "Runtime.executionContextCleared"
            || hasEvalException
            || evalStringValue == "PP_MISSING_RUNTIME" {
            if !pageSess.needsBootstrapJS && !pageSess.bootstrapInFlight {
                pageSess.needsBootstrapJS = true
                pageSess.lastSentCSSLoaded = false
                pageSess.lastSentSpriteKey = ""
                pageSess.lastHandledSeq = -1
                bus.publish(.webBootstrapRequested)
            }
            return
        }

        guard let method,
              let params = obj["params"] as? [String: Any] else {
            return
        }

        var payloadStr: String? = nil

        if method == "Runtime.bindingCalled",
           (params["name"] as? String) == pageSess.bindingName {
            payloadStr = params["payload"] as? String
        } else if method == "Runtime.consoleAPICalled",
                  let args = params["args"] as? [[String: Any]],
                  args.count >= 2,
                  (args[0]["value"] as? String) == "__PRISMPET_IPC__" {
            payloadStr = args[1]["value"] as? String
        }

        guard let rawPayload = payloadStr,
              let pData = rawPayload.data(using: .utf8),
              let payload = try? JSONSerialization.jsonObject(with: pData) as? [String: Any],
              let type = payload["type"] as? String else {
            return
        }

        // Deduplicate dual-channel packets (monotonic `<=` prevents out-of-order double execution!)
        if let seq = payload["_seq"] as? Int {
            if seq <= pageSess.lastHandledSeq { return }
            pageSess.lastHandledSeq = seq
        }

        switch type {
        case "awaiting":
            let kind = (payload["kind"] as? String) ?? "permission"
            bus.publish(.awaitingUserAction(kind: kind))
        case "activeCascade":
            if let rawCid = payload["cid"] as? String {
                let cid = rawCid.trimmingCharacters(in: .whitespacesAndNewlines)
                if pageSess.activeCascadeId != cid {
                    pageSess.activeCascadeId = cid
                    bus.publish(.activeCascadeChanged(cid))
                }
            }
        case "typingBatch":
            let k = (payload["keys"] as? Int) ?? 0
            let c = (payload["chars"] as? Int) ?? 0
            bus.publish(.typingStatsBatch(keystrokes: k, typedChars: c))
        case "uiTurn":
            bus.publish(.uiTurnCompleted)
        case "requestStats":
            let force = (payload["force"] as? Bool) ?? false
            bus.publish(.statsRefreshRequested(forceQuota: force))
        case "updateConfig":
            if let patch = payload["patch"] as? [String: Any] {
                bus.publish(.webConfigPatchRequested(patch))
            }
        case "previewMood":
            if let raw = payload["mood"] as? String, let m = PetMood(rawValue: raw) {
                bus.publish(.previewMoodRequested(m))
            }
        case "checkForUpdates":
            bus.publish(.checkForUpdatesRequested)
        case "openCustomImporter":
            bus.publish(.openCustomImporterRequested)
        case "renameCustomPet":
            if let id = payload["id"] as? String, let name = payload["name"] as? String {
                bus.publish(.renameCustomPetRequested(id: id, name: name))
            }
        case "deleteCustomPet":
            if let id = payload["id"] as? String {
                bus.publish(.deleteCustomPetRequested(id: id))
            }
        case "previewCustomImport":
            let mode = (payload["mode"] as? String) ?? "sheet"
            let images = (payload["images"] as? [String]) ?? []
            bus.publish(.previewCustomImportRequested(mode: mode, images: images))
        case "saveCustomImport":
            let name = (payload["name"] as? String) ?? ""
            let frames = (payload["frames"] as? [String: String]) ?? [:]
            let flips = (payload["flips"] as? [String]) ?? []
            bus.publish(.saveCustomImportRequested(name: name, frames: frames, flips: flips))
        case "pianoNotes":
            if let rawRows = payload["notes"] as? [[Any]] {
                var parsed: [[Int]] = []
                parsed.reserveCapacity(min(12, rawRows.count))
                for row in rawRows.prefix(12) {
                    let ints = row.compactMap { ($0 as? Int) ?? ($0 as? NSNumber)?.intValue }
                    if ints.count >= 2 {
                        parsed.append(ints)
                    }
                }
                if !parsed.isEmpty {
                    bus.publish(.playPianoNotes(parsed))
                }
            }
        default:
            break
        }
    }

    // MARK: - State JSON Serialization (Zero `DispatchQueue.main.sync` on `ioQueue`!)

    private func buildBaseSyncStateDict(
        config: PetConfig,
        officialQuota: OfficialGeminiQuota?,
        statsSummary: [String: Any]?,
        hostState: HostWindowState,
        systemIsDark: Bool,
        availableUpdateVersion: String?
    ) -> [String: Any] {
        let resolvedTheme = config.themeMode.resolvedSlug(systemIsDark: systemIsDark)
        let isDarkPalette = config.themeMode.isDarkPalette(systemIsDark: systemIsDark)
        let accentHex = isDarkPalette ? config.accentTone.darkHex : config.accentTone.lightHex

        let customPets = CustomPetImporter.listCustomSkins()
        let customById = Dictionary(uniqueKeysWithValues: customPets.map { ($0.id, $0) })
        let owner = config.trimmedOwnerName
        let mainNick: String
        var greetings: [String]
        if !config.mainCustomPetId.isEmpty, let cm = customById[config.mainCustomPetId] {
            let overrideNick = (config.petNicknames[cm.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            mainNick = overrideNick.isEmpty ? cm.name : overrideNick
            greetings = [
                "\(mainNick)在这里陪着你 ✦",
                "今天也要元气满满哦~",
                "摸摸头，\(mainNick)干劲十足！",
            ]
        } else {
            mainNick = config.nickname(for: config.species)
            greetings = config.species.shortGreetings
        }
        if !owner.isEmpty {
            greetings.insert("\(owner)摸摸~ \(mainNick)最开心啦 ♥", at: 0)
            greetings.append("\(owner)加油，\(mainNick)一直陪着你 ✦")
        }
        if config.lateNightGreeting {
            let hr = Calendar.current.component(.hour, from: Date())
            if hr >= 23 || hr <= 4 {
                let prefix = owner.isEmpty ? "" : "\(owner)，"
                greetings.append("\(prefix)夜深啦，\(mainNick)陪你收完尾就早点睡哦 🌙")
            }
        }

        var resolvedNicknames: [String: String] = [:]
        var companionGreetings: [String: [String]] = [:]
        for sp in PetSpecies.allCases {
            resolvedNicknames[sp.rawValue] = config.nickname(for: sp)
        }
        for sp in config.activeSquad {
            companionGreetings[sp.rawValue] = sp.shortGreetings
        }
        for cp in customPets {
            let overrideNick = (config.petNicknames[cp.id] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
            let cName = overrideNick.isEmpty ? cp.name : overrideNick
            resolvedNicknames[cp.id] = cName
            companionGreetings[cp.id] = [
                "\(cName)在这里陪着你 ✦",
                "嗨，我是\(cName)~",
                "加油呀，\(cName)看好你！",
            ]
        }

        let isZenMuted = config.focusMute || (config.autoMirrorMute && hostState.isScreenMirrored)
        let dailyAutoAcc = (statsSummary?["dailyAutoAccessory"] as? String)
            ?? (statsSummary?["highestAccessory"] as? String)
            ?? "clover"
        let equippedAccessory: String
        switch config.accessoryMode {
        case .none:
            equippedAccessory = "none"
        case .auto:
            equippedAccessory = dailyAutoAcc
        default:
            equippedAccessory = config.accessoryMode.rawValue
        }

        let sendShortcut = readHostSendShortcutLocked()
        let iconSpec = AppIconSpec.resolve(config: config, systemIsDark: systemIsDark)
        let appIconPreview = AppIconManager.shared.previewDataURI(for: iconSpec) ?? ""

        let customSkinList: [[String: String]] = customPets.map { cp in
            var entry: [String: String] = ["id": cp.id, "name": resolvedNicknames[cp.id] ?? cp.name]
            if let thumb = SpriteCoordinator.shared.customIdleThumbnailDataURI(skinId: cp.id) {
                entry["preview"] = thumb
            }
            return entry
        }
        var dict: [String: Any] = [
            "hostKind": host.rawValue,
            "species": config.mainSpeciesKey,
            "builtInSpecies": config.species.rawValue,
            "mainCustomPetId": config.mainCustomPetId,
            "customCompanions": config.customCompanions,
            "sendShortcut": sendShortcut,
            "iconStyle": config.iconStyle.rawValue,
            "iconSpecies": config.iconSpecies,
            "iconCrown": config.iconCrown,
            "showDockIcon": config.showDockIcon,
            "launchAtLogin": config.launchAtLogin,
            "resolvedIconSpecies": iconSpec.species.rawValue,
            "resolvedIconLight": iconSpec.isLightKeycap,
            "appIconPreview": appIconPreview,
            "companions": config.activeSquadKeys.dropFirst().map { $0 },
            "builtInCompanions": config.companions.map(\.rawValue),
            "squadFormation": config.squadFormation.rawValue,
            "ownerName": owner,
            "petNicknames": config.petNicknames,
            "resolvedNicknames": resolvedNicknames,
            "companionGreetings": companionGreetings,
            "detailTier": config.detailTier.rawValue,
            "artStyle": config.artStyle.rawValue,
            "availableArtStyles": PetArtStyle.builtInStyles.filter(\.isBuiltInAvailable).map(\.rawValue),
            "customSkins": customSkinList,
            "isPixelated": config.detailTier.isPixelated,
            "carrierMode": config.carrierMode.rawValue,
            "musicVisualizer": config.musicVisualizer.rawValue,
            "petScale": config.petScale,
            "themeMode": config.themeMode.rawValue,
            "resolvedTheme": resolvedTheme,
            "isDarkPalette": isDarkPalette,
            "accentTone": config.accentTone.rawValue,
            "accentHex": accentHex,
            "accessoryMode": config.accessoryMode.rawValue,
            "milestoneTheme": config.milestoneTheme.rawValue,
            "equippedAccessory": equippedAccessory,
            "petVisible": config.petVisible,
            "showPerimeterRing": config.showPerimeterRing,
            "socialTheater": config.socialTheater,
            "deepThemeCards": config.deepThemeCards,
            "focusMute": config.focusMute,
            "autoMirrorMute": config.autoMirrorMute,
            "isScreenMirrored": hostState.isScreenMirrored,
            "isHostFrontmost": hostState.frontmostHost == host,
            "isZenMuted": isZenMuted,
            "showBubbles": config.showBubbles,
            "showFooterHUD": config.showFooterHUD,
            "showMenuBarPercent": config.showMenuBarPercent,
            "dialogInteraction": config.dialogInteraction,
            "approvalAlert": config.approvalAlert,
            "contextAlert80": config.contextAlert80,
            "vitalityLink": config.vitalityLink,
            "soundAlert": config.soundAlert,
            "pianoSound": config.pianoSound,
            "pianoSoundMode": config.pianoSoundMode.rawValue,
            "lowBatterySaver": config.lowBatterySaver,
            "lateNightGreeting": config.lateNightGreeting,
            "statsEnabled": config.statsEnabled,
            "availableUpdateVersion": availableUpdateVersion ?? "",
            "greetings": greetings,
        ]

        if let stats = statsSummary {
            dict["statsSummary"] = stats
        }

        if let q = officialQuota {
            var qDict: [String: Any] = [
                "fiveHourRemainingPct": q.fiveHourRemainingPct,
            ]
            if let iso5 = q.fiveHourResetISO {
                qDict["fiveHourResetISO"] = iso5
            }
            if let cd5 = q.fiveHourResetCountdown() {
                qDict["fiveHourResetLabel"] = cd5
            }
            if let wp = q.weeklyRemainingPct {
                qDict["weeklyRemainingPct"] = wp
            }
            if let isow = q.weeklyResetISO {
                qDict["weeklyResetISO"] = isow
            }
            if let cdw = q.weeklyResetCountdown() {
                qDict["weeklyResetLabel"] = cdw
            }
            if host == .antigravity {
                dict["geminiQuota"] = qDict
            }
        }

        return dict
    }

    private static func serializeWindowSyncStateJSON(
        baseDict: [String: Any],
        metrics: ConversationMetrics?,
        activeCascadeId: String?,
        squadSprites: [String: [String: String]]?,
        milestoneProps: [String: [String: String]]?,
        cssText: String?
    ) -> String {
        var dict = baseDict
        dict["activeCascadeId"] = activeCascadeId ?? ""

        if let m = metrics {
            dict["metrics"] = [
                "cid": m.conversationId,
                "pct": m.contextPercentInt,
                "usedLabel": ConversationMetrics.formatTokens(m.contextUsedTokens),
                "cacheLabel": String(format: "%.0f%%", m.cacheHitPercent),
                "lastOutLabel": ConversationMetrics.formatTokens(m.lastOutputTokens),
                "totalOutLabel": ConversationMetrics.formatTokens(m.totalOutputTokens),
                "vitality": m.vitality.rawValue,
            ]
        } else if activeCascadeId == nil || activeCascadeId == "" {
            dict["metrics"] = NSNull()
        }

        if let squadSprites {
            dict["squadSprites"] = squadSprites
        }
        if let milestoneProps {
            dict["milestoneProps"] = milestoneProps
        }
        if let cssText {
            dict["css"] = cssText
        }

        guard let data = try? JSONSerialization.data(withJSONObject: dict),
              let str = String(data: data, encoding: .utf8) else {
            return "{}"
        }
        return str
    }

    private func readHostSendShortcutLocked() -> String {
        if host != .antigravity { return "enter" }
        let url = Self.hostAppStorageURL
        let mdate = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
        if let hit = cachedSendShortcut, hit.modDate == mdate {
            return hit.value
        }
        var resolved = "enter"
        if let data = try? Data(contentsOf: url),
           let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
           let raw = root["sendMessageShortcut"] as? String,
           !raw.isEmpty {
            resolved = raw
        }
        cachedSendShortcut = (mdate, resolved)
        return resolved
    }

    // MARK: - Loopback Discovery Helpers

    private func readActivePort() -> (port: Int, modDate: Date?)? {
        for url in host.portFileURLs {
            let mdate = (try? url.resourceValues(forKeys: [.contentModificationDateKey]))?.contentModificationDate
            guard let text = try? String(contentsOf: url, encoding: .utf8) else { continue }
            let first = text.components(separatedBy: .newlines).first?.trimmingCharacters(in: .whitespacesAndNewlines) ?? ""
            if let port = Int(first), port > 0 && port < 65536 {
                return (port, mdate)
            }
        }
        return nil
    }

    private static func fetchPageWebSockets(port: Int) -> [URL]? {
        guard let url = URL(string: "http://127.0.0.1:\(port)/json/list") else { return nil }
        var req = URLRequest(url: url)
        req.timeoutInterval = 1.5
        req.setValue("close", forHTTPHeaderField: "Connection")
        let sem = DispatchSemaphore(value: 0)
        var urls: [URL]? = nil

        URLSession.shared.dataTask(with: req) { data, _, error in
            defer { sem.signal() }
            guard error == nil,
                  let data,
                  let list = try? JSONSerialization.jsonObject(with: data) as? [[String: Any]] else { return }
            var found: [URL] = []
            for item in list {
                let type = (item["type"] as? String) ?? ""
                let pageURL = (item["url"] as? String) ?? ""
                let ws = (item["webSocketDebuggerUrl"] as? String) ?? ""
                guard !ws.isEmpty,
                      Self.isCandidateWorkbenchTarget(type: type, pageURL: pageURL),
                      let u = URL(string: ws) else {
                    continue
                }
                found.append(u)
            }
            urls = found
        }.resume()
        _ = sem.wait(timeout: .now() + 1.8)
        return urls
    }

    /// Filters out Electron internal helper pages (`data:text/html` loadingOverlay/splash/wizard,
    /// `about:blank` scriptJail, `plugin://` MCP views, and external webview browser tabs) before opening sockets.
    static func isCandidateWorkbenchTarget(type: String, pageURL: String) -> Bool {
        guard type == "page", !pageURL.isEmpty else { return false }
        let lower = pageURL.lowercased()
        if lower.hasPrefix("about:")
            || lower.hasPrefix("data:")
            || lower.hasPrefix("blob:")
            || lower.hasPrefix("devtools://")
            || lower.hasPrefix("chrome-extension://")
            || lower.hasPrefix("plugin://")
            || lower.contains("vscode-webview") {
            return false
        }
        if lower.hasPrefix("http://") || lower.hasPrefix("https://") {
            guard let host = URL(string: pageURL)?.host?.lowercased() else { return false }
            return host == "127.0.0.1" || host == "localhost" || host == "::1"
        }
        return lower.hasPrefix("file://") || lower.hasPrefix("vscode-file://") || lower.hasPrefix("dsh-app://")
    }

    private static func jsonStr(_ s: String) -> String {
        guard let data = try? JSONSerialization.data(withJSONObject: [s]),
              let arr = String(data: data, encoding: .utf8),
              arr.count >= 2 else { return "\"\"" }
        return String(arr.dropFirst().dropLast())
    }
}
