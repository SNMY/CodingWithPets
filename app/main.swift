import AppKit
import Darwin
import Foundation

/// Top-level Application Coordinator wiring decoupled services exclusively via EventBus.
final class AppCoordinator: NSObject, NSApplicationDelegate {
    private let bus = EventBus()
    private var config: PetConfig = PetConfig.load()
    private let metricsService = TranscriptMetricsService()
    private let quotaService = OfficialQuotaService()
    private let statsStore = StatsStore()
    private let windowTracker = WindowTracker()
    private let udpServer = EventServer()

    private var hostClients: [HostAppKind: CDPClient] = [:]
    private var desktopPet: DesktopPetWindow!
    private var menuBar: MenuBarController!
    private var didFinishBootstrap: Bool = false

    private var latestMetrics: ConversationMetrics?
    private var warned80ConversationId: String?
    private var lastSyncedFrontmostHost: HostAppKind? = nil
    private var lastSyncedMirrored: Bool = false
    private var pendingOneTimeUpdateTag: String? = nil

    func applicationDidFinishLaunching(_ notification: Notification) {
        NSApp.setActivationPolicy(config.showDockIcon ? .regular : .accessory)
        if AppLifecycleManager.shared.promptMoveToApplicationsIfNeeded() {
            return
        }
        // Smooth single-instance takeover: gracefully quit any older running PrismPet before binding UDP 47831
        AppLifecycleManager.terminateOtherRunningInstances()
        didFinishBootstrap = true
        PowerMonitor.startMonitoringIfNeeded()

        let frontendURL = Self.resolveResource("prism-frontend.js", fallbackRel: "dist/prism-frontend.js")
        let cssURL = Self.resolveResource("prism-lite.css", fallbackRel: "theme/prism-lite.css")

        desktopPet = DesktopPetWindow(config: config)
        menuBar = MenuBarController(bus: bus, initialConfig: config)
        for kind in HostAppKind.allCases {
            let client = CDPClient(
                host: kind,
                bus: bus,
                frontendJSURL: frontendURL,
                cssURL: cssURL,
                publishBridgeEvents: (kind == .antigravity)
            )
            client.onConnectionChanged = { [weak self] connected, statusText in
                guard let self else { return }
                self.menuBar.update(
                    hostConnected: (kind, connected),
                    bridgeStatus: (kind == .antigravity) ? statusText : nil
                )
                self.syncDesktopPetBridgeFlag()
            }
            hostClients[kind] = client
        }
        if let cachedQuota = quotaService.latestQuota {
            desktopPet.updateOfficialQuota(cachedQuota)
            menuBar.update(officialQuota: cachedQuota)
        }

        desktopPet.onDesktopPositionSaved = { [weak self] rx, yo, did in
            guard let self else { return }
            self.config.desktopXRatio = rx
            self.config.desktopYOffset = yo
            self.config.desktopDisplayID = did
            self.menuBar.update(config: self.config)
            self.config.saveAsync()
        }
        desktopPet.onRequestContextMenu = { [weak self] view, ev in
            self?.menuBar.popUpContextMenu(in: view, with: ev)
        }
        desktopPet.onUpdateBubbleClicked = { [weak self] in
            self?.bus.publish(.checkForUpdatesRequested)
        }

        wireEventBus()

        windowTracker.onStateChange = { [weak self] state in
            guard let self else { return }
            self.desktopPet.updateHostState(state)
            self.syncDesktopPetBridgeFlag()
            let activeNeedsConnect = state.frontmostHost.map { !(self.hostClients[$0]?.isConnected ?? false) } ?? false
            let focusOrMirrorChanged = (state.frontmostHost != self.lastSyncedFrontmostHost)
                || (state.isScreenMirrored != self.lastSyncedMirrored)
                || activeNeedsConnect
            if focusOrMirrorChanged {
                self.lastSyncedFrontmostHost = state.frontmostHost
                self.lastSyncedMirrored = state.isScreenMirrored
                if self.isEffectiveZenMute {
                    NativePianoSampler.shared.stopImmediate()
                }
                if state.frontmostHost == .antigravity && self.quotaService.shouldRefreshOnFocus {
                    self.triggerOfficialQuotaRefresh(force: false)
                }
                if state.isAntigravityFrontmost {
                    self.triggerPassiveUpdateCheckIfNeeded()
                }
                self.syncWeb(discoverTargets: state.isAntigravityFrontmost)
                self.deliverPendingOneTimeUpdateNudgeIfReady()
            }
        }
        windowTracker.onHostDidLaunchImmediately = { [weak self] kind, app in
            self?.handleExternalHostDidLaunch(kind, app: app)
        }
        windowTracker.onAntigravityLaunched = { [weak self] in
            guard let self else { return }
            self.triggerOfficialQuotaRefresh(force: false)
            self.syncWeb(discoverTargets: true, forceFullPayload: true)
            // Cold Electron boots (especially Trae CN) may write DevToolsActivePort before creating
            // the workbench page target; schedule one quiet follow-up probe 3s later.
            DispatchQueue.main.asyncAfter(deadline: .now() + 3.0) { [weak self] in
                guard let self else { return }
                let anyUnconnectedRunning = HostAppKind.allCases.contains { kind in
                    Self.findRunningHost(kind) != nil && self.hostClients[kind]?.isConnected != true
                }
                if anyUnconnectedRunning {
                    self.syncWeb(discoverTargets: true, forceFullPayload: true)
                }
            }
        }
        windowTracker.start()
        lastSyncedFrontmostHost = windowTracker.state.frontmostHost
        lastSyncedMirrored = windowTracker.state.isScreenMirrored
        desktopPet.updateHostState(windowTracker.state)

        // If user is currently outside Antigravity (or in `.desktopOnly`), show desktop pet immediately;
        // if inside Antigravity (`.relay` / `.inDialogOnly`), let initial CDP attach finish first so NSPanel
        // is NEVER allocated (~25 MB saved) and never flashes a ghost desktop pet on launch!
        if config.carrierMode == .desktopOnly || !windowTracker.state.isAntigravityFrontmost {
            desktopPet.enableArbitration()
        } else {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
                self?.desktopPet.enableArbitration()
            }
        }

        udpServer.onEvent = { [weak self] ev in
            self?.bus.publish(.hookReceived(ev))
        }
        udpServer.start()

        DistributedNotificationCenter.default().addObserver(
            self,
            selector: #selector(onSystemAppearanceChanged),
            name: Notification.Name("AppleInterfaceThemeChangedNotification"),
            object: nil
        )

        let launchedInBackground = CommandLine.arguments.contains("--background")
        syncAppIcon()

        // Sync embedded plugin & LaunchAgent off main thread BEFORE first host activation so brand-new installs pick up hooks.json on boot 1!
        AppLifecycleManager.shared.syncEmbeddedPluginAndLoginItemAsync(config: config) { [weak self] in
            guard let self else { return }
            self.metricsService.readMetricsDetailedAsync(transcriptPath: nil, conversationId: nil) { [weak self] res in
                guard let self else { return }
                if let m = res.displayMetrics {
                    self.latestMetrics = m
                    self.desktopPet.updateMetrics(m)
                    self.menuBar.update(metrics: m)
                }
                self.syncWeb(discoverTargets: true, forceFullPayload: true) { [weak self] in
                    guard let self else { return }
                    self.desktopPet.enableArbitration()
                    if !launchedInBackground {
                        self.activatePreferredOrRunningHost()
                    }
                }
            }
        }
        triggerOfficialQuotaRefresh(force: true)
        DispatchQueue.main.asyncAfter(deadline: .now() + 6.0) { [weak self] in
            self?.triggerPassiveUpdateCheckIfNeeded()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        activatePreferredOrRunningHost()
        return true
    }

    private func triggerOfficialQuotaRefresh(force: Bool = false) {
        quotaService.refreshIfNeeded(force: force) { [weak self] quota in
            self?.bus.publish(.officialQuotaUpdated(quota))
        }
    }

    private func triggerPassiveUpdateCheckIfNeeded() {
        guard AppLifecycleManager.shared.shouldPerformPassiveUpdateCheck else { return }
        AppLifecycleManager.shared.checkForUpdatesSilently(config: config) { [weak self] detectedTag in
            if let tag = detectedTag, !tag.isEmpty {
                self?.bus.publish(.availableUpdateDetected(tag))
            }
        }
    }

    /// Delivers the proactive Pet Update Speech Bubble STRICTLY ONCE per new remote version.
    /// Waits if the user is currently in Focus/Mirror Zen Mute or no pet carrier is visible yet,
    /// then immediately persists `lastNotifiedUpdateVersion` so the user is never nagged a second time.
    private func deliverPendingOneTimeUpdateNudgeIfReady() {
        guard let tag = pendingOneTimeUpdateTag, !tag.isEmpty else { return }
        guard AppLifecycleManager.shouldNotifyOnce(
            remoteTag: tag,
            currentVersion: AppLifecycleManager.currentVersionString,
            lastNotifiedVersion: config.lastNotifiedUpdateVersion
        ) else {
            pendingOneTimeUpdateTag = nil
            return
        }
        guard config.petVisible, !isEffectiveZenMute else { return }

        let inDialogLive = hostClients.values.contains(where: \.isConnected) && config.carrierMode != .desktopOnly
        let desktopLive = desktopPet.isCurrentlyVisible && config.carrierMode != .inDialogOnly
        guard inDialogLive || desktopLive else { return }

        pendingOneTimeUpdateTag = nil
        config.lastNotifiedUpdateVersion = AppLifecycleManager.makeDailyNotifyToken(remoteTag: tag)
        config.saveAsync()

        let ownerPrefix = config.trimmedOwnerName.isEmpty ? "" : "\(config.trimmedOwnerName)，"
        let nick = config.nickname(for: config.species)
        if desktopLive {
            desktopPet.showUpdateAvailableNudge(versionLabel: tag, ownerPrefix: ownerPrefix, petNickname: nick)
        }
        if inDialogLive {
            let bubble = "[PP_UPDATE:\(tag)]\(ownerPrefix)\(nick)发现新版本 \(tag) 啦！点气泡一键更新 ✦"
            syncWeb(pendingMood: CDPClient.PendingMood(mood: .happy, bubbleText: bubble, targetConversationId: nil))
        }
    }

    private var isEffectiveZenMute: Bool {
        config.focusMute || (config.autoMirrorMute && windowTracker.state.isScreenMirrored)
    }

    private var currentSystemIsDark: Bool {
        NSApp.effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
    }

    private func syncAppIcon() {
        let wantPolicy: NSApplication.ActivationPolicy = config.showDockIcon ? .regular : .accessory
        if NSApp.activationPolicy() != wantPolicy {
            _ = NSApp.setActivationPolicy(wantPolicy)
        }
        AppIconManager.shared.syncAppIconIfNeeded(config: config, systemIsDark: currentSystemIsDark)
    }

    private func syncDesktopPetBridgeFlag() {
        let connectedForFront = windowTracker.state.frontmostHost.flatMap { hostClients[$0]?.isConnected } ?? false
        desktopPet?.updateCDPConnected(connectedForFront)
    }

    private func syncWeb(
        discoverTargets: Bool = false,
        forceFullPayload: Bool = false,
        pendingMood: CDPClient.PendingMood? = nil,
        onCompleted: (() -> Void)? = nil
    ) {
        let stats = statsStore.summaryDictionary()
        let hostState = windowTracker.state
        let isDark = currentSystemIsDark
        let updVer = AppLifecycleManager.shared.availableUpdateVersion
        let front = hostState.frontmostHost

        if let agy = hostClients[.antigravity] {
            agy.syncAll(
                config: config,
                metrics: latestMetrics,
                metricsResolver: { [weak self] cid in
                    self?.metricsService.metrics(forConversationId: cid)
                },
                officialQuota: quotaService.latestQuota,
                statsSummary: stats,
                hostState: hostState,
                systemIsDark: isDark,
                availableUpdateVersion: updVer,
                discoverTargets: discoverTargets && (front == .antigravity || front == nil),
                forceFullPayload: forceFullPayload,
                pendingMood: pendingMood,
                onCompleted: onCompleted
            )
        } else if let onCompleted {
            DispatchQueue.main.async(execute: onCompleted)
        }

        for kind in HostAppKind.allCases where kind != .antigravity {
            guard let client = hostClients[kind] else { continue }
            guard client.isConnected || kind.isInstalled || Self.findRunningHost(kind) != nil else { continue }
            let shouldTouch = client.isConnected || forceFullPayload || (discoverTargets && front == kind)
            guard shouldTouch else { continue }
            client.syncAll(
                config: config,
                metrics: nil,
                metricsResolver: nil,
                officialQuota: nil,
                statsSummary: stats,
                hostState: hostState,
                systemIsDark: isDark,
                availableUpdateVersion: updVer,
                discoverTargets: discoverTargets && (front == kind || forceFullPayload),
                forceFullPayload: forceFullPayload,
                pendingMood: pendingMood
            )
        }
    }

    func applicationWillTerminate(_ notification: Notification) {
        guard didFinishBootstrap else { return }
        NativePianoSampler.shared.stopImmediate()
        statsStore.saveNow()
        for client in hostClients.values {
            client.disconnect()
        }
        windowTracker.stop()
        udpServer.stop()
    }

    private func wireEventBus() {
        bus.subscribe { [weak self] event in
            guard let self else { return }
            switch event {
            case .configUpdated(let newCfg):
                let prevMode = self.config.pianoSoundMode
                let prevAutoBridge = self.config.autoBridgeOnLaunch
                self.config = newCfg
                if newCfg.autoBridgeOnLaunch != prevAutoBridge {
                    AppLifecycleManager.shared.syncTraeArgvJSONAsync(enabled: newCfg.autoBridgeOnLaunch)
                }
                if newCfg.pianoSoundMode != .grand || self.isEffectiveZenMute {
                    NativePianoSampler.shared.stopImmediate()
                } else if prevMode != .grand && newCfg.pianoSoundMode == .grand {
                    NativePianoSampler.shared.playPreviewChord()
                }
                self.desktopPet.updateConfig(newCfg)
                self.menuBar.update(config: newCfg)
                self.syncAppIcon()
                AppLifecycleManager.shared.syncLaunchAtLoginAsync(enabled: newCfg.launchAtLogin)
                self.syncWeb()
                self.deliverPendingOneTimeUpdateNudgeIfReady()

            case .webConfigPatchRequested(let patch):
                var next = self.config
                next.applyPatch(patch)
                self.config = next
                if next.pianoSoundMode != .grand || self.isEffectiveZenMute {
                    NativePianoSampler.shared.stopImmediate()
                }
                // Push updated state & newly requested companion sprites to Web immediately (<8ms),
                // then persist config JSON asynchronously off the main thread!
                self.syncWeb()
                self.desktopPet.updateConfig(next)
                self.menuBar.update(config: next)
                self.syncAppIcon()
                AppLifecycleManager.shared.syncLaunchAtLoginAsync(enabled: next.launchAtLogin)
                next.saveAsync()
                self.deliverPendingOneTimeUpdateNudgeIfReady()

            case .playPianoNotes(let notes):
                guard self.config.pianoSoundMode == .grand, !self.isEffectiveZenMute else { return }
                NativePianoSampler.shared.playNotes(notes)

            case .typingStatsBatch(let keys, let chars):
                self.statsStore.recordTypingBatch(keystrokes: keys, typedChars: chars, enabled: self.config.statsEnabled)

            case .uiTurnCompleted:
                self.statsStore.recordUITurn(enabled: self.config.statsEnabled)

            case .statsRefreshRequested(let forceQuota):
                self.triggerOfficialQuotaRefresh(force: forceQuota)
                self.syncWeb(discoverTargets: true)

            case .webBootstrapRequested:
                if self.quotaService.shouldRefreshOnFocus {
                    self.triggerOfficialQuotaRefresh(force: false)
                }
                self.syncWeb(forceFullPayload: true)

            case .officialQuotaUpdated(let quota):
                self.desktopPet.updateOfficialQuota(quota)
                self.menuBar.update(metrics: self.latestMetrics, officialQuota: quota)
                self.syncWeb()

            case .activeCascadeChanged(let cid):
                if cid.isEmpty {
                    self.latestMetrics = nil
                    self.desktopPet.updateMetrics(nil)
                    self.menuBar.update(metrics: nil)
                } else if let m = self.metricsService.metrics(forConversationId: cid) {
                    self.latestMetrics = m
                    self.desktopPet.updateMetrics(m)
                    self.menuBar.update(metrics: m)
                }
                self.syncWeb()

            case .bridgeStateChanged(let connected, let statusText):
                self.syncDesktopPetBridgeFlag()
                self.menuBar.update(hostConnected: (.antigravity, connected), bridgeStatus: statusText)
                if connected {
                    DispatchQueue.main.asyncAfter(deadline: .now() + 0.8) { [weak self] in
                        self?.deliverPendingOneTimeUpdateNudgeIfReady()
                    }
                }

            case .availableUpdateDetected(let tag):
                self.menuBar.update(availableUpdate: tag)
                self.pendingOneTimeUpdateTag = tag
                self.syncWeb()
                self.deliverPendingOneTimeUpdateNudgeIfReady()

            case .hookReceived(let ev):
                self.handleHook(ev)

            case .awaitingUserAction(let kind):
                guard self.config.approvalAlert else { return }
                let ownerPrefix = self.config.trimmedOwnerName.isEmpty ? "" : "\(self.config.trimmedOwnerName)快看！"
                let nick = self.config.nickname(for: self.config.species)
                if kind == "permission" {
                    self.desktopPet.handleHookMood(.awaiting, bubble: "\(ownerPrefix)\(nick)等你点权限确认啦 !")
                    self.playChime("Glass")
                } else if kind == "question" {
                    self.desktopPet.handleHookMood(.awaiting, bubble: "\(ownerPrefix)AI 有选择题请教你 ✦")
                    self.playChime("Tink")
                } else {
                    self.desktopPet.handleHookMood(.idle, bubble: nil)
                }

            case .previewMoodRequested(let mood):
                self.desktopPet.previewMood(mood)
                let label = "预览：\(mood.rawValue)"
                for client in self.hostClients.values where client.isConnected {
                    client.pushMoodToDialog(mood: mood, bubbleText: mood == .sleep ? "" : label)
                }

            case .metricsUpdated(let m):
                self.latestMetrics = m
                self.desktopPet.updateMetrics(m)
                self.menuBar.update(metrics: m)

            case .activateHostRequested(let kind):
                self.activateOrLaunchHost(kind)

            case .checkForUpdatesRequested:
                AppLifecycleManager.shared.checkForUpdatesInteractively(config: self.config) { [weak self] savedSlug in
                    guard let self else { return }
                    self.config.updateRepoSlug = savedSlug
                    self.config.saveAsync()
                    self.menuBar.update(config: self.config)
                }

            case .openCustomImporterRequested:
                CustomPetImporter.presentImporter { [weak self] meta in
                    guard let self else { return }
                    self.config.detailTier = .hd
                    self.config.mainCustomPetId = meta.id
                    self.config.customCompanions.removeAll { $0 == meta.id }
                    self.config.sanitizeCompanions()
                    self.config.saveAsync()
                    self.menuBar.update(config: self.config)
                    self.desktopPet.updateConfig(self.config)
                    self.syncWeb(forceFullPayload: true)
                }

            case .renameCustomPetRequested(let id, let name):
                let clean = name.trimmingCharacters(in: .whitespacesAndNewlines)
                if !clean.isEmpty {
                    _ = CustomPetImporter.renameCustomSkin(id: id, newName: clean)
                    self.config.petNicknames[id] = String(clean.prefix(16))
                    self.config.saveAsync()
                    self.syncWeb(forceFullPayload: true)
                }

            case .deleteCustomPetRequested(let id):
                CustomPetImporter.deleteCustomSkin(id: id)
                if self.config.mainCustomPetId == id { self.config.mainCustomPetId = "" }
                self.config.customCompanions.removeAll { $0 == id }
                self.config.petNicknames.removeValue(forKey: id)
                self.config.sanitizeCompanions()
                self.config.saveAsync()
                self.menuBar.update(config: self.config)
                self.desktopPet.updateConfig(self.config)
                self.syncWeb(forceFullPayload: true)

            case .previewCustomImportRequested(let mode, let images):
                DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                    let decoded = images.compactMap { CustomPetImporter.decodeBase64Image($0) }
                    guard !decoded.isEmpty else {
                        DispatchQueue.main.async {
                            guard let self else { return }
                            for c in self.hostClients.values where c.isConnected {
                                c.pushCustomImportPreview(frames: [:], error: "无法读取图片，请选择 PNG / JPG / WebP。")
                            }
                        }
                        return
                    }
                    let outFrames: [CGImage]
                    if mode == "sheet", let first = decoded.first {
                        outFrames = CustomPetImporter.sliceSpriteSheet(image: first, size: 200)
                    } else {
                        outFrames = CustomPetImporter.normalizeSingleImages(Array(decoded.prefix(6)), size: 200, autoCutout: true)
                    }
                    var map: [String: String] = [:]
                    if mode == "sheet" && outFrames.count == 6 {
                        for (i, pose) in CustomPetImporter.poses.enumerated() {
                            if let uri = CustomPetImporter.encodePreviewPNGDataURI(outFrames[i]) { map[pose] = uri }
                        }
                    } else {
                        for (i, cg) in outFrames.enumerated() where i < CustomPetImporter.poses.count {
                            if let uri = CustomPetImporter.encodePreviewPNGDataURI(cg) { map[CustomPetImporter.poses[i]] = uri }
                        }
                        if map["idle"] == nil, let firstURI = map.values.first { map["idle"] = firstURI }
                    }
                    DispatchQueue.main.async {
                        guard let self else { return }
                        for c in self.hostClients.values where c.isConnected {
                            c.pushCustomImportPreview(frames: map, error: map.isEmpty ? "切图失败，请确认图片清晰且为纯白或透明底。" : nil)
                        }
                    }
                }

            case .saveCustomImportRequested(let name, let frames, let flips):
                DispatchQueue.global(qos: .userInitiated).async { [weak self] in
                    var cgMap: [String: CGImage] = [:]
                    for (pose, uri) in frames {
                        if let cg = CustomPetImporter.decodeBase64Image(uri) { cgMap[pose] = cg }
                    }
                    guard let meta = CustomPetImporter.saveCustomSkin(name: name, frames: cgMap, flips: Set(flips)) else { return }
                    DispatchQueue.main.async {
                        guard let self else { return }
                        self.config.petNicknames[meta.id] = meta.name
                        self.config.customCompanions.append(meta.id)
                        self.config.sanitizeCompanions()
                        self.config.saveAsync()
                        self.menuBar.update(config: self.config)
                        self.desktopPet.updateConfig(self.config)
                        self.syncWeb(forceFullPayload: true)
                    }
                }

            case .uninstallAppRequested:
                AppLifecycleManager.shared.promptAndUninstall { [weak self] done in
                    guard let self else { done(); return }
                    NativePianoSampler.shared.stopImmediate()
                    self.statsStore.saveNow()
                    var hiddenCfg = self.config
                    hiddenCfg.petVisible = false
                    self.desktopPet.updateConfig(hiddenCfg)
                    self.windowTracker.stop()
                    self.udpServer.stop()
                    let g = DispatchGroup()
                    for client in self.hostClients.values {
                        g.enter()
                        client.teardownRemoteUIAndDisconnect { g.leave() }
                    }
                    g.notify(queue: .main, execute: done)
                }
            }
        }
    }

    private func handleHook(_ ev: AgentHookEvent) {
        metricsService.readMetricsDetailedAsync(transcriptPath: ev.transcriptPath, conversationId: ev.conversationId) { [weak self] res in
            self?.applyHookMetricsResult(ev: ev, res: res)
        }
    }

    private func applyHookMetricsResult(ev: AgentHookEvent, res: TranscriptMetricsService.ReadResult) {
        statsStore.recordHookActivity(
            stepKey: res.rawHookStepKey,
            inputTokens: res.rawHookInputTokens,
            cacheTokens: res.rawHookCacheTokens,
            outputTokens: res.rawHookOutputTokens,
            enabled: config.statsEnabled
        )

        // Strict Subagent Isolation: background subagents never play false "Pop" completion chimes,
        // wake the Desktop Pet, or broadcast bubbles across unrelated Antigravity windows!
        guard res.isPrimaryConversation else {
            if let m = res.displayMetrics {
                latestMetrics = m
            }
            if ev.event == "Stop" {
                triggerOfficialQuotaRefresh(force: false)
            }
            return
        }

        let owner = config.trimmedOwnerName
        let ownerCall = owner.isEmpty ? "" : "\(owner)，"
        let nick = config.nickname(for: config.species)
        let targetCid = res.displayMetrics?.conversationId
        var newlyCrossed80 = false

        if let m = res.displayMetrics {
            latestMetrics = m
            desktopPet.updateMetrics(m)
            menuBar.update(metrics: m)

            if m.contextPercentInt < 80, warned80ConversationId == m.conversationId {
                warned80ConversationId = nil
            }
            if config.contextAlert80 && m.contextPercentInt >= 80 && warned80ConversationId != m.conversationId {
                warned80ConversationId = m.conversationId
                newlyCrossed80 = true
            }
        }

        let mood: PetMood
        var bubble: String
        var hasMoodEvent = true
        switch ev.event {
        case "SessionStart":
            if quotaService.shouldRefreshOnFocus {
                triggerOfficialQuotaRefresh(force: false)
            }
            mood = .happy; bubble = "\(ownerCall)\(nick)陪你开新对话啦 ✦"
        case "PreInvocation":
            mood = .thinking; bubble = "\(nick)思考中…"
        case "PostToolUse":
            if ev.hasError == true {
                mood = .error; bubble = "\(ownerCall)工具报错了 !"
            } else {
                let t = (ev.tool ?? "").lowercased()
                if t.contains("read_file") || t.contains("view_file") || t.contains("search_web") || t.contains("grep") {
                    mood = .reading; bubble = "\(nick)查完资料啦…"
                } else {
                    mood = .working; bubble = "\(nick)写完代码啦…"
                }
            }
        case "Stop":
            triggerOfficialQuotaRefresh(force: false)
            if ev.hasError == true || ev.reason == "ERROR" {
                mood = .error; bubble = "\(ownerCall)本轮异常停止"
            } else {
                mood = .happy
                if let pct = res.displayMetrics?.contextPercentInt ?? latestMetrics?.contextPercentInt {
                    if newlyCrossed80 {
                        bubble = "\(ownerCall)搞定 ✓ · 上下文 \(pct)%（点此填 /compact）"
                    } else {
                        bubble = "\(ownerCall)搞定 ✓ · 上下文 \(pct)%"
                    }
                } else {
                    bubble = "\(ownerCall)搞定 ✓"
                }
                if !windowTracker.state.isAntigravityFrontmost {
                    playChime("Pop")
                }
            }
        default:
            mood = .idle
            bubble = ""
            hasMoodEvent = false
        }

        if hasMoodEvent && newlyCrossed80 && ev.event != "Stop", let pct = res.displayMetrics?.contextPercentInt {
            bubble += " · 已达 \(pct)% 可点此 /compact"
        }

        if isEffectiveZenMute || !hasMoodEvent {
            if res.displayMetrics != nil {
                syncWeb()
            }
            return
        }

        desktopPet.handleHookMood(mood, bubble: bubble)
        // Single coalesced CDP sync delivering both updated metrics AND mood/bubble in 1 WebSocket frame!
        syncWeb(pendingMood: CDPClient.PendingMood(mood: mood, bubbleText: bubble, targetConversationId: targetCid))
    }

    private func playChime(_ name: String) {
        guard config.soundAlert, !isEffectiveZenMute else { return }
        NSSound(named: NSSound.Name(name))?.play()
    }

    @objc private func onSystemAppearanceChanged() {
        if config.themeMode == .auto || config.iconStyle == .auto {
            DispatchQueue.main.asyncAfter(deadline: .now() + 0.35) { [weak self] in
                guard let self else { return }
                self.syncAppIcon()
                self.syncWeb()
            }
        }
    }

    private var isPromptingHostBridge = false
    private var lastAutoRelaunchAt: [HostAppKind: Date] = [:]
    private var lastManagedLaunchAt: [HostAppKind: Date] = [:]

    private static func findRunningHost(_ kind: HostAppKind) -> NSRunningApplication? {
        NSWorkspace.shared.runningApplications.first { app in
            !app.isTerminated && kind.matches(app)
        }
    }

    private static func resolveHostAppURL(_ kind: HostAppKind, running: NSRunningApplication?) -> URL? {
        if let u = running?.bundleURL, FileManager.default.fileExists(atPath: u.path) {
            return u
        }
        for candidate in kind.candidateAppPaths {
            if FileManager.default.fileExists(atPath: candidate) {
                return URL(fileURLWithPath: candidate)
            }
        }
        return nil
    }

    private static func isDevToolsPortReachable(for kind: HostAppKind) -> Bool {
        for portFile in kind.portFileURLs {
            guard let raw = try? String(contentsOf: portFile, encoding: .utf8),
                  let firstLine = raw.split(whereSeparator: \.isNewline).first,
                  let port = UInt16(firstLine.trimmingCharacters(in: .whitespaces)),
                  port > 0 else {
                continue
            }
            let fd = socket(AF_INET, SOCK_STREAM, 0)
            guard fd >= 0 else { continue }
            defer { close(fd) }
            let flags = fcntl(fd, F_GETFL, 0)
            _ = fcntl(fd, F_SETFL, flags | O_NONBLOCK)

            var addr = sockaddr_in()
            addr.sin_len = UInt8(MemoryLayout<sockaddr_in>.size)
            addr.sin_family = sa_family_t(AF_INET)
            addr.sin_port = port.bigEndian
            addr.sin_addr.s_addr = inet_addr("127.0.0.1")

            let rc = withUnsafePointer(to: &addr) {
                $0.withMemoryRebound(to: sockaddr.self, capacity: 1) {
                    connect(fd, $0, socklen_t(MemoryLayout<sockaddr_in>.size))
                }
            }
            if rc == 0 { return true }
            guard errno == EINPROGRESS else { continue }

            var pfd = pollfd(fd: fd, events: Int16(POLLOUT), revents: 0)
            let pr = poll(&pfd, 1, 150)
            guard pr > 0 && (pfd.revents & Int16(POLLOUT)) != 0 else { continue }
            var soErr: Int32 = 0
            var len = socklen_t(MemoryLayout<Int32>.size)
            getsockopt(fd, SOL_SOCKET, SO_ERROR, &soErr, &len)
            if soErr == 0 { return true }
        }
        return false
    }

    private func launchHostWithBridge(kind: HostAppKind, appURL: URL) {
        lastManagedLaunchAt[kind] = Date()
        let proc = Process()
        proc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
        proc.arguments = ["-a", appURL.path, "--args", "--remote-debugging-port=0"]
        try? proc.run()
    }

    static func readProcessArguments(pid: pid_t) -> [String]? {
        var mib: [Int32] = [CTL_KERN, KERN_PROCARGS2, pid]
        var size: Int = 0
        guard sysctl(&mib, 3, nil, &size, nil, 0) == 0, size >= MemoryLayout<Int32>.size else {
            return nil
        }
        var buf = [UInt8](repeating: 0, count: size)
        guard sysctl(&mib, 3, &buf, &size, nil, 0) == 0, size >= MemoryLayout<Int32>.size else {
            return nil
        }
        let argc: Int32 = buf.withUnsafeBytes { $0.load(as: Int32.self) }
        guard argc > 0, argc < 4096 else { return nil }
        var idx = MemoryLayout<Int32>.size
        while idx < size && buf[idx] != 0 { idx += 1 }
        while idx < size && buf[idx] == 0 { idx += 1 }
        var args: [String] = []
        args.reserveCapacity(Int(argc))
        for _ in 0..<argc {
            guard idx < size else { break }
            let start = idx
            while idx < size && buf[idx] != 0 { idx += 1 }
            if let s = String(bytes: buf[start..<idx], encoding: .utf8) {
                args.append(s)
            }
            idx += 1
        }
        return args.isEmpty ? nil : args
    }

    static func shouldAutoRelaunchForBridge(args: [String]) -> Bool {
        guard !args.isEmpty else { return false }
        if args.contains(where: { $0.hasPrefix("--remote-debugging-port") }) {
            return false
        }
        for arg in args.dropFirst() {
            if arg.isEmpty || arg.hasPrefix("-psn_") || arg.hasPrefix("-") {
                continue
            }
            // Positional arg (opened file/folder path or deep link) -> skip relaunch to avoid dropping it.
            return false
        }
        return true
    }

    private func handleExternalHostDidLaunch(_ kind: HostAppKind, app: NSRunningApplication) {
        guard config.autoBridgeOnLaunch, config.carrierMode != .desktopOnly else { return }
        let now = Date()
        guard now.timeIntervalSince(lastManagedLaunchAt[kind] ?? .distantPast) >= 8.0 else { return }
        guard now.timeIntervalSince(lastAutoRelaunchAt[kind] ?? .distantPast) >= 60.0 else { return }

        if kind == .trae {
            let isCN = (app.bundleIdentifier?.lowercased() == "cn.trae.app")
                || (app.bundleURL?.path.lowercased().hasSuffix("/trae cn.app") == true)
            let argvURL = FileManager.default.homeDirectoryForCurrentUser
                .appendingPathComponent(isCN ? ".trae-cn/argv.json" : ".trae/argv.json")
            if AppLifecycleManager.hasTraeArgvDebugPort(argvURLs: [argvURL]) {
                return
            }
        }

        guard let args = Self.readProcessArguments(pid: app.processIdentifier),
              Self.shouldAutoRelaunchForBridge(args: args),
              let appURL = Self.resolveHostAppURL(kind, running: app) else {
            return
        }

        lastAutoRelaunchAt[kind] = now
        _ = app.terminate()
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            for _ in 0..<25 {
                if app.isTerminated || Self.findRunningHost(kind) == nil { break }
                Thread.sleep(forTimeInterval: 0.15)
            }
            DispatchQueue.main.async {
                self?.launchHostWithBridge(kind: kind, appURL: appURL)
            }
        }
    }

    private static func activateApp(_ app: NSRunningApplication) {
        if #available(macOS 14.0, *) {
            app.activate()
        } else {
            app.activate(options: [.activateIgnoringOtherApps])
        }
    }

    private static func activateSelf() {
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    /// Smart PrismPet icon click / reopen behavior:
    /// 1. Prefer activating an already-running supported host (frontmost -> CDP-connected -> any running).
    /// 2. If none is running and exactly 1 supported host is installed, launch it directly with bridge.
    /// 3. If multiple hosts are installed and none is running, let the user pick instead of forcing Antigravity.
    private func activatePreferredOrRunningHost() {
        if let front = windowTracker.state.frontmostHost, Self.findRunningHost(front) != nil {
            activateOrLaunchHost(front)
            return
        }
        let runningKinds = HostAppKind.allCases.filter { Self.findRunningHost($0) != nil }
        if let connectedRunning = runningKinds.first(where: { hostClients[$0]?.isConnected == true }) {
            activateOrLaunchHost(connectedRunning)
            return
        }
        if let firstRunning = runningKinds.first {
            activateOrLaunchHost(firstRunning)
            return
        }

        let installed = HostAppKind.allCases.filter(\.isInstalled)
        if installed.count == 1 {
            activateOrLaunchHost(installed[0])
            return
        }
        if installed.isEmpty {
            activateOrLaunchHost(.antigravity)
            return
        }

        guard !isPromptingHostBridge else { return }
        isPromptingHostBridge = true
        defer { isPromptingHostBridge = false }

        Self.activateSelf()
        let alert = NSAlert()
        alert.icon = NSApp.applicationIconImage
        alert.messageText = "选择要启动的宿主应用"
        alert.informativeText = "当前没有正在运行的 AI 宿主应用。选择一项即可以框内灵宠与三角钢琴桥接模式启动；也可随时通过右上角菜单栏单独切换。"
        for kind in installed {
            alert.addButton(withTitle: kind.displayName)
        }
        alert.addButton(withTitle: "取消")
        let resp = alert.runModal()
        let idx = resp.rawValue - NSApplication.ModalResponse.alertFirstButtonReturn.rawValue
        if idx >= 0 && idx < installed.count {
            activateOrLaunchHost(installed[idx])
        }
    }

    private func activateOrLaunchHost(_ kind: HostAppKind) {
        let running = Self.findRunningHost(kind)
        let appURL = Self.resolveHostAppURL(kind, running: running)
        let label = kind.displayName
        let client = hostClients[kind]

        // 1) Host is not running -> launch directly with in-window bridge enabled!
        guard let runningApp = running else {
            if let url = appURL {
                self.launchHostWithBridge(kind: kind, appURL: url)
            } else {
                Self.activateSelf()
                let alert = NSAlert()
                alert.icon = NSApp.applicationIconImage
                alert.messageText = "PrismPet 灵宠已在菜单栏与桌面就绪"
                alert.informativeText = "未在 /Applications 或 ~/Applications 检测到 \(label).app。安装后再次点击即可自动点亮框内多宠剧场与拟物三角钢琴。"
                alert.addButton(withTitle: "好的")
                alert.runModal()
            }
            return
        }

        // 2) Host is already running and CDP is connected -> bring to front immediately!
        if client?.isConnected == true {
            Self.activateApp(runningApp)
            syncWeb(discoverTargets: true, forceFullPayload: true)
            return
        }

        // 3) Check DevToolsActivePort off the main thread
        DispatchQueue.global(qos: .userInitiated).async { [weak self] in
            let reachable = Self.isDevToolsPortReachable(for: kind)
            DispatchQueue.main.async {
                guard let self else { return }
                if reachable {
                    Self.activateApp(runningApp)
                    self.syncWeb(discoverTargets: true, forceFullPayload: true)
                    return
                }
                guard !self.isPromptingHostBridge else { return }
                self.isPromptingHostBridge = true
                defer { self.isPromptingHostBridge = false }

                Self.activateSelf()
                let alert = NSAlert()
                alert.icon = NSApp.applicationIconImage
                alert.messageText = "激活 \(label) 框内灵宠与三角钢琴舞台？"
                alert.informativeText = "检测到 \(label) 已在运行，但当前未开启本地框内桥接端口（桌面灵宠与右上角菜单栏已就绪）。\n\n点击「重启并激活」将自动平滑重启一次 \(label)，点亮框内多宠剧场、拟物三角琴与微嵌进度环。"
                alert.addButton(withTitle: "重启并激活")
                alert.addButton(withTitle: "仅用桌面宠")
                let resp = alert.runModal()
                if resp == .alertFirstButtonReturn, let url = appURL {
                    _ = runningApp.terminate()
                    DispatchQueue.global(qos: .userInitiated).async {
                        for _ in 0..<25 {
                            if runningApp.isTerminated || Self.findRunningHost(kind) == nil { break }
                            Thread.sleep(forTimeInterval: 0.2)
                        }
                        DispatchQueue.main.async { [weak self] in
                            self?.launchHostWithBridge(kind: kind, appURL: url)
                        }
                    }
                } else {
                    Self.activateApp(runningApp)
                }
            }
        }
    }

    private static func resolveResource(_ fileName: String, fallbackRel: String) -> URL {
        if let u = Bundle.main.resourceURL?.appendingPathComponent(fileName),
           FileManager.default.fileExists(atPath: u.path) {
            return u
        }
        let pluginBase = FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/config/plugins/prism-pet")
        for rel in [fileName, fallbackRel] {
            let candidate = pluginBase.appendingPathComponent(rel)
            if FileManager.default.fileExists(atPath: candidate.path) {
                return candidate
            }
        }
        return URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent(fallbackRel)
    }
}

let app = NSApplication.shared
let coordinator = AppCoordinator()
app.delegate = coordinator
app.run()
