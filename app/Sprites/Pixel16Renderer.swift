import CoreGraphics
import Foundation

struct PetPaletteColors {
    let outline: RGBA
    let main: RGBA
    let light: RGBA
    let shadow: RGBA
    let belly: RGBA
    let mark1: RGBA
    let mark2: RGBA
    let innerEar: RGBA
    let eye: RGBA
    let nose: RGBA
    let blush: RGBA
    let accessory: RGBA
    let charm: RGBA

    static func of(_ species: PetSpecies) -> PetPaletteColors {
        switch species {
        case .nyx:
            return PetPaletteColors(
                outline: RGBA(14, 12, 22), main: RGBA(38, 34, 54), light: RGBA(64, 58, 92), shadow: RGBA(24, 22, 36),
                belly: RGBA(52, 48, 76), mark1: RGBA(92, 78, 142), mark2: RGBA(28, 25, 42),
                innerEar: RGBA(226, 138, 180), eye: RGBA(176, 138, 255), nose: RGBA(238, 162, 196),
                blush: RGBA(198, 120, 180), accessory: RGBA(94, 68, 178), charm: RGBA(208, 182, 255)
            )
        case .mochi:
            return PetPaletteColors(
                outline: RGBA(58, 42, 34), main: RGBA(250, 244, 232), light: RGBA(255, 253, 248), shadow: RGBA(226, 212, 192),
                belly: RGBA(255, 250, 244), mark1: RGBA(232, 138, 72), mark2: RGBA(96, 68, 52),
                innerEar: RGBA(246, 172, 182), eye: RGBA(54, 40, 32), nose: RGBA(236, 146, 158),
                blush: RGBA(248, 168, 182), accessory: RGBA(218, 86, 98), charm: RGBA(250, 214, 96)
            )
        case .redpanda:
            return PetPaletteColors(
                outline: RGBA(52, 28, 20), main: RGBA(218, 102, 48), light: RGBA(242, 136, 78), shadow: RGBA(176, 72, 30),
                belly: RGBA(58, 36, 30), mark1: RGBA(252, 246, 236), mark2: RGBA(128, 46, 22), // mark1 = cream face/ear rims, mark2 = dark tail rings!
                innerEar: RGBA(252, 246, 236), eye: RGBA(34, 20, 16), nose: RGBA(42, 24, 20),
                blush: RGBA(246, 152, 148), accessory: RGBA(94, 168, 96), charm: RGBA(248, 214, 96)
            )
        case .panda:
            return PetPaletteColors(
                outline: RGBA(20, 18, 26), main: RGBA(250, 248, 244), light: RGBA(255, 255, 255), shadow: RGBA(226, 224, 220),
                belly: RGBA(252, 250, 246), mark1: RGBA(52, 50, 64), mark2: RGBA(116, 188, 92),
                innerEar: RGBA(76, 72, 90), eye: RGBA(255, 255, 255), nose: RGBA(28, 26, 34),
                blush: RGBA(248, 162, 180), accessory: RGBA(216, 66, 72), charm: RGBA(248, 214, 92)
            )
        case .voltchu:
            return PetPaletteColors(
                outline: RGBA(56, 38, 16), main: RGBA(252, 214, 58), light: RGBA(255, 236, 118), shadow: RGBA(224, 174, 34),
                belly: RGBA(255, 230, 102), mark1: RGBA(34, 30, 32), mark2: RGBA(236, 72, 68), // mark1 = black ear tips, mark2 = red electric cheeks!
                innerEar: RGBA(34, 30, 32), eye: RGBA(32, 24, 20), nose: RGBA(42, 30, 24),
                blush: RGBA(236, 72, 68), accessory: RGBA(224, 174, 34), charm: RGBA(255, 244, 156)
            )
        case .emberdino:
            return PetPaletteColors(
                outline: RGBA(62, 28, 16), main: RGBA(244, 126, 52), light: RGBA(254, 162, 88), shadow: RGBA(204, 92, 32),
                belly: RGBA(252, 232, 164), mark1: RGBA(246, 62, 46), mark2: RGBA(255, 218, 68), // mark1+mark2 = tail flame!
                innerEar: RGBA(244, 126, 52), eye: RGBA(28, 72, 118), nose: RGBA(168, 72, 26),
                blush: RGBA(248, 148, 122), accessory: RGBA(244, 126, 52), charm: RGBA(255, 218, 68)
            )
        case .aquaturtle:
            return PetPaletteColors(
                outline: RGBA(26, 46, 68), main: RGBA(104, 188, 238), light: RGBA(154, 218, 252), shadow: RGBA(72, 148, 204),
                belly: RGBA(248, 236, 178), mark1: RGBA(156, 92, 52), mark2: RGBA(244, 242, 236), // mark1 = brown shell, mark2 = white shell rim!
                innerEar: RGBA(104, 188, 238), eye: RGBA(96, 36, 36), nose: RGBA(62, 128, 178),
                blush: RGBA(242, 152, 168), accessory: RGBA(156, 92, 52), charm: RGBA(154, 218, 252)
            )
        case .leafdino:
            return PetPaletteColors(
                outline: RGBA(22, 54, 58), main: RGBA(72, 188, 182), light: RGBA(116, 218, 210), shadow: RGBA(46, 146, 144),
                belly: RGBA(96, 204, 196), mark1: RGBA(238, 124, 156), mark2: RGBA(38, 122, 124), // mark1 = back flower bud, mark2 = teal spots!
                innerEar: RGBA(46, 146, 144), eye: RGBA(186, 38, 62), nose: RGBA(38, 122, 124),
                blush: RGBA(244, 152, 172), accessory: RGBA(72, 188, 182), charm: RGBA(252, 212, 92)
            )
        case .rat:
            return PetPaletteColors(
                outline: RGBA(54, 46, 44), main: RGBA(198, 194, 190), light: RGBA(222, 218, 214), shadow: RGBA(162, 156, 154),
                belly: RGBA(248, 244, 238), mark1: RGBA(176, 170, 168), mark2: RGBA(142, 136, 134),
                innerEar: RGBA(246, 172, 186), eye: RGBA(36, 30, 30), nose: RGBA(238, 144, 162),
                blush: RGBA(246, 164, 178), accessory: RGBA(208, 68, 68), charm: RGBA(228, 172, 74)
            )
        case .ox:
            return PetPaletteColors(
                outline: RGBA(52, 38, 30), main: RGBA(250, 246, 238), light: RGBA(255, 254, 250), shadow: RGBA(224, 216, 204),
                belly: RGBA(252, 248, 242), mark1: RGBA(96, 66, 48), mark2: RGBA(232, 186, 98), // mark2 = golden horns!
                innerEar: RGBA(244, 178, 182), eye: RGBA(42, 32, 26), nose: RGBA(246, 182, 188), // wide pink muzzle!
                blush: RGBA(242, 152, 164), accessory: RGBA(212, 68, 68), charm: RGBA(248, 212, 92)
            )
        case .tiger:
            return PetPaletteColors(
                outline: RGBA(56, 34, 18), main: RGBA(242, 158, 56), light: RGBA(252, 186, 92), shadow: RGBA(208, 122, 34),
                belly: RGBA(252, 246, 232), mark1: RGBA(36, 26, 22), mark2: RGBA(36, 26, 22), // black tiger stripes!
                innerEar: RGBA(246, 176, 164), eye: RGBA(34, 22, 14), nose: RGBA(232, 132, 142),
                blush: RGBA(246, 154, 146), accessory: RGBA(206, 62, 62), charm: RGBA(248, 214, 96)
            )
        case .rabbit:
            return PetPaletteColors(
                outline: RGBA(68, 48, 62), main: RGBA(252, 250, 252), light: RGBA(255, 255, 255), shadow: RGBA(230, 222, 234),
                belly: RGBA(255, 253, 255), mark1: RGBA(242, 234, 246), mark2: RGBA(246, 182, 202),
                innerEar: RGBA(248, 172, 196), eye: RGBA(208, 62, 108), nose: RGBA(242, 148, 174),
                blush: RGBA(248, 172, 198), accessory: RGBA(176, 142, 232), charm: RGBA(216, 196, 252)
            )
        case .dragon:
            return PetPaletteColors(
                outline: RGBA(34, 32, 68), main: RGBA(146, 168, 246), light: RGBA(184, 204, 255), shadow: RGBA(112, 132, 216),
                belly: RGBA(248, 242, 224), mark1: RGBA(242, 202, 104), mark2: RGBA(196, 162, 252), // mark1 = golden antlers!
                innerEar: RGBA(198, 168, 252), eye: RGBA(52, 34, 128), nose: RGBA(112, 132, 216),
                blush: RGBA(236, 158, 198), accessory: RGBA(126, 104, 218), charm: RGBA(252, 250, 255)
            )
        case .snake:
            return PetPaletteColors(
                outline: RGBA(66, 46, 62), main: RGBA(250, 244, 246), light: RGBA(255, 252, 254), shadow: RGBA(228, 214, 222),
                belly: RGBA(254, 236, 242), mark1: RGBA(248, 146, 178), mark2: RGBA(252, 216, 108), // sakura flower!
                innerEar: RGBA(248, 162, 188), eye: RGBA(108, 58, 138), nose: RGBA(238, 136, 164),
                blush: RGBA(248, 166, 188), accessory: RGBA(246, 142, 176), charm: RGBA(252, 218, 112)
            )
        case .horse:
            return PetPaletteColors(
                outline: RGBA(58, 36, 22), main: RGBA(196, 124, 72), light: RGBA(218, 148, 94), shadow: RGBA(162, 96, 50),
                belly: RGBA(236, 198, 156), mark1: RGBA(246, 222, 158), mark2: RGBA(252, 250, 244), // mark1 = blonde mane, mark2 = star
                innerEar: RGBA(236, 162, 154), eye: RGBA(44, 30, 22), nose: RGBA(142, 82, 46),
                blush: RGBA(238, 148, 142), accessory: RGBA(206, 64, 64), charm: RGBA(246, 208, 88)
            )
        case .goat:
            return PetPaletteColors(
                outline: RGBA(62, 46, 36), main: RGBA(250, 246, 236), light: RGBA(255, 254, 250), shadow: RGBA(226, 218, 202),
                belly: RGBA(248, 222, 198), mark1: RGBA(198, 146, 88), mark2: RGBA(168, 118, 66), // curled ram horns, belly = peach face!
                innerEar: RGBA(244, 174, 168), eye: RGBA(48, 34, 26), nose: RGBA(226, 146, 146),
                blush: RGBA(246, 164, 162), accessory: RGBA(224, 92, 92), charm: RGBA(248, 212, 94)
            )
        case .monkey:
            return PetPaletteColors(
                outline: RGBA(58, 36, 20), main: RGBA(198, 132, 64), light: RGBA(222, 158, 88), shadow: RGBA(164, 102, 44),
                belly: RGBA(250, 228, 198), mark1: RGBA(246, 204, 76), mark2: RGBA(212, 64, 64), // mark1 = Wukong golden circlet!
                innerEar: RGBA(242, 186, 162), eye: RGBA(46, 30, 20), nose: RGBA(92, 56, 36),
                blush: RGBA(244, 156, 148), accessory: RGBA(212, 64, 64), charm: RGBA(246, 204, 76)
            )
        case .rooster:
            return PetPaletteColors(
                outline: RGBA(64, 42, 22), main: RGBA(250, 214, 78), light: RGBA(255, 234, 128), shadow: RGBA(224, 178, 48),
                belly: RGBA(255, 238, 152), mark1: RGBA(226, 58, 58), mark2: RGBA(242, 142, 42), // mark1 = red comb, mark2 = orange beak/feet!
                innerEar: RGBA(226, 58, 58), eye: RGBA(40, 28, 20), nose: RGBA(242, 142, 42),
                blush: RGBA(246, 148, 136), accessory: RGBA(216, 62, 62), charm: RGBA(252, 232, 128)
            )
        case .shiba:
            return PetPaletteColors(
                outline: RGBA(64, 42, 24), main: RGBA(230, 156, 72), light: RGBA(246, 186, 108), shadow: RGBA(194, 120, 46),
                belly: RGBA(252, 245, 230), mark1: RGBA(252, 245, 230), mark2: RGBA(210, 136, 58),
                innerEar: RGBA(242, 174, 158), eye: RGBA(42, 30, 22), nose: RGBA(44, 30, 24),
                blush: RGBA(246, 164, 154), accessory: RGBA(210, 66, 66), charm: RGBA(248, 220, 126)
            )
        case .pig:
            return PetPaletteColors(
                outline: RGBA(68, 42, 48), main: RGBA(250, 198, 208), light: RGBA(255, 220, 228), shadow: RGBA(228, 166, 180),
                belly: RGBA(255, 218, 226), mark1: RGBA(242, 146, 168), mark2: RGBA(168, 86, 106), // mark1 = oval pig snout, mark2 = nostrils!
                innerEar: RGBA(242, 152, 172), eye: RGBA(46, 30, 34), nose: RGBA(242, 146, 168),
                blush: RGBA(246, 138, 162), accessory: RGBA(208, 62, 68), charm: RGBA(248, 212, 88)
            )
        }
    }
}

/// Strategy 1: Genuine 16x16 Dot-Matrix Pixel Art Renderer (100% razor-sharp integer grid,
/// zero downscaling blur, customized species traits across all 14 pets x 6 poses).
final class Pixel16Renderer: SpriteRendererProtocol {
    let tier: PixelDetailTier = .pixel16

    func render(species: PetSpecies, pose: String, phase: Int) -> CGImage? {
        let b = SpriteGridBuffer(width: 16, height: 16)
        let p = PetPaletteColors.of(species)

        switch pose {
        case "sleep":
            drawSleep16(b, species: species, p: p)
        case "dragged":
            drawDragged16(b, species: species, p: p, phase: phase)
        default:
            drawUpright16(b, species: species, p: p, pose: pose, phase: phase)
        }
        return b.toCGImage()
    }

    private func drawUpright16(_ b: SpriteGridBuffer, species: PetSpecies, p: PetPaletteColors, pose: String, phase: Int) {
        let walkShift = (pose == "walk" && phase % 2 == 1) ? -1 : 0
        let hy = 5 + walkShift

        // Special silhouettes: Snake (coiled S-body) & Rooster (round chick)
        if species == .snake {
            // Coiled S-loop body
            b.fillRect(4, 11, 8, 3, p.main)
            b.fillRect(5, 13, 6, 1, p.belly)
            b.fillRect(6, 8, 4, 3, p.main)
            // Head
            b.fillRect(5, 4 + walkShift, 6, 4, p.main)
            b.set(6, 5 + walkShift, p.eye)
            b.set(9, 5 + walkShift, p.eye)
            b.set(5, 6 + walkShift, p.blush)
            b.set(10, 6 + walkShift, p.blush)
            // Pink sakura blossom on head!
            b.set(5, 3 + walkShift, p.mark1)
            b.set(6, 3 + walkShift, p.mark2)
            b.set(6, 2 + walkShift, p.mark1)
            b.applyOutline(p.outline)
            drawProps16(b, pose: pose)
            return
        }

        if species == .rooster {
            // Round fluffy chick silhouette + red 3-peak comb + orange beak & feet
            b.fillRect(4, 6 + walkShift, 8, 7, p.main)
            b.fillRect(5, 5 + walkShift, 6, 2, p.light)
            b.fillRect(3, 8 + walkShift, 2, 3, p.shadow) // little wing
            // Red crest/comb on top!
            b.set(6, 3 + walkShift, p.mark1)
            b.set(7, 2 + walkShift, p.mark1)
            b.set(7, 3 + walkShift, p.mark1)
            b.set(8, 3 + walkShift, p.mark1)
            // Eyes & orange beak
            b.set(6, 7 + walkShift, p.eye)
            b.set(9, 7 + walkShift, p.eye)
            b.set(8, 8 + walkShift, p.mark2)
            b.set(9, 8 + walkShift, p.mark2)
            // Red collar ribbon
            b.fillRect(5, 10 + walkShift, 6, 1, p.accessory)
            // Two little orange feet
            let step = (pose == "walk" && phase % 2 == 1) ? 1 : 0
            b.set(6, 13 - step, p.mark2)
            b.set(9, 13 - (1 - step), p.mark2)
            b.applyOutline(p.outline)
            drawProps16(b, pose: pose)
            return
        }

        // Tail on left
        switch species {
        case .rabbit, .goat:
            b.fillRect(3, 11, 2, 2, p.light) // fluffy puff tail
        case .pig:
            b.set(3, 11, p.mark1); b.set(2, 10, p.mark1) // curly pig tail
        case .shiba:
            b.fillRect(3, 10, 2, 2, p.main); b.set(3, 10, p.belly) // donut tail
        case .dragon:
            b.drawLine(4, 12, 2, 9, p.main); b.set(2, 8, p.mark2) // dragon tail tuft
        case .redpanda:
            // Bushy striped red-panda tail!
            b.fillRect(2, 9, 3, 4, p.main)
            b.set(2, 10, p.mark1); b.set(3, 10, p.mark1)
            b.set(2, 11, p.mark2); b.set(3, 11, p.mark2)
        case .panda:
            b.set(4, 12, p.mark1) // tiny round panda tail puff
        case .voltchu:
            // Zig-zag yellow lightning-bolt tail!
            b.set(4, 11, p.shadow); b.set(3, 10, p.main); b.set(4, 9, p.main); b.fillRect(2, 7, 2, 2, p.light)
        case .emberdino:
            // Orange dino tail + glowing red-gold flame tip!
            b.drawLine(4, 12, 2, 10, p.main); b.set(2, 9, p.mark1); b.set(2, 8, p.mark2); b.set(3, 9, p.mark2)
        case .aquaturtle:
            // Brown shell back + curled wave tail!
            b.fillRect(4, 9, 2, 4, p.mark1); b.fillRect(2, 10, 2, 2, p.main); b.set(2, 10, p.light)
        case .leafdino:
            // Plump flower bud on back!
            b.fillRect(3, 8, 3, 3, p.mark1); b.set(4, 7, p.charm)
        default:
            b.drawLine(4, 12, 2, 9 + (phase % 2), species == .mochi ? p.mark2 : p.main)
        }

        // Body (rows 9..13)
        b.fillRect(5, 9, 6, 4, p.main)
        b.fillRect(6, 10, 4, 3, p.belly)
        if species == .mochi {
            b.fillRect(5, 10, 2, 2, p.mark1)
        } else if species == .ox {
            b.fillRect(5, 10, 2, 2, p.mark1)
        } else if species == .tiger {
            b.set(5, 10, p.mark1); b.set(5, 12, p.mark1)
        } else if species == .panda {
            b.fillRect(5, 9, 6, 2, p.mark1) // black shoulder band
        }

        // Feet (row 13..14)
        let footCol = (species == .panda) ? p.mark1 : p.belly
        if pose == "walk" {
            let s = phase % 2
            b.set(5 + s, 13, footCol); b.set(10 - s, 13, footCol)
        } else {
            b.fillRect(5, 13, 2, 1, footCol)
            b.fillRect(9, 13, 2, 1, footCol)
        }

        // Head (cols 4..11, rows hy..hy+4)
        let headColor = (species == .goat) ? p.belly : p.main
        if species == .goat {
            // Fluffy wool crown & cheeks around peach face
            b.fillRect(4, hy - 1, 8, 2, p.main)
            b.fillRect(3, hy + 1, 2, 2, p.main)
            b.fillRect(11, hy + 1, 2, 2, p.main)
        }
        b.fillRect(4, hy, 8, 5, headColor)

        // Species-specific Ears / Horns / Headgear!
        switch species {
        case .rabbit:
            // Tall upright bunny ears!
            b.fillRect(5, hy - 4, 2, 4, p.main); b.set(5, hy - 3, p.innerEar)
            b.fillRect(9, hy - 4, 2, 4, p.main); b.set(10, hy - 3, p.innerEar)
        case .rat:
            // Big round side mouse ears!
            b.fillRect(2, hy - 2, 3, 3, p.main); b.set(3, hy - 1, p.innerEar)
            b.fillRect(11, hy - 2, 3, 3, p.main); b.set(12, hy - 1, p.innerEar)
        case .ox:
            // Golden horns + side cow ears + dark spot
            b.set(4, hy - 2, p.mark2); b.set(5, hy - 1, p.mark2)
            b.set(11, hy - 2, p.mark2); b.set(10, hy - 1, p.mark2)
            b.set(3, hy, p.mark1); b.set(12, hy, p.main)
            b.fillRect(4, hy, 3, 2, p.mark1)
        case .dragon:
            // Branched golden antlers!
            b.set(5, hy - 3, p.mark1); b.set(5, hy - 2, p.mark1); b.set(4, hy - 2, p.mark1)
            b.set(10, hy - 3, p.mark1); b.set(10, hy - 2, p.mark1); b.set(11, hy - 2, p.mark1)
        case .goat:
            // Curled caramel ram horns!
            b.fillRect(3, hy - 1, 2, 2, p.mark1)
            b.fillRect(11, hy - 1, 2, 2, p.mark1)
        case .monkey:
            // Round side ears + cream heart face + Wukong golden headband!
            b.fillRect(3, hy + 1, 1, 2, p.main); b.fillRect(12, hy + 1, 1, 2, p.main)
            b.fillRect(5, hy + 1, 6, 4, p.belly)
            b.fillRect(4, hy, 8, 1, p.mark1) // golden headband!
        case .horse:
            // Pointed ears + blonde mane & white star!
            b.set(5, hy - 2, p.main); b.set(5, hy - 1, p.main)
            b.set(10, hy - 2, p.main); b.set(10, hy - 1, p.main)
            b.fillRect(7, hy - 1, 2, 2, p.mark1) // blonde forelock
            b.set(8, hy + 1, p.mark2) // white forehead star
        case .tiger:
            b.fillRect(4, hy - 2, 2, 2, p.main)
            b.fillRect(10, hy - 2, 2, 2, p.main)
            b.fillRect(7, hy, 2, 1, p.mark1) // forehead stripe
            b.set(4, hy + 3, p.mark1); b.set(11, hy + 3, p.mark1) // cheek stripe shifted 1px below eyes!
        case .pig:
            // Floppy pink ears
            b.fillRect(3, hy - 1, 2, 2, p.shadow)
            b.fillRect(11, hy - 1, 2, 2, p.shadow)
        case .panda:
            // Round black panda ears + oval eye patches!
            b.fillRect(3, hy - 2, 3, 2, p.mark1)
            b.fillRect(10, hy - 2, 3, 2, p.mark1)
            b.fillRect(4, hy + 1, 3, 2, p.mark1)
            b.fillRect(9, hy + 1, 3, 2, p.mark1)
        case .redpanda:
            // White-rimmed ears + white cheek & eyebrow masks!
            b.fillRect(4, hy - 2, 2, 2, p.mark1); b.set(4, hy - 1, p.main)
            b.fillRect(10, hy - 2, 2, 2, p.mark1); b.set(11, hy - 1, p.main)
            b.fillRect(4, hy + 3, 2, 2, p.mark1); b.fillRect(10, hy + 3, 2, 2, p.mark1)
            b.set(6, hy + 1, p.mark1); b.set(9, hy + 1, p.mark1)
        case .voltchu:
            // Long yellow ears with black tips + bright red electric cheeks!
            b.fillRect(4, hy - 3, 2, 3, p.main); b.set(4, hy - 3, p.mark1)
            b.fillRect(10, hy - 3, 2, 3, p.main); b.set(11, hy - 3, p.mark1)
            b.set(4, hy + 3, p.mark2); b.set(11, hy + 3, p.mark2)
        case .emberdino, .aquaturtle:
            // Smooth round hornless baby dino / turtle dome!
            b.fillRect(5, hy - 1, 6, 1, p.light)
        case .leafdino:
            // Short teal cat-dino ears + forehead spots!
            b.set(4, hy - 1, p.main); b.set(11, hy - 1, p.main)
            b.set(6, hy, p.mark2); b.set(9, hy + 1, p.mark2)
        default:
            // Pointed cat/shiba ears
            let lEar = species == .mochi ? p.mark1 : p.main
            let rEar = species == .mochi ? p.mark2 : p.main
            b.fillRect(4, hy - 2, 2, 2, lEar); b.set(5, hy - 1, p.innerEar)
            b.fillRect(10, hy - 2, 2, 2, rEar); b.set(10, hy - 1, p.innerEar)
            if species == .shiba {
                b.fillRect(5, hy + 3, 6, 2, p.belly)
                b.set(6, hy + 1, p.belly); b.set(9, hy + 1, p.belly) // white dot eyebrows!
            } else if species == .mochi {
                b.fillRect(4, hy, 3, 2, p.mark1)
                b.fillRect(9, hy, 3, 2, p.mark2)
            }
        }

        // Eyes & Nose/Muzzle
        b.set(5, hy + 2, p.eye)
        b.set(10, hy + 2, p.eye)
        if species == .ox {
            b.fillRect(6, hy + 3, 4, 2, p.nose) // wide pink cow muzzle
        } else if species == .pig {
            b.fillRect(6, hy + 2, 4, 2, p.mark1) // prominent pig snout
            b.set(7, hy + 3, p.mark2); b.set(8, hy + 3, p.mark2)
        } else {
            b.set(7, hy + 3, p.nose); b.set(8, hy + 3, p.nose)
        }

        // Collar & charm
        b.fillRect(5, hy + 5, 6, 1, p.accessory)
        b.set(8, hy + 5, p.charm)

        b.applyOutline(p.outline)
        drawProps16(b, pose: pose)
    }

    private func drawSleep16(_ b: SpriteGridBuffer, species: PetSpecies, p: PetPaletteColors) {
        b.fillRect(3, 9, 10, 4, p.main)
        b.fillRect(4, 8, 8, 2, p.light)
        if species == .mochi || species == .ox {
            b.fillRect(4, 9, 3, 2, p.mark1)
        } else if species == .tiger {
            b.set(5, 9, p.mark1); b.set(7, 9, p.mark1)
        } else if species == .rooster {
            b.set(9, 7, p.mark1); b.set(10, 7, p.mark1)
        }
        // Closed sleeping eyes
        b.set(8, 11, p.outline); b.set(11, 11, p.outline)
        b.set(9, 12, p.nose)
        b.applyOutline(p.outline)
        // Tiny crisp blue pixel 'z'
        let z = RGBA(130, 180, 250)
        b.set(11, 3, z); b.set(12, 3, z); b.set(12, 4, z); b.set(11, 5, z); b.set(12, 5, z)
    }

    private func drawDragged16(_ b: SpriteGridBuffer, species: PetSpecies, p: PetPaletteColors, phase: Int) {
        // Dangling vertical body + wide surprised eyes!
        b.fillRect(4, 3, 8, 5, p.main)
        if species == .rabbit {
            b.fillRect(5, 1, 2, 2, p.main); b.fillRect(9, 1, 2, 2, p.main)
        } else if species == .rooster {
            b.set(7, 2, p.mark1); b.set(8, 2, p.mark1)
        } else {
            b.set(4, 2, p.main); b.set(11, 2, p.main)
        }
        b.fillRect(5, 8, 6, 5, p.main)
        b.fillRect(6, 9, 4, 3, p.belly)
        let k = phase % 2
        if species != .snake {
            b.set(5, 13 + k, p.main); b.set(10, 14 - k, p.main)
        }
        // Surprised white eyes
        let w = RGBA(255, 255, 255)
        b.fillRect(5, 5, 2, 2, w); b.set(6, 5, p.outline)
        b.fillRect(9, 5, 2, 2, w); b.set(10, 5, p.outline)
        b.fillRect(5, 8, 6, 1, p.accessory)
        b.applyOutline(p.outline)
    }

    private func drawProps16(_ b: SpriteGridBuffer, pose: String) {
        if pose == "working" {
            // Crisp 16x16 mini pixel laptop in front
            let dark = RGBA(24, 24, 36)
            let lid = RGBA(72, 78, 102)
            let glow = RGBA(168, 142, 255)
            b.fillRect(6, 11, 7, 4, dark)
            b.fillRect(7, 12, 5, 2, lid)
            b.set(9, 12, glow)
        } else if pose == "reading" {
            // Crisp 16x16 mini open book
            let cover = RGBA(136, 74, 152)
            let page = RGBA(250, 246, 234)
            b.fillRect(5, 11, 7, 4, cover)
            b.fillRect(6, 11, 2, 3, page)
            b.fillRect(9, 11, 2, 3, page)
        }
    }
}
