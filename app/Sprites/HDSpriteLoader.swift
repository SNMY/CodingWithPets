import CoreGraphics
import Foundation
import ImageIO

/// Strategy 3: Studio-grade 160x160 Retina HD sprite loader (multi-style WebP/PNG + custom skins).
final class HDSpriteLoader: SpriteRendererProtocol {
    let tier: PixelDetailTier = .hd

    struct EncodedSprite {
        let mime: String
        let data: Data
    }

    static let customSkinsRoot: URL = {
        FileManager.default.homeDirectoryForCurrentUser
            .appendingPathComponent(".gemini/config/prism-pet-custom")
    }()

    static let styleRoots: [URL] = {
        var roots: [URL] = []
        if let res = Bundle.main.resourceURL?.appendingPathComponent("styles") {
            roots.append(res)
        }
        let cwdStyles = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("assets/styles")
        roots.append(cwdStyles)
        let repoStyles = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("assets/styles")
        if repoStyles.path != cwdStyles.path {
            roots.append(repoStyles)
        }
        return roots
    }()

    private let spriteRoots: [URL] = {
        var roots: [URL] = []
        if let res = Bundle.main.resourceURL?.appendingPathComponent("sprites") {
            roots.append(res)
        }
        let cwdSprites = URL(fileURLWithPath: FileManager.default.currentDirectoryPath)
            .appendingPathComponent("assets/sprites")
        roots.append(cwdSprites)
        let repoSprites = URL(fileURLWithPath: #filePath)
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .deletingLastPathComponent()
            .appendingPathComponent("assets/sprites")
        if repoSprites.path != cwdSprites.path {
            roots.append(repoSprites)
        }
        return roots
    }()

    static func styleDirectoryExists(style: String) -> Bool {
        let fm = FileManager.default
        for root in styleRoots {
            let candidate = root.appendingPathComponent(style).appendingPathComponent("nyx")
            if fm.fileExists(atPath: candidate.appendingPathComponent("idle.webp").path)
                || fm.fileExists(atPath: candidate.appendingPathComponent("idle.png").path) {
                return true
            }
        }
        return false
    }

    static func customSkinModificationStamp(skinId: String) -> String {
        guard !skinId.isEmpty else { return "" }
        let fm = FileManager.default
        let dir = customSkinsRoot.appendingPathComponent(skinId)
        var maxMS: Int64 = 0
        var totalBytes: Int64 = 0
        for name in ["", "idle.webp", "idle.png", "meta.json"] {
            let target = name.isEmpty ? dir : dir.appendingPathComponent(name)
            guard let attr = try? fm.attributesOfItem(atPath: target.path) else { continue }
            if let d = attr[.modificationDate] as? Date {
                maxMS = max(maxMS, Int64(d.timeIntervalSince1970 * 1000.0))
            }
            if !name.isEmpty, let sz = attr[.size] as? Int64 {
                totalBytes += sz
            }
        }
        return "\(skinId)_\(maxMS)_\(totalBytes)"
    }

    func render(species: PetSpecies, pose: String, phase: Int) -> CGImage? {
        render(species: species, pose: pose, phase: phase, artStyle: .storybook)
    }

    func render(species: PetSpecies, pose: String, phase: Int, artStyle: PetArtStyle) -> CGImage? {
        if artStyle != .storybook {
            if let styleCG = loadStyleImage(style: artStyle.rawValue, species: species.rawValue, pose: pose) {
                return styleCG
            }
        }
        return loadFromDisk(species: species.rawValue, pose: pose)
            ?? loadFromDisk(species: "nyx", pose: pose)
    }

    func renderCustom(skinId: String, pose: String) -> CGImage? {
        loadCustomImage(skinId: skinId, pose: pose)
    }

    /// Zero-decode direct WebP/PNG read for Web DataURI export (avoids ImageIO decode+re-encode MALLOC_LARGE spikes!).
    func rawSpriteData(species: PetSpecies, pose: String, artStyle: PetArtStyle = .storybook) -> EncodedSprite? {
        if artStyle != .storybook {
            if let styled = loadStyleRaw(style: artStyle.rawValue, species: species.rawValue, pose: pose) {
                return styled
            }
        }
        if let raw = loadRawData(species: species.rawValue, pose: pose) {
            return raw
        }
        return loadRawData(species: "nyx", pose: pose)
    }

    func rawCustomData(skinId: String, pose: String) -> EncodedSprite? {
        loadCustomRaw(skinId: skinId, pose: pose)
    }

    func rawPNGData(species: PetSpecies, pose: String) -> Data? {
        rawSpriteData(species: species, pose: pose, artStyle: .storybook)?.data
    }

    private func loadCustomRaw(skinId: String, pose: String) -> EncodedSprite? {
        let dir = Self.customSkinsRoot.appendingPathComponent(skinId)
        for p in [pose, "idle"] {
            for (ext, mime) in [("webp", "image/webp"), ("png", "image/png")] {
                let url = dir.appendingPathComponent("\(p).\(ext)")
                if let d = try? Data(contentsOf: url), !d.isEmpty {
                    return EncodedSprite(mime: mime, data: d)
                }
            }
        }
        return nil
    }

    private func loadCustomImage(skinId: String, pose: String) -> CGImage? {
        let dir = Self.customSkinsRoot.appendingPathComponent(skinId)
        for p in [pose, "idle"] {
            for ext in ["webp", "png"] {
                let url = dir.appendingPathComponent("\(p).\(ext)")
                if FileManager.default.fileExists(atPath: url.path),
                   let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                   let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) {
                    return cg
                }
            }
        }
        return nil
    }

    private func loadStyleRaw(style: String, species: String, pose: String) -> EncodedSprite? {
        for root in Self.styleRoots {
            let spDir = root.appendingPathComponent(style).appendingPathComponent(species)
            for (ext, mime) in [("webp", "image/webp"), ("png", "image/png")] {
                let url = spDir.appendingPathComponent("\(pose).\(ext)")
                if let d = try? Data(contentsOf: url), !d.isEmpty {
                    return EncodedSprite(mime: mime, data: d)
                }
            }
        }
        return nil
    }

    private func loadStyleImage(style: String, species: String, pose: String) -> CGImage? {
        for root in Self.styleRoots {
            let spDir = root.appendingPathComponent(style).appendingPathComponent(species)
            for ext in ["webp", "png"] {
                let url = spDir.appendingPathComponent("\(pose).\(ext)")
                if FileManager.default.fileExists(atPath: url.path),
                   let src = CGImageSourceCreateWithURL(url as CFURL, nil),
                   let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) {
                    return cg
                }
            }
        }
        return nil
    }

    private func loadRawData(species: String, pose: String) -> EncodedSprite? {
        for root in spriteRoots {
            let url = root.appendingPathComponent(species).appendingPathComponent("\(pose).png")
            if let d = try? Data(contentsOf: url), !d.isEmpty {
                return EncodedSprite(mime: "image/png", data: d)
            }
        }
        return nil
    }

    private func loadFromDisk(species: String, pose: String) -> CGImage? {
        for root in spriteRoots {
            let url = root.appendingPathComponent(species).appendingPathComponent("\(pose).png")
            if FileManager.default.fileExists(atPath: url.path),
               let src = CGImageSourceCreateWithURL(url as CFURL, nil),
               let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) {
                return cg
            }
        }
        return nil
    }
}
