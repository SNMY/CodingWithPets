import CoreGraphics
import Foundation

/// Strategy 2: Genuine 32x28 16-bit Layered Pixel Art Renderer.
/// Zero image downscaling blur; draws crisp 3-tone shaded pixel art with 1px dark outline
/// and dedicated species anatomy across all 14 pets x 6 poses.
final class Pixel32Renderer: SpriteRendererProtocol {
    let tier: PixelDetailTier = .pixel32

    func render(species: PetSpecies, pose: String, phase: Int) -> CGImage? {
        let b = SpriteGridBuffer(width: 32, height: 28)
        let p = PetPaletteColors.of(species)

        switch pose {
        case "sleep":
            drawSleep32(b, species: species, p: p, phase: phase)
        case "dragged":
            drawDragged32(b, species: species, p: p, phase: phase)
        case "walk":
            drawWalk32(b, species: species, p: p, phase: phase)
        default:
            drawSitting32(b, species: species, p: p, pose: pose, phase: phase)
        }
        return b.toCGImage()
    }

    // MARK: - Sitting / Working / Reading (32x28)

    private func drawSitting32(_ b: SpriteGridBuffer, species: PetSpecies, p: PetPaletteColors, pose: String, phase: Int) {
        if species == .snake {
            drawSnake32(b, p: p, pose: pose, phase: phase)
            return
        }
        if species == .rooster {
            drawRooster32(b, p: p, pose: pose, phase: phase)
            return
        }

        // 1) Species Tail
        drawTail32(b, species: species, p: p, phase: phase, yOffset: 0)

        // 2) Torso
        if species == .goat {
            // Fluffy cloud-scalloped wool torso
            b.fillEllipse(cx: 15.0, cy: 19.5, rx: 7.0, ry: 5.8, color: p.main)
            b.fillEllipse(cx: 10.5, cy: 18.5, rx: 2.5, ry: 2.5, color: p.light)
            b.fillEllipse(cx: 19.5, cy: 18.5, rx: 2.5, ry: 2.5, color: p.shadow)
        } else {
            b.fillEllipse(cx: 15.0, cy: 19.5, rx: 6.4, ry: 5.5, color: p.main)
            b.fillEllipseIfFilled(cx: 13.5, cy: 17.5, rx: 4.4, ry: 3.0, color: p.light)
            b.fillEllipseIfFilled(cx: 17.2, cy: 21.5, rx: 4.8, ry: 3.4, color: p.shadow)
            b.fillEllipseIfFilled(cx: 15.8, cy: 20.5, rx: 3.6, ry: 3.8, color: p.belly)
        }

        drawBodyMarkings32(b, species: species, p: p, cx: 15.0, cy: 19.5)

        // Paws / Hooves
        let pawCol = (species == .ox || species == .horse || species == .goat || species == .panda) ? p.mark1 : p.belly
        if pose == "working" {
            let lY = 23 - (phase % 2 == 0 ? 3 : 2)
            let rY = 23 - (phase % 2 == 1 ? 3 : 2)
            b.fillRect(11, lY, 3, 2, pawCol)
            b.fillRect(18, rY, 3, 2, pawCol)
        } else if pose == "reading" {
            b.fillRect(11, 21, 3, 2, pawCol)
            b.fillRect(19, 21, 3, 2, pawCol)
        } else {
            b.fillEllipse(cx: 12.5, cy: 24.0, rx: 2.1, ry: 1.6, color: pawCol)
            b.fillEllipse(cx: 18.5, cy: 24.0, rx: 2.1, ry: 1.6, color: pawCol)
        }

        // Collar & Charm
        b.fillRect(11, 15, 9, 1, p.accessory)
        if species == .shiba || species == .monkey {
            b.fillRect(12, 16, 7, 1, p.accessory)
            b.fillRect(14, 17, 3, 1, p.accessory)
        }
        b.fillRect(15, 16, 2, 2, p.charm)

        // Head
        drawHead32(b, species: species, p: p, hx: 15, hy: 10, pose: pose, phase: phase)
        b.applyOutline(p.outline)

        if pose == "working" {
            drawLaptop32(b, x: 11, y: 19, phase: phase)
        } else if pose == "reading" {
            drawBook32(b, x: 12, y: 19, phase: phase)
        }
    }

    private func drawWalk32(_ b: SpriteGridBuffer, species: PetSpecies, p: PetPaletteColors, phase: Int) {
        if species == .snake || species == .rooster {
            drawSitting32(b, species: species, p: p, pose: "walk", phase: phase)
            return
        }
        let bob = (phase % 2 == 1) ? -1 : 0
        drawTail32(b, species: species, p: p, phase: phase, yOffset: bob)
        b.fillEllipse(cx: 14.5, cy: 18.0 + Double(bob), rx: 7.0, ry: 4.3, color: p.main)
        b.fillEllipseIfFilled(cx: 13.0, cy: 16.0 + Double(bob), rx: 4.8, ry: 2.3, color: p.light)
        b.fillEllipseIfFilled(cx: 14.5, cy: 20.2 + Double(bob), rx: 5.2, ry: 2.0, color: p.belly)
        drawBodyMarkings32(b, species: species, p: p, cx: 13.5, cy: 17.5 + Double(bob))

        let liftA = (phase % 2 == 0) ? 0 : 1
        let liftB = 1 - liftA
        b.fillRect(10, 21 + bob - liftA, 2, 4, p.main)
        b.fillRect(13, 21 + bob - liftB, 2, 4, p.shadow)
        b.fillRect(17, 21 + bob - liftA, 2, 4, p.shadow)
        b.fillRect(20, 21 + bob - liftB, 2, 4, p.main)

        b.fillRect(16, 14 + bob, 5, 2, p.accessory)
        drawHead32(b, species: species, p: p, hx: 18, hy: 10 + bob, pose: "walk", phase: phase)
        b.applyOutline(p.outline)
    }

    private func drawSleep32(_ b: SpriteGridBuffer, species: PetSpecies, p: PetPaletteColors, phase: Int) {
        b.fillEllipse(cx: 15.5, cy: 20.2, rx: 8.8, ry: 4.8, color: p.main)
        b.fillEllipseIfFilled(cx: 14.5, cy: 17.5, rx: 6.4, ry: 2.5, color: p.light)
        b.fillEllipseIfFilled(cx: 16.5, cy: 23.0, rx: 7.2, ry: 2.0, color: p.shadow)
        drawBodyMarkings32(b, species: species, p: p, cx: 13.5, cy: 19.0)

        let hx = 19, hy = 17
        drawEarsAndHorns32(b, species: species, p: p, hx: hx, hy: hy)
        let faceBase = (species == .goat) ? p.belly : p.main
        b.fillEllipse(cx: Double(hx), cy: Double(hy), rx: 5.2, ry: 4.2, color: faceBase)
        b.drawLine(hx - 2, hy + 1, hx - 1, hy + 1, p.outline)
        b.drawLine(hx + 2, hy + 1, hx + 3, hy + 1, p.outline)
        b.set(hx - 3, hy + 2, p.blush); b.set(hx + 4, hy + 2, p.blush)
        b.set(hx + 1, hy + 2, p.nose)
        b.applyOutline(p.outline)
    }

    private func drawDragged32(_ b: SpriteGridBuffer, species: PetSpecies, p: PetPaletteColors, phase: Int) {
        b.fillEllipse(cx: 15.5, cy: 17.5, rx: 4.8, ry: 6.2, color: p.main)
        b.fillEllipseIfFilled(cx: 15.5, cy: 18.0, rx: 3.0, ry: 4.4, color: p.belly)
        let k = phase % 2
        if species != .snake {
            b.fillRect(9, 14 + k, 3, 2, p.belly)
            b.fillRect(19, 15 - k, 3, 2, p.belly)
            b.fillRect(12, 22 + (1 - k), 2, 4, p.main)
            b.fillRect(17, 22 + k, 2, 4, p.main)
        }
        b.fillRect(12, 13, 7, 1, p.accessory)
        b.set(15, 14, p.charm)
        drawHead32(b, species: species, p: p, hx: 15, hy: 8, pose: "dragged", phase: phase)
        b.applyOutline(p.outline)
    }

    // MARK: - Dedicated Coiled Snake & Fluffy Rooster Chick (32x28)

    private func drawSnake32(_ b: SpriteGridBuffer, p: PetPaletteColors, pose: String, phase: Int) {
        let slide = (pose == "walk" && phase % 2 == 1) ? 1 : 0
        // Double coiled base loops
        b.fillEllipse(cx: 15.5, cy: 22.5, rx: 7.5, ry: 2.8, color: p.shadow)
        b.fillEllipse(cx: 15.5, cy: 20.5, rx: 6.2, ry: 2.5, color: p.main)
        b.fillEllipseIfFilled(cx: 15.5, cy: 21.2, rx: 4.5, ry: 1.4, color: p.belly)
        // Graceful S-neck rising to head
        b.fillEllipse(cx: 15.0 + Double(slide), cy: 16.0, rx: 3.2, ry: 3.8, color: p.main)
        b.fillEllipseIfFilled(cx: 16.0 + Double(slide), cy: 16.0, rx: 1.8, ry: 3.2, color: p.belly)
        // Head + pink sakura blossom
        drawHead32(b, species: .snake, p: p, hx: 15 + slide, hy: 10, pose: pose, phase: phase)
        // 5-petal sakura blossom on top-left of head!
        let fx = 11 + slide, fy = 5
        b.fillRect(fx - 1, fy, 3, 3, p.mark1)
        b.set(fx, fy - 1, p.mark1); b.set(fx, fy + 3, p.mark1)
        b.set(fx - 2, fy + 1, p.mark1); b.set(fx + 2, fy + 1, p.mark1)
        b.set(fx, fy + 1, p.mark2)

        b.applyOutline(p.outline)
        if pose == "working" { drawLaptop32(b, x: 11, y: 19, phase: phase) }
        else if pose == "reading" { drawBook32(b, x: 12, y: 19, phase: phase) }
    }

    private func drawRooster32(_ b: SpriteGridBuffer, p: PetPaletteColors, pose: String, phase: Int) {
        let hop = (pose == "walk" && phase % 2 == 1) ? -1 : 0
        // Round chubby chick body + head merged seamlessly
        b.fillEllipse(cx: 15.5, cy: 17.5 + Double(hop), rx: 6.8, ry: 6.2, color: p.main)
        b.fillEllipse(cx: 15.5, cy: 10.5 + Double(hop), rx: 5.8, ry: 5.0, color: p.main)
        b.fillEllipseIfFilled(cx: 14.0, cy: 8.5 + Double(hop), rx: 4.0, ry: 2.4, color: p.light)
        b.fillEllipseIfFilled(cx: 16.2, cy: 18.8 + Double(hop), rx: 4.5, ry: 4.2, color: p.belly)
        // Cute side wing + tail feathers
        b.fillEllipse(cx: 10.2, cy: 17.5 + Double(hop), rx: 2.4, ry: 3.2, color: p.shadow)
        b.fillEllipse(cx: 8.5, cy: 15.5 + Double(hop), rx: 1.8, ry: 2.2, color: p.main)
        // Bright red 3-lobed rooster crest/comb!
        b.fillEllipse(cx: 14.0, cy: 4.8 + Double(hop), rx: 1.4, ry: 1.8, color: p.mark1)
        b.fillEllipse(cx: 16.0, cy: 4.2 + Double(hop), rx: 1.6, ry: 2.2, color: p.mark1)
        b.fillEllipse(cx: 18.0, cy: 5.0 + Double(hop), rx: 1.3, ry: 1.6, color: p.mark1)
        // Glossy eyes with white catchlights + orange beak
        let ey = 9 + hop
        b.fillRect(12, ey, 2, 3, p.eye); b.set(12, ey, RGBA(255, 255, 255))
        b.fillRect(18, ey, 2, 3, p.eye); b.set(18, ey, RGBA(255, 255, 255))
        b.fillRect(10, ey + 3, 2, 1, p.blush); b.fillRect(20, ey + 3, 2, 1, p.blush)
        // Orange diamond beak
        b.fillRect(15, ey + 2, 3, 2, p.mark2); b.set(16, ey + 4, p.mark2)
        // Red bow collar
        b.fillRect(11, 14 + hop, 9, 1, p.accessory)
        b.fillRect(14, 15 + hop, 3, 2, p.accessory)
        // Two little orange bird feet
        b.fillRect(13, 23 + hop, 2, 2, p.mark2)
        b.fillRect(18, 23 - hop, 2, 2, p.mark2)

        b.applyOutline(p.outline)
        if pose == "working" { drawLaptop32(b, x: 11, y: 19, phase: phase) }
        else if pose == "reading" { drawBook32(b, x: 12, y: 19, phase: phase) }
    }

    // MARK: - Species-Specific Anatomy Helpers (32x28)

    private func drawHead32(_ b: SpriteGridBuffer, species: PetSpecies, p: PetPaletteColors, hx: Int, hy: Int, pose: String, phase: Int) {
        drawEarsAndHorns32(b, species: species, p: p, hx: hx, hy: hy)

        if species == .goat {
            // Fluffy wool puffs framing peach lamb face!
            b.fillEllipse(cx: Double(hx) + 0.5, cy: Double(hy) - 3.2, rx: 6.2, ry: 2.8, color: p.main)
            b.fillEllipse(cx: Double(hx) - 4.8, cy: Double(hy) + 0.6, rx: 2.4, ry: 2.8, color: p.main)
            b.fillEllipse(cx: Double(hx) + 5.8, cy: Double(hy) + 0.6, rx: 2.4, ry: 2.8, color: p.main)
            b.fillEllipse(cx: Double(hx) + 0.5, cy: Double(hy) + 0.8, rx: 5.2, ry: 4.2, color: p.belly)
        } else {
            b.fillEllipse(cx: Double(hx) + 0.5, cy: Double(hy), rx: 6.3, ry: 5.0, color: p.main)
            b.fillEllipse(cx: Double(hx) - 4.2, cy: Double(hy) + 1.4, rx: 2.2, ry: 2.0, color: p.main)
            b.fillEllipse(cx: Double(hx) + 5.2, cy: Double(hy) + 1.4, rx: 2.2, ry: 2.0, color: p.main)
            b.fillEllipseIfFilled(cx: Double(hx), cy: Double(hy) - 2.6, rx: 4.3, ry: 1.8, color: p.light)
        }

        // Markings on face
        switch species {
        case .mochi:
            b.fillEllipseIfFilled(cx: Double(hx) - 3.2, cy: Double(hy) - 2.8, rx: 3.0, ry: 2.5, color: p.mark1)
            b.fillEllipseIfFilled(cx: Double(hx) + 3.8, cy: Double(hy) - 3.0, rx: 2.6, ry: 2.2, color: p.mark2)
        case .ox:
            b.fillEllipseIfFilled(cx: Double(hx) - 3.4, cy: Double(hy) - 2.4, rx: 3.2, ry: 2.6, color: p.mark1)
        case .tiger:
            // Bold black '王' forehead stripes & cheek stripes!
            b.fillRect(hx - 1, hy - 4, 4, 1, p.mark1)
            b.fillRect(hx, hy - 3, 2, 3, p.mark1)
            b.fillRect(hx - 1, hy - 2, 4, 1, p.mark1)
            b.fillRect(hx - 5, hy + 1, 2, 1, p.mark1)
            b.fillRect(hx + 5, hy + 1, 2, 1, p.mark1)
        case .shiba:
            b.fillEllipseIfFilled(cx: Double(hx) + 0.5, cy: Double(hy) + 2.5, rx: 5.6, ry: 2.6, color: p.belly)
            b.fillRect(hx - 3, hy - 3, 2, 1, p.belly)
            b.fillRect(hx + 2, hy - 3, 2, 1, p.belly)
        case .monkey:
            // Heart-shaped cream monkey face + Wukong golden circlet headband!
            b.fillEllipseIfFilled(cx: Double(hx) - 1.5, cy: Double(hy) + 0.4, rx: 3.0, ry: 2.8, color: p.belly)
            b.fillEllipseIfFilled(cx: Double(hx) + 2.5, cy: Double(hy) + 0.4, rx: 3.0, ry: 2.8, color: p.belly)
            b.fillEllipseIfFilled(cx: Double(hx) + 0.5, cy: Double(hy) + 2.2, rx: 4.4, ry: 2.2, color: p.belly)
            b.fillRect(hx - 5, hy - 3, 12, 1, p.mark1)
            b.set(hx, hy - 4, p.mark1); b.set(hx + 1, hy - 4, p.mark1)
        case .horse:
            // Fluffy blonde forelock + white forehead star!
            b.fillEllipse(cx: Double(hx) + 0.5, cy: Double(hy) - 4.2, rx: 2.8, ry: 1.8, color: p.mark1)
            b.fillRect(hx, hy - 2, 2, 2, p.mark2)
        case .dragon:
            // Cute dragon whiskers
            b.drawLine(hx - 6, hy + 2, hx - 8, hy + 1, p.mark1)
            b.drawLine(hx + 7, hy + 2, hx + 9, hy + 1, p.mark1)
        case .panda:
            // Iconic tilted charcoal panda eye patches!
            b.fillEllipse(cx: Double(hx - 2), cy: Double(hy), rx: 2.2, ry: 2.2, color: p.mark1)
            b.fillEllipse(cx: Double(hx + 3), cy: Double(hy), rx: 2.2, ry: 2.2, color: p.mark1)
        case .redpanda:
            // Creamy-white cheek masks, muzzle & cute eyebrow dots!
            b.fillEllipseIfFilled(cx: Double(hx - 3), cy: Double(hy + 2), rx: 2.4, ry: 1.8, color: p.mark1)
            b.fillEllipseIfFilled(cx: Double(hx + 4), cy: Double(hy + 2), rx: 2.4, ry: 1.8, color: p.mark1)
            b.fillEllipseIfFilled(cx: Double(hx) + 0.5, cy: Double(hy) + 2.2, rx: 2.2, ry: 1.6, color: p.mark1)
            b.fillRect(hx - 3, hy - 3, 2, 1, p.mark1)
            b.fillRect(hx + 2, hy - 3, 2, 1, p.mark1)
        case .voltchu:
            // Iconic round red electric cheek pouches!
            b.fillEllipse(cx: Double(hx - 4), cy: Double(hy + 2), rx: 1.8, ry: 1.6, color: p.mark2)
            b.fillEllipse(cx: Double(hx + 5), cy: Double(hy + 2), rx: 1.8, ry: 1.6, color: p.mark2)
        case .leafdino:
            // Cute dark-teal forehead patches!
            b.fillRect(hx - 2, hy - 3, 2, 2, p.mark2)
            b.fillRect(hx + 2, hy - 2, 2, 1, p.mark2)
        default:
            break
        }

        // Eyes
        let lx = hx - 3, rxEye = hx + 2, ey = hy - 1
        if pose == "dragged" {
            let w = RGBA(255, 255, 255)
            b.fillRect(lx, ey - 1, 3, 3, w); b.set(lx + 1, ey, p.outline)
            b.fillRect(rxEye, ey - 1, 3, 3, w); b.set(rxEye + 1, ey, p.outline)
        } else if species == .panda {
            b.fillRect(lx, ey - 1, 2, 2, RGBA(18, 16, 22))
            b.set(lx, ey - 1, RGBA(255, 255, 255))
            b.fillRect(rxEye + 1, ey - 1, 2, 2, RGBA(18, 16, 22))
            b.set(rxEye + 1, ey - 1, RGBA(255, 255, 255))
        } else {
            b.fillRect(lx, ey - 1, 2, 3, p.eye)
            b.set(lx, ey - 1, RGBA(255, 255, 255))
            b.fillRect(rxEye + 1, ey - 1, 2, 3, p.eye)
            b.set(rxEye + 1, ey - 1, RGBA(255, 255, 255))
        }

        b.fillRect(lx - 1, ey + 2, 2, 1, p.blush)
        b.fillRect(rxEye + 2, ey + 2, 2, 1, p.blush)

        // Muzzle / Snout / Mouth
        if species == .ox {
            b.fillEllipse(cx: Double(hx) + 0.5, cy: Double(hy) + 2.4, rx: 3.4, ry: 1.9, color: p.nose)
            b.set(hx - 1, hy + 2, p.outline); b.set(hx + 2, hy + 2, p.outline)
        } else if species == .pig {
            b.fillEllipse(cx: Double(hx) + 0.5, cy: Double(hy) + 1.8, rx: 2.8, ry: 1.9, color: p.mark1)
            b.set(hx, hy + 2, p.mark2); b.set(hx + 1, hy + 2, p.mark2)
        } else {
            b.set(hx, hy + 1, p.nose); b.set(hx + 1, hy + 1, p.nose)
            b.set(hx - 1, hy + 2, p.outline); b.set(hx + 2, hy + 2, p.outline)
        }
    }

    private func drawEarsAndHorns32(_ b: SpriteGridBuffer, species: PetSpecies, p: PetPaletteColors, hx: Int, hy: Int) {
        switch species {
        case .rabbit:
            // Iconic tall upright bunny ears!
            b.fillEllipse(cx: Double(hx - 3), cy: Double(hy - 7), rx: 1.9, ry: 4.4, color: p.main)
            b.fillEllipse(cx: Double(hx - 3), cy: Double(hy - 7), rx: 0.9, ry: 2.8, color: p.innerEar)
            b.fillEllipse(cx: Double(hx + 4), cy: Double(hy - 7), rx: 1.9, ry: 4.4, color: p.main)
            b.fillEllipse(cx: Double(hx + 4), cy: Double(hy - 7), rx: 0.9, ry: 2.8, color: p.innerEar)
        case .rat:
            // Large round hamster/mouse ears!
            b.fillEllipse(cx: Double(hx - 5), cy: Double(hy - 4), rx: 3.2, ry: 3.2, color: p.main)
            b.fillEllipse(cx: Double(hx - 5), cy: Double(hy - 4), rx: 1.8, ry: 1.8, color: p.innerEar)
            b.fillEllipse(cx: Double(hx + 6), cy: Double(hy - 4), rx: 3.2, ry: 3.2, color: p.main)
            b.fillEllipse(cx: Double(hx + 6), cy: Double(hy - 4), rx: 1.8, ry: 1.8, color: p.innerEar)
        case .ox:
            // Curved golden horns + side cow ears
            b.drawLine(hx - 3, hy - 4, hx - 5, hy - 7, p.mark2, thick: true)
            b.drawLine(hx + 4, hy - 4, hx + 6, hy - 7, p.mark2, thick: true)
            b.fillEllipse(cx: Double(hx - 6), cy: Double(hy - 2), rx: 2.2, ry: 1.3, color: p.mark1)
            b.fillEllipse(cx: Double(hx + 7), cy: Double(hy - 2), rx: 2.2, ry: 1.3, color: p.main)
        case .dragon:
            // Branched golden dragon antlers + fin ears
            b.drawLine(hx - 3, hy - 4, hx - 4, hy - 8, p.mark1, thick: true)
            b.set(hx - 5, hy - 7, p.mark1)
            b.drawLine(hx + 4, hy - 4, hx + 5, hy - 8, p.mark1, thick: true)
            b.set(hx + 6, hy - 7, p.mark1)
            b.fillEllipse(cx: Double(hx - 6), cy: Double(hy - 2), rx: 2.0, ry: 1.2, color: p.light)
            b.fillEllipse(cx: Double(hx + 7), cy: Double(hy - 2), rx: 2.0, ry: 1.2, color: p.light)
        case .goat:
            // Curled caramel ram horns!
            b.fillEllipse(cx: Double(hx - 5), cy: Double(hy - 4), rx: 2.5, ry: 2.4, color: p.mark1)
            b.set(hx - 5, hy - 4, p.mark2)
            b.fillEllipse(cx: Double(hx + 6), cy: Double(hy - 4), rx: 2.5, ry: 2.4, color: p.mark1)
            b.set(hx + 6, hy - 4, p.mark2)
        case .monkey:
            // Round side monkey ears
            b.fillEllipse(cx: Double(hx - 6), cy: Double(hy), rx: 2.1, ry: 2.3, color: p.main)
            b.fillEllipse(cx: Double(hx - 6), cy: Double(hy), rx: 1.1, ry: 1.2, color: p.innerEar)
            b.fillEllipse(cx: Double(hx + 7), cy: Double(hy), rx: 2.1, ry: 2.3, color: p.main)
            b.fillEllipse(cx: Double(hx + 7), cy: Double(hy), rx: 1.1, ry: 1.2, color: p.innerEar)
        case .tiger:
            // Rounded tiger cub ears
            b.fillEllipse(cx: Double(hx - 4), cy: Double(hy - 4), rx: 2.2, ry: 2.2, color: p.main)
            b.set(hx - 4, hy - 4, p.innerEar)
            b.fillEllipse(cx: Double(hx + 5), cy: Double(hy - 4), rx: 2.2, ry: 2.2, color: p.main)
            b.set(hx + 5, hy - 4, p.innerEar)
        case .pig:
            // Floppy pink ears
            b.fillEllipse(cx: Double(hx - 5), cy: Double(hy - 3), rx: 2.4, ry: 1.8, color: p.shadow)
            b.fillEllipse(cx: Double(hx + 6), cy: Double(hy - 3), rx: 2.4, ry: 1.8, color: p.shadow)
        case .panda:
            // Round black panda ears!
            b.fillEllipse(cx: Double(hx - 5), cy: Double(hy - 4), rx: 2.5, ry: 2.5, color: p.mark1)
            b.fillEllipse(cx: Double(hx + 6), cy: Double(hy - 4), rx: 2.5, ry: 2.5, color: p.mark1)
        case .redpanda:
            // Fluffy white-rimmed triangular ears!
            b.fillRect(hx - 6, hy - 6, 4, 4, p.mark1); b.set(hx - 5, hy - 7, p.mark1)
            b.fillRect(hx - 5, hy - 5, 2, 3, p.main)
            b.fillRect(hx + 3, hy - 6, 4, 4, p.mark1); b.set(hx + 4, hy - 7, p.mark1)
            b.fillRect(hx + 4, hy - 5, 2, 3, p.main)
        case .voltchu:
            // Long pointed yellow ears with charcoal-black tips!
            b.drawLine(hx - 4, hy - 4, hx - 7, hy - 9, p.main, thick: true)
            b.fillRect(hx - 8, hy - 10, 2, 2, p.mark1)
            b.drawLine(hx + 4, hy - 4, hx + 7, hy - 9, p.main, thick: true)
            b.fillRect(hx + 7, hy - 10, 2, 2, p.mark1)
        case .leafdino:
            // Short cute pointed dino-cat ears
            b.fillRect(hx - 5, hy - 5, 2, 3, p.main)
            b.fillRect(hx + 4, hy - 5, 2, 3, p.main)
        case .emberdino, .aquaturtle, .snake, .rooster:
            break
        default:
            // Pointed ears (cats, shiba, horse + blonde mane)
            let lCol = species == .mochi ? p.mark1 : p.main
            let rCol = species == .mochi ? p.mark2 : p.main
            b.fillRect(hx - 5, hy - 6, 3, 4, lCol); b.set(hx - 4, hy - 7, lCol); b.set(hx - 4, hy - 5, p.innerEar)
            b.fillRect(hx + 3, hy - 6, 3, 4, rCol); b.set(hx + 4, hy - 7, rCol); b.set(hx + 4, hy - 5, p.innerEar)
            if species == .horse {
                b.fillEllipse(cx: Double(hx - 4), cy: Double(hy + 2), rx: 2.0, ry: 4.0, color: p.mark1) // flowing mane
            }
        }
    }

    private func drawBodyMarkings32(_ b: SpriteGridBuffer, species: PetSpecies, p: PetPaletteColors, cx: Double, cy: Double) {
        switch species {
        case .mochi:
            b.fillEllipseIfFilled(cx: cx - 3.6, cy: cy - 1.2, rx: 2.8, ry: 2.8, color: p.mark1)
            b.fillEllipseIfFilled(cx: cx - 4.2, cy: cy + 1.8, rx: 2.2, ry: 2.0, color: p.mark2)
        case .ox:
            b.fillEllipseIfFilled(cx: cx - 3.2, cy: cy - 0.8, rx: 3.0, ry: 2.6, color: p.mark1)
            b.fillEllipseIfFilled(cx: cx + 3.0, cy: cy + 1.4, rx: 2.0, ry: 1.8, color: p.mark1)
        case .tiger:
            b.fillRect(Int(cx) - 6, Int(cy) - 2, 3, 1, p.mark1)
            b.fillRect(Int(cx) - 6, Int(cy), 4, 1, p.mark1)
            b.fillRect(Int(cx) - 5, Int(cy) + 2, 3, 1, p.mark1)
        case .panda:
            // Charcoal black panda shoulder band!
            b.fillRect(Int(cx) - 5, Int(cy) - 4, 11, 3, p.mark1)
        case .aquaturtle:
            // Chestnut turtle shell rim visible on back!
            b.fillEllipse(cx: cx - 4.2, cy: cy - 0.5, rx: 2.6, ry: 4.4, color: p.mark1)
            b.fillRect(Int(cx) - 3, Int(cy) - 4, 1, 8, p.mark2)
        case .leafdino:
            // Plump sakura-gold flower bud perched on back!
            b.fillEllipse(cx: cx - 3.8, cy: cy - 2.8, rx: 3.2, ry: 2.8, color: p.mark1)
            b.fillRect(Int(cx) - 5, Int(cy) - 5, 2, 2, p.charm)
        default:
            break
        }
    }

    private func drawTail32(_ b: SpriteGridBuffer, species: PetSpecies, p: PetPaletteColors, phase: Int, yOffset: Int) {
        let wag = (phase % 2 == 1) ? -1 : 0
        let y0 = 21 + yOffset
        switch species {
        case .shiba:
            b.fillEllipse(cx: 7.5, cy: Double(y0 - 4 + wag), rx: 3.0, ry: 2.8, color: p.main)
            b.fillEllipse(cx: 7.5, cy: Double(y0 - 4 + wag), rx: 1.4, ry: 1.4, color: p.belly)
        case .rabbit, .goat:
            b.fillEllipse(cx: 8.0, cy: Double(y0 - 1 + wag), rx: 2.4, ry: 2.4, color: p.light)
        case .pig:
            b.drawLine(9, y0 - 1, 6, y0 - 3 + wag, p.mark1)
            b.set(6, y0 - 4 + wag, p.mark1); b.set(7, y0 - 4 + wag, p.mark1)
        case .horse:
            b.fillEllipse(cx: 7.2, cy: Double(y0 - 2 + wag), rx: 2.4, ry: 3.6, color: p.mark1)
        case .dragon:
            b.drawLine(9, y0, 5, y0 - 6 + wag, p.main, thick: true)
            b.fillEllipse(cx: 4.5, cy: Double(y0 - 7 + wag), rx: 2.0, ry: 1.6, color: p.mark2)
        case .redpanda:
            // Signature large bushy ringed tail!
            b.fillEllipse(cx: 6.8, cy: Double(y0 - 2 + wag), rx: 3.8, ry: 2.8, color: p.main)
            b.fillRect(5, y0 - 4 + wag, 2, 5, p.mark2)
            b.fillRect(7, y0 - 4 + wag, 1, 5, p.mark1)
            b.fillRect(4, y0 - 3 + wag, 1, 3, p.mark1)
        case .panda:
            b.fillEllipse(cx: 8.5, cy: Double(y0 - 1), rx: 1.6, ry: 1.6, color: p.mark1)
        case .voltchu:
            // Iconic zig-zag lightning bolt tail!
            b.drawLine(9, y0, 6, y0 - 3, p.shadow, thick: true)
            b.drawLine(6, y0 - 3, 8, y0 - 5, p.main, thick: true)
            b.fillRect(4, y0 - 9 + wag, 4, 4, p.light)
        case .emberdino:
            // Curved dino tail + glowing 2-tone flame!
            b.drawLine(9, y0, 5, y0 - 4 + wag, p.main, thick: true)
            b.fillEllipse(cx: 5.0, cy: Double(y0 - 6 + wag), rx: 2.2, ry: 2.6, color: p.mark1)
            b.fillEllipse(cx: 5.0, cy: Double(y0 - 6 + wag), rx: 1.2, ry: 1.5, color: p.mark2)
        case .aquaturtle:
            // Curled squirrel-wave water tail!
            b.fillEllipse(cx: 6.5, cy: Double(y0 - 2 + wag), rx: 2.8, ry: 2.6, color: p.main)
            b.set(6, y0 - 2 + wag, p.shadow)
        case .leafdino:
            b.fillEllipse(cx: 8.2, cy: Double(y0), rx: 1.5, ry: 1.4, color: p.shadow)
        default:
            let col = species == .mochi ? p.mark2 : p.main
            b.drawLine(9, y0, 6, y0 - 3, col, thick: true)
            b.drawLine(6, y0 - 3, 4 - wag, y0 - 7 + wag, col, thick: true)
        }
    }

    private func drawLaptop32(_ b: SpriteGridBuffer, x: Int, y: Int, phase: Int) {
        let edge = RGBA(22, 22, 34), shell = RGBA(48, 52, 68), base = RGBA(84, 88, 108)
        let glow = phase % 2 == 0 ? RGBA(168, 138, 252) : RGBA(134, 192, 255)
        b.fillRect(x, y, 10, 5, edge)
        b.fillRect(x + 1, y + 1, 8, 3, shell)
        b.fillRect(x + 4, y + 2, 2, 1, glow)
        b.fillRect(x - 1, y + 5, 12, 2, edge)
        b.fillRect(x, y + 5, 10, 1, base)
    }

    private func drawBook32(_ b: SpriteGridBuffer, x: Int, y: Int, phase: Int) {
        let cover = RGBA(124, 88, 178), page = RGBA(250, 246, 236), ink = RGBA(130, 124, 146), spine = RGBA(64, 46, 98)
        b.fillRect(x - 1, y + 1, 11, 5, cover)
        b.fillRect(x, y, 4, 5, page)
        b.fillRect(x + 5, y, 4, 5, page)
        b.fillRect(x + 4, y + 1, 1, 5, spine)
        b.fillRect(x + 1, y + 1, 2, 1, ink)
        b.fillRect(x + 6, y + 1 + (phase % 2), 2, 1, ink)
    }
}
