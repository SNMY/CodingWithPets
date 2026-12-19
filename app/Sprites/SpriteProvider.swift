import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct RGBA: Equatable {
    let r: UInt8
    let g: UInt8
    let b: UInt8
    let a: UInt8

    static let clear = RGBA(0, 0, 0, 0)

    init(_ r: UInt8, _ g: UInt8, _ b: UInt8, _ a: UInt8 = 255) {
        self.r = r; self.g = g; self.b = b; self.a = a
    }
}

/// Crisp integer-grid pixel canvas with zero anti-aliasing, 1px 4-connected outline pass,
/// and exact nearest-neighbor CGImage generation.
final class SpriteGridBuffer {
    let width: Int
    let height: Int
    private var buf: [RGBA]

    init(width: Int, height: Int) {
        self.width = width
        self.height = height
        self.buf = Array(repeating: .clear, count: width * height)
    }

    func get(_ x: Int, _ y: Int) -> RGBA {
        guard x >= 0, x < width, y >= 0, y < height else { return .clear }
        return buf[y * width + x]
    }

    func set(_ x: Int, _ y: Int, _ c: RGBA) {
        guard x >= 0, x < width, y >= 0, y < height else { return }
        buf[y * width + x] = c
    }

    func setIfFilled(_ x: Int, _ y: Int, _ c: RGBA) {
        guard x >= 0, x < width, y >= 0, y < height else { return }
        if buf[y * width + x].a > 0 {
            buf[y * width + x] = c
        }
    }

    func fillRect(_ x: Int, _ y: Int, _ w: Int, _ h: Int, _ c: RGBA) {
        for py in y..<(y + h) {
            for px in x..<(x + w) {
                set(px, py, c)
            }
        }
    }

    func fillEllipse(cx: Double, cy: Double, rx: Double, ry: Double, color: RGBA) {
        let minX = max(0, Int(floor(cx - rx - 1)))
        let maxX = min(width - 1, Int(ceil(cx + rx + 1)))
        let minY = max(0, Int(floor(cy - ry - 1)))
        let maxY = min(height - 1, Int(ceil(cy + ry + 1)))
        guard minX <= maxX, minY <= maxY else { return }
        for y in minY...maxY {
            for x in minX...maxX {
                let dx = (Double(x) + 0.5 - cx) / rx
                let dy = (Double(y) + 0.5 - cy) / ry
                if dx * dx + dy * dy <= 1.0 {
                    set(x, y, color)
                }
            }
        }
    }

    func fillEllipseIfFilled(cx: Double, cy: Double, rx: Double, ry: Double, color: RGBA) {
        let minX = max(0, Int(floor(cx - rx - 1)))
        let maxX = min(width - 1, Int(ceil(cx + rx + 1)))
        let minY = max(0, Int(floor(cy - ry - 1)))
        let maxY = min(height - 1, Int(ceil(cy + ry + 1)))
        guard minX <= maxX, minY <= maxY else { return }
        for y in minY...maxY {
            for x in minX...maxX {
                let dx = (Double(x) + 0.5 - cx) / rx
                let dy = (Double(y) + 0.5 - cy) / ry
                if dx * dx + dy * dy <= 1.0 {
                    setIfFilled(x, y, color)
                }
            }
        }
    }

    func drawLine(_ x0: Int, _ y0: Int, _ x1: Int, _ y1: Int, _ c: RGBA, thick: Bool = false) {
        var x = x0, y = y0
        let dx = abs(x1 - x0), sx = x0 < x1 ? 1 : -1
        let dy = -abs(y1 - y0), sy = y0 < y1 ? 1 : -1
        var err = dx + dy
        while true {
            set(x, y, c)
            if thick {
                set(x + 1, y, c)
                set(x, y + 1, c)
            }
            if x == x1 && y == y1 { break }
            let e2 = 2 * err
            if e2 >= dy { err += dy; x += sx }
            if e2 <= dx { err += dx; y += sy }
        }
    }

    func applyOutline(_ outlineColor: RGBA) {
        let copy = buf
        for y in 0..<height {
            for x in 0..<width {
                if copy[y * width + x].a > 0 { continue }
                let n = (y > 0 && copy[(y - 1) * width + x].a > 0)
                let s = (y + 1 < height && copy[(y + 1) * width + x].a > 0)
                let w = (x > 0 && copy[y * width + (x - 1)].a > 0)
                let e = (x + 1 < width && copy[y * width + (x + 1)].a > 0)
                if n || s || w || e {
                    buf[y * width + x] = outlineColor
                }
            }
        }
    }

    func toCGImage() -> CGImage? {
        var bytes = [UInt8](repeating: 0, count: width * height * 4)
        for i in 0..<(width * height) {
            let c = buf[i]
            let o = i * 4
            bytes[o] = c.r
            bytes[o + 1] = c.g
            bytes[o + 2] = c.b
            bytes[o + 3] = c.a
        }
        let cs = CGColorSpaceCreateDeviceRGB()
        let bi = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let provider = CGDataProvider(data: Data(bytes) as CFData) else { return nil }
        return CGImage(
            width: width, height: height,
            bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: width * 4, space: cs, bitmapInfo: bi,
            provider: provider, decode: nil,
            shouldInterpolate: false, intent: .defaultIntent
        )
    }
}

/// Strategy Pattern interface for our 3 authentic sprite tiers.
protocol SpriteRendererProtocol {
    var tier: PixelDetailTier { get }
    func render(species: PetSpecies, pose: String, phase: Int) -> CGImage?
}

/// Thread-safe unified SpriteCoordinator with bounded LRU squad memory cache.
/// - Protects `scopeOrder` & `scopeEntries` with `NSLock` across MainThread (`DesktopPetWindow`) and `CDPClient.ioQueue`.
/// - Guarantees `dynamicMaxScopes >= 8` so 1 Main + 6 Desktop Companions (7 scopes) never thrash PNG decode cache!
final class SpriteCoordinator {
    static let shared = SpriteCoordinator()
    static let allPoses = ["idle", "walk", "sleep", "working", "reading", "dragged"]
    private let lock = NSLock()
    private var dynamicMaxScopes: Int = 8

    private struct ScopeEntry {
        var cgCache: [String: CGImage] = [:]
        var dataURICache: [String: String] = [:]
    }

    private let pixel16 = Pixel16Renderer()
    private let pixel32 = Pixel32Renderer()
    private let hdLoader = HDSpriteLoader()

    private var scopeOrder: [String] = []
    private var scopeEntries: [String: ScopeEntry] = [:]

    private func renderer(for tier: PixelDetailTier) -> SpriteRendererProtocol {
        switch tier {
        case .pixel16: return pixel16
        case .pixel32: return pixel32
        case .hd: return hdLoader
        }
    }

    private func touchScopeKeyLocked(_ scope: String) -> String {
        if let idx = scopeOrder.firstIndex(of: scope) {
            scopeOrder.remove(at: idx)
        }
        scopeOrder.append(scope)
        if scopeEntries[scope] == nil {
            scopeEntries[scope] = ScopeEntry()
        }
        while scopeOrder.count > dynamicMaxScopes {
            let evicted = scopeOrder.removeFirst()
            scopeEntries.removeValue(forKey: evicted)
        }
        return scope
    }

    private func touchScopeLocked(
        species: PetSpecies,
        tier: PixelDetailTier,
        artStyle: PetArtStyle = .storybook
    ) -> String {
        let styleKey = (tier != .hd) ? tier.rawValue : "hd_\(artStyle.rawValue)"
        return touchScopeKeyLocked("\(species.rawValue)_\(styleKey)")
    }

    func ensureCapacity(forSquadCount count: Int) {
        lock.lock()
        let wanted = max(8, min(21, count + 1))
        if wanted != dynamicMaxScopes {
            dynamicMaxScopes = wanted
            while scopeOrder.count > dynamicMaxScopes {
                let evicted = scopeOrder.removeFirst()
                scopeEntries.removeValue(forKey: evicted)
            }
        }
        lock.unlock()
    }

    static func poseName(for mood: PetMood) -> String {
        switch mood {
        case .walk: return "walk"
        case .sleep: return "sleep"
        case .working: return "working"
        case .reading: return "reading"
        case .dragged: return "dragged"
        case .idle, .thinking, .listening, .awaiting, .happy, .error: return "idle"
        }
    }

    func customImage(skinId: String, mood: PetMood, facingLeft: Bool = false) -> CGImage? {
        let pose = Self.poseName(for: mood)
        let key = "\(pose)_\(facingLeft ? "L" : "R")"
        let rKey = "\(pose)_R"
        let scopeKey = "custom_\(HDSpriteLoader.customSkinModificationStamp(skinId: skinId))"

        lock.lock()
        _ = touchScopeKeyLocked(scopeKey)
        if let hit = scopeEntries[scopeKey]?.cgCache[key] {
            lock.unlock()
            return hit
        }
        let cachedR = scopeEntries[scopeKey]?.cgCache[rKey]
        lock.unlock()

        let baseRight: CGImage?
        if let hitR = cachedR {
            baseRight = hitR
        } else {
            let loaded = hdLoader.renderCustom(skinId: skinId, pose: pose)
            if let b = loaded {
                lock.lock()
                _ = touchScopeKeyLocked(scopeKey)
                scopeEntries[scopeKey]?.cgCache[rKey] = b
                lock.unlock()
            }
            baseRight = loaded
        }
        guard let rightCG = baseRight else { return nil }
        if !facingLeft { return rightCG }
        if let flipped = Self.flipHorizontally(rightCG) {
            lock.lock()
            _ = touchScopeKeyLocked(scopeKey)
            scopeEntries[scopeKey]?.cgCache[key] = flipped
            lock.unlock()
            return flipped
        }
        return rightCG
    }

    func image(
        species: PetSpecies,
        mood: PetMood,
        tier: PixelDetailTier,
        phase: Int = 0,
        facingLeft: Bool = false,
        artStyle: PetArtStyle = .storybook
    ) -> CGImage? {
        let pose = Self.poseName(for: mood)
        let pMod = tier == .hd ? 0 : (phase % 2)
        let key = "\(pose)_\(pMod)_\(facingLeft ? "L" : "R")"
        let rKey = "\(pose)_\(pMod)_R"

        lock.lock()
        let scope = touchScopeLocked(species: species, tier: tier, artStyle: artStyle)
        if let hit = scopeEntries[scope]?.cgCache[key] {
            lock.unlock()
            return hit
        }
        let cachedRight = scopeEntries[scope]?.cgCache[rKey]
        lock.unlock()

        let baseRight: CGImage?
        if let hitR = cachedRight {
            baseRight = hitR
        } else {
            let rendered: CGImage?
            if tier == .hd {
                rendered = hdLoader.render(species: species, pose: pose, phase: pMod, artStyle: artStyle)
            } else {
                rendered = renderer(for: tier).render(species: species, pose: pose, phase: pMod)
            }
            if let b = rendered {
                lock.lock()
                _ = touchScopeLocked(species: species, tier: tier, artStyle: artStyle)
                scopeEntries[scope]?.cgCache[rKey] = b
                lock.unlock()
            }
            baseRight = rendered
        }

        guard let rightCG = baseRight else { return nil }
        if !facingLeft { return rightCG }
        if let flipped = Self.flipHorizontally(rightCG) {
            lock.lock()
            _ = touchScopeLocked(species: species, tier: tier, artStyle: artStyle)
            scopeEntries[scope]?.cgCache[key] = flipped
            lock.unlock()
            return flipped
        }
        return rightCG
    }

    func customDataURIPack(skinId: String) -> [String: String] {
        let scopeKey = "custom_\(HDSpriteLoader.customSkinModificationStamp(skinId: skinId))"
        lock.lock()
        _ = touchScopeKeyLocked(scopeKey)
        if let existing = scopeEntries[scopeKey]?.dataURICache, existing.count == Self.allPoses.count {
            lock.unlock()
            return existing
        }
        var pack = scopeEntries[scopeKey]?.dataURICache ?? [:]
        lock.unlock()

        for pose in Self.allPoses where pack[pose] == nil {
            if let enc = hdLoader.rawCustomData(skinId: skinId, pose: pose) {
                pack[pose] = "data:\(enc.mime);base64," + enc.data.base64EncodedString()
            }
        }
        lock.lock()
        _ = touchScopeKeyLocked(scopeKey)
        scopeEntries[scopeKey]?.dataURICache = pack
        lock.unlock()
        return pack
    }

    func customIdleThumbnailDataURI(skinId: String) -> String? {
        if let enc = hdLoader.rawCustomData(skinId: skinId, pose: "idle") {
            return "data:\(enc.mime);base64," + enc.data.base64EncodedString()
        }
        return nil
    }

    func dataURIPack(
        species: PetSpecies,
        tier: PixelDetailTier,
        artStyle: PetArtStyle = .storybook
    ) -> [String: String] {
        lock.lock()
        let scope = touchScopeLocked(species: species, tier: tier, artStyle: artStyle)
        if let existing = scopeEntries[scope]?.dataURICache, existing.count == Self.allPoses.count {
            lock.unlock()
            return existing
        }
        var pack = scopeEntries[scope]?.dataURICache ?? [:]
        lock.unlock()

        let r = renderer(for: tier)
        for pose in Self.allPoses where pack[pose] == nil {
            if tier == .hd, let encoded = hdLoader.rawSpriteData(species: species, pose: pose, artStyle: artStyle) {
                pack[pose] = "data:\(encoded.mime);base64," + encoded.data.base64EncodedString()
            } else if let cg = r.render(species: species, pose: pose, phase: 0) ?? pixel32.render(species: species, pose: pose, phase: 0),
                      let uri = Self.encodePNGDataURI(cg) {
                pack[pose] = uri
            }
        }

        lock.lock()
        _ = touchScopeLocked(species: species, tier: tier, artStyle: artStyle)
        scopeEntries[scope]?.dataURICache = pack
        lock.unlock()
        return pack
    }

    func squadDataURIPacks(
        speciesList: [PetSpecies],
        customPetIds: [String] = [],
        tier: PixelDetailTier,
        artStyle: PetArtStyle = .storybook
    ) -> [String: [String: String]] {
        ensureCapacity(forSquadCount: speciesList.count + customPetIds.count)
        var out: [String: [String: String]] = [:]
        for sp in speciesList {
            out[sp.rawValue] = dataURIPack(species: sp, tier: tier, artStyle: artStyle)
        }
        for cid in customPetIds where !cid.isEmpty {
            let pk = customDataURIPack(skinId: cid)
            if !pk.isEmpty {
                out[cid] = pk
            }
        }
        return out
    }

    private var propPackCache: [String: [String: String]] = [:]

    /// Loads & caches both illustrated HD milestone companion themes (`botanical` and `bookstack`, 12 PNGs total) as DataURIs.
    func allMilestonePropDataURIs() -> [String: [String: String]] {
        [
            "botanical": milestonePropDataURIs(theme: "botanical"),
            "bookstack": milestonePropDataURIs(theme: "bookstack"),
        ]
    }

    /// Loads & caches the 6 illustrated HD milestone companion PNGs (`plant_1..6` or `book_1..6`) as DataURIs.
    func milestonePropDataURIs(theme: String) -> [String: String] {
        let key = (theme == "bookstack") ? "bookstack" : "botanical"
        lock.lock()
        if let cached = propPackCache[key] {
            lock.unlock()
            return cached
        }
        lock.unlock()

        var roots: [URL] = []
        if let res = Bundle.main.resourceURL?.appendingPathComponent("props") {
            roots.append(res)
        }
        roots.append(URL(fileURLWithPath: FileManager.default.currentDirectoryPath).appendingPathComponent("assets/props"))
        roots.append(URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("assets/props"))

        let prefix = (key == "bookstack") ? "book" : "plant"
        let slots = ["clover", "ribbon", "note", "bloom", "crown", "moon"]
        var out: [String: String] = [:]
        for (idx, slot) in slots.enumerated() {
            let fname = "\(prefix)_\(idx + 1).png"
            for root in roots {
                let url = root.appendingPathComponent(fname)
                if let raw = try? Data(contentsOf: url), !raw.isEmpty {
                    out[slot] = "data:image/png;base64," + raw.base64EncodedString()
                    break
                }
            }
        }
        if !out.isEmpty {
            lock.lock()
            propPackCache[key] = out
            lock.unlock()
        }
        return out
    }

    private static func encodePNGDataURI(_ cg: CGImage) -> String? {
        let data = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(data as CFMutableData, UTType.png.identifier as CFString, 1, nil) else {
            return nil
        }
        CGImageDestinationAddImage(dest, cg, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return "data:image/png;base64," + (data as Data).base64EncodedString()
    }

    private static func flipHorizontally(_ cg: CGImage) -> CGImage? {
        let w = cg.width, h = cg.height
        let cs = CGColorSpaceCreateDeviceRGB()
        let bi = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
        guard let ctx = CGContext(
            data: nil, width: w, height: h, bitsPerComponent: 8,
            bytesPerRow: w * 4, space: cs, bitmapInfo: bi.rawValue
        ) else { return nil }
        ctx.translateBy(x: CGFloat(w), y: 0)
        ctx.scaleBy(x: -1.0, y: 1.0)
        ctx.interpolationQuality = .none
        ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
        return ctx.makeImage()
    }
}
