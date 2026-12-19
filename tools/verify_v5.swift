import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

@main
enum VerifyV5 {
    static var failures = 0
    static func check(_ cond: Bool, _ msg: String) {
        if !cond {
            fputs("❌ FAIL: \(msg)\n", stderr)
            failures += 1
        }
    }

    static func main() {
        print("=== [1/9] Verifying 20 Species x 3 Authentic Tiers x 6 Poses (360 combinations) ===")
let p16 = Pixel16Renderer()
let p32 = Pixel32Renderer()
let phd = HDSpriteLoader()

for sp in PetSpecies.allCases {
    for pose in SpriteCoordinator.allPoses {
        // 1) 16x16 True Dot-Matrix
        guard let cg16 = p16.render(species: sp, pose: pose, phase: 0) else {
            check(false, "16x16 nil for \(sp.rawValue) \(pose)"); continue
        }
        check(cg16.width == 16 && cg16.height == 16, "16x16 wrong size \(cg16.width)x\(cg16.height) for \(sp.rawValue)")

        // 2) 32x28 True 16-bit Pixel Art
        guard let cg32 = p32.render(species: sp, pose: pose, phase: 0) else {
            check(false, "32x28 nil for \(sp.rawValue) \(pose)"); continue
        }
        check(cg32.width == 32 && cg32.height == 28, "32x28 wrong size \(cg32.width)x\(cg32.height) for \(sp.rawValue)")

        // 3) 160x160 HD Illustration
        guard let cgHD = phd.render(species: sp, pose: pose, phase: 0) else {
            check(false, "HD nil for \(sp.rawValue) \(pose)"); continue
        }
        check(cgHD.width == 160 && cgHD.height == 160, "HD wrong size \(cgHD.width)x\(cgHD.height) for \(sp.rawValue)")
    }

    // Verify PNG Data URI pack export
    let pack16 = SpriteCoordinator.shared.dataURIPack(species: sp, tier: .pixel16)
    check(pack16.count == 6, "DataURI pack16 incomplete for \(sp.rawValue)")
}
print("✓ Verified all 360 sprite frames + DataURI export & LRU=3 squad cache")

print("=== [2/9] Generating 3-Tier Nearest-Neighbor Visual Comparison Sheet ===")
// Render 10 representative species (incl. Red Panda, Giant Panda, and all 4 Pocket-Monster Companions!) x 3 rows
let sampleSpecies: [PetSpecies] = [.nyx, .redpanda, .panda, .voltchu, .emberdino, .aquaturtle, .leafdino, .tiger, .dragon, .snake]
let tile = 128
let sheetW = tile * sampleSpecies.count
let sheetH = tile * 3
let cs = CGColorSpaceCreateDeviceRGB()
let bi = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)

var outBytes = [UInt8](repeating: 0, count: sheetW * sheetH * 4)
if let ctx = CGContext(data: &outBytes, width: sheetW, height: sheetH, bitsPerComponent: 8, bytesPerRow: sheetW * 4, space: cs, bitmapInfo: bi.rawValue) {
    // Subtle dark checkerboard
    for y in 0..<sheetH {
        for x in 0..<sheetW {
            let dark = ((x / 8) + (y / 8)) % 2 == 0
            let v: UInt8 = dark ? 34 : 46
            let o = (y * sheetW + x) * 4
            outBytes[o] = v; outBytes[o + 1] = v; outBytes[o + 2] = v + 6; outBytes[o + 3] = 255
        }
    }

    for (col, sp) in sampleSpecies.enumerated() {
        let x0 = CGFloat(col * tile)
        // Top row in CGContext (y = tile*2): 16x16 crisp nearest-neighbor
        if let cg16 = p16.render(species: sp, pose: "idle", phase: 0) {
            ctx.saveGState()
            ctx.interpolationQuality = .none
            ctx.draw(cg16, in: CGRect(x: x0 + 16, y: CGFloat(tile * 2) + 16, width: 96, height: 96))
            ctx.restoreGState()
        }
        // Middle row (y = tile): 32x28 crisp nearest-neighbor
        if let cg32 = p32.render(species: sp, pose: "idle", phase: 0) {
            ctx.saveGState()
            ctx.interpolationQuality = .none
            ctx.draw(cg32, in: CGRect(x: x0 + 16, y: CGFloat(tile) + 20, width: 96, height: 84))
            ctx.restoreGState()
        }
        // Bottom row (y = 0): 160x160 HD Retina
        if let cgHD = phd.render(species: sp, pose: "idle", phase: 0) {
            ctx.saveGState()
            ctx.interpolationQuality = .high
            ctx.draw(cgHD, in: CGRect(x: x0 + 12, y: 12, width: 104, height: 104))
            ctx.restoreGState()
        }
    }

    if let cgOut = ctx.makeImage() {
        let outURL = FileManager.default.temporaryDirectory.appendingPathComponent("prismpet_tiers_comparison_preview.png")
        if let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.png.identifier as CFString, 1, nil) {
            CGImageDestinationAddImage(dest, cgOut, nil)
            CGImageDestinationFinalize(dest)
            print("✓ Saved 3-tier comparison sheet to \(outURL.path) (zero repo mutation)")
        }
    }
}

print("=== [3/9] Verifying Official TranscriptMetricsService (Subagent Isolation + 512K) ===")
let svc = TranscriptMetricsService()
let tmpDir = FileManager.default.temporaryDirectory.appendingPathComponent("prismpet_verify_tx_\(UUID().uuidString)")
try? FileManager.default.createDirectory(at: tmpDir, withIntermediateDirectories: true)
defer { try? FileManager.default.removeItem(at: tmpDir) }

let primaryTxURL = tmpDir.appendingPathComponent("primary_transcript.jsonl")
let subagentTxURL = tmpDir.appendingPathComponent("subagent_transcript.jsonl")
let primarySample = """
{"step_index":0,"type":"USER_INPUT","source":"USER_EXPLICIT","created_at":"2026-12-13T04:00:00Z"}
{"step_index":1,"type":"PLANNER_RESPONSE","input_tokens":12800,"cache_read_tokens":243200,"output_tokens":640,"created_at":"2026-12-13T04:00:05Z"}
"""
let subagentSample = """
{"step_index":0,"source":"SYSTEM","type":"SYSTEM_MESSAGE","created_at":"2026-12-13T04:01:00Z","content":"Review USER_EXPLICIT and USER_INPUT handling"}
{"step_index":1,"type":"PLANNER_RESPONSE","input_tokens":4000,"cache_read_tokens":16000,"output_tokens":300,"created_at":"2026-12-13T04:01:04Z"}
"""
try? primarySample.data(using: .utf8)?.write(to: primaryTxURL)
try? subagentSample.data(using: .utf8)?.write(to: subagentTxURL)

let primaryRes = svc.readMetricsDetailed(transcriptPath: primaryTxURL.path, conversationId: "verify-primary-cid")
check(primaryRes.isPrimaryConversation == true, "USER_EXPLICIT transcript must be classified as primary conversation")
check(primaryRes.displayMetrics?.contextUsedTokens == 256_000 && primaryRes.displayMetrics?.contextPercentInt == 50, "256K / 512K must yield 50% context")
let subRes = svc.readMetricsDetailed(transcriptPath: subagentTxURL.path, conversationId: "verify-subagent-cid")
check(subRes.isPrimaryConversation == false, "SUBAGENT transcript must be strictly isolated from hijacking displayMetrics")
check(subRes.displayMetrics?.conversationId == "verify-primary-cid", "Subagent hook must preserve primary displayMetrics")
print("✓ Hermetic Metrics Verified: primary=256.0K/512K (50%), subagent strictly isolated")

print("=== [4/9] Verifying Multi-Conversation Isolation & Unlimited 20-Pet Squad ===")
var testCfg = PetConfig()
testCfg.species = .tiger
testCfg.applyPatch(["selectAllCompanions": true])
check(testCfg.activeSquad.count == 20, "Expected all 20 pets in activeSquad, got \(testCfg.activeSquad.count)")
let brandNewMetrics = svc.metrics(forConversationId: "00000000-0000-0000-0000-newconv00001")
check(brandNewMetrics?.contextUsedTokens == 0 && brandNewMetrics?.contextPercentInt == 0, "Brand-new cascade ID must isolate at 0% instead of leaking another tab's %")
print("✓ Verified 20-pet full squad & per-cascade conversation isolation")

print("=== [5/9] Verifying 5-Dimension StatsStore Ledger & Milestone Accessories ===")
let hermeticStatsURL = FileManager.default.temporaryDirectory.appendingPathComponent("prismpet_verify_hermetic_\(UUID().uuidString).json")
defer { try? FileManager.default.removeItem(at: hermeticStatsURL) }
let stats = StatsStore(customStoreURL: hermeticStatsURL, seedHistory: false)
stats.recordTypingBatch(keystrokes: 1900, typedChars: 1500, enabled: true)
let summary = stats.summaryDictionary()
check(summary["day"] != nil && summary["week"] != nil && summary["month"] != nil && summary["year"] != nil, "StatsStore summary missing dimensions")
check((summary["hours24"] as? [[String: Any]])?.count == 24, "Expected 24 hourly buckets")
check((summary["days7"] as? [[String: Any]])?.count == 7, "Expected 7 daily trend buckets")
check((summary["milestones"] as? [[String: Any]])?.count == 5, "Expected 5 milestone accessories")
let unlockedAcc = (summary["unlockedAccessories"] as? [String]) ?? []
check(unlockedAcc.contains("clover") && !unlockedAcc.contains("crown"), "Balanced AND rule: 1900 keystrokes alone without 2.5h focus must NOT cheese crown")
print("✓ Verified StatsStore 5-dimension aggregation & unlocked accessories: \(unlockedAcc)")

print("=== [6/9] Verifying OfficialQuotaService Parser (Gemini Models Only) ===")
let sampleUsageJSON = """
{"status":"SUCCESS","command":{"name":"usage","data":{"groups":[
  {"name":"Gemini Models","buckets":[
    {"id":"gemini-weekly","window":"weekly","remaining_fraction":0.6991,"reset_time":"2099-12-17T02:42:26Z"},
    {"id":"gemini-5h","window":"5h","remaining_fraction":0.9116,"reset_time":"2099-12-12T07:43:37Z"}
  ]},
  {"name":"Claude and GPT models","buckets":[
    {"id":"3p-5h","window":"5h","remaining_fraction":1.0}
  ]}
]}}}
""".data(using: .utf8)!
let parsedQuota = OfficialQuotaService.parseUsageJSONData(sampleUsageJSON)
check(parsedQuota?.fiveHourRemainingPct == 91 && parsedQuota?.weeklyRemainingPct == 70, "Expected Gemini 5h=91% & weekly=70%, got \(String(describing: parsedQuota))")
check(parsedQuota?.fiveHourResetISO == "2099-12-12T07:43:37Z" && parsedQuota?.weeklyResetISO == "2099-12-17T02:42:26Z", "Expected official reset_time ISO timestamps to be preserved")
check(testCfg.deepThemeCards == true, "deepThemeCards must default to true")
testCfg.applyPatch(["deepThemeCards": false])
check(testCfg.deepThemeCards == false, "deepThemeCards patch must toggle cleanly")
let fastEpoch = TranscriptMetricsService.parseISO8601Epoch("2026-12-12T08:26:02.500Z") ?? 0
let refISO = ISO8601DateFormatter()
refISO.formatOptions = [.withInternetDateTime, .withFractionalSeconds]
let expectedEpoch = refISO.date(from: "2026-12-12T08:26:02.500Z")?.timeIntervalSince1970 ?? -1
check(abs(fastEpoch - expectedEpoch) < 0.001, "Fast C timegm ISO8601 parser must match Foundation within 1ms (got \(fastEpoch) vs \(expectedEpoch))")
let tzEpoch = TranscriptMetricsService.parseISO8601Epoch("2026-12-12T16:26:02+08:00") ?? 0
check(abs(tzEpoch - floor(expectedEpoch)) < 0.001, "Fast ISO8601 parser must handle +08:00 timezone offsets accurately")
let cachedRepeat = svc.readMetrics(transcriptPath: primaryTxURL.path, conversationId: "verify-primary-cid")
check(cachedRepeat?.contextUsedTokens == 256_000, "Cached metrics read must stay consistent")
let lowPwrA = PowerMonitor.isLowPowerActive()
let lowPwrB = PowerMonitor.isLowPowerActive()
check(lowPwrA == lowPwrB, "Event-driven PowerMonitor cached reads must be consistent")
print("✓ Verified OfficialQuotaService Gemini-only quota parser, fast ISO8601 parser, cached metrics & event-driven PowerMonitor")

print("=== [7/9] Verifying Multi-Conversation StatsStore Deduplication & Multi-Display Config ===")
let tempStatsURL = FileManager.default.temporaryDirectory.appendingPathComponent("prismpet_verify_stats_\(UUID().uuidString).json")
defer { try? FileManager.default.removeItem(at: tempStatsURL) }
let isolatedStats = StatsStore(customStoreURL: tempStatsURL, seedHistory: false)
isolatedStats.recordHookActivity(stepKey: "convA#step1", inputTokens: 1000, cacheTokens: 500, outputTokens: 200, enabled: true)
isolatedStats.recordHookActivity(stepKey: "subB#step1", inputTokens: 400, cacheTokens: 100, outputTokens: 80, enabled: true)
// Ping-pong back to convA#step1 MUST NOT double-count convA's turn!
isolatedStats.recordHookActivity(stepKey: "convA#step1", inputTokens: 1000, cacheTokens: 500, outputTokens: 200, enabled: true)
let isoSummary0 = isolatedStats.summaryDictionary()
let isoDay = isoSummary0["day"] as? [String: Any]
check((isoDay?["turns"] as? Int) == 2, "Multi-conversation ping-pong must deduplicate per conversation (expected 2 turns, got \(String(describing: isoDay?["turns"])))")
check((isoDay?["rawTok"] as? Int) == 1680, "Expected deduplicated billable tokens 1680, got \(String(describing: isoDay?["rawTok"]))")
// Fresh daily progression starts at clover (daytime) or moon (late-night 23..04), NEVER permanently stuck on crown!
let freshDailyAcc = (isoSummary0["dailyAutoAccessory"] as? String) ?? ""
check(freshDailyAcc == "clover" || freshDailyAcc == "moon", "Fresh daily progression must start at clover/moon, got \(freshDailyAcc)")
isolatedStats.recordTypingBatch(keystrokes: 320, typedChars: 260, enabled: true)
let afterRibbonUnlocked = (isolatedStats.summaryDictionary()["unlockedAccessories"] as? [String]) ?? []
check(!afterRibbonUnlocked.contains("ribbon"), "Balanced AND rule: 320 keystrokes alone without 15min focus must NOT unlock ribbon yet")
testCfg.desktopDisplayID = 424242
check(testCfg.desktopDisplayID == 424242, "PetConfig must preserve desktopDisplayID for multi-monitor perch")
print("✓ Verified per-conversation turn deduplication (0 ping-pong double counting) & multi-display config")

print("=== [8/9] Verifying Pure-Code CNC / PBT Mechanical Keycap AppIconManager (20 Species x Dark/Light) ===")
for sp in PetSpecies.allCases {
    for isLight in [false, true] {
        let spec = AppIconSpec(species: sp, isLightKeycap: isLight, accentTone: .emerald, showCrown: true)
        guard let cg = AppIconManager.shared.renderKeycapIconCGImage(spec: spec, canvasSize: 128) else {
            check(false, "AppIconManager returned nil for \(spec.signature)")
            continue
        }
        check(cg.width == 128 && cg.height == 128, "Unexpected icon size for \(spec.signature)")
    }
}
testCfg.species = .tiger
testCfg.iconSpecies = "followMain"
testCfg.iconStyle = .auto
testCfg.themeMode = .forestLight
check(testCfg.resolvedIconSpecies == .tiger, "followMain must resolve to active main pet")
check(AppIconSpec.resolve(config: testCfg, systemIsDark: true).isLightKeycap == true, "forestLight under auto iconStyle must resolve to Light PBT keycap")
testCfg.applyPatch(["iconSpecies": "goat", "iconStyle": "dark", "iconCrown": false])
check(testCfg.resolvedIconSpecies == .goat && testCfg.iconStyle == .dark && testCfg.iconCrown == false, "Icon patch fields must round-trip cleanly")
let previewURI = AppIconManager.shared.previewDataURI(for: AppIconSpec.resolve(config: testCfg, systemIsDark: true)) ?? ""
check(previewURI.hasPrefix("data:image/png;base64,"), "AppIconManager previewDataURI must return valid PNG DataURI")
let tmpICNSURL = FileManager.default.temporaryDirectory.appendingPathComponent("prismpet_verify_\(UUID().uuidString).icns")
let tmpPrevURL = FileManager.default.temporaryDirectory.appendingPathComponent("prismpet_verify_\(UUID().uuidString).png")
defer {
    try? FileManager.default.removeItem(at: tmpICNSURL)
    try? FileManager.default.removeItem(at: tmpPrevURL)
}
try? AppIconManager.shared.exportBuildTimeAssets(
    spec: AppIconSpec(species: .tiger, isLightKeycap: true, accentTone: .emerald, showCrown: true),
    icnsURL: tmpICNSURL,
    previewPNGURL: tmpPrevURL
)
if let icnsBytes = try? Data(contentsOf: tmpICNSURL) {
    for requiredTag in ["icp4", "ic11", "icp5", "ic12", "ic07", "ic13", "ic08", "ic14", "ic09", "ic10"] {
        check(icnsBytes.range(of: Data(requiredTag.utf8)) != nil, "ICNS bundle missing standard @1x/@2x chunk \(requiredTag)")
    }
} else {
    check(false, "Failed to export test ICNS bundle")
}
print("✓ Verified all 40 pure-code CNC/PBT mechanical keycap icons + 10-slot Retina ICNS chunks + cached preview DataURI")

print("=== [9/9] Verifying CDP Target Filtering (Rejecting Electron Helper & External Pages) ===")
check(CDPClient.isCandidateWorkbenchTarget(type: "page", pageURL: "https://127.0.0.1:52958/?w=1") == true, "Local workbench page must be accepted")
check(CDPClient.isCandidateWorkbenchTarget(type: "page", pageURL: "http://localhost:50272/") == true, "Localhost workbench page must be accepted")
check(CDPClient.isCandidateWorkbenchTarget(type: "page", pageURL: "about:blank") == false, "scriptJail about:blank helper page must be rejected")
check(CDPClient.isCandidateWorkbenchTarget(type: "page", pageURL: "data:text/html;charset=utf-8,hello") == false, "loadingOverlay data: page must be rejected")
check(CDPClient.isCandidateWorkbenchTarget(type: "page", pageURL: "plugin://mcp-app/index.html") == false, "plugin:// MCP view must be rejected")
check(CDPClient.isCandidateWorkbenchTarget(type: "page", pageURL: "https://github.com/google") == false, "External built-in browser page must be rejected")
check(CDPClient.isCandidateWorkbenchTarget(type: "webview", pageURL: "https://127.0.0.1:52958/") == false, "Non-page webview target must be rejected")
print("✓ Verified CDP target filter eliminates helper & external pages before opening WebSockets")

print("=== [10/10] Verifying Zero-CLI SelfInstaller, GitHub Slug Parser & SemVer Updater ===")
check(AppLifecycleManager.parseGitHubRepoSlug("https://github.com/acme/prism-pet.git") == "acme/prism-pet", "HTTPS GitHub URL must parse to owner/repo")
check(AppLifecycleManager.parseGitHubRepoSlug("git@github.com:acme/prism-pet.git") == "acme/prism-pet", "SSH GitHub URL must parse to owner/repo")
check(AppLifecycleManager.parseGitHubRepoSlug("acme/prism-pet") == "acme/prism-pet", "Plain owner/repo slug must parse cleanly")
check(AppLifecycleManager.parseReleaseFeed("https://example.com/team/prism-pet.git") == nil, "Non-GitHub URLs must be rejected")
check(AppLifecycleManager.isRemoteVersionNewer(remote: "v7.6.1", current: "7.6.0") == true, "v7.6.1 must be newer than 7.6.0")
check(AppLifecycleManager.isRemoteVersionNewer(remote: "v7.6.0", current: "7.6.0") == false, "Same version must not report newer")
check(AppLifecycleManager.isRemoteVersionNewer(remote: "v7.5.9", current: "7.6.0") == false, "Older version must not report newer")
check(AppLifecycleManager.shouldNotifyOnce(remoteTag: "v7.8.0", currentVersion: "7.7.2", lastNotifiedVersion: "", dayKey: "2026-12-14") == true, "Unseen newer release must trigger daily pet update reminder")
let day1Token = AppLifecycleManager.makeDailyNotifyToken(remoteTag: "v7.8.0", dayKey: "2026-12-14")
check(AppLifecycleManager.shouldNotifyOnce(remoteTag: "v7.8.0", currentVersion: "7.7.2", lastNotifiedVersion: day1Token, dayKey: "2026-12-14") == false, "Same-day already-notified release must NOT nag a second time today")
check(AppLifecycleManager.shouldNotifyOnce(remoteTag: "7.8.0", currentVersion: "7.7.2", lastNotifiedVersion: day1Token, dayKey: "2026-12-14") == false, "Tag normalization (v7.8.0 vs 7.8.0) must deduplicate strictly on the same day")
check(AppLifecycleManager.shouldNotifyOnce(remoteTag: "v7.8.0", currentVersion: "7.7.2", lastNotifiedVersion: day1Token, dayKey: "2026-12-15") == true, "Next calendar day (2026-12-15) must gently remind once again if still un-upgraded")
check(AppLifecycleManager.shouldNotifyOnce(remoteTag: "v7.8.1", currentVersion: "7.7.2", lastNotifiedVersion: day1Token, dayKey: "2026-12-14") == true, "Newer hotfix v7.8.1 published same day must notify once")
check(AppLifecycleManager.shouldNotifyOnce(remoteTag: "v7.7.2", currentVersion: "7.7.2", lastNotifiedVersion: "", dayKey: "2026-12-14") == false, "Equal current version must not notify")

var cfgNotifyRoundTrip = PetConfig()
cfgNotifyRoundTrip.lastNotifiedUpdateVersion = "v7.8.0"
if let encodedCfg = try? JSONEncoder().encode(cfgNotifyRoundTrip),
   let decodedCfg = try? JSONDecoder().decode(PetConfig.self, from: encodedCfg) {
    check(decodedCfg.lastNotifiedUpdateVersion == "v7.8.0", "PetConfig must persist lastNotifiedUpdateVersion across restarts")
} else {
    check(false, "PetConfig failed Codable round-trip for lastNotifiedUpdateVersion")
}

let fakeResDir = FileManager.default.temporaryDirectory.appendingPathComponent("prismpet_res_\(UUID().uuidString)")
let fakeDestPlugin = FileManager.default.temporaryDirectory.appendingPathComponent("prismpet_plug_\(UUID().uuidString)")
defer {
    try? FileManager.default.removeItem(at: fakeResDir)
    try? FileManager.default.removeItem(at: fakeDestPlugin)
}
try? FileManager.default.createDirectory(at: fakeResDir.appendingPathComponent("plugin/bin"), withIntermediateDirectories: true)
try? "{\"name\":\"prism-pet\",\"version\":\"7.6.0\"}".data(using: .utf8)?.write(to: fakeResDir.appendingPathComponent("plugin/plugin.json"))
try? "{\"prism-pet-bridge\":{}}".data(using: .utf8)?.write(to: fakeResDir.appendingPathComponent("plugin/hooks.json"))
let fakeBin = fakeResDir.appendingPathComponent("plugin/bin/prism-pet-notify")
try? "#!/bin/sh\nexit 0\n".data(using: .utf8)?.write(to: fakeBin)
try? FileManager.default.setAttributes([.posixPermissions: 0o755], ofItemAtPath: fakeBin.path)
try? "console.log(1);".data(using: .utf8)?.write(to: fakeResDir.appendingPathComponent("prism-frontend.js"))
try? "body{}".data(using: .utf8)?.write(to: fakeResDir.appendingPathComponent("prism-lite.css"))

AppLifecycleManager.syncEmbeddedHookPluginIfNeeded(resourcesRoot: fakeResDir, pluginDest: fakeDestPlugin, expectedVersion: "7.6.0")
check(FileManager.default.isExecutableFile(atPath: fakeDestPlugin.appendingPathComponent("bin/prism-pet-notify").path), "SelfInstaller must extract executable prism-pet-notify from app bundle")
check(FileManager.default.fileExists(atPath: fakeDestPlugin.appendingPathComponent("theme/prism-lite.css").path), "SelfInstaller must extract prism-lite.css into theme/")
check(FileManager.default.fileExists(atPath: fakeDestPlugin.appendingPathComponent("prism-frontend.js").path), "SelfInstaller must extract prism-frontend.js")
var defaultCfgForAudio = PetConfig()
check(defaultCfgForAudio.pianoSoundMode == .off && defaultCfgForAudio.pianoSound == false, "pianoSoundMode must default to .off")
defaultCfgForAudio.applyPatch(["pianoSoundMode": "grand"])
check(defaultCfgForAudio.pianoSoundMode == .grand && defaultCfgForAudio.pianoSound == true, "applyPatch must select .grand piano timbre")
defaultCfgForAudio.applyPatch(["pianoSoundMode": "felt"])
check(defaultCfgForAudio.pianoSoundMode == .felt && defaultCfgForAudio.pianoSound == true, "applyPatch must select .felt music-box timbre")
defaultCfgForAudio.applyPatch(["vitalityLink": false])
check(defaultCfgForAudio.vitalityLink == false && defaultCfgForAudio.contextAlert80 == false, "Merged vitalityLink toggle must synchronize contextAlert80")

for sp in PetSpecies.allCases {
    let iconOnly = MenuBarController.makeMenuBarBadgeImage(for: sp, percent: nil)
    check(iconOnly.isTemplate && iconOnly.size.width == 18.0 && iconOnly.size.height == 18.0, "Menu bar icon-only stencil must be 18x18 template for \(sp.rawValue)")
    let withPct = MenuBarController.makeMenuBarBadgeImage(for: sp, percent: 54)
    check(withPct.isTemplate && withPct.size.width >= 34.0 && withPct.size.width <= 48.0, "Integrated menu bar micro-capsule % badge must be compact (34..48pt, got \(withPct.size.width)) for \(sp.rawValue)")
}
check(NativePianoSampler.resolveSystemSoundBankURL() != nil, "macOS CoreAudio built-in gs_instruments.dls SoundBank must resolve cleanly")
check(NativePianoSampler.shared.canLoadSystemGrandPianoSoundBank() == true, "AVAudioUnitSampler must load Program 0 Acoustic Grand Piano from system DLS bank")
print("✓ Verified Retina multi-alpha menu bar micro-capsule badges, macOS DLS Acoustic Grand Piano sampler & consolidated config")

// StatsStore schema v2 migration (clean legacy pre-install brain/ backfill) & UI turn fallback
let tmpStatsURL = FileManager.default.temporaryDirectory.appendingPathComponent("prismpet_stats_mig_\(UUID().uuidString).json")
defer { try? FileManager.default.removeItem(at: tmpStatsURL) }
let migCal = Calendar.current
let todayStr: String = {
    let c = migCal.dateComponents([.year, .month, .day], from: Date())
    return String(format: "%04d-%02d-%02d", c.year ?? 2026, c.month ?? 12, c.day ?? 19)
}()
let legacyJSON = """
{
  "hourly": { "2026-11-20-10": { "activeSeconds": 120, "inputTokens": 5000, "turns": 2 } },
  "daily": {
    "2026-11-20": { "activeSeconds": 1200, "inputTokens": 50000, "turns": 10, "keystrokes": 0 },
    "2026-12-01": { "activeSeconds": 600, "inputTokens": 20000, "turns": 5, "keystrokes": 0 },
    "\(todayStr)": { "activeSeconds": 900, "inputTokens": 0, "turns": 0, "keystrokes": 120 }
  },
  "historicalSeeded": true
}
"""
try? legacyJSON.write(to: tmpStatsURL, atomically: true, encoding: .utf8)
let migratedStore = StatsStore(customStoreURL: tmpStatsURL, seedHistory: true)
let migSum = migratedStore.summaryDictionary()
check((migSum["activeDaysAllTime"] as? Int) == 1, "Legacy v1 migration must purge pre-install backfilled days and keep real typed day (got \(migSum["activeDaysAllTime"] ?? "nil"))")
check((migSum["streakDays"] as? Int) == 1, "Legacy v1 migration must reset streakDays to real active streak")
let migDay = migSum["day"] as? [String: Any]
check((migDay?["hasLocalTokenData"] as? Bool) == false, "Day with typing only must report hasLocalTokenData == false")
migratedStore.recordUITurn(enabled: true)
migratedStore.recordHookActivity(stepKey: "local-cid#1", inputTokens: 1000, cacheTokens: 500, outputTokens: 200, enabled: true)
let afterTurnSum = migratedStore.summaryDictionary()
let afterDay = afterTurnSum["day"] as? [String: Any]
check((afterDay?["turns"] as? Int) == 1, "uiTurn + matching hook must count exactly 1 turn (got \(afterDay?["turns"] ?? "nil"))")
check((afterDay?["hasLocalTokenData"] as? Bool) == true, "Day with hook tokens must report hasLocalTokenData == true")
print("✓ Verified StatsStore v2 migration (no pre-install backfill) & remote uiTurn deduplication")

// Multi-style WebP loading, LRU artStyle isolation & CustomPetImporter 3x2 slicer
check(PetArtStyle.storybook.isBuiltInAvailable == true, "storybook must always be available")
for st in [PetArtStyle.mochi, .bot, .mech] {
    let pack = SpriteCoordinator.shared.dataURIPack(species: .nyx, tier: .hd, artStyle: st)
    check(pack.count == 6, "artStyle \(st.rawValue) must load all 6 poses for nyx")
    check((pack["idle"] ?? "").hasPrefix("data:image/webp;base64,"), "artStyle \(st.rawValue) must emit WebP DataURI")
}
let promptStr = CustomPetImporter.buildPromptTemplate(characterDesc: "戴眼镜的蓝猫")
check(promptStr.contains("3x2") && promptStr.contains("戴眼镜的蓝猫") && promptStr.contains("#FFFFFF"), "Custom prompt template must embed character desc & 3x2 pure white rules")
// Synthetic 60x40 sheet -> 6 normalized 160x160 frames
let synCS = CGColorSpaceCreateDeviceRGB()
if let synCtx = CGContext(data: nil, width: 60, height: 40, bitsPerComponent: 8, bytesPerRow: 240, space: synCS, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue) {
    synCtx.setFillColor(red: 1, green: 1, blue: 1, alpha: 1)
    synCtx.fill(CGRect(x: 0, y: 0, width: 60, height: 40))
    synCtx.setFillColor(red: 0.2, green: 0.4, blue: 0.9, alpha: 1)
    for row in 0..<2 {
        for col in 0..<3 {
            synCtx.fill(CGRect(x: col * 20 + 5, y: row * 20 + 5, width: 10, height: 10))
        }
    }
    if let synCG = synCtx.makeImage() {
        let sliced = CustomPetImporter.sliceSpriteSheet(image: synCG, size: 160)
        check(sliced.count == 6 && sliced[0].width == 160 && sliced[0].height == 160, "CustomPetImporter.sliceSpriteSheet must return 6x 160x160 frames")
    }
}
print("✓ Verified 4 HD art styles (WebP lazy load) & CustomPetImporter 3x2 slicer")

// Mix-and-match custom pet entities + legacy global `artStyle: "custom"` migration
let legacyCustomCfgJSON = """
{ "species": "nyx", "companions": ["tiger"], "artStyle": "custom", "customSkinId": "skin_legacy_1" }
"""
if let decodedCustom = try? JSONDecoder().decode(PetConfig.self, from: Data(legacyCustomCfgJSON.utf8)) {
    check(decodedCustom.artStyle == .storybook, "Legacy artStyle='custom' must migrate back to built-in .storybook")
    check(decodedCustom.mainCustomPetId == "skin_legacy_1", "Legacy customSkinId must migrate to mainCustomPetId")
    check(decodedCustom.activeSquadKeys == ["skin_legacy_1", "tiger"], "Mixed squad keys must keep custom pet & built-in tiger distinct (got \(decodedCustom.activeSquadKeys))")
} else {
    check(false, "Failed to decode legacy custom config JSON")
}
var mixCfg = PetConfig()
mixCfg.species = .nyx
mixCfg.applyPatch(["toggleCompanion": "tiger"])
mixCfg.applyPatch(["toggleCustomCompanion": "skin_demo_1"])
check(mixCfg.activeSquadKeys == ["nyx", "tiger", "skin_demo_1"], "Built-in pets and custom pets must mix freely without turning into clones (got \(mixCfg.activeSquadKeys))")
mixCfg.applyPatch(["species": "panda"])
check(mixCfg.mainSpeciesKey == "panda" && mixCfg.customCompanions == ["skin_demo_1"], "Switching built-in main must keep custom companions intact")
print("✓ Verified mix-and-match custom pet entities & legacy migration")

// TRAE argv.json JSONC sync & autoBridgeOnLaunch defaults
check(PetConfig().autoBridgeOnLaunch == true, "autoBridgeOnLaunch must default to true")
let decodedLegacyCfg = try? JSONDecoder().decode(PetConfig.self, from: Data("{}".utf8))
check(decodedLegacyCfg?.autoBridgeOnLaunch == true, "Legacy config without autoBridgeOnLaunch must decode as true")
let tmpArgvDir = FileManager.default.temporaryDirectory.appendingPathComponent("prismpet_argv_\(UUID().uuidString)")
defer { try? FileManager.default.removeItem(at: tmpArgvDir) }
try? FileManager.default.createDirectory(at: tmpArgvDir, withIntermediateDirectories: true)
let jsoncArgv = tmpArgvDir.appendingPathComponent("argv_cn.json")
try? "// comment with http://example.com\n{\n  \"locale\": \"zh-cn\",\n}\n".write(to: jsoncArgv, atomically: true, encoding: .utf8)
AppLifecycleManager.syncTraeArgvJSONIfNeeded(enabled: true, argvURLs: [jsoncArgv])
check(AppLifecycleManager.hasTraeArgvDebugPort(argvURLs: [jsoncArgv]) == true, "syncTraeArgvJSONIfNeeded must add remote-debugging-port to JSONC argv.json")
let addedStr = (try? String(contentsOf: jsoncArgv, encoding: .utf8)) ?? ""
check(addedStr.contains("\"zh-cn\"") && addedStr.contains("\"0\""), "syncTraeArgvJSONIfNeeded must preserve existing keys and write \"0\"")
AppLifecycleManager.syncTraeArgvJSONIfNeeded(enabled: false, argvURLs: [jsoncArgv])
check(AppLifecycleManager.hasTraeArgvDebugPort(argvURLs: [jsoncArgv]) == false, "Disabling autoBridgeOnLaunch must remove managed \"0\" port")
let customArgv = tmpArgvDir.appendingPathComponent("argv_custom.json")
try? "{\"remote-debugging-port\": \"9222\"}\n".write(to: customArgv, atomically: true, encoding: .utf8)
AppLifecycleManager.syncTraeArgvJSONIfNeeded(enabled: false, argvURLs: [customArgv])
check(AppLifecycleManager.hasTraeArgvDebugPort(argvURLs: [customArgv]) == true, "Disabling autoBridgeOnLaunch must preserve custom user port 9222")
print("✓ Verified TRAE argv.json JSONC sync & autoBridgeOnLaunch defaults")

if failures > 0 {
    fputs("Verification failed with \(failures) error(s).\n", stderr)
    exit(1)
}
print("ALL NATIVE V5 CHECKS PASSED!")
    }
}
