import AppKit
import Foundation

/// Native Zero-CLI Lifecycle Manager for non-technical macOS users:
/// 1. Prompts 1-click move to `/Applications` (or `~/Applications`) if launched directly from a `.dmg` or `Downloads`.
/// 2. Self-installs & upgrades `~/.gemini/config/plugins/prism-pet` from embedded `Contents/Resources/` (`0` disk writes when up-to-date).
/// 3. Synchronizes `~/Library/LaunchAgents/io.local.prismpet.plist` with the Menu Bar `开机自动启动` toggle.
/// 4. Manual 1-click GitHub Releases update checker & `.dmg` auto-installer (`0` background network polling!).
/// 5. Native 1-click GUI Uninstaller (live CDP in-window teardown + plugin/LaunchAgent removal + move `.app` to Trash).
final class AppLifecycleManager {
    static let shared = AppLifecycleManager()

    private static let bundleIdentifier = "io.local.prismpet"
    private static let lsregisterPath = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
    private let ioQueue = DispatchQueue(label: "io.local.prismpet.lifecycle", qos: .utility)
    private var isCheckingUpdates = false
    private var isSilentChecking = false
    private var lastSilentCheckAt: Date = .distantPast
    private(set) var availableUpdateVersion: String? = nil

    private init() {}

    static var currentVersionString: String {
        (Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String) ?? "7.11.0"
    }

    var shouldPerformPassiveUpdateCheck: Bool {
        !isCheckingUpdates && !isSilentChecking && Date().timeIntervalSince(lastSilentCheckAt) >= 12 * 3600
    }

    private static var homeDir: URL {
        FileManager.default.homeDirectoryForCurrentUser
    }

    private static var pluginDestDir: URL {
        homeDir.appendingPathComponent(".gemini/config/plugins/prism-pet")
    }

    private static var launchAgentPlistURL: URL {
        homeDir.appendingPathComponent("Library/LaunchAgents/io.local.prismpet.plist")
    }

    private static var isInstalledAppLocation: Bool {
        let bundleURL = Bundle.main.bundleURL.standardizedFileURL
        guard bundleURL.pathExtension == "app" else { return false }
        let p = bundleURL.path
        if p.hasPrefix("/Volumes/")
            || p.contains("/AppTranslocation/")
            || p.contains("/Downloads/")
            || p.contains("/dist/PrismPet.app") {
            return false
        }
        return true
    }

    // MARK: - 1. First-Run DMG / Downloads Move-to-Applications Helper

    /// Returns `true` if the user chose to move & relaunch into Applications (caller should abort further startup).
    func promptMoveToApplicationsIfNeeded() -> Bool {
        let args = CommandLine.arguments
        if args.contains("--background") || args.contains("--skip-move-prompt") {
            return false
        }
        let bundleURL = Bundle.main.bundleURL.standardizedFileURL
        guard bundleURL.pathExtension == "app" else { return false }
        let path = bundleURL.path
        let needsMove = path.hasPrefix("/Volumes/")
            || path.contains("/AppTranslocation/")
            || path.contains("/Downloads/")
        guard needsMove else { return false }

        activateSelf()
        let alert = NSAlert()
        alert.messageText = "将 PrismPet 移入“应用程序”文件夹？"
        alert.informativeText = "当前正在安装镜像或下载目录中运行。移入“应用程序”后即可自动配置 Antigravity 框内灵宠插件与开机静默自启，无需任何命令行操作。"
        alert.addButton(withTitle: "移入“应用程序”并启动")
        alert.addButton(withTitle: "暂不移动")

        guard alert.runModal() == .alertFirstButtonReturn else {
            return false
        }

        let fm = FileManager.default
        let destDir: URL
        if fm.isWritableFile(atPath: "/Applications") {
            destDir = URL(fileURLWithPath: "/Applications")
        } else {
            let userApps = Self.homeDir.appendingPathComponent("Applications")
            try? fm.createDirectory(at: userApps, withIntermediateDirectories: true)
            destDir = userApps
        }
        let destAppURL = destDir.appendingPathComponent("PrismPet.app")

        do {
            // Quit any running older PrismPet instance first so Finder/APFS replacement & UDP 47831 bind succeed cleanly!
            Self.terminateOtherRunningInstances()
            if fm.fileExists(atPath: destAppURL.path), destAppURL.standardizedFileURL != bundleURL {
                if (try? fm.trashItem(at: destAppURL, resultingItemURL: nil)) == nil {
                    try? fm.removeItem(at: destAppURL)
                }
            }
            try fm.copyItem(at: bundleURL, to: destAppURL)
            Self.stripQuarantineAndRegister(appURL: destAppURL)
            Self.removeLegacyLauncherIfPresent()

            let openProc = Process()
            openProc.executableURL = URL(fileURLWithPath: "/usr/bin/open")
            openProc.arguments = ["-n", destAppURL.path]
            try? openProc.run()

            NSApp.terminate(nil)
            return true
        } catch {
            let errAlert = NSAlert()
            errAlert.alertStyle = .warning
            errAlert.messageText = "自动移动失败"
            errAlert.informativeText = "请手动在访达中将 PrismPet.app 拖入“应用程序 (Applications)”文件夹后再双击打开。\n(\(error.localizedDescription))"
            errAlert.addButton(withTitle: "好的")
            errAlert.runModal()
            return false
        }
    }

    /// Gracefully stops any previously running `io.local.prismpet` instance so upgrades never duplicate menu bar icons or collide on UDP 47831.
    static func terminateOtherRunningInstances() {
        let myPID = ProcessInfo.processInfo.processIdentifier
        let others = NSRunningApplication.runningApplications(withBundleIdentifier: bundleIdentifier)
            .filter { !$0.isTerminated && $0.processIdentifier != myPID }
        guard !others.isEmpty else { return }
        for app in others {
            _ = app.terminate()
        }
        for _ in 0..<12 {
            if others.allSatisfy({ $0.isTerminated }) { return }
            Thread.sleep(forTimeInterval: 0.1)
        }
        for app in others where !app.isTerminated {
            _ = app.forceTerminate()
        }
        Thread.sleep(forTimeInterval: 0.1)
    }

    // MARK: - 2. Idempotent Embedded Hook Plugin & LaunchAgent Self-Sync

    func syncEmbeddedPluginAndLoginItemAsync(config: PetConfig, completion: (() -> Void)? = nil) {
        let launchAtLogin = config.launchAtLogin
        let autoBridge = config.autoBridgeOnLaunch
        ioQueue.async {
            Self.syncEmbeddedHookPluginIfNeeded()
            Self.syncLaunchAgentIfNeeded(enabled: launchAtLogin)
            Self.syncTraeArgvJSONIfNeeded(enabled: autoBridge)
            if let completion {
                DispatchQueue.main.async(execute: completion)
            }
        }
    }

    func syncLaunchAtLoginAsync(enabled: Bool) {
        ioQueue.async {
            Self.syncLaunchAgentIfNeeded(enabled: enabled)
        }
    }

    func syncTraeArgvJSONAsync(enabled: Bool) {
        ioQueue.async {
            Self.syncTraeArgvJSONIfNeeded(enabled: enabled)
        }
    }

    /// Strips `//` line comments (outside double-quoted strings) and trailing commas before `}`
    /// so VS Code / TRAE default JSONC `argv.json` templates parse cleanly with `JSONSerialization`.
    static func stripJSONCComments(_ raw: String) -> String {
        var out = ""
        out.reserveCapacity(raw.count)
        let chars = Array(raw)
        var i = 0
        var inString = false
        var escaped = false
        while i < chars.count {
            let c = chars[i]
            if inString {
                out.append(c)
                if escaped {
                    escaped = false
                } else if c == "\\" {
                    escaped = true
                } else if c == "\"" {
                    inString = false
                }
                i += 1
            } else {
                if c == "\"" {
                    inString = true
                    out.append(c)
                    i += 1
                } else if c == "/" && i + 1 < chars.count && chars[i + 1] == "/" {
                    i += 2
                    while i < chars.count && chars[i] != "\n" && chars[i] != "\r" {
                        i += 1
                    }
                } else {
                    out.append(c)
                    i += 1
                }
            }
        }
        return out.replacingOccurrences(of: #",\s*(\})"#, with: "$1", options: .regularExpression)
    }

    private static var defaultTraeArgvTargets: [(argvURL: URL, installedPaths: [String])] {
        let home = homeDir.path
        return [
            (
                homeDir.appendingPathComponent(".trae-cn/argv.json"),
                ["/Applications/Trae CN.app", "\(home)/Applications/Trae CN.app"]
            ),
            (
                homeDir.appendingPathComponent(".trae/argv.json"),
                ["/Applications/Trae.app", "\(home)/Applications/Trae.app"]
            ),
        ]
    }

    static func hasTraeArgvDebugPort(argvURLs: [URL]? = nil) -> Bool {
        let urls = argvURLs ?? defaultTraeArgvTargets.map(\.argvURL)
        let fm = FileManager.default
        for url in urls where fm.fileExists(atPath: url.path) {
            guard let raw = try? String(contentsOf: url, encoding: .utf8),
                  let clean = stripJSONCComments(raw).data(using: .utf8),
                  let dict = try? JSONSerialization.jsonObject(with: clean) as? [String: Any],
                  dict["remote-debugging-port"] != nil else {
                continue
            }
            return true
        }
        return false
    }

    static func syncTraeArgvJSONIfNeeded(enabled: Bool, argvURLs: [URL]? = nil) {
        let fm = FileManager.default
        let targets: [(argvURL: URL, shouldCreate: Bool)]
        if let explicit = argvURLs {
            targets = explicit.map { ($0, true) }
        } else {
            targets = defaultTraeArgvTargets.map { entry in
                let installed = entry.installedPaths.contains { fm.fileExists(atPath: $0) }
                return (entry.argvURL, installed)
            }
        }

        for (url, shouldCreate) in targets {
            let exists = fm.fileExists(atPath: url.path)
            if enabled {
                if !exists {
                    guard shouldCreate else { continue }
                    try? fm.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
                    let initial = "{\n  \"remote-debugging-port\": \"0\"\n}\n"
                    try? initial.write(to: url, atomically: true, encoding: .utf8)
                    continue
                }
                guard let raw = try? String(contentsOf: url, encoding: .utf8),
                      let clean = stripJSONCComments(raw).data(using: .utf8),
                      var dict = try? JSONSerialization.jsonObject(with: clean) as? [String: Any] else {
                    continue // Never overwrite an unparseable user config
                }
                if dict["remote-debugging-port"] != nil {
                    continue // Already configured (0 disk writes; preserves custom user ports)
                }
                dict["remote-debugging-port"] = "0"
                if let data = try? JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted, .sortedKeys]),
                   var str = String(data: data, encoding: .utf8) {
                    if !str.hasSuffix("\n") { str.append("\n") }
                    try? str.write(to: url, atomically: true, encoding: .utf8)
                }
            } else {
                guard exists,
                      let raw = try? String(contentsOf: url, encoding: .utf8),
                      let clean = stripJSONCComments(raw).data(using: .utf8),
                      var dict = try? JSONSerialization.jsonObject(with: clean) as? [String: Any],
                      let val = dict["remote-debugging-port"],
                      String(describing: val).trimmingCharacters(in: .whitespacesAndNewlines) == "0" else {
                    continue // Only remove our managed `"0"` value
                }
                dict.removeValue(forKey: "remote-debugging-port")
                if let data = try? JSONSerialization.data(withJSONObject: dict, options: [.prettyPrinted, .sortedKeys]),
                   var str = String(data: data, encoding: .utf8) {
                    if !str.hasSuffix("\n") { str.append("\n") }
                    try? str.write(to: url, atomically: true, encoding: .utf8)
                }
            }
        }
    }

    static func syncEmbeddedHookPluginIfNeeded(
        resourcesRoot: URL? = Bundle.main.resourceURL,
        pluginDest: URL? = nil,
        expectedVersion: String? = nil
    ) {
        guard let resURL = resourcesRoot else { return }
        let embeddedPluginDir = resURL.appendingPathComponent("plugin")
        let srcPluginJSON = embeddedPluginDir.appendingPathComponent("plugin.json")
        let srcHooksJSON = embeddedPluginDir.appendingPathComponent("hooks.json")
        let srcNotifyBin = embeddedPluginDir.appendingPathComponent("bin/prism-pet-notify")
        let fm = FileManager.default

        guard fm.fileExists(atPath: srcPluginJSON.path),
              fm.fileExists(atPath: srcHooksJSON.path),
              fm.isExecutableFile(atPath: srcNotifyBin.path) else {
            return
        }

        let destRoot = pluginDest ?? pluginDestDir
        let destPluginJSON = destRoot.appendingPathComponent("plugin.json")
        let destHooksJSON = destRoot.appendingPathComponent("hooks.json")
        let destNotifyBin = destRoot.appendingPathComponent("bin/prism-pet-notify")
        let destFrontendJS = destRoot.appendingPathComponent("prism-frontend.js")
        let destThemeCSS = destRoot.appendingPathComponent("theme/prism-lite.css")

        let targetVer = expectedVersion ?? currentVersionString
        let installedVer: String? = {
            guard let d = try? Data(contentsOf: destPluginJSON),
                  let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] else {
                return nil
            }
            return obj["version"] as? String
        }()

        let srcFrontendJS = resURL.appendingPathComponent("prism-frontend.js")
        let srcThemeCSS = resURL.appendingPathComponent("prism-lite.css")
        let srcJSSize = (try? fm.attributesOfItem(atPath: srcFrontendJS.path)[.size] as? Int) ?? -1
        let dstJSSize = (try? fm.attributesOfItem(atPath: destFrontendJS.path)[.size] as? Int) ?? -2

        if installedVer == targetVer,
           fm.isExecutableFile(atPath: destNotifyBin.path),
           fm.fileExists(atPath: destHooksJSON.path),
           (srcJSSize < 0 || srcJSSize == dstJSSize) {
            return // 0 disk writes on steady-state startups!
        }

        try? fm.createDirectory(at: destRoot.appendingPathComponent("bin"), withIntermediateDirectories: true)
        try? fm.createDirectory(at: destRoot.appendingPathComponent("theme"), withIntermediateDirectories: true)

        Self.replaceFile(from: srcPluginJSON, to: destPluginJSON)
        Self.replaceFile(from: srcHooksJSON, to: destHooksJSON)
        Self.replaceFile(from: srcNotifyBin, to: destNotifyBin)
        try? fm.setAttributes([.posixPermissions: 0o755], ofItemAtPath: destNotifyBin.path)

        if fm.fileExists(atPath: srcFrontendJS.path) {
            Self.replaceFile(from: srcFrontendJS, to: destFrontendJS)
        }
        if fm.fileExists(atPath: srcThemeCSS.path) {
            Self.replaceFile(from: srcThemeCSS, to: destThemeCSS)
        }
    }

    private static func syncLaunchAgentIfNeeded(enabled: Bool) {
        let plistURL = launchAgentPlistURL
        let fm = FileManager.default
        if !enabled {
            if fm.fileExists(atPath: plistURL.path) {
                try? fm.removeItem(at: plistURL)
            }
            return
        }
        guard isInstalledAppLocation,
              let execPath = Bundle.main.executableURL?.standardizedFileURL.path,
              !execPath.isEmpty else {
            return
        }

        if let existingData = try? Data(contentsOf: plistURL),
           let existingDict = try? PropertyListSerialization.propertyList(from: existingData, format: nil) as? [String: Any],
           let args = existingDict["ProgramArguments"] as? [String],
           args == [execPath, "--background"],
           (existingDict["RunAtLoad"] as? Bool) == true,
           (existingDict["AbandonProcessGroup"] as? Bool) == true {
            return // Already exact: 0 disk writes!
        }

        let plistDict: [String: Any] = [
            "Label": bundleIdentifier,
            "ProgramArguments": [execPath, "--background"],
            "RunAtLoad": true,
            "KeepAlive": false,
            "AbandonProcessGroup": true,
        ]
        guard let data = try? PropertyListSerialization.data(fromPropertyList: plistDict, format: .xml, options: 0) else {
            return
        }
        try? fm.createDirectory(at: plistURL.deletingLastPathComponent(), withIntermediateDirectories: true)
        try? data.write(to: plistURL, options: .atomic)
    }

    // MARK: - 3. Manual 1-Click GitHub Releases Update Checker (Zero Background Polling!)

    enum ReleaseFeed: Equatable {
        case github(slug: String)

        var webReleasesURL: URL? {
            switch self {
            case .github(let slug):
                return URL(string: "https://github.com/\(slug)/releases/latest")
            }
        }
    }

    static func parseGitHubRepoSlug(_ raw: String) -> String? {
        var s = raw.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !s.isEmpty else { return nil }
        if s.hasSuffix(".git") { s = String(s.dropLast(4)) }
        if s.contains("://") && !s.contains("github.com") { return nil }
        if let r = s.range(of: "github.com/") {
            s = String(s[r.upperBound...])
        } else if let r = s.range(of: "github.com:") {
            s = String(s[r.upperBound...])
        }
        let parts = s.split(separator: "/").map(String.init).filter { !$0.isEmpty }
        guard parts.count == 2 else { return nil }
        let owner = parts[0]
        let repo = parts[1]
        let allowed = CharacterSet.alphanumerics.union(CharacterSet(charactersIn: "-._"))
        guard owner.unicodeScalars.allSatisfy({ allowed.contains($0) }),
              repo.unicodeScalars.allSatisfy({ allowed.contains($0) }) else {
            return nil
        }
        return "\(owner)/\(repo)"
    }

    static func parseReleaseFeed(_ raw: String) -> ReleaseFeed? {
        guard let slug = parseGitHubRepoSlug(raw) else { return nil }
        return .github(slug: slug)
    }

    static func normalizeVersionTag(_ raw: String) -> String {
        raw.trimmingCharacters(in: .whitespacesAndNewlines)
            .replacingOccurrences(of: "^[vV]", with: "", options: .regularExpression)
    }

    static func todayDateKey(_ date: Date = Date()) -> String {
        let cal = Calendar.current
        let comps = cal.dateComponents([.year, .month, .day], from: date)
        return String(format: "%04d-%02d-%02d", comps.year ?? 2026, comps.month ?? 1, comps.day ?? 1)
    }

    static func makeDailyNotifyToken(remoteTag: String, dayKey: String = todayDateKey()) -> String {
        "\(normalizeVersionTag(remoteTag))@\(dayKey)"
    }

    /// Reminds at most ONCE per calendar day for the same un-upgraded remote version
    /// (and immediately once if an even newer hotfix tag is published the same day).
    static func shouldNotifyOnce(
        remoteTag: String,
        currentVersion: String,
        lastNotifiedVersion: String,
        dayKey: String = todayDateKey()
    ) -> Bool {
        let normRemote = normalizeVersionTag(remoteTag)
        guard !normRemote.isEmpty, isRemoteVersionNewer(remote: normRemote, current: currentVersion) else {
            return false
        }
        let todayToken = "\(normRemote)@\(dayKey)"
        if lastNotifiedVersion == todayToken {
            return false
        }
        return true
    }

    static func isRemoteVersionNewer(remote: String, current: String) -> Bool {
        func parseNums(_ v: String) -> [Int] {
            let trimmed = v.trimmingCharacters(in: .whitespacesAndNewlines)
                .replacingOccurrences(of: "^[vV]", with: "", options: .regularExpression)
            let core = trimmed.split(separator: "-").first.map(String.init) ?? trimmed
            return core.split(separator: ".").map { Int($0) ?? 0 }
        }
        let r = parseNums(remote)
        let c = parseNums(current)
        let n = max(r.count, c.count)
        for i in 0..<n {
            let rv = i < r.count ? r[i] : 0
            let cv = i < c.count ? c[i] : 0
            if rv != cv { return rv > cv }
        }
        return false
    }

    private static func resolveConfiguredFeed(config: PetConfig) -> ReleaseFeed? {
        let infoUpdateURL = (Bundle.main.object(forInfoDictionaryKey: "PPUpdateRepoURL") as? String) ?? ""
        let infoGH = (Bundle.main.object(forInfoDictionaryKey: "PPGitHubRepo") as? String) ?? ""
        return parseReleaseFeed(config.updateRepoSlug)
            ?? parseReleaseFeed(infoUpdateURL)
            ?? parseReleaseFeed(infoGH)
    }

    private static func buildReleasesAPIURL(for feed: ReleaseFeed) -> URL? {
        switch feed {
        case .github(let slug):
            return URL(string: "https://api.github.com/repos/\(slug)/releases/latest")
        }
    }

    /// Power-frugal passive update check: 0 modal alerts, 0 polling timers, runs at most once per 12h.
    func checkForUpdatesSilently(config: PetConfig, completion: @escaping (String?) -> Void) {
        guard shouldPerformPassiveUpdateCheck else { return }
        guard let feed = Self.resolveConfiguredFeed(config: config),
              let reqURL = Self.buildReleasesAPIURL(for: feed) else {
            return
        }
        isSilentChecking = true
        lastSilentCheckAt = Date()
        let curVer = Self.currentVersionString

        ioQueue.async { [weak self] in
            var req = URLRequest(url: reqURL)
            req.timeoutInterval = 6.0
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            req.setValue("PrismPet/\(curVer)", forHTTPHeaderField: "User-Agent")

            URLSession.shared.dataTask(with: req) { [weak self] data, resp, _ in
                guard let self else { return }
                let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
                var detectedTag: String? = nil

                if status == 200, let data,
                   let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    detectedTag = root["tag_name"] as? String
                }

                DispatchQueue.main.async {
                    self.isSilentChecking = false
                    if let tag = detectedTag, Self.isRemoteVersionNewer(remote: tag, current: curVer) {
                        let formatted = tag.lowercased().hasPrefix("v") ? tag : "v\(tag)"
                        self.availableUpdateVersion = formatted
                        completion(formatted)
                    } else {
                        self.availableUpdateVersion = nil
                        completion(nil)
                    }
                }
            }.resume()
        }
    }

    func checkForUpdatesInteractively(config: PetConfig, onSaveRepoSlug: @escaping (String) -> Void) {
        guard !isCheckingUpdates else { return }
        var resolvedFeed = Self.resolveConfiguredFeed(config: config)

        if resolvedFeed == nil {
            activateSelf()
            let prompt = NSAlert()
            prompt.icon = NSApp.applicationIconImage
            prompt.messageText = "检查 PrismPet 更新"
            prompt.informativeText = "粘贴 GitHub 仓库地址（如 https://github.com/SNMY/CodingWithPets）即可检测最新 Release："
            let input = NSTextField(frame: NSRect(x: 0, y: 0, width: 340, height: 24))
            input.placeholderString = "https://github.com/SNMY/CodingWithPets"
            prompt.accessoryView = input
            prompt.addButton(withTitle: "在线检查更新")
            prompt.addButton(withTitle: "取消")
            guard prompt.runModal() == .alertFirstButtonReturn else { return }
            let rawInput = input.stringValue.trimmingCharacters(in: .whitespacesAndNewlines)
            guard let enteredFeed = Self.parseReleaseFeed(rawInput) else {
                self.showSimpleAlert(title: "仓库地址格式无效", body: "请输入完整的 GitHub 仓库链接或 owner/repo。")
                return
            }
            onSaveRepoSlug(rawInput)
            resolvedFeed = enteredFeed
        }

        guard let feed = resolvedFeed,
              let reqURL = Self.buildReleasesAPIURL(for: feed) else { return }
        let curVer = Self.currentVersionString

        isCheckingUpdates = true
        ioQueue.async { [weak self] in
            guard let self else { return }
            var req = URLRequest(url: reqURL)
            req.timeoutInterval = 10.0
            req.setValue("application/json", forHTTPHeaderField: "Accept")
            req.setValue("PrismPet/\(curVer)", forHTTPHeaderField: "User-Agent")

            URLSession.shared.dataTask(with: req) { [weak self] data, resp, err in
            DispatchQueue.main.async {
                guard let self else { return }
                self.isCheckingUpdates = false
                self.activateSelf()

                let status = (resp as? HTTPURLResponse)?.statusCode ?? 0

                if let err {
                    self.showSimpleAlert(title: "检查更新失败", body: "无法连接更新源：\(err.localizedDescription)\n你也可以直接用新版 .dmg 拖拽覆盖升级。")
                    return
                }
                if status == 404 {
                    self.showSimpleAlert(title: "暂未发布在线 Release", body: "远端仓库尚未发布 Release（当前版本 v\(curVer)）。")
                    return
                }

                var tagName: String? = nil
                var releaseNotes: String = ""
                var htmlURL: URL? = feed.webReleasesURL
                var dmgDownloadURL: URL? = nil

                if status == 200, let data,
                   let root = try? JSONSerialization.jsonObject(with: data) as? [String: Any] {
                    tagName = root["tag_name"] as? String
                    releaseNotes = ((root["body"] as? String) ?? "").trimmingCharacters(in: .whitespacesAndNewlines)
                    if let u = root["html_url"] as? String, let parsed = URL(string: u) { htmlURL = parsed }
                    if let assets = root["assets"] as? [[String: Any]] {
                        let dmgAsset = assets.first { (($0["name"] as? String) ?? "").lowercased().hasSuffix(".dmg") }
                        if let dl = dmgAsset?["browser_download_url"] as? String { dmgDownloadURL = URL(string: dl) }
                    }
                }

                guard let tag = tagName else {
                    self.showSimpleAlert(title: "检查更新失败", body: "远端返回状态异常 (HTTP \(status))，请稍后重试。")
                    return
                }

                if !Self.isRemoteVersionNewer(remote: tag, current: curVer) {
                    self.showSimpleAlert(title: "当前已是最新版本 ✓", body: "你正在使用的 PrismPet v\(curVer) 已是最新正式版。")
                    return
                }

                let previewNotes = releaseNotes.isEmpty ? "包含最新体验优化与问题修复。" : String(releaseNotes.prefix(360))
                let alert = NSAlert()
                alert.icon = NSApp.applicationIconImage
                alert.messageText = "发现新版本 \(tag)（当前 v\(curVer)）"
                alert.informativeText = previewNotes
                if dmgDownloadURL != nil && Bundle.main.bundleURL.pathExtension == "app" {
                    alert.addButton(withTitle: "一键下载并自动更新")
                    alert.addButton(withTitle: "打开网页下载页")
                    alert.addButton(withTitle: "稍后")
                    let choice = alert.runModal()
                    if choice == .alertFirstButtonReturn, let dlURL = dmgDownloadURL {
                        self.downloadAndInstallDMGUpdate(from: dlURL, versionLabel: tag, fallbackWebURL: htmlURL)
                    } else if choice == .alertSecondButtonReturn, let web = htmlURL {
                        NSWorkspace.shared.open(web)
                    }
                } else {
                    alert.addButton(withTitle: "前往下载新版")
                    alert.addButton(withTitle: "稍后")
                    if alert.runModal() == .alertFirstButtonReturn, let web = htmlURL {
                        NSWorkspace.shared.open(web)
                    }
                }
            }
            }.resume()
        }
    }

    private func downloadAndInstallDMGUpdate(from dmgURL: URL, versionLabel: String, fallbackWebURL: URL?) {
        isCheckingUpdates = true
        let targetAppURL = Bundle.main.bundleURL.standardizedFileURL

        var dlReq = URLRequest(url: dmgURL)
        dlReq.timeoutInterval = 60.0
        URLSession.shared.downloadTask(with: dlReq) { [weak self] tempFile, resp, err in
            guard let self else { return }
            let status = (resp as? HTTPURLResponse)?.statusCode ?? 0
            let mime = ((resp as? HTTPURLResponse)?.mimeType ?? "").lowercased()
            if mime.contains("html") || status == 401 || status == 403 {
                DispatchQueue.main.async {
                    self.isCheckingUpdates = false
                    NSWorkspace.shared.open(dmgURL)
                }
                return
            }
            guard err == nil, status == 200, let tempFile else {
                DispatchQueue.main.async {
                    self.isCheckingUpdates = false
                    self.activateSelf()
                    self.showSimpleAlert(title: "下载更新包失败", body: "网络中断或链接失效，请尝试从 GitHub 下载页手动下载 .dmg 覆盖安装。")
                    if let web = fallbackWebURL { NSWorkspace.shared.open(web) }
                }
                return
            }

            let workDir = FileManager.default.temporaryDirectory.appendingPathComponent("prismpet_upd_\(UUID().uuidString)")
            let dmgFile = workDir.appendingPathComponent("update.dmg")
            let mountDir = workDir.appendingPathComponent("mnt")
            let stagedApp = workDir.appendingPathComponent("PrismPet.app")

            do {
                try FileManager.default.createDirectory(at: mountDir, withIntermediateDirectories: true)
                try FileManager.default.moveItem(at: tempFile, to: dmgFile)

                let attach = Process()
                attach.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
                attach.arguments = ["attach", "-nobrowse", "-readonly", "-quiet", "-mountpoint", mountDir.path, dmgFile.path]
                try attach.run()
                attach.waitUntilExit()
                guard attach.terminationStatus == 0 else {
                    throw NSError(domain: "AppLifecycleManager", code: 20, userInfo: [NSLocalizedDescriptionKey: "无法挂载更新镜像"])
                }

                defer {
                    let detach = Process()
                    detach.executableURL = URL(fileURLWithPath: "/usr/bin/hdiutil")
                    detach.arguments = ["detach", "-quiet", "-force", mountDir.path]
                    try? detach.run()
                    detach.waitUntilExit()
                }

                let mountedApp = mountDir.appendingPathComponent("PrismPet.app")
                let mountedPlist = mountedApp.appendingPathComponent("Contents/Info.plist")
                guard let plistData = try? Data(contentsOf: mountedPlist),
                      let plistObj = try? PropertyListSerialization.propertyList(from: plistData, format: nil) as? [String: Any],
                      (plistObj["CFBundleIdentifier"] as? String) == Self.bundleIdentifier else {
                    throw NSError(domain: "AppLifecycleManager", code: 21, userInfo: [NSLocalizedDescriptionKey: "更新包标识符校验未通过"])
                }

                try FileManager.default.copyItem(at: mountedApp, to: stagedApp)
                if FileManager.default.isExecutableFile(atPath: "/usr/bin/codesign") {
                    let verify = Process()
                    verify.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
                    verify.arguments = ["--verify", "--deep", "--strict", stagedApp.path]
                    verify.standardOutput = FileHandle.nullDevice
                    verify.standardError = FileHandle.nullDevice
                    try verify.run()
                    verify.waitUntilExit()
                    guard verify.terminationStatus == 0 else {
                        throw NSError(domain: "AppLifecycleManager", code: 22, userInfo: [NSLocalizedDescriptionKey: "更新包代码签名完整性校验未通过"])
                    }
                }
                Self.stripQuarantineAndRegister(appURL: stagedApp)

                // Atomically swap `.app` on APFS BEFORE terminating so `launchd` process-group cleanup can NEVER interrupt a half-finished move!
                _ = try FileManager.default.replaceItemAt(targetAppURL, withItemAt: stagedApp)
                Self.stripQuarantineAndRegister(appURL: targetAppURL)
                try? FileManager.default.removeItem(at: workDir)

                DispatchQueue.main.async {
                    self.isCheckingUpdates = false
                    let pid = ProcessInfo.processInfo.processIdentifier
                    let relaunchScript = """
                    for _ in 1 2 3 4 5 6 7 8 9 10 11 12 13 14 15; do
                      kill -0 \(pid) 2>/dev/null || break
                      sleep 0.2
                    done
                    open -n "$1"
                    """
                    let proc = Process()
                    proc.executableURL = URL(fileURLWithPath: "/usr/bin/nohup")
                    proc.arguments = ["/bin/sh", "-c", relaunchScript, "prismpet-relauncher", targetAppURL.path]
                    proc.standardOutput = FileHandle.nullDevice
                    proc.standardError = FileHandle.nullDevice
                    try? proc.run()
                    NSApp.terminate(nil)
                }
            } catch {
                try? FileManager.default.removeItem(at: workDir)
                DispatchQueue.main.async {
                    self.isCheckingUpdates = false
                    self.activateSelf()
                    self.showSimpleAlert(title: "自动安装更新未完成", body: "\(error.localizedDescription)\n已为你打开下载页，直接拖拽新版 .dmg 到应用程序即可。")
                    if let web = fallbackWebURL { NSWorkspace.shared.open(web) }
                }
            }
        }.resume()
    }

    // MARK: - 4. Native 1-Click GUI Uninstaller (Live In-Window Teardown + Move to Trash)

    func promptAndUninstall(performWebTeardown: @escaping (@escaping () -> Void) -> Void) {
        activateSelf()
        let alert = NSAlert()
        alert.alertStyle = .warning
        alert.icon = NSApp.applicationIconImage
        alert.messageText = "卸载 PrismPet？"
        alert.informativeText = "将立即恢复已打开的 Antigravity 窗口原生界面（无需重启编辑器），自动移除生命周期插件与开机自启项，并将 PrismPet.app 移入废纸篓。"
        alert.addButton(withTitle: "卸载（保留个人配置与手账）")
        alert.addButton(withTitle: "彻底卸载（清除所有配置与手账）")
        alert.addButton(withTitle: "取消")

        let resp = alert.runModal()
        guard resp == .alertFirstButtonReturn || resp == .alertSecondButtonReturn else {
            return
        }
        let purgeData = (resp == .alertSecondButtonReturn)

        performWebTeardown { [weak self] in
            self?.finishUninstallOnMainThread(purgeUserData: purgeData)
        }
    }

    private func finishUninstallOnMainThread(purgeUserData: Bool) {
        let fm = FileManager.default

        // 1) Remove LaunchAgent plist, Antigravity hook plugin & managed TRAE argv debug flag
        try? fm.removeItem(at: Self.launchAgentPlistURL)
        try? fm.removeItem(at: Self.pluginDestDir)
        Self.syncTraeArgvJSONIfNeeded(enabled: false)
        Self.removeLegacyLauncherIfPresent()

        // 2) Optionally purge preferences, stats ledger & quota cache
        if purgeUserData {
            let cfgDir = Self.homeDir.appendingPathComponent(".gemini/config")
            for file in ["prism-pet.json", "prism-pet-stats.json", "prism-pet-quota-cache.json"] {
                try? fm.removeItem(at: cfgDir.appendingPathComponent(file))
            }
        }

        // 3) Unregister from LaunchServices & move PrismPet.app bundle to macOS Trash
        let bundleURL = Bundle.main.bundleURL.standardizedFileURL
        if bundleURL.pathExtension == "app", fm.fileExists(atPath: bundleURL.path) {
            if fm.isExecutableFile(atPath: Self.lsregisterPath) {
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: Self.lsregisterPath)
                proc.arguments = ["-u", bundleURL.path]
                proc.standardOutput = FileHandle.nullDevice
                proc.standardError = FileHandle.nullDevice
                try? proc.run()
                proc.waitUntilExit()
            }
            if (try? fm.trashItem(at: bundleURL, resultingItemURL: nil)) == nil {
                try? fm.removeItem(at: bundleURL)
            }
        }

        let done = NSAlert()
        done.messageText = "PrismPet 已干净卸载 ✓"
        done.informativeText = purgeUserData
            ? "应用已移入废纸篓，插件、开机自启与本地配置手账均已彻底清除。"
            : "应用已移入废纸篓，插件与开机自启已移除（你的个人偏好已保留）。"
        done.addButton(withTitle: "完成并退出")
        done.runModal()

        let uid = getuid()
        let cleanup = Process()
        cleanup.executableURL = URL(fileURLWithPath: "/bin/sh")
        cleanup.arguments = ["-c", "sleep 0.25; launchctl bootout gui/\(uid)/\(Self.bundleIdentifier) >/dev/null 2>&1 || true"]
        cleanup.standardOutput = FileHandle.nullDevice
        cleanup.standardError = FileHandle.nullDevice
        try? cleanup.run()

        exit(0)
    }

    // MARK: - Helpers

    private func activateSelf() {
        if #available(macOS 14.0, *) {
            NSApp.activate()
        } else {
            NSApp.activate(ignoringOtherApps: true)
        }
    }

    private func showSimpleAlert(title: String, body: String) {
        let a = NSAlert()
        a.icon = NSApp.applicationIconImage
        a.messageText = title
        a.informativeText = body
        a.addButton(withTitle: "好的")
        a.runModal()
    }

    private static func replaceFile(from src: URL, to dst: URL) {
        let fm = FileManager.default
        if let data = try? Data(contentsOf: src) {
            try? data.write(to: dst, options: .atomic)
        } else {
            try? fm.removeItem(at: dst)
            try? fm.copyItem(at: src, to: dst)
        }
    }

    private static func stripQuarantineAndRegister(appURL: URL) {
        let xattrProc = Process()
        xattrProc.executableURL = URL(fileURLWithPath: "/usr/bin/xattr")
        xattrProc.arguments = ["-cr", appURL.path]
        xattrProc.standardOutput = FileHandle.nullDevice
        xattrProc.standardError = FileHandle.nullDevice
        try? xattrProc.run()
        xattrProc.waitUntilExit()

        if FileManager.default.isExecutableFile(atPath: lsregisterPath) {
            let lsProc = Process()
            lsProc.executableURL = URL(fileURLWithPath: lsregisterPath)
            lsProc.arguments = ["-f", appURL.path]
            lsProc.standardOutput = FileHandle.nullDevice
            lsProc.standardError = FileHandle.nullDevice
            try? lsProc.run()
            lsProc.waitUntilExit()
        }
    }

    private static func removeLegacyLauncherIfPresent() {
        let legacy = homeDir.appendingPathComponent("Applications/Antigravity PrismPet.app")
        guard FileManager.default.fileExists(atPath: legacy.path) else { return }
        if FileManager.default.isExecutableFile(atPath: lsregisterPath) {
            let proc = Process()
            proc.executableURL = URL(fileURLWithPath: lsregisterPath)
            proc.arguments = ["-u", legacy.path]
            proc.standardOutput = FileHandle.nullDevice
            proc.standardError = FileHandle.nullDevice
            try? proc.run()
            proc.waitUntilExit()
        }
        try? FileManager.default.removeItem(at: legacy)
    }
}
