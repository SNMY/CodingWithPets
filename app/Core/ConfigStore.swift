import Foundation
import CoreGraphics

// MARK: - 20 Species Roster (Cats & Pandas + 4 Pocket-Monster Elementals + 12 Chinese Zodiacs)

enum PetCategory: String, Codable {
    case classic = "classic"
    case pocket = "pocket"
    case zodiac = "zodiac"
}

enum PetSpecies: String, CaseIterable, Codable {
    // Classic Cats & Pandas (4)
    case nyx = "nyx"
    case mochi = "mochi"
    case redpanda = "redpanda"
    case panda = "panda"
    // Pocket-Monster Elemental Companions (4)
    case voltchu = "voltchu"
    case emberdino = "emberdino"
    case aquaturtle = "aquaturtle"
    case leafdino = "leafdino"
    // 12 Chinese Zodiacs (12)
    case rat = "rat"
    case ox = "ox"
    case tiger = "tiger"
    case rabbit = "rabbit"
    case dragon = "dragon"
    case snake = "snake"
    case horse = "horse"
    case goat = "goat"
    case monkey = "monkey"
    case rooster = "rooster"
    case shiba = "shiba"
    case pig = "pig"

    var category: PetCategory {
        switch self {
        case .nyx, .mochi, .redpanda, .panda: return .classic
        case .voltchu, .emberdino, .aquaturtle, .leafdino: return .pocket
        default: return .zodiac
        }
    }

    var isZodiac: Bool { category == .zodiac }

    var defaultShortName: String {
        switch self {
        case .nyx: return "Nyx"
        case .mochi: return "三花"
        case .redpanda: return "小熊猫"
        case .panda: return "团子"
        case .voltchu: return "电电鼠"
        case .emberdino: return "小火龙"
        case .aquaturtle: return "小水龟"
        case .leafdino: return "小草龙"
        case .rat: return "小仓鼠"
        case .ox: return "小奶牛"
        case .tiger: return "小胖虎"
        case .rabbit: return "小玉兔"
        case .dragon: return "小神龙"
        case .snake: return "小白蛇"
        case .horse: return "小矮马"
        case .goat: return "小绵羊"
        case .monkey: return "小灵猴"
        case .rooster: return "小黄鸡"
        case .shiba: return "小柴犬"
        case .pig: return "小福猪"
        }
    }

    var displayName: String {
        switch self {
        case .nyx: return "🐈‍⬛ Nyx · 黑曜紫眸猫"
        case .mochi: return "🐱 Mochi · 三花软糯猫"
        case .redpanda: return "🐾 小熊猫 · 蓬尾红小熊猫"
        case .panda: return "🐼 熊猫 · 滚滚小团子"
        case .voltchu: return "⚡ 电电鼠 · 闪电皮卡崽"
        case .emberdino: return "🔥 小火龙 · 尾焰暖暖崽"
        case .aquaturtle: return "💧 小水龟 · 泡泡水箭崽"
        case .leafdino: return "🌱 小草龙 · 花苞妙蛙崽"
        case .rat: return "🐭 子鼠 · 团子小仓鼠"
        case .ox: return "🐮 丑牛 · 软萌小奶牛"
        case .tiger: return "🐯 寅虎 · 威风小胖虎"
        case .rabbit: return "🐰 卯兔 · 雪白小玉兔"
        case .dragon: return "🐲 辰龙 · 紫晶小神龙"
        case .snake: return "🐍 巳蛇 · 灵玉小白蛇"
        case .horse: return "🐴 午马 · 栗色小矮马"
        case .goat: return "🐑 未羊 · 云朵小绵羊"
        case .monkey: return "🐵 申猴 · 金丝小灵猴"
        case .rooster: return "🐥 酉鸡 · 圆滚小黄鸡"
        case .shiba: return "🐶 戌狗 · 元气小柴犬"
        case .pig: return "🐷 亥猪 · 粉嫩小福猪"
        }
    }

    var shortGreetings: [String] {
        switch self {
        case .nyx, .mochi: return ["喵~ ♡", "摸摸头 ♪", "加油写代码!", "我在呢 ✦"]
        case .redpanda: return ["嘤嘤~ ♡", "摇摇大花尾 ♪", "举高高吓一跳!", "陪你写好码 ✦"]
        case .panda: return ["滚滚~ ♡", "嚼口小竹笋 ♪", "圆滚滚加油!", "抱抱团子 ✦"]
        case .voltchu: return ["皮卡皮卡~ ⚡", "十万伏特充电 ♪", "电光一闪过编译!", "蹭蹭电力脸颊 ✦"]
        case .emberdino: return ["嗷呜~ 🔥", "尾焰燃起来啦 ♪", "火力全开写好码!", "暖洋洋陪着你 ✦"]
        case .aquaturtle: return ["杰尼杰尼~ 💧", "吐个彩虹泡泡 ♪", "清清爽爽零 Bug!", "缩壳滑行冲呀 ✦"]
        case .leafdino: return ["种子种子~ 🌱", "背上花苞晒太阳 ♪", "生机勃勃写代码!", "藤鞭比个心 ✦"]
        case .shiba: return ["汪~ ♡", "摇尾巴 ♪", "冲呀写代码!", "摸摸狗头 ✦"]
        case .rat: return ["吱吱~ ♡", "送你小松果 ♪", "灵感满满 ✦"]
        case .ox: return ["哞~ ♡", "稳扎稳打 ♪", "干劲十足 ✦"]
        case .tiger: return ["嗷呜~ ♡", "小胖虎护体!", "Bug 退散 ✦"]
        case .rabbit: return ["蹦蹦~ ♡", "摸摸长耳朵 ♪", "顺顺利利 ✦"]
        case .dragon: return ["吟~ ✦", "紫气东来!", "一次编译过 ♪"]
        case .snake: return ["嘶嘶~ ♡", "灵思敏捷 ♪", "静心写好码 ✦"]
        case .horse: return ["咴咴~ ♡", "马到成功!", "效率拉满 ✦"]
        case .goat: return ["咩~ ♡", "软绵绵摸摸 ♪", "不急慢慢来 ✦"]
        case .monkey: return ["吱~ ♡", "灵机一动!", "火眼金睛查 Bug ✦"]
        case .rooster: return ["啾啾~ ♡", "元气满满 ♪", "精神百倍 ✦"]
        case .pig: return ["哼哼~ ♡", "福气满满 ♪", "劳逸结合哦 ✦"]
        }
    }
}

// MARK: - 3 Authentic Independent Pixel / Art Detail Tiers

enum PixelDetailTier: String, CaseIterable, Codable {
    case pixel16 = "pixel16"
    case pixel32 = "pixel32"
    case hd = "hd"

    var displayName: String {
        switch self {
        case .pixel16: return "16×16 经典点阵（真像素网格 · 掌机风）"
        case .pixel32: return "32×28 精致像素（16-bit 手绘分层像素）"
        case .hd: return "160px 画师精绘（HD Retina 独立游戏风）"
        }
    }

    var isPixelated: Bool { self != .hd }
}

// MARK: - Orthogonal HD Art Style Packs (WebP lazy-loaded, pixel tiers independent!)

enum PetArtStyle: String, CaseIterable, Codable {
    case storybook = "storybook"
    case mochi = "mochi"
    case bot = "bot"
    case mech = "mech"
    case pastel = "pastel"
    case ink = "ink"
    case sketch = "sketch"

    static var builtInStyles: [PetArtStyle] { allCases }

    var displayName: String {
        switch self {
        case .storybook: return "📖 经典绘本"
        case .mochi: return "🍡 极简软团子"
        case .bot: return "🤖 复古胶囊机甲"
        case .mech: return "🦾 合金重工潮玩"
        case .pastel: return "🖍 歪扭油画棒"
        case .ink: return "🖌 粗墨写意"
        case .sketch: return "✏️ 线稿荧光笔"
        }
    }

    var shortName: String {
        switch self {
        case .storybook: return "绘本"
        case .mochi: return "软团子"
        case .bot: return "胶囊机"
        case .mech: return "合金机"
        case .pastel: return "油画棒"
        case .ink: return "水墨"
        case .sketch: return "速写"
        }
    }

    var needsDarkOutline: Bool {
        self == .ink || self == .sketch
    }

    var isBuiltInAvailable: Bool {
        switch self {
        case .storybook:
            return true
        default:
            return HDSpriteLoader.styleDirectoryExists(style: rawValue)
        }
    }
}

// MARK: - Dual-Carrier Relay, In-Dialog Placement & Multi-Pet Squad Formation

enum CarrierMode: String, CaseIterable, Codable {
    case relay = "relay"
    case inDialogOnly = "inDialogOnly"
    case desktopOnly = "desktopOnly"

    var displayName: String {
        switch self {
        case .relay: return "智能无缝接力（框内滑块宠 ↔ 切出变桌面宠 · 推荐）"
        case .inDialogOnly: return "仅在 Antigravity 对话框内显示"
        case .desktopOnly: return "仅在 Mac 桌面上悬浮显示"
        }
    }
}

enum SquadFormation: String, CaseIterable, Codable {
    case topPlayground = "topPlayground"
    case aroundBox = "aroundBox"
    case classicPlayhead = "classicPlayhead"

    var displayName: String {
        switch self {
        case .topPlayground: return "栖息 A：框顶自由散步乐园（多宠分散溜达 · 全员互动 · 推荐）"
        case .aroundBox: return "栖息 B：环框四周立体扒框（顶沿 + 左右边缘立体探头）"
        case .classicPlayhead: return "栖息 C：经典进度滑块队列（主宠沿进度走 · 小火车跟随）"
        }
    }

    init(from decoder: Decoder) throws {
        let raw = (try? decoder.singleValueContainer().decode(String.self)) ?? "topPlayground"
        switch raw {
        case "aroundBox", "cornerGuards": self = .aroundBox
        case "classicPlayhead": self = .classicPlayhead
        default: self = .topPlayground
        }
    }
}

// MARK: - Advanced Musical Rhythm Visual Theme & Multi-Palette Static Themes

enum MusicVisualizerMode: String, CaseIterable, Codable {
    case off = "off"
    case soundwave = "soundwave"
    case piano = "piano"

    var displayName: String {
        switch self {
        case .off: return "关闭（默认 · 0 内存 0 功耗）"
        case .soundwave: return "律动音波谱（Hi-Fi 峰值悬浮频谱）"
        case .piano: return "微缩三角钢琴（主题同源嵌合 · 真实物理灰影触键）"
        }
    }
}

enum PianoSoundMode: String, CaseIterable, Codable {
    case off = "off"
    case grand = "grand"
    case felt = "felt"

    var displayName: String {
        switch self {
        case .off:   return "琴音：静音（0 音频线程 · 0 功耗）"
        case .grand: return "🎹 原声真三角琴（macOS CoreAudio 真实多采样三角琴音色）"
        case .felt:  return "🎐 治愈暖毡八音盒（柔和五声和谐音阶）"
        }
    }
}

enum ThemeMode: String, CaseIterable, Codable {
    case auto = "auto"
    case warmDark = "warmDark"
    case alabasterLight = "alabasterLight"
    case parchment = "parchment"
    case forestDark = "forestDark"
    case forestLight = "forestLight"
    case off = "off"

    var displayName: String {
        switch self {
        case .auto: return "跟随系统（暖灰暗 / 暖白亮）"
        case .warmDark: return "暖灰暗色（Warm Charcoal）"
        case .alabasterLight: return "暖白陶瓷（Warm Alabaster）"
        case .parchment: return "📜 复古纸质（Vintage Paper · 护眼手账）"
        case .forestDark: return "🌲 松针暗绿（Deep Forest · 深夜静心）"
        case .forestLight: return "🌿 晨林浅绿（Morning Matcha · 清爽抹茶）"
        case .off: return "关闭美化（原生界面）"
        }
    }

    func resolvedSlug(systemIsDark: Bool) -> String {
        switch self {
        case .off: return "off"
        case .warmDark: return "dark"
        case .alabasterLight: return "light"
        case .parchment: return "parchment"
        case .forestDark: return "forest-dark"
        case .forestLight: return "forest-light"
        case .auto: return systemIsDark ? "dark" : "light"
        }
    }

    func isDarkPalette(systemIsDark: Bool) -> Bool {
        switch self {
        case .warmDark, .forestDark: return true
        case .alabasterLight, .parchment, .forestLight, .off: return false
        case .auto: return systemIsDark
        }
    }
}

enum AccentTone: String, CaseIterable, Codable {
    case iris = "iris"
    case amber = "amber"
    case cobalt = "cobalt"
    case emerald = "emerald"

    var displayName: String {
        switch self {
        case .iris: return "鸢尾紫（Iris）"
        case .amber: return "暖琥珀（Amber）"
        case .cobalt: return "钴蓝（Cobalt）"
        case .emerald: return "翡翠绿（Emerald）"
        }
    }

    var darkHex: String {
        switch self {
        case .iris: return "#A58AF8"
        case .amber: return "#F2B84B"
        case .cobalt: return "#669DF6"
        case .emerald: return "#52C48C"
        }
    }

    var lightHex: String {
        switch self {
        case .iris: return "#7C3AED"
        case .amber: return "#D97706"
        case .cobalt: return "#2563EB"
        case .emerald: return "#15803D"
        }
    }
}

enum PetMood: String, Codable {
    case idle
    case walk
    case sleep
    case thinking
    case reading
    case working
    case listening
    case awaiting
    case happy
    case error
    case dragged
}

enum VitalityState: String, Codable {
    case energetic = "energetic"
    case focused = "focused"
    case stuffed = "stuffed"
}

enum MilestoneTheme: String, CaseIterable, Codable {
    case botanical = "botanical"
    case bookstack = "bookstack"

    var displayName: String {
        switch self {
        case .botanical: return "🌿 成长花语"
        case .bookstack: return "📚 书山灯火"
        }
    }
}

enum AccessoryMode: String, CaseIterable, Codable {
    case auto = "auto"
    case crown = "crown"
    case bloom = "bloom"
    case note = "note"
    case ribbon = "ribbon"
    case clover = "clover"
    case moon = "moon"
    case none = "none"

    var displayName: String { displayName(for: .botanical) }

    func displayName(for theme: MilestoneTheme) -> String {
        switch self {
        case .auto: return "✨ 今日养成自动升级（每日 0 点刷新）"
        case .crown: return theme == .bookstack ? "👑 Lv5 书山（戴冠）" : "💐 Lv5 繁花（戴冠）"
        case .bloom: return theme == .bookstack ? "📚 Lv4 笃学（4 册）" : "🌸 Lv4 开花"
        case .note: return theme == .bookstack ? "📚 Lv3 书签（3 册）" : "🌷 Lv3 含苞"
        case .ribbon: return theme == .bookstack ? "📕 Lv2 叠册（2 册）" : "🍀 Lv2 长叶"
        case .clover: return theme == .bookstack ? "📖 Lv1 开卷" : "🌱 Lv1 萌芽"
        case .moon: return theme == .bookstack ? "🕯️ 深夜 · 书山灯火" : "🌙 深夜 · 月牙夜灯"
        case .none: return "不使用装扮"
        }
    }
}

enum AppIconStyle: String, CaseIterable, Codable {
    case dark = "dark"
    case light = "light"
    case auto = "auto"

    var displayName: String {
        switch self {
        case .dark: return "暗曜黑 CNC 键帽（Dark）"
        case .light: return "复古银白 PBT 键帽（Light）"
        case .auto: return "跟随当前主题明暗（Auto）"
        }
    }

    func resolvesToLight(themeMode: ThemeMode, systemIsDark: Bool) -> Bool {
        switch self {
        case .dark:
            return false
        case .light:
            return true
        case .auto:
            if themeMode == .off { return !systemIsDark }
            return !themeMode.isDarkPalette(systemIsDark: systemIsDark)
        }
    }
}

// MARK: - Single Source of Truth ConfigStore (Backward-Compatible Codable)

struct PetConfig: Codable, Equatable {
    var species: PetSpecies = .nyx
    var companions: [PetSpecies] = [] // Unlimited up to all 19 companions (20 pets total!)
    var squadFormation: SquadFormation = .topPlayground
    var ownerName: String = ""
    var petNicknames: [String: String] = [:]

    var detailTier: PixelDetailTier = .hd
    var artStyle: PetArtStyle = .storybook
    var mainCustomPetId: String = ""
    var customCompanions: [String] = []
    var carrierMode: CarrierMode = .relay
    var musicVisualizer: MusicVisualizerMode = .off
    var petScale: Int = 3
    var themeMode: ThemeMode = .auto
    var accentTone: AccentTone = .iris
    var accessoryMode: AccessoryMode = .auto
    var milestoneTheme: MilestoneTheme = .botanical
    var iconStyle: AppIconStyle = .dark
    var iconSpecies: String = "followMain" // "followMain" or PetSpecies.rawValue
    var iconCrown: Bool = true
    var showDockIcon: Bool = false
    var launchAtLogin: Bool = true
    var autoBridgeOnLaunch: Bool = true
    var updateRepoSlug: String = ""
    var lastNotifiedUpdateVersion: String = ""

    // Independent Feature Toggles (17 switches)
    var petVisible: Bool = true
    var showPerimeterRing: Bool = true
    var socialTheater: Bool = true
    var deepThemeCards: Bool = true
    var focusMute: Bool = false
    var autoMirrorMute: Bool = true
    var showBubbles: Bool = true
    var showFooterHUD: Bool = true
    var showMenuBarPercent: Bool = false
    var dialogInteraction: Bool = true
    var approvalAlert: Bool = true
    var contextAlert80: Bool = true
    var vitalityLink: Bool = true
    var soundAlert: Bool = false
    var pianoSoundMode: PianoSoundMode = .off
    var lowBatterySaver: Bool = true

    var pianoSound: Bool {
        get { pianoSoundMode != .off }
        set { pianoSoundMode = newValue ? (pianoSoundMode == .off ? .grand : pianoSoundMode) : .off }
    }
    var lateNightGreeting: Bool = true
    var statsEnabled: Bool = true

    // Desktop perch saved ratio & multi-monitor display affinity
    var desktopXRatio: Double = 0.82
    var desktopYOffset: Double = 0.0
    var desktopDisplayID: UInt32? = nil

    private enum CodingKeys: String, CodingKey {
        case species, companions, squadFormation, ownerName, petNicknames
        case detailTier, artStyle, mainCustomPetId, customCompanions, customSkinId, carrierMode, musicVisualizer, petScale, themeMode, accentTone, accessoryMode, milestoneTheme
        case iconStyle, iconSpecies, iconCrown, showDockIcon, launchAtLogin, autoBridgeOnLaunch, updateRepoSlug, lastNotifiedUpdateVersion
        case petVisible, showPerimeterRing, socialTheater, deepThemeCards, focusMute, autoMirrorMute
        case showBubbles, showFooterHUD, showMenuBarPercent, dialogInteraction, approvalAlert
        case contextAlert80, vitalityLink, soundAlert, pianoSoundMode, pianoSound, lowBatterySaver, lateNightGreeting, statsEnabled
        case desktopXRatio, desktopYOffset, desktopDisplayID
    }

    func encode(to encoder: Encoder) throws {
        var c = encoder.container(keyedBy: CodingKeys.self)
        try c.encode(species, forKey: .species)
        try c.encode(companions, forKey: .companions)
        try c.encode(squadFormation, forKey: .squadFormation)
        try c.encode(ownerName, forKey: .ownerName)
        try c.encode(petNicknames, forKey: .petNicknames)
        try c.encode(detailTier, forKey: .detailTier)
        try c.encode(artStyle, forKey: .artStyle)
        try c.encode(mainCustomPetId, forKey: .mainCustomPetId)
        try c.encode(customCompanions, forKey: .customCompanions)
        try c.encode(carrierMode, forKey: .carrierMode)
        try c.encode(musicVisualizer, forKey: .musicVisualizer)
        try c.encode(petScale, forKey: .petScale)
        try c.encode(themeMode, forKey: .themeMode)
        try c.encode(accentTone, forKey: .accentTone)
        try c.encode(accessoryMode, forKey: .accessoryMode)
        try c.encode(milestoneTheme, forKey: .milestoneTheme)
        try c.encode(iconStyle, forKey: .iconStyle)
        try c.encode(iconSpecies, forKey: .iconSpecies)
        try c.encode(iconCrown, forKey: .iconCrown)
        try c.encode(showDockIcon, forKey: .showDockIcon)
        try c.encode(launchAtLogin, forKey: .launchAtLogin)
        try c.encode(autoBridgeOnLaunch, forKey: .autoBridgeOnLaunch)
        try c.encode(updateRepoSlug, forKey: .updateRepoSlug)
        try c.encode(lastNotifiedUpdateVersion, forKey: .lastNotifiedUpdateVersion)
        try c.encode(petVisible, forKey: .petVisible)
        try c.encode(showPerimeterRing, forKey: .showPerimeterRing)
        try c.encode(socialTheater, forKey: .socialTheater)
        try c.encode(deepThemeCards, forKey: .deepThemeCards)
        try c.encode(focusMute, forKey: .focusMute)
        try c.encode(autoMirrorMute, forKey: .autoMirrorMute)
        try c.encode(showBubbles, forKey: .showBubbles)
        try c.encode(showFooterHUD, forKey: .showFooterHUD)
        try c.encode(showMenuBarPercent, forKey: .showMenuBarPercent)
        try c.encode(dialogInteraction, forKey: .dialogInteraction)
        try c.encode(approvalAlert, forKey: .approvalAlert)
        try c.encode(contextAlert80, forKey: .contextAlert80)
        try c.encode(vitalityLink, forKey: .vitalityLink)
        try c.encode(soundAlert, forKey: .soundAlert)
        try c.encode(pianoSoundMode, forKey: .pianoSoundMode)
        try c.encode(lowBatterySaver, forKey: .lowBatterySaver)
        try c.encode(lateNightGreeting, forKey: .lateNightGreeting)
        try c.encode(statsEnabled, forKey: .statsEnabled)
        try c.encode(desktopXRatio, forKey: .desktopXRatio)
        try c.encode(desktopYOffset, forKey: .desktopYOffset)
        try c.encodeIfPresent(desktopDisplayID, forKey: .desktopDisplayID)
    }

    init() {}

    var activeSquad: [PetSpecies] {
        var out: [PetSpecies] = []
        if mainCustomPetId.isEmpty {
            out.append(species)
        }
        for c in companions where !out.contains(c) {
            out.append(c)
        }
        return out
    }

    var activeCustomIds: [String] {
        var out: [String] = []
        if !mainCustomPetId.isEmpty {
            out.append(mainCustomPetId)
        }
        for id in customCompanions where !id.isEmpty && !out.contains(id) {
            out.append(id)
        }
        return out
    }

    var activeSquadKeys: [String] {
        var out: [String] = []
        if !mainCustomPetId.isEmpty {
            out.append(mainCustomPetId)
            for c in companions where !out.contains(c.rawValue) {
                out.append(c.rawValue)
            }
        } else {
            out.append(species.rawValue)
            for c in companions where c != species && !out.contains(c.rawValue) {
                out.append(c.rawValue)
            }
        }
        for cid in customCompanions where !cid.isEmpty && cid != mainCustomPetId && !out.contains(cid) {
            out.append(cid)
        }
        return out
    }

    var mainSpeciesKey: String {
        mainCustomPetId.isEmpty ? species.rawValue : mainCustomPetId
    }

    func nickname(for sp: PetSpecies) -> String {
        let custom = (petNicknames[sp.rawValue] ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
        return custom.isEmpty ? sp.defaultShortName : custom
    }

    var trimmedOwnerName: String {
        ownerName.trimmingCharacters(in: .whitespacesAndNewlines)
    }

    var resolvedIconSpecies: PetSpecies {
        if let explicit = PetSpecies(rawValue: iconSpecies) {
            return explicit
        }
        return species
    }

    mutating func sanitizeCompanions() {
        var clean: [PetSpecies] = []
        for c in companions where (mainCustomPetId.isEmpty ? c != species : true) && !clean.contains(c) {
            clean.append(c)
        }
        companions = clean

        var cleanCustom: [String] = []
        for cid in customCompanions {
            let trimmed = cid.trimmingCharacters(in: .whitespacesAndNewlines)
            if !trimmed.isEmpty && trimmed != mainCustomPetId && !cleanCustom.contains(trimmed) {
                cleanCustom.append(trimmed)
            }
        }
        customCompanions = cleanCustom
    }

    init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let def = PetConfig()
        species = (try? c.decode(PetSpecies.self, forKey: .species)) ?? def.species
        companions = (try? c.decode([PetSpecies].self, forKey: .companions)) ?? def.companions
        squadFormation = (try? c.decode(SquadFormation.self, forKey: .squadFormation)) ?? def.squadFormation
        ownerName = (try? c.decode(String.self, forKey: .ownerName)) ?? def.ownerName
        petNicknames = (try? c.decode([String: String].self, forKey: .petNicknames)) ?? def.petNicknames

        detailTier = (try? c.decode(PixelDetailTier.self, forKey: .detailTier)) ?? def.detailTier
        let rawStyleStr = (try? c.decode(String.self, forKey: .artStyle)) ?? "storybook"
        artStyle = PetArtStyle(rawValue: rawStyleStr) ?? .storybook
        mainCustomPetId = (try? c.decode(String.self, forKey: .mainCustomPetId)) ?? ""
        customCompanions = (try? c.decode([String].self, forKey: .customCompanions)) ?? []
        if rawStyleStr == "custom",
           let legacyId = (try? c.decode(String.self, forKey: .customSkinId))?.trimmingCharacters(in: .whitespacesAndNewlines),
           !legacyId.isEmpty,
           mainCustomPetId.isEmpty {
            mainCustomPetId = legacyId
        }
        carrierMode = (try? c.decode(CarrierMode.self, forKey: .carrierMode)) ?? def.carrierMode
        musicVisualizer = (try? c.decode(MusicVisualizerMode.self, forKey: .musicVisualizer)) ?? def.musicVisualizer
        let rawScale = (try? c.decode(Int.self, forKey: .petScale)) ?? def.petScale
        petScale = min(4, max(2, rawScale))
        themeMode = (try? c.decode(ThemeMode.self, forKey: .themeMode)) ?? def.themeMode
        accentTone = (try? c.decode(AccentTone.self, forKey: .accentTone)) ?? def.accentTone
        accessoryMode = (try? c.decode(AccessoryMode.self, forKey: .accessoryMode)) ?? def.accessoryMode
        milestoneTheme = (try? c.decode(MilestoneTheme.self, forKey: .milestoneTheme)) ?? def.milestoneTheme
        iconStyle = (try? c.decode(AppIconStyle.self, forKey: .iconStyle)) ?? def.iconStyle
        let rawIconSp = (try? c.decode(String.self, forKey: .iconSpecies)) ?? def.iconSpecies
        iconSpecies = (rawIconSp == "followMain" || PetSpecies(rawValue: rawIconSp) != nil) ? rawIconSp : "followMain"
        iconCrown = (try? c.decode(Bool.self, forKey: .iconCrown)) ?? def.iconCrown
        showDockIcon = (try? c.decode(Bool.self, forKey: .showDockIcon)) ?? def.showDockIcon
        launchAtLogin = (try? c.decode(Bool.self, forKey: .launchAtLogin)) ?? def.launchAtLogin
        autoBridgeOnLaunch = (try? c.decode(Bool.self, forKey: .autoBridgeOnLaunch)) ?? def.autoBridgeOnLaunch
        updateRepoSlug = (try? c.decode(String.self, forKey: .updateRepoSlug)) ?? def.updateRepoSlug
        lastNotifiedUpdateVersion = (try? c.decode(String.self, forKey: .lastNotifiedUpdateVersion)) ?? def.lastNotifiedUpdateVersion

        petVisible = (try? c.decode(Bool.self, forKey: .petVisible)) ?? def.petVisible
        showPerimeterRing = (try? c.decode(Bool.self, forKey: .showPerimeterRing)) ?? def.showPerimeterRing
        socialTheater = (try? c.decode(Bool.self, forKey: .socialTheater)) ?? def.socialTheater
        deepThemeCards = (try? c.decode(Bool.self, forKey: .deepThemeCards)) ?? def.deepThemeCards
        focusMute = (try? c.decode(Bool.self, forKey: .focusMute)) ?? def.focusMute
        autoMirrorMute = (try? c.decode(Bool.self, forKey: .autoMirrorMute)) ?? def.autoMirrorMute
        showBubbles = (try? c.decode(Bool.self, forKey: .showBubbles)) ?? def.showBubbles
        showFooterHUD = (try? c.decode(Bool.self, forKey: .showFooterHUD)) ?? def.showFooterHUD
        showMenuBarPercent = (try? c.decode(Bool.self, forKey: .showMenuBarPercent)) ?? def.showMenuBarPercent
        dialogInteraction = (try? c.decode(Bool.self, forKey: .dialogInteraction)) ?? def.dialogInteraction
        approvalAlert = (try? c.decode(Bool.self, forKey: .approvalAlert)) ?? def.approvalAlert
        contextAlert80 = (try? c.decode(Bool.self, forKey: .contextAlert80)) ?? def.contextAlert80
        vitalityLink = (try? c.decode(Bool.self, forKey: .vitalityLink)) ?? def.vitalityLink
        soundAlert = (try? c.decode(Bool.self, forKey: .soundAlert)) ?? def.soundAlert
        if let mode = try? c.decode(PianoSoundMode.self, forKey: .pianoSoundMode) {
            pianoSoundMode = mode
        } else if let legacyBool = try? c.decode(Bool.self, forKey: .pianoSound) {
            pianoSoundMode = legacyBool ? .grand : .off
        } else {
            pianoSoundMode = def.pianoSoundMode
        }
        lowBatterySaver = (try? c.decode(Bool.self, forKey: .lowBatterySaver)) ?? def.lowBatterySaver
        lateNightGreeting = (try? c.decode(Bool.self, forKey: .lateNightGreeting)) ?? def.lateNightGreeting
        statsEnabled = (try? c.decode(Bool.self, forKey: .statsEnabled)) ?? def.statsEnabled
        desktopXRatio = (try? c.decode(Double.self, forKey: .desktopXRatio)) ?? def.desktopXRatio
        desktopYOffset = (try? c.decode(Double.self, forKey: .desktopYOffset)) ?? def.desktopYOffset
        desktopDisplayID = try? c.decodeIfPresent(UInt32.self, forKey: .desktopDisplayID)
        sanitizeCompanions()
    }

    static var configURL: URL {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/config/prism-pet.json")
    }

    static func load() -> PetConfig {
        guard let data = try? Data(contentsOf: configURL),
              let cfg = try? JSONDecoder().decode(PetConfig.self, from: data) else {
            return PetConfig()
        }
        return cfg
    }

    private static let saveQueue = DispatchQueue(label: "io.local.prismpet.configsave", qos: .utility)

    func save() {
        let url = Self.configURL
        try? FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        let enc = JSONEncoder()
        enc.outputFormatting = [.prettyPrinted, .sortedKeys]
        if let data = try? enc.encode(self) {
            try? data.write(to: url, options: .atomic)
        }
    }

    func saveAsync() {
        let snapshot = self
        Self.saveQueue.async {
            snapshot.save()
        }
    }

    mutating func applyPatch(_ patch: [String: Any]) {
        if let v = patch["species"] as? String, let e = PetSpecies(rawValue: v) {
            mainCustomPetId = ""
            species = e
        }
        if let arr = patch["companions"] as? [String] {
            companions = arr.compactMap { PetSpecies(rawValue: $0) }
        }
        if let clearAll = patch["clearCompanions"] as? Bool, clearAll {
            companions.removeAll()
            customCompanions.removeAll()
        }
        if let addAll = patch["selectAllCompanions"] as? Bool, addAll {
            companions = mainCustomPetId.isEmpty
                ? PetSpecies.allCases.filter { $0 != species }
                : PetSpecies.allCases
        }
        if let toggleComp = patch["toggleCompanion"] as? String, let sp = PetSpecies(rawValue: toggleComp), (!mainCustomPetId.isEmpty || sp != species) {
            if let idx = companions.firstIndex(of: sp) {
                companions.remove(at: idx)
            } else {
                companions.append(sp)
            }
        }
        if let v = patch["squadFormation"] as? String, let e = SquadFormation(rawValue: v) { squadFormation = e }
        if let v = patch["ownerName"] as? String { ownerName = String(v.prefix(20)) }
        if let nickMap = patch["petNicknames"] as? [String: String] {
            for (k, val) in nickMap {
                let clean = val.trimmingCharacters(in: .whitespacesAndNewlines)
                if clean.isEmpty {
                    petNicknames.removeValue(forKey: k)
                } else {
                    petNicknames[k] = String(clean.prefix(16))
                }
            }
        }
        if let spKey = patch["nicknameSpecies"] as? String, let val = patch["nicknameValue"] as? String {
            let clean = val.trimmingCharacters(in: .whitespacesAndNewlines)
            if clean.isEmpty {
                petNicknames.removeValue(forKey: spKey)
            } else {
                petNicknames[spKey] = String(clean.prefix(16))
            }
        }

        if let v = patch["detailTier"] as? String, let e = PixelDetailTier(rawValue: v) { detailTier = e }
        if let v = patch["artStyle"] as? String, let e = PetArtStyle(rawValue: v), e.isBuiltInAvailable {
            artStyle = e
        }
        if let cid = patch["selectCustomMain"] as? String {
            let clean = cid.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty {
                mainCustomPetId = clean
                customCompanions.removeAll { $0 == clean }
                sanitizeCompanions()
            }
        }
        if let cid = patch["toggleCustomCompanion"] as? String {
            let clean = cid.trimmingCharacters(in: .whitespacesAndNewlines)
            if !clean.isEmpty {
                if mainCustomPetId == clean {
                    mainCustomPetId = ""
                } else if let idx = customCompanions.firstIndex(of: clean) {
                    customCompanions.remove(at: idx)
                } else {
                    customCompanions.append(clean)
                }
                sanitizeCompanions()
            }
        }
        if let v = patch["carrierMode"] as? String, let e = CarrierMode(rawValue: v) { carrierMode = e }
        if let v = patch["musicVisualizer"] as? String, let e = MusicVisualizerMode(rawValue: v) { musicVisualizer = e }
        if let v = (patch["petScale"] as? NSNumber)?.intValue {
            petScale = min(4, max(2, v))
        } else if let s = patch["petScale"] as? String, let v = Int(s) {
            petScale = min(4, max(2, v))
        }
        if let v = patch["themeMode"] as? String, let e = ThemeMode(rawValue: v) { themeMode = e }
        if let v = patch["accentTone"] as? String, let e = AccentTone(rawValue: v) { accentTone = e }
        if let v = patch["accessoryMode"] as? String, let e = AccessoryMode(rawValue: v) { accessoryMode = e }
        if let v = patch["milestoneTheme"] as? String, let e = MilestoneTheme(rawValue: v) { milestoneTheme = e }
        if let v = patch["iconStyle"] as? String, let e = AppIconStyle(rawValue: v) { iconStyle = e }
        if let v = patch["iconSpecies"] as? String, (v == "followMain" || PetSpecies(rawValue: v) != nil) {
            iconSpecies = v
        }
        if let v = patch["iconCrown"] as? Bool { iconCrown = v }
        if let v = patch["showDockIcon"] as? Bool { showDockIcon = v }
        if let v = patch["launchAtLogin"] as? Bool { launchAtLogin = v }
        if let v = patch["updateRepoSlug"] as? String {
            updateRepoSlug = v.trimmingCharacters(in: .whitespacesAndNewlines)
        }

        if let v = patch["petVisible"] as? Bool { petVisible = v }
        if let v = patch["showPerimeterRing"] as? Bool { showPerimeterRing = v }
        if let v = patch["socialTheater"] as? Bool { socialTheater = v }
        if let v = patch["deepThemeCards"] as? Bool { deepThemeCards = v }
        if let v = patch["focusMute"] as? Bool { focusMute = v }
        if let t = patch["toggleFocusMute"] as? Bool, t { focusMute.toggle() }
        if let v = patch["autoMirrorMute"] as? Bool { autoMirrorMute = v }
        if let v = patch["showBubbles"] as? Bool { showBubbles = v }
        if let v = patch["showFooterHUD"] as? Bool { showFooterHUD = v }
        if let v = patch["showMenuBarPercent"] as? Bool { showMenuBarPercent = v }
        if let v = patch["dialogInteraction"] as? Bool { dialogInteraction = v }
        if let v = patch["approvalAlert"] as? Bool { approvalAlert = v }
        if let v = patch["contextAlert80"] as? Bool { contextAlert80 = v }
        if let v = patch["vitalityLink"] as? Bool {
            vitalityLink = v
            if patch["contextAlert80"] == nil {
                contextAlert80 = v
            }
        }
        if let v = patch["soundAlert"] as? Bool { soundAlert = v }
        if let mStr = patch["pianoSoundMode"] as? String, let mode = PianoSoundMode(rawValue: mStr) {
            pianoSoundMode = mode
        } else if let v = patch["pianoSound"] as? Bool {
            pianoSound = v
        }
        if let v = patch["lowBatterySaver"] as? Bool { lowBatterySaver = v }
        if let v = patch["lateNightGreeting"] as? Bool { lateNightGreeting = v }
        if let v = patch["statsEnabled"] as? Bool { statsEnabled = v }
        sanitizeCompanions()
    }
}

struct AgentHookEvent: Decodable {
    let event: String
    let tool: String?
    let hasError: Bool?
    let reason: String?
    let conversationId: String?
    let transcriptPath: String?
}

/// Official telemetry derived strictly from Antigravity's documented `transcript.jsonl`.
struct ConversationMetrics: Equatable, Codable {
    static let officialContextCeiling: Int = 512_000

    var conversationId: String
    var contextUsedTokens: Int
    var cacheReadTokens: Int
    var lastOutputTokens: Int
    var totalOutputTokens: Int
    var stepCount: Int

    // Latest single-step billable tokens (used strictly for deduplicated StatsStore ledger accounting)
    var latestStepKey: String = ""
    var latestRawInputTokens: Int = 0
    var latestRawCacheTokens: Int = 0
    var latestRawOutputTokens: Int = 0

    var contextFraction: Double {
        min(1.0, max(0.0, Double(contextUsedTokens) / Double(Self.officialContextCeiling)))
    }

    var contextPercentInt: Int {
        Int(round(contextFraction * 100.0))
    }

    var cacheHitPercent: Double {
        guard contextUsedTokens > 0 else { return 0 }
        return min(100.0, max(0.0, Double(cacheReadTokens) / Double(contextUsedTokens) * 100.0))
    }

    var vitality: VitalityState {
        if contextPercentInt >= 80 { return .stuffed }
        if contextPercentInt >= 65 { return .focused }
        return .energetic
    }

    static func formatTokens(_ n: Int) -> String {
        if n >= 1_000_000 {
            return String(format: "%.1fM", Double(n) / 1_000_000.0)
        } else if n >= 1_000 {
            return String(format: "%.1fK", Double(n) / 1_000.0)
        }
        return "\(n)"
    }
}
