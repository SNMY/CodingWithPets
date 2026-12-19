import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct CustomSkinMeta: Codable, Equatable {
    let id: String
    let name: String
    let createdAt: Double
}

/// Zero-dependency dual-entry custom skin importer:
///   - Entry A: 1x `3x2` sprite sheet -> automatic white-background flood-fill cutout + uniform 160x160 slicing
///   - Entry B: 1..6 individual images (`idle` required; missing poses fall back cleanly to `idle`)
/// Stores packs strictly locally under `~/.gemini/config/prism-pet-custom/<id>/` (0 network, upgrade-safe).
final class CustomPetImporter {
    static let poses = ["idle", "walk", "sleep", "working", "reading", "dragged"]
    private static let poseLabels = ["待机 idle", "行走 walk", "休眠 sleep", "敲码 working", "阅读 reading", "拎起 dragged"]

    static func listCustomSkins() -> [CustomSkinMeta] {
        let root = HDSpriteLoader.customSkinsRoot
        let fm = FileManager.default
        guard let dirs = try? fm.contentsOfDirectory(at: root, includingPropertiesForKeys: nil, options: [.skipsHiddenFiles]) else {
            return []
        }
        var out: [CustomSkinMeta] = []
        for dir in dirs {
            let id = dir.lastPathComponent
            let hasIdle = fm.fileExists(atPath: dir.appendingPathComponent("idle.webp").path)
                || fm.fileExists(atPath: dir.appendingPathComponent("idle.png").path)
            guard hasIdle else { continue }
            let metaURL = dir.appendingPathComponent("meta.json")
            if let data = try? Data(contentsOf: metaURL),
               let meta = try? JSONDecoder().decode(CustomSkinMeta.self, from: data) {
                out.append(meta)
            } else {
                out.append(CustomSkinMeta(id: id, name: id, createdAt: 0))
            }
        }
        return out.sorted { $0.createdAt > $1.createdAt }
    }

    static func buildPromptTemplate(characterDesc: String) -> String {
        let trimmed = characterDesc.trimmingCharacters(in: .whitespacesAndNewlines)
        let subject = trimmed.isEmpty ? "一只戴圆框眼镜的蓝灰色小猫" : trimmed
        return """
        Generate ONE 3x2 character sprite sheet image for a desktop companion pet: \(subject).
        - Layout: EXACT 3 columns x 2 rows grid on a 100% pure solid flat #FFFFFF white background, wide generous pure-white margins between all 6 poses, NO grid lines, NO borders, NO text, NO labels, NO numbers, NO floor shadows, NO cast shadows.
        - Row 1 (left to right): 1. idle (sitting happily facing slightly right), 2. walk (walking cheerfully facing RIGHT), 3. sleep (curled up sleeping peacefully with eyes closed).
        - Row 2 (left to right): 4. working (sitting typing on a tiny laptop), 5. reading (sitting holding a tiny open book), 6. dragged (playfully dangled mid-air by the back, surprised face, limbs dangling).
        - Cute chibi proportions, consistent character design & colors across all 6 poses.
        """
    }

    static func sliceSpriteSheet(image: CGImage, size: Int = 200) -> [CGImage] {
        let W = image.width, H = image.height
        guard W >= 24, H >= 16 else { return [] }
        let cs = CGColorSpaceCreateDeviceRGB()
        var sdata = [UInt8](repeating: 0, count: W * H * 4)
        guard let sctx = CGContext(
            data: &sdata, width: W, height: H, bitsPerComponent: 8, bytesPerRow: W * 4,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return [] }
        sctx.draw(image, in: CGRect(x: 0, y: 0, width: W, height: H))

        let y1 = bestHorizontalCut(data: sdata, w: W, h: H, around: H / 2, radius: max(4, H / 10))
        let ys = [0, y1, H]

        var tightCrops: [CGImage] = []
        for row in 0..<2 {
            let x1 = bestVerticalCut(data: sdata, w: W, y0: ys[row], y1: ys[row + 1], around: W / 3, radius: max(4, W / 10))
            let x2 = bestVerticalCut(data: sdata, w: W, y0: ys[row], y1: ys[row + 1], around: (2 * W) / 3, radius: max(4, W / 10))
            let xs = [0, x1, x2, W]
            for col in 0..<3 {
                let rect = CGRect(x: xs[col], y: ys[row], width: max(1, xs[col + 1] - xs[col]), height: max(1, ys[row + 1] - ys[row]))
                if let cell = image.cropping(to: rect) {
                    tightCrops.append(cutoutTight(cell))
                }
            }
        }
        return normalizeFrames(tightCrops, size: size)
    }

    static func normalizeSingleImages(_ images: [CGImage], size: Int = 200, autoCutout: Bool = true) -> [CGImage] {
        let prepared = images.map { autoCutout ? cutoutTight($0) : $0 }
        return normalizeFrames(prepared, size: size)
    }

    static func saveCustomSkin(name: String, frames: [String: CGImage], flips: Set<String> = []) -> CustomSkinMeta? {
        guard let idle = frames["idle"] else { return nil }
        let cleanName = name.trimmingCharacters(in: .whitespacesAndNewlines)
        let finalName = cleanName.isEmpty ? "自定义灵宠" : String(cleanName.prefix(18))
        let id = "skin_\(Int(Date().timeIntervalSince1970))"
        let dir = HDSpriteLoader.customSkinsRoot.appendingPathComponent(id)
        let fm = FileManager.default
        do {
            try fm.createDirectory(at: dir, withIntermediateDirectories: true)
        } catch {
            return nil
        }

        let hasCwebp = fm.isExecutableFile(atPath: "/opt/homebrew/bin/cwebp")
        for pose in poses {
            guard let rawCG = frames[pose] ?? (pose == "idle" ? idle : nil) else { continue }
            let finalCG = flips.contains(pose) ? (flipHorizontal(rawCG) ?? rawCG) : rawCG
            let pngURL = dir.appendingPathComponent("\(pose).png")
            guard writePNG(finalCG, to: pngURL) else { continue }
            if hasCwebp {
                let webpURL = dir.appendingPathComponent("\(pose).webp")
                let proc = Process()
                proc.executableURL = URL(fileURLWithPath: "/opt/homebrew/bin/cwebp")
                proc.arguments = ["-quiet", "-q", "92", "-alpha_q", "98", "-m", "6", pngURL.path, "-o", webpURL.path]
                try? proc.run()
                proc.waitUntilExit()
                if proc.terminationStatus == 0 && fm.fileExists(atPath: webpURL.path) {
                    try? fm.removeItem(at: pngURL)
                }
            }
        }

        let meta = CustomSkinMeta(id: id, name: finalName, createdAt: Date().timeIntervalSince1970)
        if let data = try? JSONEncoder().encode(meta) {
            try? data.write(to: dir.appendingPathComponent("meta.json"), options: .atomic)
        }
        return meta
    }

    static func renameCustomSkin(id: String, newName: String) -> CustomSkinMeta? {
        guard !id.isEmpty, !id.contains("/"), !id.contains("..") else { return nil }
        let clean = newName.trimmingCharacters(in: .whitespacesAndNewlines)
        guard !clean.isEmpty else { return nil }
        let dir = HDSpriteLoader.customSkinsRoot.appendingPathComponent(id)
        let metaURL = dir.appendingPathComponent("meta.json")
        let created: Double
        if let data = try? Data(contentsOf: metaURL),
           let old = try? JSONDecoder().decode(CustomSkinMeta.self, from: data) {
            created = old.createdAt
        } else {
            created = Date().timeIntervalSince1970
        }
        let updated = CustomSkinMeta(id: id, name: String(clean.prefix(18)), createdAt: created)
        if let data = try? JSONEncoder().encode(updated) {
            try? data.write(to: metaURL, options: .atomic)
        }
        return updated
    }

    static func decodeBase64Image(_ dataURIOrB64: String) -> CGImage? {
        let b64: String
        if let comma = dataURIOrB64.firstIndex(of: ",") {
            b64 = String(dataURIOrB64[dataURIOrB64.index(after: comma)...])
        } else {
            b64 = dataURIOrB64
        }
        guard let data = Data(base64Encoded: b64, options: .ignoreUnknownCharacters),
              let src = CGImageSourceCreateWithData(data as CFData, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
            return nil
        }
        return cg
    }

    static func encodePreviewPNGDataURI(_ cg: CGImage) -> String? {
        let mdata = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(mdata as CFMutableData, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, cg, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return "data:image/png;base64," + (mdata as Data).base64EncodedString()
    }

    static func deleteCustomSkin(id: String) {
        guard !id.isEmpty, !id.contains("/"), !id.contains("..") else { return }
        let dir = HDSpriteLoader.customSkinsRoot.appendingPathComponent(id)
        try? FileManager.default.removeItem(at: dir)
    }

    // MARK: - Image Helpers

    private static func bestVerticalCut(data: [UInt8], w: Int, y0: Int, y1: Int, around: Int, radius: Int) -> Int {
        let lo = max(1, around - radius), hi = min(w - 2, around + radius)
        var bestX = around, bestInk = Int.max
        guard lo <= hi else { return around }
        for x in lo...hi {
            var ink = 0
            for y in stride(from: y0, to: y1, by: 2) {
                let o = (y * w + x) * 4
                if data[o + 3] > 20 && (data[o] < 238 || data[o + 1] < 238 || data[o + 2] < 238) {
                    ink += 1
                }
            }
            if ink < bestInk || (ink == bestInk && abs(x - around) < abs(bestX - around)) {
                bestInk = ink; bestX = x
            }
        }
        return bestX
    }

    private static func bestHorizontalCut(data: [UInt8], w: Int, h: Int, around: Int, radius: Int) -> Int {
        let lo = max(1, around - radius), hi = min(h - 2, around + radius)
        var bestY = around, bestInk = Int.max
        guard lo <= hi else { return around }
        for y in lo...hi {
            var ink = 0
            for x in stride(from: 0, to: w, by: 2) {
                let o = (y * w + x) * 4
                if data[o + 3] > 20 && (data[o] < 238 || data[o + 1] < 238 || data[o + 2] < 238) {
                    ink += 1
                }
            }
            if ink < bestInk || (ink == bestInk && abs(y - around) < abs(bestY - around)) {
                bestInk = ink; bestY = y
            }
        }
        return bestY
    }

    private static func cutoutTight(_ cg: CGImage, tol: Int = 24) -> CGImage {
        let w = cg.width, h = cg.height
        var data = [UInt8](repeating: 0, count: w * h * 4)
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: &data, width: w, height: h, bitsPerComponent: 8, bytesPerRow: w * 4,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return cg }
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))

        // Only run white flood-fill if corners look opaque white (preserve already-transparent PNG/WebP!)
        let corners = [(0, 0), (w - 1, 0), (0, h - 1), (w - 1, h - 1)]
        let opaqueWhiteCorners = corners.filter { x, y in
            let o = (y * w + x) * 4
            let a = Int(data[o + 3]), r = Int(data[o]), g = Int(data[o + 1]), b = Int(data[o + 2])
            return a > 200 && min(r, min(g, b)) >= 255 - tol && (max(r, max(g, b)) - min(r, min(g, b))) <= 16
        }.count

        if opaqueWhiteCorners >= 2 {
            var vis = [UInt8](repeating: 0, count: w * h)
            var q: [Int] = []
            q.reserveCapacity(w * 2 + h * 2)
            func push(_ x: Int, _ y: Int) {
                let i = y * w + x
                if vis[i] == 0 { vis[i] = 1; q.append(i) }
            }
            for x in 0..<w { push(x, 0); push(x, h - 1) }
            for y in 0..<h { push(0, y); push(w - 1, y) }
            var head = 0
            while head < q.count {
                let cur = q[head]; head += 1
                let o = cur * 4
                let r = Int(data[o]), g = Int(data[o + 1]), b = Int(data[o + 2])
                if data[o + 3] == 0 || (min(r, min(g, b)) >= 255 - tol && (max(r, max(g, b)) - min(r, min(g, b))) <= 14) {
                    data[o] = 0; data[o + 1] = 0; data[o + 2] = 0; data[o + 3] = 0
                    let x = cur % w, y = cur / w
                    if x > 0 { push(x - 1, y) }
                    if x + 1 < w { push(x + 1, y) }
                    if y > 0 { push(x, y - 1) }
                    if y + 1 < h { push(x, y + 1) }
                }
            }
            var soften: [(Int, Int)] = []
            if w > 2 && h > 2 {
                for y in 1..<(h - 1) {
                    for x in 1..<(w - 1) {
                        let idx = y * w + x
                        let o = idx * 4
                        if data[o + 3] == 0 { continue }
                        if data[(idx - 1) * 4 + 3] == 0 || data[(idx + 1) * 4 + 3] == 0 || data[(idx - w) * 4 + 3] == 0 || data[(idx + w) * 4 + 3] == 0 {
                            let r = Int(data[o]), g = Int(data[o + 1]), b = Int(data[o + 2])
                            let lum = (r * 299 + g * 587 + b * 114) / 1000
                            if lum >= 165 && (max(r, max(g, b)) - min(r, min(g, b))) <= 24 {
                                soften.append((x, y))
                            }
                        }
                    }
                }
            }
            for (x, y) in soften {
                let o = (y * w + x) * 4
                let lum = (Int(data[o]) + Int(data[o + 1]) + Int(data[o + 2])) / 3
                let newA = max(0, min(255, (238 - lum) * 3))
                if newA < 20 {
                    data[o] = 0; data[o + 1] = 0; data[o + 2] = 0; data[o + 3] = 0
                } else {
                    let dark = UInt8(max(30, min(255, (48 * newA) / 255)))
                    data[o] = dark; data[o + 1] = dark; data[o + 2] = dark; data[o + 3] = UInt8(newA)
                }
            }
        }

        var minX = w, minY = h, maxX = -1, maxY = -1
        for y in 0..<h {
            for x in 0..<w where data[(y * w + x) * 4 + 3] > 20 {
                if x < minX { minX = x }; if x > maxX { maxX = x }
                if y < minY { minY = y }; if y > maxY { maxY = y }
            }
        }
        guard maxX >= minX, maxY >= minY, let full = ctx.makeImage(),
              let cropped = full.cropping(to: CGRect(x: minX, y: minY, width: maxX - minX + 1, height: maxY - minY + 1)) else {
            return cg
        }
        return cropped
    }

    private static func normalizeFrames(_ crops: [CGImage], size: Int) -> [CGImage] {
        guard !crops.isEmpty else { return [] }
        let pad = max(4, size / 44)
        let maxBox = CGFloat(size - pad * 2)
        // Anchor scale on idle (index 0) targeting ~90% frame height to match built-in storybook sprites,
        // while keeping relative proportions for other poses (only clamping individual outliers that overflow).
        let idleCrop = crops[0]
        let targetIdleH = CGFloat(size) * 0.90
        let scaleByH = targetIdleH / CGFloat(max(1, idleCrop.height))
        let scaleByW = maxBox / CGFloat(max(1, idleCrop.width))
        let baseScale = min(scaleByH, scaleByW)
        let cs = CGColorSpaceCreateDeviceRGB()

        return crops.enumerated().compactMap { idx, cropped in
            let pose = idx < poses.count ? poses[idx] : "idle"
            let cw = CGFloat(max(1, cropped.width))
            let ch = CGFloat(max(1, cropped.height))
            let fitScale = min(baseScale, maxBox / cw, maxBox / ch)
            let dw = max(1, cw * fitScale)
            let dh = max(1, ch * fitScale)
            let dx = (CGFloat(size) - dw) * 0.5
            let dy: CGFloat = (pose == "dragged") ? ((CGFloat(size) - dh) * 0.5) : 5.0
            guard let outCtx = CGContext(
                data: nil, width: size, height: size, bitsPerComponent: 8, bytesPerRow: size * 4,
                space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
            ) else { return nil }
            outCtx.interpolationQuality = .high
            outCtx.draw(cropped, in: CGRect(x: dx, y: dy, width: dw, height: dh))
            return outCtx.makeImage()
        }
    }

    private static func flipHorizontal(_ cg: CGImage) -> CGImage? {
        let cs = CGColorSpaceCreateDeviceRGB()
        guard let ctx = CGContext(
            data: nil, width: cg.width, height: cg.height, bitsPerComponent: 8, bytesPerRow: cg.width * 4,
            space: cs, bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        ) else { return nil }
        ctx.translateBy(x: CGFloat(cg.width), y: 0)
        ctx.scaleBy(x: -1, y: 1)
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: cg.width, height: cg.height))
        return ctx.makeImage()
    }

    private static func writePNG(_ cg: CGImage, to url: URL) -> Bool {
        guard let dest = CGImageDestinationCreateWithURL(url as CFURL, UTType.png.identifier as CFString, 1, nil) else {
            return false
        }
        CGImageDestinationAddImage(dest, cg, nil)
        return CGImageDestinationFinalize(dest)
    }

    // MARK: - Lightweight Native AppKit Importer Window

    private static var activeWindowController: CustomPetImporterWindowController?

    static func presentImporter(onImported: @escaping (CustomSkinMeta) -> Void) {
        if let existing = activeWindowController {
            existing.onImported = onImported
            existing.showWindow(nil)
            existing.window?.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }
        let wc = CustomPetImporterWindowController(onImported: onImported)
        wc.onClose = { activeWindowController = nil }
        activeWindowController = wc
        wc.showWindow(nil)
        wc.window?.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
    }
}

private final class CustomPetImporterWindowController: NSWindowController {
    var onImported: (CustomSkinMeta) -> Void
    var onClose: (() -> Void)?

    private let nameField = NSTextField(string: "")
    private let descField = NSTextField(string: "")
    private let statusLabel = NSTextField(labelWithString: "支持拖入或选择 1 张 3×2 姿势表自动切图，或选择 1–6 张散图（仅 1 张也可）。")
    private var previewViews: [NSImageView] = []
    private var flipChecks: [NSButton] = []
    private var loadedFrames: [String: CGImage] = [:]
    private let saveBtn = NSButton(title: "保存并立即启用", target: nil, action: nil)

    init(onImported: @escaping (CustomSkinMeta) -> Void) {
        self.onImported = onImported
        let win = NSWindow(
            contentRect: NSRect(x: 0, y: 0, width: 560, height: 390),
            styleMask: [.titled, .closable],
            backing: .buffered,
            defer: false
        )
        win.title = "PrismPet · 导入自定义皮肤（本地零联网）"
        win.isReleasedWhenClosed = false
        win.center()
        super.init(window: win)
        buildUI()
    }

    required init?(coder: NSCoder) { fatalError("init(coder:) not implemented") }

    private func buildUI() {
        guard let content = window?.contentView else { return }
        let root = NSStackView()
        root.orientation = .vertical
        root.alignment = .leading
        root.spacing = 12
        root.edgeInsets = NSEdgeInsets(top: 16, left: 18, bottom: 16, right: 18)
        root.translatesAutoresizingMaskIntoConstraints = false
        content.addSubview(root)
        NSLayoutConstraint.activate([
            root.topAnchor.constraint(equalTo: content.topAnchor),
            root.bottomAnchor.constraint(equalTo: content.bottomAnchor),
            root.leadingAnchor.constraint(equalTo: content.leadingAnchor),
            root.trailingAnchor.constraint(equalTo: content.trailingAnchor),
        ])

        // Row 1: Prompt builder + Copy button
        let promptRow = NSStackView()
        promptRow.spacing = 8
        let descLbl = NSTextField(labelWithString: "角色描述")
        descField.placeholderString = "例如：戴圆框眼镜的蓝灰色小猫"
        descField.widthAnchor.constraint(equalToConstant: 290).isActive = true
        let copyBtn = NSButton(title: "复制 3×2 生图提示词", target: self, action: #selector(onCopyPrompt))
        promptRow.addArrangedSubview(descLbl)
        promptRow.addArrangedSubview(descField)
        promptRow.addArrangedSubview(copyBtn)
        root.addArrangedSubview(promptRow)

        // Row 2: Skin Name + Entry A / B buttons
        let actRow = NSStackView()
        actRow.spacing = 8
        let nameLbl = NSTextField(labelWithString: "皮肤名称")
        nameField.placeholderString = "例如：蓝猫眼镜"
        nameField.widthAnchor.constraint(equalToConstant: 150).isActive = true
        let sheetBtn = NSButton(title: "导入 3×2 姿势表…", target: self, action: #selector(onPickSheet))
        let multiBtn = NSButton(title: "导入 1–6 张散图…", target: self, action: #selector(onPickIndividual))
        actRow.addArrangedSubview(nameLbl)
        actRow.addArrangedSubview(nameField)
        actRow.addArrangedSubview(sheetBtn)
        actRow.addArrangedSubview(multiBtn)
        root.addArrangedSubview(actRow)

        // Row 3: 6-pose preview strip
        let grid = NSStackView()
        grid.spacing = 8
        grid.distribution = .fillEqually
        grid.widthAnchor.constraint(equalToConstant: 520).isActive = true
        for (idx, pose) in CustomPetImporter.poses.enumerated() {
            let col = NSStackView()
            col.orientation = .vertical
            col.alignment = .centerX
            col.spacing = 4

            let iv = NSImageView()
            iv.wantsLayer = true
            iv.layer?.backgroundColor = (idx % 2 == 0)
                ? NSColor(white: 0.95, alpha: 1).cgColor
                : NSColor(red: 0.14, green: 0.15, blue: 0.17, alpha: 1).cgColor
            iv.layer?.cornerRadius = 8
            iv.imageScaling = .scaleProportionallyUpOrDown
            iv.widthAnchor.constraint(equalToConstant: 76).isActive = true
            iv.heightAnchor.constraint(equalToConstant: 76).isActive = true

            let lbl = NSTextField(labelWithString: pose)
            lbl.font = .systemFont(ofSize: 10.5, weight: .medium)
            let flip = NSButton(checkboxWithTitle: "翻转", target: self, action: #selector(onToggleFlip(_:)))
            flip.tag = idx
            flip.font = .systemFont(ofSize: 10)

            col.addArrangedSubview(iv)
            col.addArrangedSubview(lbl)
            col.addArrangedSubview(flip)
            grid.addArrangedSubview(col)
            previewViews.append(iv)
            flipChecks.append(flip)
        }
        root.addArrangedSubview(grid)

        // Row 4: Status + Save/Cancel
        statusLabel.font = .systemFont(ofSize: 11)
        statusLabel.textColor = .secondaryLabelColor
        statusLabel.lineBreakMode = .byWordWrapping
        root.addArrangedSubview(statusLabel)

        let foot = NSStackView()
        foot.spacing = 8
        let spacer = NSView()
        spacer.setContentHuggingPriority(.defaultLow, for: .horizontal)
        saveBtn.target = self
        saveBtn.action = #selector(onSave)
        saveBtn.keyEquivalent = "\r"
        saveBtn.isEnabled = false
        let closeBtn = NSButton(title: "关闭", target: self, action: #selector(onCloseClicked))
        foot.addArrangedSubview(spacer)
        foot.addArrangedSubview(closeBtn)
        foot.addArrangedSubview(saveBtn)
        foot.widthAnchor.constraint(equalToConstant: 520).isActive = true
        root.addArrangedSubview(foot)

        NotificationCenter.default.addObserver(
            self,
            selector: #selector(onWindowWillClose),
            name: NSWindow.willCloseNotification,
            object: window
        )
    }

    @objc private func onCopyPrompt() {
        let prompt = CustomPetImporter.buildPromptTemplate(characterDesc: descField.stringValue)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(prompt, forType: .string)
        statusLabel.stringValue = "已复制 3×2 标准生图提示词 ✓ 直接粘贴到任意生图工具即可。"
    }

    @objc private func onPickSheet() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .webP]
        panel.allowsMultipleSelection = false
        guard panel.runModal() == .OK, let url = panel.url,
              let src = CGImageSourceCreateWithURL(url as CFURL, nil),
              let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else { return }

        let frames = CustomPetImporter.sliceSpriteSheet(image: cg, size: 160)
        guard frames.count == 6 else {
            statusLabel.stringValue = "切图失败：请确认上传的是清晰的 3 列 × 2 行图片。"
            return
        }
        loadedFrames.removeAll()
        for (i, pose) in CustomPetImporter.poses.enumerated() {
            loadedFrames[pose] = frames[i]
            flipChecks[i].state = .off
        }
        refreshPreviews()
        saveBtn.isEnabled = true
        statusLabel.stringValue = "已自动抠图并切出 6 个姿势（160×160）。核对无误后点击「保存并立即启用」。"
    }

    @objc private func onPickIndividual() {
        let panel = NSOpenPanel()
        panel.allowedContentTypes = [.png, .jpeg, .webP]
        panel.allowsMultipleSelection = true
        panel.message = "按文件名（idle/walk/sleep/working/reading/dragged）自动匹配；只选 1 张也可作为待机图。"
        guard panel.runModal() == .OK, !panel.urls.isEmpty else { return }

        var rawMap: [String: CGImage] = [:]
        var fallbackList: [CGImage] = []
        for url in panel.urls.prefix(6) {
            guard let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                  let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else { continue }
            let base = url.deletingPathExtension().lastPathComponent.lowercased()
            if let hit = CustomPetImporter.poses.first(where: { base.contains($0) }) {
                rawMap[hit] = cg
            } else {
                fallbackList.append(cg)
            }
        }
        for pose in CustomPetImporter.poses where rawMap[pose] == nil && !fallbackList.isEmpty {
            rawMap[pose] = fallbackList.removeFirst()
        }
        guard !rawMap.isEmpty else { return }
        let orderedPoses = CustomPetImporter.poses.filter { rawMap[$0] != nil }
        let normalized = CustomPetImporter.normalizeSingleImages(orderedPoses.compactMap { rawMap[$0] }, size: 160, autoCutout: true)
        loadedFrames.removeAll()
        for (i, pose) in orderedPoses.enumerated() where i < normalized.count {
            loadedFrames[pose] = normalized[i]
        }
        if loadedFrames["idle"] == nil, let first = normalized.first {
            loadedFrames["idle"] = first
        }
        for i in 0..<flipChecks.count { flipChecks[i].state = .off }
        refreshPreviews()
        saveBtn.isEnabled = loadedFrames["idle"] != nil
        statusLabel.stringValue = "已导入 \(loadedFrames.count) 张散图（缺失姿势自动复用 idle）。点击「保存并立即启用」。"
    }

    @objc private func onToggleFlip(_ sender: NSButton) {
        refreshPreviews()
    }

    private func refreshPreviews() {
        for (i, pose) in CustomPetImporter.poses.enumerated() {
            guard let cg = loadedFrames[pose] ?? loadedFrames["idle"] else {
                previewViews[i].image = nil
                continue
            }
            let ns = NSImage(cgImage: cg, size: NSSize(width: cg.width, height: cg.height))
            if flipChecks[i].state == .on {
                let flipped = NSImage(size: ns.size, flipped: false) { r in
                    guard let ctx = NSGraphicsContext.current?.cgContext else { return false }
                    ctx.translateBy(x: r.width, y: 0)
                    ctx.scaleBy(x: -1, y: 1)
                    ns.draw(in: r)
                    return true
                }
                previewViews[i].image = flipped
            } else {
                previewViews[i].image = ns
            }
        }
    }

    @objc private func onSave() {
        var flips: Set<String> = []
        for (i, pose) in CustomPetImporter.poses.enumerated() where flipChecks[i].state == .on {
            flips.insert(pose)
        }
        guard let meta = CustomPetImporter.saveCustomSkin(name: nameField.stringValue, frames: loadedFrames, flips: flips) else {
            statusLabel.stringValue = "保存失败：请检查 ~/.gemini/config 目录写入权限。"
            return
        }
        onImported(meta)
        window?.close()
    }

    @objc private func onCloseClicked() { window?.close() }
    @objc private func onWindowWillClose() { onClose?() }
}
