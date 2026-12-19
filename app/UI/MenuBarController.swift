import AppKit
import Foundation

/// Cohesive macOS Menu Bar UI Controller managing all 20 species, 3 authentic pixel tiers,
/// Dual-Carrier relay modes, Advanced Musical Visualizers, and 17 independent feature switches.
/// Uses `NSMenuDelegate` on-demand lazy menu construction so background hooks allocate 0 `NSMenuItem`s!
final class MenuBarController: NSObject, NSMenuDelegate {
    private static let autosaveName = "PrismPetMainStatusItem"
    private static let preferredPosKey = "NSStatusItem Preferred Position PrismPetMainStatusItem"

    private var statusItem: NSStatusItem!
    private let rootMenu = NSMenu()
    private let bus: EventBus
    private var config: PetConfig
    private var metrics: ConversationMetrics?
    private var officialQuota: OfficialGeminiQuota?
    private var connectedHosts: Set<HostAppKind> = []
    private var bridgeStatus: String = "等待连接"
    private var availableUpdateVersion: String? = nil
    private var lastBadgePercent: Int? = nil
    private var lastBadgeShown: Bool? = nil
    private var lastMenuBarIconSpecies: PetSpecies? = nil
    private var isNotchCompacted: Bool = false
    private var didAttemptNotchRescue: Bool = false
    private static var stencilCache: [PetSpecies: CGImage] = [:]

    init(bus: EventBus, initialConfig: PetConfig) {
        self.bus = bus
        self.config = initialConfig
        super.init()
        setupStatusItem()
    }

    func update(
        config: PetConfig? = nil,
        metrics: ConversationMetrics? = nil,
        officialQuota: OfficialGeminiQuota? = nil,
        hostConnected: (HostAppKind, Bool)? = nil,
        bridgeStatus: String? = nil,
        availableUpdate: String? = nil
    ) {
        if let c = config { self.config = c }
        if let m = metrics { self.metrics = m }
        if let q = officialQuota { self.officialQuota = q }
        if let (host, conn) = hostConnected {
            if conn {
                self.connectedHosts.insert(host)
            } else {
                self.connectedHosts.remove(host)
            }
        }
        if let b = bridgeStatus { self.bridgeStatus = b }
        if let u = availableUpdate { self.availableUpdateVersion = u.isEmpty ? nil : u }
        syncBadge()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        populateMenuItems(into: menu)
    }

    func popUpContextMenu(in view: NSView, with event: NSEvent) {
        let menu = buildMenu()
        let pt = view.convert(event.locationInWindow, from: nil)
        menu.popUp(positioning: nil, at: pt, in: view)
    }

    private func setupStatusItem() {
        // Seed a notch-safe right-side menu bar position on first run (before wide lyrics bars near the camera notch),
        // while preserving any custom Cmd+Drag position the user later chooses!
        if UserDefaults.standard.object(forKey: Self.preferredPosKey) == nil {
            UserDefaults.standard.set(345.0, forKey: Self.preferredPosKey)
        }
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        statusItem.autosaveName = Self.autosaveName
        statusItem.isVisible = true
        if let btn = statusItem.button {
            let sp = config.resolvedIconSpecies
            btn.imagePosition = .imageOnly
            btn.title = ""
            btn.toolTip = "PrismPet · 十二生肖灵宠 & 上下文设置"
            lastMenuBarIconSpecies = nil
            lastBadgeShown = nil
            lastBadgePercent = nil
            _ = sp
        }
        rootMenu.delegate = self
        statusItem.menu = rootMenu
        syncBadge()
        scheduleNotchOcclusionRescue()
    }

    private func scheduleNotchOcclusionRescue() {
        DispatchQueue.main.asyncAfter(deadline: .now() + 0.45) { [weak self] in
            guard let self, let win = self.statusItem?.button?.window else { return }
            let screen = win.screen ?? NSScreen.main
            guard let auxRight = screen?.auxiliaryTopRightArea, auxRight.width > 0 else { return }
            if win.frame.minX < auxRight.minX {
                // First compact the `%` text badge if menu bar space is tight near the MacBook camera notch
                if !self.isNotchCompacted && self.config.showMenuBarPercent {
                    self.isNotchCompacted = true
                    self.syncBadge()
                }
                DispatchQueue.main.asyncAfter(deadline: .now() + 0.15) { [weak self] in
                    guard let self, !self.didAttemptNotchRescue,
                          let w2 = self.statusItem?.button?.window,
                          w2.frame.minX < auxRight.minX else { return }
                    self.didAttemptNotchRescue = true
                    NSStatusBar.system.removeStatusItem(self.statusItem)
                    UserDefaults.standard.set(320.0, forKey: Self.preferredPosKey)
                    self.lastMenuBarIconSpecies = nil
                    self.setupStatusItem()
                }
            }
        }
    }

    private func syncBadge() {
        guard let btn = statusItem?.button else { return }
        statusItem.isVisible = true
        let targetIconSpecies = config.resolvedIconSpecies
        let wantPct: Int? = (config.showMenuBarPercent && !isNotchCompacted) ? metrics?.contextPercentInt : nil
        let wantShown = (wantPct != nil)

        if lastMenuBarIconSpecies == targetIconSpecies && lastBadgeShown == wantShown && lastBadgePercent == wantPct {
            return
        }
        lastMenuBarIconSpecies = targetIconSpecies
        lastBadgeShown = wantShown
        lastBadgePercent = wantPct

        btn.title = ""
        btn.imagePosition = .imageOnly
        statusItem.length = wantShown ? NSStatusItem.variableLength : NSStatusItem.squareLength
        let badgeImg = Self.makeMenuBarBadgeImage(for: targetIconSpecies, percent: wantPct)
        badgeImg.isTemplate = true
        btn.image = badgeImg
    }

    func buildMenu() -> NSMenu {
        let menu = NSMenu()
        populateMenuItems(into: menu)
        return menu
    }

    private func populateMenuItems(into menu: NSMenu) {
        let ver = AppLifecycleManager.currentVersionString
        let header = NSMenuItem(title: "PrismPet v\(ver) · 全局同源五级材质 & 原声三角琴剧场", action: nil, keyEquivalent: "")
        header.isEnabled = false
        menu.addItem(header)

        if let m = metrics {
            let u = ConversationMetrics.formatTokens(m.contextUsedTokens)
            let quotaSuffix: String
            if let q = officialQuota {
                if let wp = q.weeklyRemainingPct {
                    quotaSuffix = " · 5h \(q.fiveHourRemainingPct)% · 7d \(wp)%"
                } else {
                    quotaSuffix = " · 5h \(q.fiveHourRemainingPct)%"
                }
            } else {
                quotaSuffix = ""
            }
            let info = NSMenuItem(
                title: "ctx \(m.contextPercentInt)% (\(u)/512K) · 缓存 \(Int(round(m.cacheHitPercent)))%\(quotaSuffix)",
                action: nil,
                keyEquivalent: ""
            )
            info.isEnabled = false
            menu.addItem(info)
        }
        let visibleHosts = HostAppKind.allCases.filter { kind in
            connectedHosts.contains(kind) || kind.isInstalled
        }
        let hostsToShow = visibleHosts.isEmpty ? [.antigravity] : visibleHosts
        for kind in hostsToShow {
            let isConn = connectedHosts.contains(kind)
            let label = (kind == .dsh) ? "DeepSeek Harness (DSH)" : kind.displayName
            let title: String
            if isConn {
                title = "打开 \(kind.displayName) 框内舞台（已连接 ✓）"
            } else if kind == .antigravity {
                title = "⚡️ 启动 / 激活 Antigravity 框内灵宠与钢琴..."
            } else {
                title = "⚡️ 启动 / 激活 \(label)..."
            }
            let item = NSMenuItem(title: title, action: #selector(onActivateHost(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = kind.rawValue
            menu.addItem(item)
        }
        menu.addItem(.separator())

        // 1) 20 Species Roster (Main Pet)
        let spMenu = NSMenu()
        let catHdr = NSMenuItem(title: "—— 经典猫咪 & 小熊猫 ——", action: nil, keyEquivalent: "")
        catHdr.isEnabled = false
        spMenu.addItem(catHdr)
        for sp in PetSpecies.allCases where sp.category == .classic {
            addRadio(to: spMenu, title: sp.displayName, value: sp.rawValue, selected: config.species == sp, action: #selector(onSelectSpecies(_:)))
        }
        spMenu.addItem(.separator())
        let pkHdr = NSMenuItem(title: "—— 宝可梦元素伙伴 ——", action: nil, keyEquivalent: "")
        pkHdr.isEnabled = false
        spMenu.addItem(pkHdr)
        for sp in PetSpecies.allCases where sp.category == .pocket {
            addRadio(to: spMenu, title: sp.displayName, value: sp.rawValue, selected: config.species == sp, action: #selector(onSelectSpecies(_:)))
        }
        spMenu.addItem(.separator())
        let zodHdr = NSMenuItem(title: "—— 十二生肖全图鉴 ——", action: nil, keyEquivalent: "")
        zodHdr.isEnabled = false
        spMenu.addItem(zodHdr)
        for sp in PetSpecies.allCases where sp.category == .zodiac {
            addRadio(to: spMenu, title: sp.displayName, value: sp.rawValue, selected: config.species == sp, action: #selector(onSelectSpecies(_:)))
        }
        let mainNick = config.nickname(for: config.species)
        let spRoot = NSMenuItem(title: "主宠选择（\(mainNick) · \(config.species.displayName)）", action: nil, keyEquivalent: "")
        spRoot.submenu = spMenu
        menu.addItem(spRoot)

        // 1b) Multi-Pet Squad Companions & Formation A/B
        let compMenu = NSMenu()
        for fm in SquadFormation.allCases {
            addRadio(to: compMenu, title: fm.displayName, value: fm.rawValue, selected: config.squadFormation == fm, action: #selector(onSelectFormation(_:)))
        }
        compMenu.addItem(.separator())
        let clearComp = NSMenuItem(title: "单宠模式（清空副宠）", action: #selector(onClearCompanions), keyEquivalent: "")
        clearComp.target = self
        clearComp.state = config.companions.isEmpty ? .on : .off
        compMenu.addItem(clearComp)
        let selectAllComp = NSMenuItem(title: "全员集结（20 只全家福同屏）", action: #selector(onSelectAllCompanions), keyEquivalent: "")
        selectAllComp.target = self
        selectAllComp.state = (config.activeSquad.count == PetSpecies.allCases.count) ? .on : .off
        compMenu.addItem(selectAllComp)
        compMenu.addItem(.separator())
        for sp in PetSpecies.allCases where sp != config.species {
            let item = NSMenuItem(title: "副宠：" + sp.displayName, action: #selector(onToggleCompanion(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = sp.rawValue
            item.state = config.companions.contains(sp) ? .on : .off
            compMenu.addItem(item)
        }
        let compLabel = config.companions.isEmpty ? "单宠" : "共 \(config.activeSquad.count) 只同屏"
        let compRoot = NSMenuItem(title: "多宠同屏编队（\(compLabel)）", action: nil, keyEquivalent: "")
        compRoot.submenu = compMenu
        menu.addItem(compRoot)

        // 1c) Milestone Growth Companion (Dual-Theme: Botanical / Bookstack)
        let accMenu = NSMenu()
        for mt in MilestoneTheme.allCases {
            addRadio(to: accMenu, title: "主题：" + mt.displayName, value: mt.rawValue, selected: config.milestoneTheme == mt, action: #selector(onSelectMilestoneTheme(_:)))
        }
        accMenu.addItem(.separator())
        for am in AccessoryMode.allCases {
            addRadio(to: accMenu, title: am.displayName(for: config.milestoneTheme), value: am.rawValue, selected: config.accessoryMode == am, action: #selector(onSelectAccessory(_:)))
        }
        let accRoot = NSMenuItem(title: "陪伴里程碑装扮（\(config.milestoneTheme.displayName) · \(config.accessoryMode.displayName(for: config.milestoneTheme))）", action: nil, keyEquivalent: "")
        accRoot.submenu = accMenu
        menu.addItem(accRoot)

        // 2) 3 Authentic Pixel / Art Detail Tiers
        let tierMenu = NSMenu()
        for t in PixelDetailTier.allCases {
            addRadio(to: tierMenu, title: t.displayName, value: t.rawValue, selected: config.detailTier == t, action: #selector(onSelectTier(_:)))
        }
        let tierRoot = NSMenuItem(title: "像素精细度（3 档真渲染：\(config.detailTier.rawValue)）", action: nil, keyEquivalent: "")
        tierRoot.submenu = tierMenu
        menu.addItem(tierRoot)

        // 2b) Orthogonal Built-in HD Art Styles (purely global style for built-in 20 pets)
        let styleMenu = NSMenu()
        for st in PetArtStyle.builtInStyles {
            let avail = st.isBuiltInAvailable
            let item = NSMenuItem(
                title: avail ? st.displayName : "\(st.displayName)（素材待补全）",
                action: avail ? #selector(onSelectArtStyle(_:)) : nil,
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = st.rawValue
            item.isEnabled = avail
            item.state = (config.detailTier == .hd && config.artStyle == st) ? .on : .off
            styleMenu.addItem(item)
        }
        let styleRoot = NSMenuItem(title: "高清画风（\(config.artStyle.shortName) · 内置 20 宠）", action: nil, keyEquivalent: "")
        styleRoot.submenu = styleMenu
        menu.addItem(styleRoot)

        // 3) Dual-Carrier Relay & Unified Habitat A/B/C Formation + Pet Scale
        let posMenu = NSMenu()
        for cm in CarrierMode.allCases {
            addRadio(to: posMenu, title: cm.displayName, value: cm.rawValue, selected: config.carrierMode == cm, action: #selector(onSelectCarrier(_:)))
        }
        posMenu.addItem(.separator())
        for fm in SquadFormation.allCases {
            addRadio(to: posMenu, title: fm.displayName, value: fm.rawValue, selected: config.squadFormation == fm, action: #selector(onSelectFormation(_:)))
        }
        posMenu.addItem(.separator())
        for (lbl, sc) in [("宠物尺寸：小巧", 2), ("宠物尺寸：标准（推荐）", 3), ("宠物尺寸：偏大", 4)] {
            let item = NSMenuItem(title: lbl, action: #selector(onSelectScale(_:)), keyEquivalent: "")
            item.target = self
            item.tag = sc
            item.state = (config.petScale == sc) ? .on : .off
            posMenu.addItem(item)
        }
        let posRoot = NSMenuItem(title: "接力模式 · 框内栖息编队 · 宠物尺寸", action: nil, keyEquivalent: "")
        posRoot.submenu = posMenu
        menu.addItem(posRoot)

        // 4) Advanced Musical Dialog Theme (Default OFF)
        let visMenu = NSMenu()
        let visHdr = NSMenuItem(title: "—— 视觉律动舞台 ——", action: nil, keyEquivalent: "")
        visHdr.isEnabled = false
        visMenu.addItem(visHdr)
        for vm in MusicVisualizerMode.allCases {
            addRadio(to: visMenu, title: vm.displayName, value: vm.rawValue, selected: config.musicVisualizer == vm, action: #selector(onSelectVisualizer(_:)))
        }
        visMenu.addItem(.separator())
        let audHdr = NSMenuItem(title: "—— 打字钢琴音色（停手 3s 自动休眠 0 功耗） ——", action: nil, keyEquivalent: "")
        audHdr.isEnabled = false
        visMenu.addItem(audHdr)
        for pm in PianoSoundMode.allCases {
            addRadio(to: visMenu, title: pm.displayName, value: pm.rawValue, selected: config.pianoSoundMode == pm, action: #selector(onSelectPianoSoundMode(_:)))
        }
        visMenu.addItem(.separator())
        let visNote = NSMenuItem(title: "省电说明：仅流式吐字/打字时唤醒，停手 0.6s 停画 / 3s 停音频时钟", action: nil, keyEquivalent: "")
        visNote.isEnabled = false
        visMenu.addItem(visNote)
        let visStatus: String
        if config.musicVisualizer != .off && config.pianoSound {
            visStatus = "视觉+琴音已开"
        } else if config.musicVisualizer != .off {
            visStatus = "视觉已开"
        } else if config.pianoSound {
            visStatus = config.pianoSoundMode == .grand ? "原声琴音已开" : "治愈琴音已开"
        } else {
            visStatus = "默认关"
        }
        let visRoot = NSMenuItem(title: "高级视觉 · 音波与原声三角琴（\(visStatus)）", action: nil, keyEquivalent: "")
        visRoot.submenu = visMenu
        menu.addItem(visRoot)

        // 5) Consolidated Independent Feature Switches Center (16 clean non-overlapping toggles)
        let swMenu = NSMenu()
        addToggle(to: swMenu, title: "🔇 专注静默模式（暂停气泡/剧场/钢琴/音效，仅留环形进度线）", isOn: config.focusMute, action: #selector(onToggleFocusMute))
        addToggle(to: swMenu, title: "HDMI 投屏 / AirPlay 镜像演示时自动进入静默", isOn: config.autoMirrorMute, action: #selector(onToggleAutoMirrorMute))
        swMenu.addItem(.separator())
        addToggle(to: swMenu, title: "显示灵宠", isOn: config.petVisible, action: #selector(onTogglePet))
        addToggle(to: swMenu, title: "全局五级材质深度融合（侧栏会话行 & 对话流内嵌块同源 · 0功耗）", isOn: config.deepThemeCards, action: #selector(onToggleDeepThemeCards))
        addToggle(to: swMenu, title: "显示输入框一周环形流光进度边框（0 fps 解耦显示）", isOn: config.showPerimeterRing, action: #selector(onTogglePerimeterRing))
        addToggle(to: swMenu, title: "多宠低频自然偶遇小剧场（45~75s 低频偶发 · 失焦 0 定时器）", isOn: config.socialTheater, action: #selector(onToggleSocialTheater))
        addToggle(to: swMenu, title: "显示对话状态气泡（单击独白 · 双击开小会）", isOn: config.showBubbles, action: #selector(onToggleBubbles))
        addToggle(to: swMenu, title: "灵宠饱腹状态与 80% 满载主动提醒（一键填 /compact）", isOn: config.vitalityLink, action: #selector(onToggleVitality))
        swMenu.addItem(.separator())
        addToggle(to: swMenu, title: "在输入框底栏同行显示精简上下文与双额度", isOn: config.showFooterHUD, action: #selector(onToggleFooterHUD))
        addToggle(to: swMenu, title: "在 Mac 顶部菜单栏显示一体化精雕微胶囊 %", isOn: config.showMenuBarPercent, action: #selector(onToggleMenuBarPct))
        swMenu.addItem(.separator())
        addToggle(to: swMenu, title: "打字时暂停自动闲聊（隐私安全 · 不读取文本）", isOn: config.dialogInteraction, action: #selector(onToggleInteraction))
        addToggle(to: swMenu, title: "需要你审批权限 / 回答选择题时宠物强提醒", isOn: config.approvalAlert, action: #selector(onToggleApproval))
        addToggle(to: swMenu, title: "后台完工 / 等待确认时播放系统提示音", isOn: config.soundAlert, action: #selector(onToggleSound))
        swMenu.addItem(.separator())
        addToggle(to: swMenu, title: "低电量（<20%）超级省电锁（6秒快速 0fps 休眠）", isOn: config.lowBatterySaver, action: #selector(onToggleLowBatt))
        addToggle(to: swMenu, title: "深夜写代码暖心问候彩蛋", isOn: config.lateNightGreeting, action: #selector(onToggleLateNight))
        addToggle(to: swMenu, title: "记录陪伴与效率统计手账（零轮询顺风车落盘）", isOn: config.statsEnabled, action: #selector(onToggleStats))

        let swRoot = NSMenuItem(title: "功能开关中心（16 项精简开关）", action: nil, keyEquivalent: "")
        swRoot.submenu = swMenu
        menu.addItem(swRoot)

        // 6) Static CSS Theme
        let thMenu = NSMenu()
        for tm in ThemeMode.allCases {
            addRadio(to: thMenu, title: tm.displayName, value: tm.rawValue, selected: config.themeMode == tm, action: #selector(onSelectTheme(_:)))
        }
        thMenu.addItem(.separator())
        for ac in AccentTone.allCases {
            addRadio(to: thMenu, title: "点缀色：" + ac.displayName, value: ac.rawValue, selected: config.accentTone == ac, action: #selector(onSelectAccent(_:)))
        }
        thMenu.addItem(.separator())
        let statusItemLine = NSMenuItem(title: "状态：\(bridgeStatus)", action: nil, keyEquivalent: "")
        statusItemLine.isEnabled = false
        thMenu.addItem(statusItemLine)

        let thRoot = NSMenuItem(title: "Antigravity 纯静态 CSS 美化", action: nil, keyEquivalent: "")
        thRoot.submenu = thMenu
        menu.addItem(thRoot)

        // 6b) Dynamic CNC / PBT Mechanical Keycap App Icon (20 Species x Dark/Light/Auto)
        let icMenu = NSMenu()
        let icStyleHdr = NSMenuItem(title: "—— 键帽材质明暗 ——", action: nil, keyEquivalent: "")
        icStyleHdr.isEnabled = false
        icMenu.addItem(icStyleHdr)
        for st in AppIconStyle.allCases {
            addRadio(to: icMenu, title: st.displayName, value: st.rawValue, selected: config.iconStyle == st, action: #selector(onSelectIconStyle(_:)))
        }
        icMenu.addItem(.separator())
        addToggle(to: icMenu, title: "👑 键帽微刻像素小皇冠", isOn: config.iconCrown, action: #selector(onToggleIconCrown))
        addToggle(to: icMenu, title: "🖥 在程序坞（Dock）实时展示键帽图标", isOn: config.showDockIcon, action: #selector(onToggleShowDockIcon))
        icMenu.addItem(.separator())

        let icSpHdr = NSMenuItem(title: "—— 键帽印刻灵宠（20 只全图鉴） ——", action: nil, keyEquivalent: "")
        icSpHdr.isEnabled = false
        icMenu.addItem(icSpHdr)
        addRadio(
            to: icMenu,
            title: "✨ 跟随当前主宠（当前：\(config.species.displayName)）",
            value: "followMain",
            selected: config.iconSpecies == "followMain",
            action: #selector(onSelectIconSpecies(_:))
        )
        icMenu.addItem(.separator())
        for sp in PetSpecies.allCases {
            addRadio(
                to: icMenu,
                title: sp.displayName,
                value: sp.rawValue,
                selected: config.iconSpecies == sp.rawValue,
                action: #selector(onSelectIconSpecies(_:))
            )
        }
        let iconPetLabel = config.iconSpecies == "followMain" ? "跟随主宠·\(config.species.defaultShortName)" : config.resolvedIconSpecies.defaultShortName
        let icRoot = NSMenuItem(title: "应用图标：CNC 机械键帽（\(iconPetLabel)）", action: nil, keyEquivalent: "")
        icRoot.submenu = icMenu
        menu.addItem(icRoot)

        // 7) Preview Animations
        let pvMenu = NSMenu()
        for (lbl, raw) in [
            ("迷你电脑敲代码", PetMood.working.rawValue),
            ("捧书读文件", PetMood.reading.rawValue),
            ("等你审批确认提醒", PetMood.awaiting.rawValue),
            ("开心小跳撒爱心", PetMood.happy.rawValue),
            ("立刻休眠打盹（0 fps）", PetMood.sleep.rawValue),
        ] {
            let item = NSMenuItem(title: lbl, action: #selector(onPreviewMood(_:)), keyEquivalent: "")
            item.target = self
            item.representedObject = raw
            pvMenu.addItem(item)
        }
        let pvRoot = NSMenuItem(title: "动作预览", action: nil, keyEquivalent: "")
        pvRoot.submenu = pvMenu
        menu.addItem(pvRoot)

        menu.addItem(.separator())
        addToggle(to: menu, title: "外部启动宿主时自动静默挂载桥接", isOn: config.autoBridgeOnLaunch, action: #selector(onToggleAutoBridgeOnLaunch))
        addToggle(to: menu, title: "开机自动静默启动", isOn: config.launchAtLogin, action: #selector(onToggleLaunchAtLogin))
        let updateTitle: String
        if let ver = availableUpdateVersion, !ver.isEmpty {
            updateTitle = "✦ 发现新版本 \(ver)（点击一键更新…）"
        } else {
            updateTitle = "检查更新…"
        }
        let updateItem = NSMenuItem(title: updateTitle, action: #selector(onCheckForUpdates), keyEquivalent: "")
        updateItem.target = self
        menu.addItem(updateItem)
        let uninstallItem = NSMenuItem(title: "卸载 PrismPet…", action: #selector(onUninstallApp), keyEquivalent: "")
        uninstallItem.target = self
        menu.addItem(uninstallItem)

        menu.addItem(.separator())
        let quit = NSMenuItem(title: "退出 PrismPet", action: #selector(onQuit), keyEquivalent: "q")
        quit.target = self
        menu.addItem(quit)
    }

    private func addRadio(to menu: NSMenu, title: String, value: String, selected: Bool, action: Selector) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.representedObject = value
        item.state = selected ? .on : .off
        menu.addItem(item)
    }

    private func addToggle(to menu: NSMenu, title: String, isOn: Bool, action: Selector) {
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.state = isOn ? .on : .off
        menu.addItem(item)
    }

    private func mutate(_ block: (inout PetConfig) -> Void) {
        block(&config)
        config.saveAsync()
        syncBadge()
        bus.publish(.configUpdated(config))
    }

    @objc private func onSelectSpecies(_ s: NSMenuItem) {
        guard let r = s.representedObject as? String, let v = PetSpecies(rawValue: r) else { return }
        mutate {
            $0.species = v
            $0.sanitizeCompanions()
        }
    }
    @objc private func onSelectFormation(_ s: NSMenuItem) {
        guard let r = s.representedObject as? String, let v = SquadFormation(rawValue: r) else { return }
        mutate { $0.squadFormation = v }
    }
    @objc private func onClearCompanions() {
        mutate { $0.companions.removeAll() }
    }
    @objc private func onSelectAllCompanions() {
        mutate { $0.applyPatch(["selectAllCompanions": true]) }
    }
    @objc private func onToggleCompanion(_ s: NSMenuItem) {
        guard let r = s.representedObject as? String else { return }
        mutate { $0.applyPatch(["toggleCompanion": r]) }
    }
    @objc private func onSelectTier(_ s: NSMenuItem) {
        guard let r = s.representedObject as? String, let v = PixelDetailTier(rawValue: r) else { return }
        mutate { $0.detailTier = v }
    }
    @objc private func onSelectArtStyle(_ s: NSMenuItem) {
        guard let r = s.representedObject as? String, let v = PetArtStyle(rawValue: r) else { return }
        mutate {
            $0.detailTier = .hd
            $0.artStyle = v
        }
    }
    @objc private func onSelectCarrier(_ s: NSMenuItem) {
        guard let r = s.representedObject as? String, let v = CarrierMode(rawValue: r) else { return }
        mutate { $0.carrierMode = v }
    }
    @objc private func onSelectScale(_ s: NSMenuItem) { mutate { $0.petScale = max(2, min(4, s.tag)) } }
    @objc private func onSelectVisualizer(_ s: NSMenuItem) {
        guard let r = s.representedObject as? String, let v = MusicVisualizerMode(rawValue: r) else { return }
        mutate { $0.musicVisualizer = v }
    }
    @objc private func onSelectPianoSoundMode(_ s: NSMenuItem) {
        guard let r = s.representedObject as? String, let v = PianoSoundMode(rawValue: r) else { return }
        mutate { $0.pianoSoundMode = v }
    }
    @objc private func onSelectTheme(_ s: NSMenuItem) {
        guard let r = s.representedObject as? String, let v = ThemeMode(rawValue: r) else { return }
        mutate { $0.themeMode = v }
    }
    @objc private func onSelectAccent(_ s: NSMenuItem) {
        guard let r = s.representedObject as? String, let v = AccentTone(rawValue: r) else { return }
        mutate { $0.accentTone = v }
    }
    @objc private func onSelectMilestoneTheme(_ s: NSMenuItem) {
        guard let r = s.representedObject as? String, let v = MilestoneTheme(rawValue: r) else { return }
        mutate { $0.milestoneTheme = v }
    }
    @objc private func onSelectAccessory(_ s: NSMenuItem) {
        guard let r = s.representedObject as? String, let v = AccessoryMode(rawValue: r) else { return }
        mutate { $0.accessoryMode = v }
    }
    @objc private func onSelectIconStyle(_ s: NSMenuItem) {
        guard let r = s.representedObject as? String, let v = AppIconStyle(rawValue: r) else { return }
        mutate { $0.iconStyle = v }
    }
    @objc private func onSelectIconSpecies(_ s: NSMenuItem) {
        guard let r = s.representedObject as? String else { return }
        mutate { $0.applyPatch(["iconSpecies": r]) }
    }
    @objc private func onToggleIconCrown() {
        mutate { $0.iconCrown.toggle() }
    }
    @objc private func onToggleShowDockIcon() {
        mutate { $0.showDockIcon.toggle() }
    }

    @objc private func onToggleFocusMute() { mutate { $0.focusMute.toggle() } }
    @objc private func onToggleAutoMirrorMute() { mutate { $0.autoMirrorMute.toggle() } }
    @objc private func onTogglePet() { mutate { $0.petVisible.toggle() } }
    @objc private func onToggleDeepThemeCards() { mutate { $0.deepThemeCards.toggle() } }
    @objc private func onTogglePerimeterRing() { mutate { $0.showPerimeterRing.toggle() } }
    @objc private func onToggleSocialTheater() { mutate { $0.socialTheater.toggle() } }
    @objc private func onToggleBubbles() { mutate { $0.showBubbles.toggle() } }
    @objc private func onToggleVitality() {
        mutate {
            $0.vitalityLink.toggle()
            $0.contextAlert80 = $0.vitalityLink
        }
    }
    @objc private func onToggleFooterHUD() { mutate { $0.showFooterHUD.toggle() } }
    @objc private func onToggleMenuBarPct() { mutate { $0.showMenuBarPercent.toggle() } }
    @objc private func onToggleInteraction() { mutate { $0.dialogInteraction.toggle() } }
    @objc private func onToggleApproval() { mutate { $0.approvalAlert.toggle() } }
    @objc private func onToggleSound() { mutate { $0.soundAlert.toggle() } }
    @objc private func onToggleLowBatt() { mutate { $0.lowBatterySaver.toggle() } }
    @objc private func onToggleLateNight() { mutate { $0.lateNightGreeting.toggle() } }
    @objc private func onToggleStats() { mutate { $0.statsEnabled.toggle() } }
    @objc private func onToggleLaunchAtLogin() { mutate { $0.launchAtLogin.toggle() } }
    @objc private func onToggleAutoBridgeOnLaunch() { mutate { $0.autoBridgeOnLaunch.toggle() } }

    @objc private func onCheckForUpdates() {
        bus.publish(.checkForUpdatesRequested)
    }

    @objc private func onUninstallApp() {
        bus.publish(.uninstallAppRequested)
    }

    @objc private func onPreviewMood(_ s: NSMenuItem) {
        guard let r = s.representedObject as? String, let m = PetMood(rawValue: r) else { return }
        bus.publish(.previewMoodRequested(m))
    }

    @objc private func onActivateHost(_ s: NSMenuItem) {
        guard let raw = s.representedObject as? String, let kind = HostAppKind(rawValue: raw) else { return }
        bus.publish(.activateHostRequested(kind))
    }

    @objc private func onQuit() { NSApp.terminate(nil) }

    // MARK: - Retina Multi-Alpha Engraved Pet Stencil & Integrated Compact Micro-Capsule `%` Badge

    private static func makeEngravedStencilCGImage(for species: PetSpecies) -> CGImage? {
        if let cached = stencilCache[species] {
            return cached
        }
        let cs = CGColorSpaceCreateDeviceRGB()
        let bi = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let cg32 = Pixel32Renderer().render(species: species, pose: "idle", phase: 0),
              cg32.width == 32, cg32.height == 28,
              let srcData = cg32.dataProvider?.data,
              let ptr = CFDataGetBytePtr(srcData) else {
            return nil
        }

        let w = 32, h = 28
        let pal = PetPaletteColors.of(species)
        func lum(_ r: UInt8, _ g: UInt8, _ b: UInt8) -> Int {
            (Int(r) * 299 + Int(g) * 587 + Int(b) * 114) / 1000
        }
        let mainLum = lum(pal.main.r, pal.main.g, pal.main.b)

        // First pass: assign crisp 4-tier SF-Symbol-style template alpha + track tight non-empty bounds
        var alphaGrid = [UInt8](repeating: 0, count: w * h)
        var eyeFlags = [Bool](repeating: false, count: w * h)
        var minX = w, minY = h, maxX = 0, maxY = 0

        for y in 0..<h {
            for x in 0..<w {
                let idx = y * w + x
                let o = idx * 4
                guard ptr[o + 3] > 0 else { continue }
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }

                let r = ptr[o], g = ptr[o + 1], b = ptr[o + 2]
                let isCharm = (r == pal.charm.r && g == pal.charm.g && b == pal.charm.b) && y >= 14 && y <= 19
                if isCharm {
                    alphaGrid[idx] = 0
                    continue
                }
                let isEye = (r == pal.eye.r && g == pal.eye.g && b == pal.eye.b) && y >= 6 && y <= 15
                if isEye {
                    eyeFlags[idx] = true
                    continue
                }
                let isOutline = (r == pal.outline.r && g == pal.outline.g && b == pal.outline.b)
                if isOutline {
                    alphaGrid[idx] = 255
                    continue
                }
                let pxLum = lum(r, g, b)
                let isBellyOrMuzzle = ((r == pal.belly.r && g == pal.belly.g && b == pal.belly.b)
                    || (r == pal.light.r && g == pal.light.g && b == pal.light.b))
                    && (pxLum > mainLum + 16 || pxLum >= 208)
                if isBellyOrMuzzle {
                    alphaGrid[idx] = 58
                } else if (r == pal.mark1.r && g == pal.mark1.g && b == pal.mark1.b)
                    || (r == pal.shadow.r && g == pal.shadow.g && b == pal.shadow.b) {
                    alphaGrid[idx] = 232
                } else {
                    alphaGrid[idx] = 178
                }
            }
        }

        // Second pass: adaptive eye polarity (crisp solid eye inside light face patches like Panda/Shiba,
        // crisp luminous cutout eye inside dark/medium fur like Black Cat/Dragon!)
        for y in 0..<h {
            for x in 0..<w where eyeFlags[y * w + x] {
                var neighborSum = 0, neighborCount = 0
                for (dx, dy) in [(-1, 0), (1, 0), (0, -1), (0, 1)] {
                    let nx = x + dx, ny = y + dy
                    if nx >= 0 && nx < w && ny >= 0 && ny < h && !eyeFlags[ny * w + nx] {
                        let na = Int(alphaGrid[ny * w + nx])
                        if na > 0 {
                            neighborSum += na
                            neighborCount += 1
                        }
                    }
                }
                let avgNeighbor = neighborCount > 0 ? (neighborSum / neighborCount) : 180
                alphaGrid[y * w + x] = avgNeighbor < 112 ? 255 : 0
            }
        }

        guard minX <= maxX, minY <= maxY else { return nil }
        let cw = maxX - minX + 1
        let ch = maxY - minY + 1
        var cropped = [UInt8](repeating: 0, count: cw * ch * 4)
        for cy in 0..<ch {
            for cx in 0..<cw {
                let a = alphaGrid[(minY + cy) * w + (minX + cx)]
                if a > 0 {
                    // Premultiplied black `(0, 0, 0, a)` for macOS template tinting
                    cropped[(cy * cw + cx) * 4 + 3] = a
                }
            }
        }

        guard let prov = CGDataProvider(data: Data(cropped) as CFData),
              let cg = CGImage(
                  width: cw, height: ch,
                  bitsPerComponent: 8, bitsPerPixel: 32, bytesPerRow: cw * 4,
                  space: cs, bitmapInfo: bi, provider: prov,
                  decode: nil, shouldInterpolate: false, intent: .defaultIntent
              ) else {
            return nil
        }
        stencilCache[species] = cg
        return cg
    }

    static func makeMenuBarBadgeImage(for species: PetSpecies, percent: Int?) -> NSImage {
        let stencil = makeEngravedStencilCGImage(for: species)
        let canvasH: CGFloat = 18.0
        let petBox: CGFloat = 15.5

        guard let pctRaw = percent else {
            let img = NSImage(size: NSSize(width: 18.0, height: canvasH), flipped: false) { rect in
                guard let cg = stencil, let ctx = NSGraphicsContext.current?.cgContext else { return true }
                let aspect = CGFloat(cg.width) / CGFloat(max(1, cg.height))
                let drawW = aspect >= 1.0 ? petBox : round(petBox * aspect * 2.0) / 2.0
                let drawH = aspect >= 1.0 ? round((petBox / aspect) * 2.0) / 2.0 : petBox
                let drawRect = CGRect(
                    x: round((rect.width - drawW) * 0.5 * 2.0) / 2.0,
                    y: round((rect.height - drawH) * 0.5 * 2.0) / 2.0,
                    width: drawW,
                    height: drawH
                )
                ctx.interpolationQuality = .none
                ctx.draw(cg, in: drawRect)
                return true
            }
            img.isTemplate = true
            return img
        }

        let pct = max(0, min(100, pctRaw))
        let isHigh = pct >= 80
        let label = "\(pct)%"
        let font = NSFont.monospacedDigitSystemFont(ofSize: 9.2, weight: isHigh ? .bold : .semibold)
        let attrs: [NSAttributedString.Key: Any] = [
            .font: font,
            .kern: -0.25,
            .foregroundColor: NSColor.black.withAlphaComponent(0.96)
        ]
        let textSize = (label as NSString).size(withAttributes: attrs)
        let pillW = ceil(textSize.width) + 6.0
        let pillH: CGFloat = 13.0
        let petAreaW: CGFloat = 15.5
        let gap: CGFloat = 2.5
        let totalW = ceil(petAreaW + gap + pillW + 0.5)

        let img = NSImage(size: NSSize(width: totalW, height: canvasH), flipped: false) { rect in
            guard let ctx = NSGraphicsContext.current?.cgContext else { return true }

            // 1) Crisp 1:1 Retina Multi-Alpha Engraved Pet Glyph
            if let cg = stencil {
                let aspect = CGFloat(cg.width) / CGFloat(max(1, cg.height))
                let maxSide: CGFloat = 14.5
                let drawW = aspect >= 1.0 ? maxSide : round(maxSide * aspect * 2.0) / 2.0
                let drawH = aspect >= 1.0 ? round((maxSide / aspect) * 2.0) / 2.0 : maxSide
                let petRect = CGRect(
                    x: round((petAreaW - drawW) * 0.5 * 2.0) / 2.0,
                    y: round((rect.height - drawH) * 0.5 * 2.0) / 2.0,
                    width: drawW,
                    height: drawH
                )
                ctx.saveGState()
                ctx.interpolationQuality = .none
                ctx.draw(cg, in: petRect)
                ctx.restoreGState()
            }

            // 2) Integrated Rounded Micro-Capsule with Hairline Rim & Subtle Bottom Progress Bar
            let pillRect = NSRect(
                x: petAreaW + gap,
                y: round((rect.height - pillH) * 0.5 * 2.0) / 2.0,
                width: pillW,
                height: pillH
            )
            let pillPath = NSBezierPath(roundedRect: pillRect.insetBy(dx: 0.45, dy: 0.45), xRadius: 3.8, yRadius: 3.8)
            NSColor.black.withAlphaComponent(isHigh ? 0.16 : 0.08).setFill()
            pillPath.fill()

            if pct > 0 {
                NSGraphicsContext.current?.saveGraphicsState()
                pillPath.addClip()
                let fillW = max(1.5, pillRect.width * CGFloat(pct) / 100.0)
                let barRect = NSRect(x: pillRect.minX, y: pillRect.minY, width: fillW, height: 1.5)
                NSColor.black.withAlphaComponent(isHigh ? 0.72 : 0.36).setFill()
                barRect.fill()
                NSGraphicsContext.current?.restoreGraphicsState()
            }

            pillPath.lineWidth = isHigh ? 1.05 : 0.85
            NSColor.black.withAlphaComponent(isHigh ? 0.78 : 0.34).setStroke()
            pillPath.stroke()

            // 3) Optical-centered Monospaced Retina Vector Percentage
            let textRect = NSRect(
                x: pillRect.minX + (pillRect.width - textSize.width) * 0.5 + 0.15,
                y: pillRect.minY + (pillRect.height - textSize.height) * 0.5 + 0.2,
                width: textSize.width,
                height: textSize.height
            )
            (label as NSString).draw(in: textRect, withAttributes: attrs)
            return true
        }
        img.isTemplate = true
        return img
    }
}
