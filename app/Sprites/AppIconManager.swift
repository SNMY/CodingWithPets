import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

/// Value specification uniquely identifying a CNC/PBT Keycap App Icon variant.
struct AppIconSpec: Equatable, Hashable {
    let species: PetSpecies
    let isLightKeycap: Bool
    let accentTone: AccentTone
    let showCrown: Bool

    var signature: String {
        "\(species.rawValue)|\(isLightKeycap ? "light" : "dark")|\(accentTone.rawValue)|\(showCrown ? "1" : "0")"
    }

    static func resolve(config: PetConfig, systemIsDark: Bool) -> AppIconSpec {
        AppIconSpec(
            species: config.resolvedIconSpecies,
            isLightKeycap: config.iconStyle.resolvesToLight(themeMode: config.themeMode, systemIsDark: systemIsDark),
            accentTone: config.accentTone,
            showCrown: config.iconCrown
        )
    }
}

/// Pure-Code CNC / Retro-PBT Mechanical Keycap App Icon Engine (0 AI assets, 0 MB disk bloat, 0 idle CPU).
/// - Single Source of Truth: drives both build-time `AppIcon.icns` packaging and live dynamic icon switching
///   across all 20 species x Dark/Light keycaps x 4 accent light-pipes, plus `128x128` Settings preview DataURIs.
/// - Idempotent persistence: records `.applied-icon-sig` inside `Contents/Resources/` so cold launches perform
///   `0` disk writes, while app upgrades via `install.sh` self-heal the user's chosen icon automatically.
final class AppIconManager {
    static let shared = AppIconManager()

    private static let sigMarkerFileName = ".applied-icon-v2-sig"
    private static let lsregisterPath = "/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"
    private let lock = NSLock()
    private let workQueue = DispatchQueue(label: "io.local.prismpet.appicon", qos: .utility)
    private let pixel16 = Pixel16Renderer()

    private var lastScheduledSignature: String = ""
    private var didApplyRuntimeImage: Bool = false
    private var generation: UInt64 = 0
    private var previewDataURICache: [String: String] = [:]
    private var previewCacheOrder: [String] = []

    private init() {}

    // MARK: - Live Settings Preview (Cached 128x128 PNG DataURI)

    func previewDataURI(for spec: AppIconSpec) -> String? {
        let sig = spec.signature
        lock.lock()
        if let hit = previewDataURICache[sig] {
            lock.unlock()
            return hit
        }
        lock.unlock()

        // Render at 256px and downsample cleanly to 128px inside an explicit autoreleasepool
        let uri: String? = autoreleasepool {
            guard let master256 = renderKeycapIconCGImage(spec: spec, canvasSize: 256),
                  let scaled128 = Self.downsample(master256, to: 128),
                  let pngData = Self.encodePNGData(scaled128) else {
                return nil
            }
            return "data:image/png;base64," + pngData.base64EncodedString()
        }
        guard let uri else { return nil }

        lock.lock()
        previewDataURICache[sig] = uri
        previewCacheOrder.removeAll { $0 == sig }
        previewCacheOrder.append(sig)
        if previewCacheOrder.count > 12, let oldest = previewCacheOrder.first {
            previewCacheOrder.removeFirst()
            previewDataURICache.removeValue(forKey: oldest)
        }
        lock.unlock()
        return uri
    }

    // MARK: - Persistent macOS App Icon Sync (Launchpad / Finder / Spotlight / Runtime)

    func syncAppIconIfNeeded(config: PetConfig, systemIsDark: Bool, force: Bool = false) {
        let spec = AppIconSpec.resolve(config: config, systemIsDark: systemIsDark)
        let sig = spec.signature
        let needRuntimeOnly = config.showDockIcon && !didApplyRuntimeImage

        lock.lock()
        if !force && !needRuntimeOnly && sig == lastScheduledSignature {
            lock.unlock()
            return
        }
        lastScheduledSignature = sig
        generation &+= 1
        let expectedGen = generation
        lock.unlock()

        workQueue.asyncAfter(deadline: .now() + 0.05) { [weak self] in
            guard let self else { return }
            self.lock.lock()
            let isLatest = (self.generation == expectedGen)
            self.lock.unlock()
            guard isLatest else { return }
            self.applyIconOnUtilityQueue(spec: spec, expectedGen: expectedGen, force: force, ensureRuntimeImage: config.showDockIcon)
        }
    }

    private func applyIconOnUtilityQueue(spec: AppIconSpec, expectedGen: UInt64, force: Bool, ensureRuntimeImage: Bool) {
        let bundleURL = Bundle.main.bundleURL
        let isAppBundle = bundleURL.pathExtension == "app"
        let resourcesURL = Bundle.main.resourceURL
        let markerURL = resourcesURL?.appendingPathComponent(Self.sigMarkerFileName)

        let diskAlreadyMatches: Bool = {
            guard !force, isAppBundle, let mURL = markerURL,
                  let onDiskSig = (try? String(contentsOf: mURL, encoding: .utf8))?.trimmingCharacters(in: .whitespacesAndNewlines) else {
                return false
            }
            return onDiskSig == spec.signature
        }()

        if diskAlreadyMatches && !ensureRuntimeImage {
            return
        }

        // Wrap transient CoreGraphics / ImageIO buffers in an explicit autoreleasepool
        let runtimeDockCG: CGImage? = autoreleasepool {
            if diskAlreadyMatches {
                return renderKeycapIconCGImage(spec: spec, canvasSize: 512)
            }
            guard let master1024 = renderKeycapIconCGImage(spec: spec, canvasSize: 1024) else { return nil }

            lock.lock()
            let stillLatest = (generation == expectedGen)
            lock.unlock()
            guard stillLatest else { return nil }

            if isAppBundle {
                let bundleWritable = FileManager.default.isWritableFile(atPath: bundleURL.path)
                if let resURL = resourcesURL, FileManager.default.isWritableFile(atPath: resURL.path) {
                    let icnsURL = resURL.appendingPathComponent("AppIcon.icns")
                    try? Self.writeICNSBundle(master1024: master1024, to: icnsURL)
                    if let mURL = markerURL {
                        try? spec.signature.data(using: .utf8)?.write(to: mURL, options: .atomic)
                    }
                }
                if bundleWritable {
                    // Strip any legacy FinderInfo/ResourceFork xattrs so strict macOS Gatekeeper/codesign stays 100% clean
                    let iconForkURL = bundleURL.appendingPathComponent("Icon\r")
                    if FileManager.default.fileExists(atPath: iconForkURL.path) {
                        try? FileManager.default.removeItem(at: iconForkURL)
                    }
                    _ = removexattr(bundleURL.path, "com.apple.FinderInfo", 0)

                    // Re-seal ad-hoc bundle signature so `codesign --verify --deep --strict` always remains 100% valid!
                    if FileManager.default.isExecutableFile(atPath: "/usr/bin/codesign") {
                        let signProc = Process()
                        signProc.executableURL = URL(fileURLWithPath: "/usr/bin/codesign")
                        signProc.arguments = ["--force", "--deep", "--sign", "-", bundleURL.path]
                        signProc.standardOutput = FileHandle.nullDevice
                        signProc.standardError = FileHandle.nullDevice
                        try? signProc.run()
                        signProc.waitUntilExit()
                    }
                    // Bump `.app` modification timestamp + notify LaunchServices so Finder / Launchpad / Spotlight reload `AppIcon.icns`
                    try? FileManager.default.setAttributes([.modificationDate: Date()], ofItemAtPath: bundleURL.path)
                    NSWorkspace.shared.noteFileSystemChanged(bundleURL.path)
                    if FileManager.default.isExecutableFile(atPath: Self.lsregisterPath) {
                        let proc = Process()
                        proc.executableURL = URL(fileURLWithPath: Self.lsregisterPath)
                        proc.arguments = ["-f", bundleURL.path]
                        proc.standardOutput = FileHandle.nullDevice
                        proc.standardError = FileHandle.nullDevice
                        try? proc.run()
                        proc.waitUntilExit()
                    }
                }
            }
            return Self.downsample(master1024, to: 512)
        }

        guard let dockCG = runtimeDockCG else { return }
        didApplyRuntimeImage = true
        DispatchQueue.main.async {
            NSApp.applicationIconImage = NSImage(cgImage: dockCG, size: NSSize(width: 256, height: 256))
        }
    }

    // MARK: - Build-Time Offline Export Helper (`tools/generate_app_icon.swift`)

    func exportBuildTimeAssets(spec: AppIconSpec, icnsURL: URL, previewPNGURL: URL) throws {
        guard let master1024 = renderKeycapIconCGImage(spec: spec, canvasSize: 1024) else {
            throw NSError(domain: "AppIconManager", code: 1, userInfo: [NSLocalizedDescriptionKey: "Failed to render 1024px master keycap icon"])
        }
        try Self.writeICNSBundle(master1024: master1024, to: icnsURL)
        guard let preview256 = Self.downsample(master1024, to: 256),
              let pngData = Self.encodePNGData(preview256) else {
            throw NSError(domain: "AppIconManager", code: 2, userInfo: [NSLocalizedDescriptionKey: "Failed to encode 256px preview PNG"])
        }
        try pngData.write(to: previewPNGURL, options: .atomic)
    }

    // MARK: - Pure CoreGraphics CNC / Retro-PBT Keycap Renderer

    func renderKeycapIconCGImage(spec: AppIconSpec, canvasSize: Int = 1024) -> CGImage? {
        let S = CGFloat(canvasSize)
        let k = S / 256.0
        // Exact Apple macOS HIG proportions: 824x824 body inside 1024x1024 canvas (100px margin, 22.5% continuous corner)
        let pad = 25.0 * k
        let body = S - pad * 2.0
        let cornerRad = body * 0.225

        let cs = CGColorSpaceCreateDeviceRGB()
        let bi = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)

        // Single-buffer pure CoreGraphics pipeline (0 CALayer / 0 CoreAnimation offscreen heap!)
        guard let ctx = CGContext(
            data: nil, width: canvasSize, height: canvasSize,
            bitsPerComponent: 8, bytesPerRow: canvasSize * 4,
            space: cs, bitmapInfo: bi.rawValue
        ) else { return nil }

        // Flip once to top-down coordinates (0,0 = top-left)
        ctx.translateBy(x: 0, y: S)
        ctx.scaleBy(x: 1, y: -1)

        let bodyRect = CGRect(x: pad, y: pad, width: body, height: body)
        let squirclePath = Self.continuousSquirclePath(in: bodyRect, cornerRadius: cornerRad)

        // 1) Authentic Apple HIG outer ambient drop shadow (note: CGContext setShadow offset is in device space)
        ctx.saveGState()
        let shadowAlpha: CGFloat = spec.isLightKeycap ? 0.24 : 0.38
        ctx.setShadow(
            offset: CGSize(width: 0, height: -3.2 * k),
            blur: 6.8 * k,
            color: CGColor(red: 0.04, green: 0.06, blue: 0.10, alpha: shadowAlpha)
        )
        ctx.addPath(squirclePath)
        ctx.setFillColor(spec.isLightKeycap ? Self.rgb(0xCB, 0xD5, 0xE1) : Self.rgb(0x0F, 0x13, 0x1B))
        ctx.fillPath()
        ctx.restoreGState()

        // 2) Clip directly to G2-continuous squircle path and draw CNC/PBT keycap interior
        ctx.saveGState()
        ctx.addPath(squirclePath)
        ctx.clip()
        drawKeycapInteriorTopDown(ctx: ctx, spec: spec, pad: pad, body: body, cornerRad: cornerRad, squirclePath: squirclePath, k: k, cs: cs)
        ctx.restoreGState()

        return ctx.makeImage()
    }

    /// Analytical G2-continuous curvature squircle matching Apple's `kCACornerCurveContinuous`:
    /// - Flat straight middle edges with zero curvature jump (`y' = 0, y'' = 0` at shoulder join)
    /// - Exact 45° diagonal intersection (`half - 0.29289 * r`) aligning 1:1 with CNC chamfer ridges
    private static func continuousSquirclePath(in rect: CGRect, cornerRadius r: CGFloat) -> CGPath {
        let halfW = rect.width * 0.5
        let halfH = rect.height * 0.5
        let cx = rect.midX
        let cy = rect.midY
        let c = min(min(halfW, halfH), 1.1676 * r)
        let sx = halfW - c
        let sy = halfH - c
        let n = 2.4
        let invN = 1.0 / n
        let steps = 28

        let path = CGMutablePath()
        // Top straight edge -> Top-Right corner
        path.move(to: CGPoint(x: cx - sx, y: rect.minY))
        path.addLine(to: CGPoint(x: cx + sx, y: rect.minY))
        for i in 1...steps {
            let theta = (Double(i) / Double(steps)) * (.pi * 0.5)
            let ux = pow(sin(theta), invN)
            let uy = pow(cos(theta), invN)
            path.addLine(to: CGPoint(x: cx + sx + c * CGFloat(ux), y: cy - sy - c * CGFloat(uy)))
        }
        // Right straight edge -> Bottom-Right corner
        path.addLine(to: CGPoint(x: rect.maxX, y: cy + sy))
        for i in 1...steps {
            let theta = (Double(i) / Double(steps)) * (.pi * 0.5)
            let ux = pow(cos(theta), invN)
            let uy = pow(sin(theta), invN)
            path.addLine(to: CGPoint(x: cx + sx + c * CGFloat(ux), y: cy + sy + c * CGFloat(uy)))
        }
        // Bottom straight edge -> Bottom-Left corner
        path.addLine(to: CGPoint(x: cx - sx, y: rect.maxY))
        for i in 1...steps {
            let theta = (Double(i) / Double(steps)) * (.pi * 0.5)
            let ux = pow(sin(theta), invN)
            let uy = pow(cos(theta), invN)
            path.addLine(to: CGPoint(x: cx - sx - c * CGFloat(ux), y: cy + sy + c * CGFloat(uy)))
        }
        // Left straight edge -> Top-Left corner
        path.addLine(to: CGPoint(x: rect.minX, y: cy - sy))
        for i in 1...steps {
            let theta = (Double(i) / Double(steps)) * (.pi * 0.5)
            let ux = pow(cos(theta), invN)
            let uy = pow(sin(theta), invN)
            path.addLine(to: CGPoint(x: cx - sx - c * CGFloat(ux), y: cy - sy - c * CGFloat(uy)))
        }
        path.closeSubpath()
        return path
    }

    private func drawKeycapInteriorTopDown(
        ctx: CGContext,
        spec: AppIconSpec,
        pad: CGFloat,
        body: CGFloat,
        cornerRad: CGFloat,
        squirclePath: CGPath,
        k: CGFloat,
        cs: CGColorSpace
    ) {
        let isLight = spec.isLightKeycap
        let dishX = pad + 18.5 * k
        let dishY = pad + 13.5 * k
        let dishW = body - 37.0 * k
        let dishH = body - 42.0 * k
        let dishRad = 27.0 * k

        // 1) Base / Bottom Keycap Skirt Gradient
        let skirtStops: [CGColor] = isLight
            ? [Self.rgb(0xE2, 0xE7, 0xF0), Self.rgb(0xCB, 0xD3, 0xE1), Self.rgb(0xAE, 0xB8, 0xCA)]
            : [Self.rgb(0x2A, 0x32, 0x42), Self.rgb(0x17, 0x1C, 0x26), Self.rgb(0x0C, 0x0F, 0x16)]
        let skirtLocs: [CGFloat] = [0.0, 0.65, 1.0]
        if let grad = CGGradient(colorsSpace: cs, colors: skirtStops as CFArray, locations: skirtLocs) {
            ctx.saveGState()
            ctx.clip(to: CGRect(x: pad, y: pad, width: body, height: body))
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: pad, y: pad),
                end: CGPoint(x: pad, y: pad + body),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
            ctx.restoreGState()
        }

        // 2) Top, Left, Right 3D Trapezoidal Keycap Walls (aligned strictly to 45° rounded-arc tangents so zero sharp miter triangles peek outside the rounded dish corners!)
        let oOff = cornerRad * 0.2929
        let iOff = dishRad * 0.2929
        let oTL = CGPoint(x: pad + oOff, y: pad + oOff)
        let oTR = CGPoint(x: pad + body - oOff, y: pad + oOff)
        let oBL = CGPoint(x: pad + oOff, y: pad + body - oOff)
        let oBR = CGPoint(x: pad + body - oOff, y: pad + body - oOff)

        let iTL = CGPoint(x: dishX + iOff, y: dishY + iOff)
        let iTR = CGPoint(x: dishX + dishW - iOff, y: dishY + iOff)
        let iBL = CGPoint(x: dishX + iOff, y: dishY + dishH - iOff)
        let iBR = CGPoint(x: dishX + dishW - iOff, y: dishY + dishH - iOff)
        let centerPt = CGPoint(x: dishX + dishW * 0.5, y: dishY + dishH * 0.5)

        // Extend each wall wedge past the dish perimeter toward centerPt; dishPath cleanly masks the interior!
        Self.fillPolygon(
            ctx,
            points: [CGPoint(x: pad, y: pad), CGPoint(x: pad + body, y: pad), oTR, iTR, centerPt, iTL, oTL],
            color: isLight ? Self.rgb(0xF5, 0xF7, 0xFB) : Self.rgb(0x31, 0x3A, 0x4D)
        )
        Self.fillPolygon(
            ctx,
            points: [CGPoint(x: pad, y: pad), oTL, iTL, centerPt, iBL, oBL, CGPoint(x: pad, y: pad + body)],
            color: isLight ? Self.rgb(0xE6, 0xEB, 0xF3) : Self.rgb(0x22, 0x29, 0x37)
        )
        Self.fillPolygon(
            ctx,
            points: [CGPoint(x: pad + body, y: pad), CGPoint(x: pad + body, y: pad + body), oBR, iBR, centerPt, iTR, oTR],
            color: isLight ? Self.rgb(0xCF, 0xD7, 0xE5) : Self.rgb(0x18, 0x1D, 0x28)
        )

        // 45-degree CNC chamfer ridge highlights connecting exact arc midpoints
        ctx.saveGState()
        ctx.setStrokeColor(isLight ? CGColor(red: 1, green: 1, blue: 1, alpha: 0.72) : CGColor(red: 1, green: 1, blue: 1, alpha: 0.14))
        ctx.setLineWidth(1.2 * k)
        ctx.setLineCap(.round)
        for (a, b) in [(oTL, iTL), (oTR, iTR), (oBL, iBL), (oBR, iBR)] {
            ctx.move(to: a)
            ctx.addLine(to: b)
            ctx.strokePath()
        }
        ctx.restoreGState()

        // 3) Spherical Recessed Keycap Dish Top
        let dishRect = CGRect(x: dishX, y: dishY, width: dishW, height: dishH)
        let dishPath = CGPath(roundedRect: dishRect, cornerWidth: dishRad, cornerHeight: dishRad, transform: nil)
        let dishStops: [CGColor] = isLight
            ? [Self.rgb(0xEA, 0xEE, 0xF5), Self.rgb(0xF6, 0xF8, 0xFC), Self.rgb(0xFD, 0xFE, 0xFF)]
            : [Self.rgb(0x14, 0x19, 0x23), Self.rgb(0x1B, 0x22, 0x30), Self.rgb(0x23, 0x2B, 0x3C)]
        let dishLocs: [CGFloat] = [0.0, 0.38, 1.0]
        if let dishGrad = CGGradient(colorsSpace: cs, colors: dishStops as CFArray, locations: dishLocs) {
            ctx.saveGState()
            ctx.addPath(dishPath)
            ctx.clip()
            ctx.drawLinearGradient(
                dishGrad,
                start: CGPoint(x: dishX, y: dishY),
                end: CGPoint(x: dishX, y: dishY + dishH),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
            ctx.restoreGState()
        }
        ctx.saveGState()
        ctx.addPath(dishPath)
        ctx.setStrokeColor(isLight ? CGColor(red: 1, green: 1, blue: 1, alpha: 0.92) : CGColor(red: 1, green: 1, blue: 1, alpha: 0.16))
        ctx.setLineWidth(1.4 * k)
        ctx.strokePath()
        ctx.restoreGState()

        // 4) Razor-Sharp 16x16 Dye-Sub Pixel Pet Legend + Adaptive Contrast & Dynamic Crown
        drawPixelLegendAndCrown(ctx: ctx, spec: spec, pad: pad, body: body, dishY: dishY, k: k)

        // 5) Milled Recessed Piano Bezel Window
        let kw = 17.5 * k
        let kh = 17.5 * k
        let gap = 2.0 * k
        let totalKW = 7.0 * kw + 6.0 * gap
        let kx0 = pad + floor((body - totalKW) * 0.5)
        let ky0 = dishY + dishH - kh - 9.5 * k

        let pocketRect = CGRect(x: kx0 - 3.0 * k, y: ky0 - 3.0 * k, width: totalKW + 6.0 * k, height: kh + 6.0 * k)
        let pocketPath = CGPath(roundedRect: pocketRect, cornerWidth: 4.0 * k, cornerHeight: 4.0 * k, transform: nil)
        ctx.saveGState()
        ctx.addPath(pocketPath)
        ctx.setFillColor(isLight ? Self.rgb(0x94, 0xA3, 0xB8) : Self.rgb(0x0B, 0x0E, 0x15))
        ctx.fillPath()

        let accentPrimary = Self.accentColors(for: spec.accentTone).primary
        for keyIdx in 0..<7 {
            let hit = (keyIdx == 4)
            let x = kx0 + CGFloat(keyIdx) * (kw + gap)
            let pressDy = hit ? 2.0 * k : 0.0
            ctx.setFillColor(hit ? (isLight ? Self.rgb(0xCB, 0xD5, 0xE1) : Self.rgb(0x94, 0xA3, 0xB8)) : Self.rgb(0xF8, 0xFA, 0xFC))
            ctx.fill(CGRect(x: x, y: ky0 + pressDy, width: kw, height: kh - pressDy))

            // Front key lip (depressed key glows subtly with active AccentTone!)
            ctx.setFillColor(hit ? accentPrimary : Self.rgb(0xCB, 0xD5, 0xE1))
            ctx.fill(CGRect(x: x, y: ky0 + kh - 2.5 * k, width: kw, height: 2.5 * k))
        }
        for bk in [0, 1, 3, 4, 5] {
            let bx = kx0 + CGFloat(bk + 1) * (kw + gap) - 6.0 * k
            ctx.setFillColor(Self.rgb(0x1E, 0x29, 0x3B))
            ctx.fill(CGRect(x: bx, y: ky0, width: 10.0 * k, height: 11.0 * k))
            ctx.setFillColor(Self.rgb(0x33, 0x41, 0x55))
            ctx.fill(CGRect(x: bx + 1.0 * k, y: ky0, width: 8.0 * k, height: 8.8 * k))
        }
        ctx.restoreGState()

        // 6) Front Skirt Mechanical Switch Light-Pipe Bar (AccentTone-Harmonized!)
        let ledW = totalKW - 30.0 * k
        let ledX = pad + floor((body - ledW) * 0.5)
        let ledY = pad + body - 14.5 * k
        let slotPath = CGPath(
            roundedRect: CGRect(x: ledX - 1.0 * k, y: ledY - 1.0 * k, width: ledW + 2.0 * k, height: 5.5 * k),
            cornerWidth: 2.5 * k, cornerHeight: 2.5 * k, transform: nil
        )
        ctx.saveGState()
        ctx.addPath(slotPath)
        ctx.setFillColor(isLight ? CGColor(red: 0.06, green: 0.09, blue: 0.16, alpha: 0.18) : CGColor(red: 0, green: 0, blue: 0, alpha: 0.46))
        ctx.fillPath()
        ctx.restoreGState()

        let ac = Self.accentColors(for: spec.accentTone)
        let pipePath = CGPath(
            roundedRect: CGRect(x: ledX, y: ledY, width: ledW, height: 3.5 * k),
            cornerWidth: 1.75 * k, cornerHeight: 1.75 * k, transform: nil
        )
        if let ledGrad = CGGradient(colorsSpace: cs, colors: [ac.start, ac.primary, ac.end] as CFArray, locations: [0.0, 0.5, 1.0]) {
            ctx.saveGState()
            ctx.addPath(pipePath)
            ctx.clip()
            ctx.drawLinearGradient(
                ledGrad,
                start: CGPoint(x: ledX, y: ledY),
                end: CGPoint(x: ledX + ledW, y: ledY),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
            ctx.restoreGState()
        }

        // 7) Outer Top-Lit Specular Rim Highlight (stroked directly along squirclePath!)
        ctx.saveGState()
        ctx.setLineWidth(2.8 * k) // clipped inside squirclePath -> crisp 1.4*k inner glass rim!
        ctx.addPath(squirclePath)
        ctx.replacePathWithStrokedPath()
        ctx.clip()
        let rimStops: [CGColor] = isLight
            ? [CGColor(red: 1, green: 1, blue: 1, alpha: 0.90), CGColor(red: 1, green: 1, blue: 1, alpha: 0.24), CGColor(red: 0.06, green: 0.09, blue: 0.16, alpha: 0.24)]
            : [CGColor(red: 1, green: 1, blue: 1, alpha: 0.26), CGColor(red: 1, green: 1, blue: 1, alpha: 0.06), CGColor(red: 0, green: 0, blue: 0, alpha: 0.40)]
        if let rimGrad = CGGradient(colorsSpace: cs, colors: rimStops as CFArray, locations: [0.0, 0.5, 1.0]) {
            ctx.drawLinearGradient(
                rimGrad,
                start: CGPoint(x: pad, y: pad),
                end: CGPoint(x: pad, y: pad + body),
                options: [.drawsBeforeStartLocation, .drawsAfterEndLocation]
            )
        }
        ctx.restoreGState()
    }

    private func drawPixelLegendAndCrown(
        ctx: CGContext,
        spec: AppIconSpec,
        pad: CGFloat,
        body: CGFloat,
        dishY: CGFloat,
        k: CGFloat
    ) {
        guard let spriteCG = pixel16.render(species: spec.species, pose: "idle", phase: 0),
              spriteCG.width == 16, spriteCG.height == 16,
              let data = spriteCG.dataProvider?.data,
              let ptr = CFDataGetBytePtr(data) else {
            return
        }

        let px = floor(7.5 * k * 2.0) * 0.5 // exact integer at 256/512/1024 (`30px` at 1024px)
        let sx = pad + floor((body - 16.0 * px) * 0.5)
        let sy = dishY + (spec.showCrown ? 14.5 * k : 10.5 * k)

        // Scan central head columns (x in 6...9) so crown perches naturally on every species' head anatomy
        var centerTopRow = 4
        outerScan: for y in 0..<16 {
            for x in 6...9 {
                if ptr[(y * 16 + x) * 4 + 3] > 0 {
                    centerTopRow = y
                    break outerScan
                }
            }
        }

        // Pass 1: 1px Dye-Sub Tactile Micro-Shadow (keeps white pets like Goat/Rabbit/Mochi razor-sharp on Light PBT!)
        ctx.saveGState()
        ctx.setShouldAntialias(false)
        ctx.setFillColor(
            spec.isLightKeycap
                ? CGColor(red: 0.06, green: 0.09, blue: 0.16, alpha: 0.14)
                : CGColor(red: 0, green: 0, blue: 0, alpha: 0.34)
        )
        let shDx = 1.0 * k
        let shDy = 1.8 * k
        for y in 0..<16 {
            for x in 0..<16 {
                let o = (y * 16 + x) * 4
                if ptr[o + 3] > 0 {
                    ctx.fill(CGRect(x: sx + CGFloat(x) * px + shDx, y: sy + CGFloat(y) * px + shDy, width: px, height: px))
                }
            }
        }

        // Pass 2: Adaptive Dye-Sub Pixel Ink
        for y in 0..<16 {
            for x in 0..<16 {
                let o = (y * 16 + x) * 4
                guard ptr[o + 3] > 0 else { continue }
                let col = Self.adaptedPixelColor(
                    r: ptr[o], g: ptr[o + 1], b: ptr[o + 2],
                    isLightKeycap: spec.isLightKeycap,
                    species: spec.species
                )
                ctx.setFillColor(col)
                ctx.fill(CGRect(x: sx + CGFloat(x) * px, y: sy + CGFloat(y) * px, width: px, height: px))
            }
        }

        // Pass 3: Optional 6x4 Golden Dot-Matrix Milestone Crown
        if spec.showCrown {
            let crownRows: [[CGColor?]] = [
                [Self.rgb(0x5C, 0x3D, 0x0E), nil, nil, nil, nil, Self.rgb(0x5C, 0x3D, 0x0E)],
                [Self.rgb(0xFA, 0xCC, 0x15), Self.rgb(0x5C, 0x3D, 0x0E), Self.rgb(0xFA, 0xCC, 0x15), Self.rgb(0xFA, 0xCC, 0x15), Self.rgb(0x5C, 0x3D, 0x0E), Self.rgb(0xFA, 0xCC, 0x15)],
                [Self.rgb(0xFA, 0xCC, 0x15), Self.rgb(0xFE, 0xF0, 0x8A), Self.rgb(0xEF, 0x44, 0x44), Self.rgb(0xEF, 0x44, 0x44), Self.rgb(0xFE, 0xF0, 0x8A), Self.rgb(0xFA, 0xCC, 0x15)],
                [Self.rgb(0xB4, 0x53, 0x09), Self.rgb(0xB4, 0x53, 0x09), Self.rgb(0xB4, 0x53, 0x09), Self.rgb(0xB4, 0x53, 0x09), Self.rgb(0xB4, 0x53, 0x09), Self.rgb(0xB4, 0x53, 0x09)],
            ]
            let cpx = floor(4.8 * k * 2.0) * 0.5
            let csx = pad + floor((body - 6.0 * cpx) * 0.5)
            let desiredCrownTop = sy + CGFloat(centerTopRow) * px - 4.0 * cpx
            let csy = max(dishY + 4.5 * k, desiredCrownTop)

            for (cy, row) in crownRows.enumerated() {
                for (cx, maybeCol) in row.enumerated() {
                    guard let col = maybeCol else { continue }
                    ctx.setFillColor(col)
                    ctx.fill(CGRect(x: csx + CGFloat(cx) * cpx, y: csy + CGFloat(cy) * cpx, width: cpx, height: cpx))
                }
            }
        }
        ctx.restoreGState()
    }

    // MARK: - Pure Static Color & ImageIO Utilities

    private static func adaptedPixelColor(r: UInt8, g: UInt8, b: UInt8, isLightKeycap: Bool, species: PetSpecies) -> CGColor {
        if !isLightKeycap {
            let lum = (0.299 * Double(r) + 0.587 * Double(g) + 0.114 * Double(b)) / 255.0
            if species == .nyx && lum < 0.10 {
                return rgb(0x56, 0x4D, 0x82)
            }
            if species == .nyx && lum < 0.20 {
                return rgb(0x35, 0x2F, 0x54)
            }
            if lum < 0.09 {
                return rgb(0x2D, 0x27, 0x36)
            }
        }
        return rgb(r, g, b)
    }

    private static func accentColors(for tone: AccentTone) -> (start: CGColor, primary: CGColor, end: CGColor) {
        switch tone {
        case .emerald:
            return (rgb(0x10, 0xB9, 0x81), rgb(0x06, 0xB6, 0xD4), rgb(0x34, 0xD3, 0x99))
        case .amber:
            return (rgb(0xF5, 0x9E, 0x0B), rgb(0xFB, 0xBF, 0x24), rgb(0xF9, 0x73, 0x16))
        case .cobalt:
            return (rgb(0x38, 0xBD, 0xF8), rgb(0x3B, 0x82, 0xF6), rgb(0x81, 0x8C, 0xF8))
        case .iris:
            return (rgb(0x22, 0xD3, 0xEE), rgb(0x8B, 0x5C, 0xF6), rgb(0xEC, 0x48, 0x99))
        }
    }

    private static func rgb(_ r: UInt8, _ g: UInt8, _ b: UInt8, _ a: CGFloat = 1.0) -> CGColor {
        CGColor(red: CGFloat(r) / 255.0, green: CGFloat(g) / 255.0, blue: CGFloat(b) / 255.0, alpha: a)
    }

    private static func fillPolygon(_ ctx: CGContext, points: [CGPoint], color: CGColor) {
        guard let first = points.first else { return }
        ctx.saveGState()
        ctx.beginPath()
        ctx.move(to: first)
        for pt in points.dropFirst() {
            ctx.addLine(to: pt)
        }
        ctx.closePath()
        ctx.setFillColor(color)
        ctx.fillPath()
        ctx.restoreGState()
    }

    private static func downsample(_ image: CGImage, to pixelSize: Int) -> CGImage? {
        if image.width == pixelSize && image.height == pixelSize { return image }
        let cs = CGColorSpaceCreateDeviceRGB()
        let bi = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let ctx = CGContext(
            data: nil, width: pixelSize, height: pixelSize,
            bitsPerComponent: 8, bytesPerRow: pixelSize * 4,
            space: cs, bitmapInfo: bi.rawValue
        ) else { return nil }
        ctx.interpolationQuality = .high
        ctx.draw(image, in: CGRect(x: 0, y: 0, width: pixelSize, height: pixelSize))
        return ctx.makeImage()
    }

    private static func encodePNGData(_ image: CGImage, dpi: Int = 72) -> Data? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        let props: [CFString: Any] = [
            kCGImagePropertyDPIWidth: dpi,
            kCGImagePropertyDPIHeight: dpi,
        ]
        CGImageDestinationAddImage(dest, image, props as CFDictionary)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return data as Data
    }

    /// Writes a standard Apple 10-slot (`@1x` 72 DPI + `@2x` 144 DPI) PNG-based `.icns` container:
    /// `icp4`(16), `ic11`(16@2x), `icp5`(32), `ic12`(32@2x), `ic07`(128), `ic13`(128@2x),
    /// `ic08`(256), `ic14`(256@2x), `ic09`(512), `ic10`(512@2x).
    /// Eliminates legacy `is32` 16x16 fallback blur in macOS Launchpad / Dock / Finder!
    private static func writeICNSBundle(master1024: CGImage, to url: URL) throws {
        let slots: [(tag: String, px: Int, dpi: Int)] = [
            ("icp4", 16,   72),
            ("ic11", 32,   144),
            ("icp5", 32,   72),
            ("ic12", 64,   144),
            ("ic07", 128,  72),
            ("ic13", 256,  144),
            ("ic08", 256,  72),
            ("ic14", 512,  144),
            ("ic09", 512,  72),
            ("ic10", 1024, 144),
        ]

        var scaledCache: [Int: CGImage] = [1024: master1024]
        var chunks: [(tag: String, png: Data)] = []
        chunks.reserveCapacity(slots.count)

        for slot in slots {
            let cg: CGImage
            if let hit = scaledCache[slot.px] {
                cg = hit
            } else {
                guard let down = downsample(master1024, to: slot.px) else {
                    throw NSError(domain: "AppIconManager", code: 10)
                }
                scaledCache[slot.px] = down
                cg = down
            }
            guard let png = encodePNGData(cg, dpi: slot.dpi) else {
                throw NSError(domain: "AppIconManager", code: 11)
            }
            chunks.append((slot.tag, png))
        }

        let totalBytes = 8 + chunks.reduce(0) { $0 + 8 + $1.png.count }
        var out = Data(capacity: totalBytes)

        @inline(__always) func appendFourCC(_ s: String) {
            out.append(contentsOf: s.utf8.prefix(4))
        }
        @inline(__always) func appendUInt32BE(_ v: UInt32) {
            var be = v.bigEndian
            withUnsafeBytes(of: &be) { out.append(contentsOf: $0) }
        }

        appendFourCC("icns")
        appendUInt32BE(UInt32(totalBytes))
        for ch in chunks {
            appendFourCC(ch.tag)
            appendUInt32BE(UInt32(8 + ch.png.count))
            out.append(ch.png)
        }

        try out.write(to: url, options: .atomic)
    }
}
