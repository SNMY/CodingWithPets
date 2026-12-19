import AppKit
import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

struct Job {
    let species: String
    let inputPath: String
}

let repoRoot = URL(fileURLWithPath: #filePath)
    .deletingLastPathComponent()
    .deletingLastPathComponent()
    .path
let artifactDir = CommandLine.arguments.count > 1
    ? CommandLine.arguments[1]
    : "\(repoRoot)/raw_sheets"
let outRoot = "\(repoRoot)/assets/sprites"
let rosterPreviewPath = "\(repoRoot)/assets/zodiac_roster_preview.png"

let jobs = [
    Job(species: "nyx", inputPath: "\(artifactDir)/nyx_sheet_1797003818845.jpg"),
    Job(species: "mochi", inputPath: "\(artifactDir)/mochi_sheet_1797003820361.jpg"),
    Job(species: "redpanda", inputPath: "\(artifactDir)/red_panda_sprite_sheet_1797011055542.jpg"),
    Job(species: "panda", inputPath: "\(artifactDir)/baby_panda_sprite_sheet_1797011058257.jpg"),
    Job(species: "voltchu", inputPath: "\(artifactDir)/voltchu_sprite_sheet_1797012252087.jpg"),
    Job(species: "emberdino", inputPath: "\(artifactDir)/emberdino_sprite_sheet_v2_1797012269891.jpg"),
    Job(species: "aquaturtle", inputPath: "\(artifactDir)/aquaturtle_spritesheet_1797012415995.jpg"),
    Job(species: "leafdino", inputPath: "\(artifactDir)/leafdino_sprite_sheet_1797012425899.jpg"),
    Job(species: "rat", inputPath: "\(artifactDir)/zodiac_rat_sprite_sheet_1797005446340.jpg"),
    Job(species: "ox", inputPath: "\(artifactDir)/ox_calf_sprite_sheet_1797005488088.jpg"),
    Job(species: "tiger", inputPath: "\(artifactDir)/tiger_cub_sprite_sheet_1797005116070.jpg"),
    Job(species: "rabbit", inputPath: "\(artifactDir)/bunny_sprite_sheet_1797005121682.jpg"),
    Job(species: "dragon", inputPath: "\(artifactDir)/baby_cloud_dragon_sprite_sheet_v2_1797005140590.jpg"),
    Job(species: "snake", inputPath: "\(artifactDir)/zodiac_snake_spritesheet_v2_1797005142089.jpg"),
    Job(species: "horse", inputPath: "\(artifactDir)/pony_sprite_sheet_1797005274109.jpg"),
    Job(species: "goat", inputPath: "\(artifactDir)/lamb_sprite_sheet_v2_1797005319525.jpg"),
    Job(species: "monkey", inputPath: "\(artifactDir)/golden_monkey_sprite_sheet_1797005277310.jpg"),
    Job(species: "rooster", inputPath: "\(artifactDir)/rooster_chick_sprite_sheet_1797005442632.jpg"),
    Job(species: "shiba", inputPath: "\(artifactDir)/shiba_sheet_fixed_1797003883686.jpg"),
    Job(species: "pig", inputPath: "\(artifactDir)/chibi_piggy_sprite_sheet_1797005445093.jpg"),
]

let poseNames = ["idle", "walk", "sleep", "working", "reading", "dragged"]

func loadRGBA(path: String) -> (w: Int, h: Int, data: [UInt8])? {
    guard let url = URL(fileURLWithPath: path) as CFURL?,
          let src = CGImageSourceCreateWithURL(url, nil),
          let cg = CGImageSourceCreateImageAtIndex(src, 0, nil) else {
        return nil
    }
    let w = cg.width
    let h = cg.height
    var buf = [UInt8](repeating: 0, count: w * h * 4)
    let cs = CGColorSpaceCreateDeviceRGB()
    let bi = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
    guard let ctx = CGContext(
        data: &buf, width: w, height: h, bitsPerComponent: 8,
        bytesPerRow: w * 4, space: cs, bitmapInfo: bi.rawValue
    ) else { return nil }
    ctx.draw(cg, in: CGRect(x: 0, y: 0, width: w, height: h))
    return (w, h, buf)
}

func savePNG(w: Int, h: Int, data: [UInt8], to path: String) {
    let cs = CGColorSpaceCreateDeviceRGB()
    let bi = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
    let cfData = Data(data) as CFData
    guard let provider = CGDataProvider(data: cfData),
          let cg = CGImage(
            width: w, height: h, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: w * 4, space: cs, bitmapInfo: bi,
            provider: provider, decode: nil, shouldInterpolate: false, intent: .defaultIntent
          ) else { return }

    let outURL = URL(fileURLWithPath: path)
    try? FileManager.default.createDirectory(at: outURL.deletingLastPathComponent(), withIntermediateDirectories: true)
    guard let dest = CGImageDestinationCreateWithURL(outURL as CFURL, UTType.png.identifier as CFString, 1, nil) else { return }
    CGImageDestinationAddImage(dest, cg, nil)
    CGImageDestinationFinalize(dest)
}

func isChromaGreen(_ r: Int, _ g: Int, _ b: Int) -> Bool {
    let maxRB = max(r, b)
    if g >= 115 && (g - maxRB) >= 34 { return true }
    if g >= 150 && (g - r) >= 55 && b <= 235 && (g - b) >= 12 { return true }
    return false
}

func isStrictInteriorGreen(_ r: Int, _ g: Int, _ b: Int) -> Bool {
    let maxRB = max(r, b)
    return g >= 165 && maxRB <= 105 && (g - maxRB) >= 75
}

func processCell(src: [UInt8], srcW: Int, x0: Int, y0: Int, cw: Int, ch: Int, pose: String) -> (w: Int, h: Int, data: [UInt8]) {
    var cell = [UInt8](repeating: 0, count: cw * ch * 4)
    for y in 0..<ch {
        let sy = y0 + y
        for x in 0..<cw {
            let sx = x0 + x
            let sOff = (sy * srcW + sx) * 4
            let dOff = (y * cw + x) * 4
            cell[dOff] = src[sOff]
            cell[dOff + 1] = src[sOff + 1]
            cell[dOff + 2] = src[sOff + 2]
            cell[dOff + 3] = 255
        }
    }

    var visited = [Bool](repeating: false, count: cw * ch)
    var queue = [Int]()
    queue.reserveCapacity(cw * ch / 2)

    func trySeed(_ x: Int, _ y: Int) {
        let idx = y * cw + x
        if visited[idx] { return }
        let o = idx * 4
        if isChromaGreen(Int(cell[o]), Int(cell[o + 1]), Int(cell[o + 2])) {
            visited[idx] = true
            queue.append(idx)
        }
    }

    for x in 0..<cw { trySeed(x, 0); trySeed(x, ch - 1) }
    for y in 0..<ch { trySeed(0, y); trySeed(cw - 1, y) }

    var head = 0
    while head < queue.count {
        let idx = queue[head]
        head += 1
        let o = idx * 4
        cell[o] = 0; cell[o + 1] = 0; cell[o + 2] = 0; cell[o + 3] = 0
        let x = idx % cw, y = idx / cw
        if x > 0 { trySeed(x - 1, y) }
        if x + 1 < cw { trySeed(x + 1, y) }
        if y > 0 { trySeed(x, y - 1) }
        if y + 1 < ch { trySeed(x, y + 1) }
    }

    for idx in 0..<(cw * ch) {
        let o = idx * 4
        if cell[o + 3] == 0 { continue }
        if isStrictInteriorGreen(Int(cell[o]), Int(cell[o + 1]), Int(cell[o + 2])) {
            cell[o] = 0; cell[o + 1] = 0; cell[o + 2] = 0; cell[o + 3] = 0
        }
    }

    for _ in 0..<2 {
        let alphaCopy = (0..<(cw * ch)).map { cell[$0 * 4 + 3] }
        for y in 0..<ch {
            for x in 0..<cw {
                let idx = y * cw + x
                if alphaCopy[idx] == 0 { continue }
                let touchesTransparent =
                    (x == 0 || alphaCopy[idx - 1] == 0) ||
                    (x + 1 == cw || alphaCopy[idx + 1] == 0) ||
                    (y == 0 || alphaCopy[idx - cw] == 0) ||
                    (y + 1 == ch || alphaCopy[idx + cw] == 0)
                if !touchesTransparent { continue }
                let o = idx * 4
                let r = Int(cell[o]), g = Int(cell[o + 1]), b = Int(cell[o + 2])
                let maxRB = max(r, b)
                if g > maxRB + 16 {
                    if g >= 96 && maxRB < 110 {
                        cell[o] = 0; cell[o + 1] = 0; cell[o + 2] = 0; cell[o + 3] = 0
                    } else {
                        cell[o + 1] = UInt8(maxRB)
                    }
                }
            }
        }
    }

    var minX = cw, maxX = -1, minY = ch, maxY = -1
    for y in 0..<ch {
        for x in 0..<cw {
            if cell[(y * cw + x) * 4 + 3] > 0 {
                if x < minX { minX = x }
                if x > maxX { maxX = x }
                if y < minY { minY = y }
                if y > maxY { maxY = y }
            }
        }
    }

    let outSize = 160
    var outBuf = [UInt8](repeating: 0, count: outSize * outSize * 4)
    guard maxX >= minX, maxY >= minY else { return (outSize, outSize, outBuf) }

    let bw = maxX - minX + 1
    let bh = maxY - minY + 1
    let cs = CGColorSpaceCreateDeviceRGB()
    let bi = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
    var cropped = [UInt8](repeating: 0, count: bw * bh * 4)
    for y in 0..<bh {
        for x in 0..<bw {
            let sOff = ((minY + y) * cw + (minX + x)) * 4
            let dOff = (y * bw + x) * 4
            cropped[dOff] = cell[sOff]
            cropped[dOff + 1] = cell[sOff + 1]
            cropped[dOff + 2] = cell[sOff + 2]
            cropped[dOff + 3] = cell[sOff + 3]
        }
    }

    guard let provider = CGDataProvider(data: Data(cropped) as CFData),
          let cropCG = CGImage(
            width: bw, height: bh, bitsPerComponent: 8, bitsPerPixel: 32,
            bytesPerRow: bw * 4, space: cs, bitmapInfo: bi,
            provider: provider, decode: nil, shouldInterpolate: true, intent: .defaultIntent
          ),
          let ctx = CGContext(
            data: &outBuf, width: outSize, height: outSize, bitsPerComponent: 8,
            bytesPerRow: outSize * 4, space: cs, bitmapInfo: bi.rawValue
          ) else {
        return (outSize, outSize, outBuf)
    }

    let maxW: CGFloat = (pose == "sleep") ? 144 : 148
    let maxH: CGFloat = (pose == "sleep") ? 104 : 144
    let scale = min(maxW / CGFloat(bw), maxH / CGFloat(bh))
    let dw = round(CGFloat(bw) * scale)
    let dh = round(CGFloat(bh) * scale)
    let dx = floor((CGFloat(outSize) - dw) / 2.0)
    let dy: CGFloat = (pose == "dragged") ? floor((CGFloat(outSize) - dh) / 2.0) : 6.0

    ctx.interpolationQuality = .high
    ctx.draw(cropCG, in: CGRect(x: dx, y: dy, width: dw, height: dh))
    return (outSize, outSize, outBuf)
}

// 10 cols x 2 rows contact sheet showcasing all 20 species (idle pose)
let tile = 160
let previewCols = 10
let previewRows = 2
let previewW = tile * previewCols
let previewH = tile * previewRows
var preview = [UInt8](repeating: 0, count: previewW * previewH * 4)
for y in 0..<previewH {
    for x in 0..<previewW {
        let dark = ((x / 10) + (y / 10)) % 2 == 0
        let v: UInt8 = dark ? 40 : 54
        let o = (y * previewW + x) * 4
        preview[o] = v; preview[o + 1] = v; preview[o + 2] = v + 6; preview[o + 3] = 255
    }
}

for (spIdx, job) in jobs.enumerated() {
    guard let img = loadRGBA(path: job.inputPath) else {
        fputs("Failed to load \(job.inputPath)\n", stderr)
        exit(1)
    }
    let cellW = img.w / 3
    let cellH = img.h / 2
    print("[\(spIdx + 1)/\(jobs.count)] Slicing \(job.species) (\(img.w)x\(img.h))...")

    for i in 0..<6 {
        let col = i % 3
        let row = i / 3
        let pose = poseNames[i]
        let out = processCell(
            src: img.data, srcW: img.w,
            x0: col * cellW, y0: row * cellH,
            cw: cellW, ch: cellH, pose: pose
        )
        let outFile = "\(outRoot)/\(job.species)/\(pose).png"
        savePNG(w: out.w, h: out.h, data: out.data, to: outFile)

        if i == 0 {
            let pCol = spIdx % previewCols
            let pRow = spIdx / previewCols
            let px0 = pCol * tile
            let py0 = pRow * tile
            for y in 0..<tile {
                for x in 0..<tile {
                    let sO = (y * tile + x) * 4
                    let a = Int(out.data[sO + 3])
                    if a == 0 { continue }
                    let dO = ((py0 + y) * previewW + (px0 + x)) * 4
                    let inv = 255 - a
                    preview[dO] = UInt8(min(255, Int(out.data[sO]) + (Int(preview[dO]) * inv) / 255))
                    preview[dO + 1] = UInt8(min(255, Int(out.data[sO + 1]) + (Int(preview[dO + 1]) * inv) / 255))
                    preview[dO + 2] = UInt8(min(255, Int(out.data[sO + 2]) + (Int(preview[dO + 2]) * inv) / 255))
                    preview[dO + 3] = 255
                }
            }
        }
    }
}

savePNG(w: previewW, h: previewH, data: preview, to: rosterPreviewPath)
print("Successfully sliced 120 sprites across 20 species! Roster preview: \(rosterPreviewPath)")
