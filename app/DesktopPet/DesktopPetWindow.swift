import AppKit
import CoreGraphics

private enum ParticleKind {
    case heart, sparkle, zzz, alert, sweat
}

private struct DesktopParticle {
    var kind: ParticleKind
    var x: CGFloat
    var y: CGFloat
    var vx: CGFloat
    var vy: CGFloat
    var age: CGFloat
    var life: CGFloat
}

private final class DesktopPetCanvas: NSView {
    var spriteCGImage: CGImage?
    var companionSprites: [(image: CGImage, xOffset: CGFloat, hopScale: CGFloat)] = []
    var bubbleText: String? {
        didSet {
            if bubbleText != oldValue { commitFrame() }
        }
    }
    var hoverText: String? {
        didSet {
            if hoverText != oldValue { commitFrame() }
        }
    }
    var accentColor: NSColor = NSColor(calibratedRed: 0.65, green: 0.54, blue: 0.97, alpha: 1.0)
    var petSize: CGFloat = 88
    var isPixelated: Bool = false

    var hopOffset: CGFloat = 0
    var squashX: CGFloat = 1.0
    var squashY: CGFloat = 1.0
    var tiltRad: CGFloat = 0
    var pivotAtTop: Bool = false
    fileprivate var particles: [DesktopParticle] = []

    var onClicked: (() -> Void)?
    var onHoverChanged: ((Bool) -> Void)?
    var onDragStarted: (() -> Void)?
    var onDragEnded: ((CGPoint) -> Void)?
    var onRightClick: ((NSEvent) -> Void)?

    private var dragStartMouse: CGPoint = .zero
    private var dragStartOrigin: CGPoint = .zero
    private var didDrag: Bool = false
    private var tracking: NSTrackingArea?
    private var bitmapCtx: CGContext?
    private var bitmapPxW: Int = 0
    private var bitmapPxH: Int = 0

    override init(frame frameRect: NSRect) {
        super.init(frame: frameRect)
        wantsLayer = true
        layer?.backgroundColor = CGColor.clear
    }

    required init?(coder: NSCoder) {
        super.init(coder: coder)
        wantsLayer = true
    }

    override var isOpaque: Bool { false }

    func releaseSurface() {
        bitmapCtx = nil
        bitmapPxW = 0
        bitmapPxH = 0
        layer?.contents = nil
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let t = tracking { removeTrackingArea(t) }
        let t = NSTrackingArea(rect: bounds, options: [.mouseEnteredAndExited, .activeAlways, .inVisibleRect], owner: self, userInfo: nil)
        addTrackingArea(t)
        tracking = t
    }

    override func mouseEntered(with event: NSEvent) { onHoverChanged?(true) }
    override func mouseExited(with event: NSEvent) { onHoverChanged?(false) }

    /// Pure CPU `CGBitmapContext` -> `layer.contents` pipeline:
    /// Avoids `NSView.draw(_:)`'s `NSViewBackingLayer` Metal `IOAccelerator` initialization (~48–56 MB GPU dirty heap saved!),
    /// keeping physical memory ~21–23 MB even after switching between Antigravity and the macOS Desktop!
    func commitFrame() {
        guard bounds.width >= 2, bounds.height >= 2 else { return }
        autoreleasepool {
            let scale = min(2.0, max(1.0, window?.backingScaleFactor ?? NSScreen.main?.backingScaleFactor ?? 2.0))
            let pxW = max(2, Int(ceil(bounds.width * scale)))
            let pxH = max(2, Int(ceil(bounds.height * scale)))

            if bitmapCtx == nil || bitmapPxW != pxW || bitmapPxH != pxH {
                let cs = CGColorSpaceCreateDeviceRGB()
                let bi = CGBitmapInfo(rawValue: CGImageAlphaInfo.premultipliedLast.rawValue)
                bitmapCtx = CGContext(
                    data: nil,
                    width: pxW,
                    height: pxH,
                    bitsPerComponent: 8,
                    bytesPerRow: pxW * 4,
                    space: cs,
                    bitmapInfo: bi.rawValue
                )
                bitmapPxW = pxW
                bitmapPxH = pxH
            }
            guard let ctx = bitmapCtx else { return }
            ctx.clear(CGRect(x: 0, y: 0, width: CGFloat(pxW), height: CGFloat(pxH)))
            ctx.saveGState()
            ctx.scaleBy(x: scale, y: scale)

            let baseFootY: CGFloat = 8
            let cx = floor(bounds.width / 2.0)

            // Contact shadow
            let air = pivotAtTop ? 0.68 : min(1.0, hopOffset / 24.0)
            let sW = petSize * 0.58 * (1.0 - air * 0.28)
            let sH = max(5.0, petSize * 0.10 * (1.0 - air * 0.25))
            ctx.saveGState()
            ctx.setFillColor(NSColor(calibratedWhite: 0, alpha: max(0.05, 0.22 * (1.0 - air * 0.7))).cgColor)
            ctx.fillEllipse(in: CGRect(x: cx - sW / 2.0, y: baseFootY - 3, width: sW, height: sH))
            ctx.restoreGState()

            // Companion Pets (drawn slightly behind/beside main pet when multi-pet squad is active)
            for comp in companionSprites {
                let cw = petSize * 0.80 * squashX
                let ch = petSize * 0.80 * squashY
                let ccx = cx + comp.xOffset
                let cfy = baseFootY + hopOffset * comp.hopScale
                ctx.saveGState()
                ctx.setFillColor(NSColor(calibratedWhite: 0, alpha: 0.16).cgColor)
                ctx.fillEllipse(in: CGRect(x: ccx - cw * 0.28, y: baseFootY - 2.5, width: cw * 0.56, height: max(4.0, ch * 0.09)))
                ctx.translateBy(x: ccx, y: cfy)
                ctx.rotate(by: tiltRad * 0.8)
                ctx.translateBy(x: -cw / 2.0, y: 0)
                ctx.interpolationQuality = isPixelated ? .none : .high
                ctx.draw(comp.image, in: CGRect(x: 0, y: 0, width: cw, height: ch))
                ctx.restoreGState()
            }

            // Crisp Main Sprite
            if let cg = spriteCGImage {
                let dw = petSize * squashX
                let dh = petSize * squashY
                let fy = baseFootY + hopOffset
                ctx.saveGState()
                if pivotAtTop {
                    ctx.translateBy(x: cx, y: fy + dh * 0.88)
                    ctx.rotate(by: tiltRad)
                    ctx.translateBy(x: -dw / 2.0, y: -dh * 0.88)
                } else {
                    ctx.translateBy(x: cx, y: fy)
                    ctx.rotate(by: tiltRad)
                    ctx.translateBy(x: -dw / 2.0, y: 0)
                }
                ctx.interpolationQuality = isPixelated ? .none : .high
                ctx.draw(cg, in: CGRect(x: 0, y: 0, width: dw, height: dh))
                ctx.restoreGState()
            }

            // Particles
            if !particles.isEmpty {
                ctx.saveGState()
                ctx.interpolationQuality = .none
                for p in particles {
                    let prog = min(1.0, max(0.0, p.age / max(0.01, p.life)))
                    let alpha = prog < 0.15 ? (prog / 0.15) : (1.0 - (prog - 0.15) / 0.85)
                    drawParticle(ctx: ctx, p: p, alpha: max(0, min(1, alpha)))
                }
                ctx.restoreGState()
            }

            // Speech Bubble
            let text = (bubbleText?.isEmpty == false) ? bubbleText : hoverText
            if let text, !text.isEmpty {
                let isDark = effectiveAppearance.bestMatch(from: [.darkAqua, .aqua]) == .darkAqua
                let bg = isDark ? NSColor(calibratedRed: 0.11, green: 0.10, blue: 0.12, alpha: 0.95)
                                : NSColor(calibratedRed: 0.98, green: 0.97, blue: 0.95, alpha: 0.96)
                let fg = isDark ? NSColor(calibratedRed: 0.95, green: 0.94, blue: 0.92, alpha: 1.0)
                                : NSColor(calibratedRed: 0.13, green: 0.11, blue: 0.09, alpha: 1.0)
                let attrs: [NSAttributedString.Key: Any] = [
                    .font: NSFont.monospacedDigitSystemFont(ofSize: 11, weight: .medium),
                    .foregroundColor: fg,
                ]
                NSGraphicsContext.saveGraphicsState()
                NSGraphicsContext.current = NSGraphicsContext(cgContext: ctx, flipped: false)
                let s = NSAttributedString(string: text, attributes: attrs)
                let sz = s.size()
                let pw = min(bounds.width - 8, ceil(sz.width) + 18)
                let ph = ceil(sz.height) + 8
                let px = floor(cx - pw / 2.0)
                let py = min(bounds.height - ph - 2, baseFootY + petSize + 8)
                let rect = CGRect(x: px, y: py, width: pw, height: ph)
                let path = NSBezierPath(roundedRect: rect, xRadius: 9, yRadius: 9)
                bg.setFill(); path.fill()
                accentColor.withAlphaComponent(0.55).setStroke(); path.lineWidth = 1; path.stroke()
                s.draw(in: CGRect(x: px + 9, y: py + 3.5, width: pw - 18, height: sz.height))
                NSGraphicsContext.restoreGraphicsState()
            }

            ctx.restoreGState()
            layer?.contentsScale = scale
            layer?.contents = ctx.makeImage()
        }
    }

    private func drawParticle(ctx: CGContext, p: DesktopParticle, alpha: CGFloat) {
        let grid: [String]
        let col: NSColor
        switch p.kind {
        case .heart:
            grid = [".X.X.", "XXXXX", "XXXXX", ".XXX.", "..X.."]
            col = NSColor(calibratedRed: 0.96, green: 0.44, blue: 0.58, alpha: alpha)
        case .sparkle:
            grid = ["..X..", "..X..", "XXXXX", "..X..", "..X.."]
            col = accentColor.withAlphaComponent(alpha)
        case .zzz:
            grid = ["XXXX", "..X.", ".X..", "XXXX"]
            col = NSColor(calibratedRed: 0.56, green: 0.74, blue: 0.98, alpha: alpha)
        case .alert:
            grid = ["XX", "XX", "XX", "..", "XX"]
            col = NSColor(calibratedRed: 0.95, green: 0.34, blue: 0.34, alpha: alpha)
        case .sweat:
            grid = [".X.", "XXX", "XXX", ".X."]
            col = NSColor(calibratedRed: 0.44, green: 0.78, blue: 0.98, alpha: alpha)
        }
        ctx.setFillColor(col.cgColor)
        let px: CGFloat = 2.0
        for r in 0..<grid.count {
            let chars = Array(grid[r])
            for c in 0..<chars.count where chars[c] == "X" {
                ctx.fill(CGRect(x: floor(p.x + CGFloat(c) * px), y: floor(p.y + CGFloat(grid.count - 1 - r) * px), width: px, height: px))
            }
        }
    }

    override func mouseDown(with event: NSEvent) {
        dragStartMouse = NSEvent.mouseLocation
        dragStartOrigin = window?.frame.origin ?? .zero
        didDrag = false
    }

    override func mouseDragged(with event: NSEvent) {
        let cur = NSEvent.mouseLocation
        let dx = cur.x - dragStartMouse.x
        let dy = cur.y - dragStartMouse.y
        if !didDrag && hypot(dx, dy) > 3 {
            didDrag = true
            onDragStarted?()
        }
        if didDrag {
            window?.setFrameOrigin(CGPoint(x: dragStartOrigin.x + dx, y: dragStartOrigin.y + dy))
        }
    }

    override func mouseUp(with event: NSEvent) {
        if didDrag {
            onDragEnded?(window?.frame.origin ?? dragStartOrigin)
        } else {
            onClicked?()
        }
    }

    override func rightMouseDown(with event: NSEvent) { onRightClick?(event) }
}

/// macOS Desktop Relay Pet Window:
/// In `.relay` mode, automatically hides & enters 0fps deep sleep whenever Antigravity is
/// frontmost and connected over CDP (letting the In-Dialog Playhead Pet shine with zero ghosting!),
/// and seamlessly hops onto the desktop the instant you switch to another app!
final class DesktopPetWindow {
    private var panel: NSPanel?
    private var canvas: DesktopPetCanvas?
    private var config: PetConfig
    private var hostState = HostWindowState()
    private var cdpConnected: Bool = false
    private var metrics: ConversationMetrics?

    private var mood: PetMood = .idle
    private var preDragMood: PetMood = .idle
    private var elapsed: Double = 0
    private var tick: Int = 0
    private var facingLeft: Bool = false
    private var lastActivityAt: Date = Date()
    private var isDragging: Bool = false
    private var isHovering: Bool = false

    private var hopOffset: CGFloat = 0
    private var hopVel: CGFloat = 0
    private var squashX: CGFloat = 1.0
    private var squashY: CGFloat = 1.0
    private var particles: [DesktopParticle] = []
    private var strollDir: CGFloat = 0

    private var timer: Timer?
    private var curInterval: TimeInterval = 0
    private var bubbleWork: DispatchWorkItem?
    private var moodWork: DispatchWorkItem?
    private var arbitrationEnabled: Bool = false
    private var officialQuota: OfficialGeminiQuota? = nil
    private var activeUpdateBubbleUntil: Date = .distantPast

    var onDesktopPositionSaved: ((Double, Double, UInt32?) -> Void)?
    var onRequestContextMenu: ((NSView, NSEvent) -> Void)?
    var onUpdateBubbleClicked: (() -> Void)?

    var isCurrentlyVisible: Bool {
        panel?.isVisible == true
    }

    func showUpdateAvailableNudge(versionLabel: String, ownerPrefix: String, petNickname: String) {
        guard panel?.isVisible == true else { return }
        activeUpdateBubbleUntil = Date().addingTimeInterval(8.5)
        lastActivityAt = Date()
        hopVel = 5.6
        squashX = 1.16; squashY = 0.86
        spawn(.sparkle, count: 3)
        setTemporaryMood(
            .happy,
            bubble: "\(ownerPrefix)\(petNickname)发现新版 \(versionLabel) · 点我更新 ✦",
            seconds: 8.5,
            forceBubble: true
        )
    }

    private var petSize: CGFloat {
        config.petScale == 2 ? 68 : (config.petScale == 4 ? 112 : 88)
    }

    private var desiredPanelWidth: CGFloat {
        let visComps = min(6, config.companions.count)
        return max(330, min(680, 230 + CGFloat(visComps) * petSize * 0.66))
    }

    init(config: PetConfig) {
        self.config = config
        SpriteCoordinator.shared.ensureCapacity(forSquadCount: config.activeSquad.count)
        // True Lazy NSPanel allocation: wait for `enableArbitration()` after initial hostState
        // & CDP probe settle so `.relay` / `.inDialogOnly` NEVER allocates ~25+ MB of AppKit window buffers
        // or flashes a ghost desktop pet on launch!
    }

    func enableArbitration() {
        guard !arbitrationEnabled else { return }
        arbitrationEnabled = true
        arbitrateVisibility()
    }

    private func ensurePanelCreated() {
        guard panel == nil else { return }
        let sz = petSize
        let w = desiredPanelWidth
        let h = sz + 56

        let p = NSPanel(
            contentRect: NSRect(x: 240, y: 80, width: w, height: h),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: true
        )
        p.isOpaque = false
        p.backgroundColor = .clear
        p.hasShadow = false
        p.level = .floating
        p.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .ignoresCycle]
        p.hidesOnDeactivate = false

        let v = DesktopPetCanvas(frame: NSRect(x: 0, y: 0, width: w, height: h))
        v.petSize = sz
        v.isPixelated = config.detailTier.isPixelated
        p.contentView = v

        self.panel = p
        self.canvas = v
        wireEvents()
        syncAccent()
        placeOnDesktop()
        renderFrame()
    }

    func updateConfig(_ cfg: PetConfig) {
        self.config = cfg
        SpriteCoordinator.shared.ensureCapacity(forSquadCount: cfg.activeSquad.count)
        if let panel, let canvas {
            canvas.petSize = petSize
            canvas.isPixelated = cfg.detailTier.isPixelated
            let newW = desiredPanelWidth
            let newH = petSize + 56
            if abs(panel.frame.height - newH) > 0.5 || abs(panel.frame.width - newW) > 0.5 {
                var f = panel.frame
                let midX = f.midX
                f.size.width = newW
                f.size.height = newH
                f.origin.x = floor(midX - newW / 2.0)
                panel.setFrame(f, display: false)
                canvas.frame = NSRect(origin: .zero, size: f.size)
            }
            syncAccent()
            if panel.isVisible {
                renderFrame()
            }
        }
        arbitrateVisibility()
    }

    func updateHostState(_ st: HostWindowState) {
        self.hostState = st
        arbitrateVisibility()
    }

    func updateCDPConnected(_ connected: Bool) {
        self.cdpConnected = connected
        arbitrateVisibility()
    }

    func updateOfficialQuota(_ q: OfficialGeminiQuota?) {
        self.officialQuota = q
        syncHoverText()
    }

    func updateMetrics(_ m: ConversationMetrics?) {
        let wasStuffed = (metrics?.vitality == .stuffed)
        self.metrics = m
        syncHoverText()
        if config.vitalityLink {
            if m?.vitality == .stuffed, mood == .idle {
                mood = .sleep
                if panel?.isVisible == true {
                    renderFrame()
                    syncTimer()
                }
            } else if wasStuffed, m?.vitality != .stuffed, mood == .sleep {
                mood = .idle
                lastActivityAt = Date()
                if panel?.isVisible == true {
                    renderFrame()
                    syncTimer()
                }
            }
        }
    }

    func handleHookMood(_ newMood: PetMood, bubble: String?) {
        guard panel?.isVisible == true else { return }
        lastActivityAt = Date()
        strollDir = 0
        if newMood == .happy || newMood == .awaiting || newMood == .error {
            hopVel = 5.2
            squashX = 1.15; squashY = 0.86
            spawn(newMood == .error ? .alert : .heart, count: 2)
        }
        setTemporaryMood(newMood, bubble: bubble, seconds: newMood == .awaiting ? 20.0 : 4.2)
    }

    func previewMood(_ m: PetMood) {
        guard panel?.isVisible == true else { return }
        if m == .sleep {
            moodWork?.cancel()
            bubbleWork?.cancel()
            canvas?.bubbleText = nil
            mood = .sleep
            spawn(.zzz, count: 1)
            renderFrame()
            syncTimer()
            return
        }
        handleHookMood(m, bubble: "预览动作：\(m.rawValue)")
    }

    // MARK: - Dual-Carrier Visibility Arbitration (Zero Double-Pet Ghosting!)

    private func shouldShowOnDesktop() -> Bool {
        guard config.petVisible, !hostState.isScreenAsleep else { return false }
        switch config.carrierMode {
        case .inDialogOnly:
            return false
        case .desktopOnly:
            return true
        case .relay:
            // When Antigravity is active & CDP bridge is mounted, In-Dialog Playhead Pet owns the screen!
            if hostState.isAntigravityFrontmost && cdpConnected {
                return false
            }
            return true
        }
    }

    private func arbitrateVisibility() {
        guard arbitrationEnabled else { return }
        if shouldShowOnDesktop() {
            ensurePanelCreated()
            if let panel, !panel.isVisible {
                if mood == .sleep && !(config.vitalityLink && metrics?.vitality == .stuffed) {
                    mood = .idle
                }
                placeOnDesktop()
                renderFrame()
                panel.orderFrontRegardless()
                lastActivityAt = Date()
            }
            syncTimer()
        } else {
            if let panel, panel.isVisible {
                panel.orderOut(nil)
            }
            canvas?.releaseSurface()
            stopTimer() // 0 fps, 0% CPU, 0 bitmap surface while inside Antigravity!
        }
    }

    private static func displayID(of screen: NSScreen) -> UInt32? {
        (screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber)?.uint32Value
    }

    private func preferredDesktopScreen() -> NSScreen? {
        if let savedID = config.desktopDisplayID,
           let matched = NSScreen.screens.first(where: { Self.displayID(of: $0) == savedID }) {
            return matched
        }
        return panel?.screen ?? NSScreen.main ?? NSScreen.screens.first
    }

    private func placeOnDesktop() {
        guard let panel, let screen = preferredDesktopScreen() else { return }
        let vf = screen.visibleFrame
        let cx = vf.minX + vf.width * CGFloat(config.desktopXRatio)
        let by = vf.minY + CGFloat(config.desktopYOffset)
        panel.setFrameOrigin(CGPoint(x: floor(cx - panel.frame.width / 2.0), y: floor(by)))
    }

    private func wireEvents() {
        guard let canvas else { return }
        canvas.onHoverChanged = { [weak self] inside in
            self?.isHovering = inside
            self?.syncHoverText()
        }
        canvas.onClicked = { [weak self] in
            guard let self else { return }
            self.lastActivityAt = Date()
            if Date() < self.activeUpdateBubbleUntil {
                self.activeUpdateBubbleUntil = .distantPast
                self.setTemporaryMood(.happy, bubble: "正在打开更新向导… ✦", seconds: 2.4, forceBubble: true)
                self.onUpdateBubbleClicked?()
                return
            }
            self.hopVel = 5.0
            self.squashX = 1.15; self.squashY = 0.87
            self.spawn(.heart, count: 2)
            var pool = self.config.species.shortGreetings
            let owner = self.config.trimmedOwnerName
            let nick = self.config.nickname(for: self.config.species)
            if !owner.isEmpty {
                pool.append("\(owner)摸摸~ \(nick)超开心 ♥")
            }
            if self.config.lateNightGreeting {
                let h = Calendar.current.component(.hour, from: Date())
                if h >= 23 || h <= 4 {
                    pool.append("\(owner.isEmpty ? "" : owner + "，")夜深啦，早点休息哦 🌙")
                }
            }
            self.setTemporaryMood(.happy, bubble: pool.randomElement(), seconds: 2.4)
        }
        canvas.onDragStarted = { [weak self] in
            guard let self else { return }
            self.isDragging = true
            self.preDragMood = self.mood == .dragged ? .idle : self.mood
            self.mood = .dragged
            self.canvas?.pivotAtTop = true
            self.hopOffset = 6
            self.renderFrame()
            self.syncTimer()
        }
        canvas.onDragEnded = { [weak self] origin in
            guard let self else { return }
            self.isDragging = false
            self.canvas?.pivotAtTop = false
            self.lastActivityAt = Date()
            self.mood = self.preDragMood
            self.hopOffset = 5; self.hopVel = -1.2
            self.squashX = 1.14; self.squashY = 0.87
            self.spawn(.sparkle, count: 2)
            self.renderFrame()
            self.syncTimer()

            if let panel = self.panel {
                let centerPt = CGPoint(x: origin.x + panel.frame.width / 2.0, y: origin.y + panel.frame.height / 2.0)
                let screen = NSScreen.screens.first(where: { $0.frame.contains(centerPt) })
                    ?? panel.screen
                    ?? self.preferredDesktopScreen()
                if let screen {
                    let vf = screen.visibleFrame
                    let cx = origin.x + panel.frame.width / 2.0
                    let rx = max(0.04, min(0.96, Double((cx - vf.minX) / max(1, vf.width))))
                    let yo = max(0.0, Double(origin.y - vf.minY))
                    let did = Self.displayID(of: screen)
                    self.config.desktopXRatio = rx
                    self.config.desktopYOffset = yo
                    self.config.desktopDisplayID = did
                    self.onDesktopPositionSaved?(rx, yo, did)
                }
            }
        }
        canvas.onRightClick = { [weak self] ev in
            guard let self, let canvas = self.canvas else { return }
            self.onRequestContextMenu?(canvas, ev)
        }
    }

    private func setTemporaryMood(_ m: PetMood, bubble: String?, seconds: TimeInterval, forceBubble: Bool = false) {
        moodWork?.cancel()
        mood = m
        bubbleWork?.cancel()
        if let b = bubble, !b.isEmpty, (config.showBubbles || forceBubble) {
            canvas?.bubbleText = b
            let bw = DispatchWorkItem { [weak self] in self?.canvas?.bubbleText = nil }
            bubbleWork = bw
            DispatchQueue.main.asyncAfter(deadline: .now() + min(forceBubble ? 8.5 : 5.0, seconds), execute: bw)
        } else {
            canvas?.bubbleText = nil
        }
        renderFrame()
        syncTimer()

        let mw = DispatchWorkItem { [weak self] in
            guard let self, self.mood == m, !self.isDragging else { return }
            self.mood = (self.config.vitalityLink && self.metrics?.vitality == .stuffed) ? .sleep : .idle
            self.renderFrame()
            self.syncTimer()
        }
        moodWork = mw
        DispatchQueue.main.asyncAfter(deadline: .now() + seconds, execute: mw)
    }

    private func spawn(_ kind: ParticleKind, count: Int) {
        let cx = (panel?.frame.width ?? desiredPanelWidth) / 2.0
        let ty = 8 + petSize * 0.82
        for _ in 0..<count {
            if particles.count >= 8 { particles.removeFirst() }
            particles.append(DesktopParticle(
                kind: kind,
                x: cx + CGFloat.random(in: -20...20),
                y: ty + CGFloat.random(in: -4...6),
                vx: CGFloat.random(in: -0.5...0.5),
                vy: kind == .zzz ? 1.0 : CGFloat.random(in: 1.3...2.0),
                age: 0,
                life: kind == .zzz ? 1.8 : 1.15
            ))
        }
    }

    private func syncHoverText() {
        guard isHovering, let m = metrics else {
            canvas?.hoverText = nil
            return
        }
        if let q = officialQuota {
            if let wp = q.weeklyRemainingPct {
                canvas?.hoverText = "ctx \(m.contextPercentInt)% · 5h \(q.fiveHourRemainingPct)% · 7d \(wp)%"
            } else {
                canvas?.hoverText = "ctx \(m.contextPercentInt)% · 5h \(q.fiveHourRemainingPct)%"
            }
        } else {
            canvas?.hoverText = "ctx \(m.contextPercentInt)%"
        }
    }

    private func syncAccent() {
        guard let canvas else { return }
        switch config.accentTone {
        case .iris: canvas.accentColor = NSColor(calibratedRed: 0.65, green: 0.54, blue: 0.97, alpha: 1.0)
        case .amber: canvas.accentColor = NSColor(calibratedRed: 0.95, green: 0.72, blue: 0.29, alpha: 1.0)
        case .cobalt: canvas.accentColor = NSColor(calibratedRed: 0.40, green: 0.62, blue: 0.96, alpha: 1.0)
        case .emerald: canvas.accentColor = NSColor(calibratedRed: 0.32, green: 0.77, blue: 0.55, alpha: 1.0)
        }
    }

    private func desiredInterval() -> TimeInterval? {
        guard panel?.isVisible == true, !hostState.isScreenAsleep else { return nil }
        let lowBatt = config.lowBatterySaver && PowerMonitor.isLowPowerActive()
        let activePhysics = !particles.isEmpty || hopOffset > 0.2 || abs(hopVel) > 0.1 || abs(squashX - 1.0) > 0.01
        if activePhysics { return lowBatt ? 0.11 : 0.08 }
        if mood == .sleep { return nil } // 0 fps!
        if mood == .idle { return lowBatt ? 0.28 : 0.18 }
        return lowBatt ? 0.12 : 0.08
    }

    private func syncTimer() {
        guard let want = desiredInterval() else {
            stopTimer()
            return
        }
        if timer != nil && abs(curInterval - want) < 0.005 { return }
        stopTimer()
        curInterval = want
        let t = Timer(timeInterval: want, repeats: true) { [weak self] _ in self?.onTick(dt: want) }
        t.tolerance = want * 0.15
        RunLoop.main.add(t, forMode: .common)
        timer = t
    }

    private func stopTimer() {
        timer?.invalidate()
        timer = nil
        curInterval = 0
    }

    private func onTick(dt: TimeInterval) {
        tick &+= 1
        elapsed += dt

        if !isDragging {
            if hopOffset > 0 || abs(hopVel) > 0.05 {
                hopOffset += hopVel
                hopVel -= 0.95
                if hopOffset <= 0 {
                    hopOffset = 0
                    if abs(hopVel) > 1.8 { squashX = 1.13; squashY = 0.88 }
                    hopVel = 0
                }
            }
            squashX += (1.0 - squashX) * 0.30
            squashY += (1.0 - squashY) * 0.30
            if abs(squashX - 1.0) < 0.006 { squashX = 1.0 }
            if abs(squashY - 1.0) < 0.006 { squashY = 1.0 }
        }

        for i in particles.indices.reversed() {
            particles[i].age += CGFloat(dt)
            particles[i].x += particles[i].vx
            particles[i].y += particles[i].vy
            if particles[i].age >= particles[i].life { particles.remove(at: i) }
        }

        let lowBatt = config.lowBatterySaver && PowerMonitor.isLowPowerActive()
        let timeout: TimeInterval = lowBatt ? 6.0 : 20.0
        let idleSec = Date().timeIntervalSince(lastActivityAt)

        if mood == .idle && !isDragging && idleSec > timeout {
            if !lowBatt && config.desktopYOffset < 10 && Int.random(in: 0..<4) == 0 {
                mood = .walk
                strollDir = Bool.random() ? 1 : -1
                facingLeft = strollDir < 0
                lastActivityAt = Date().addingTimeInterval(-timeout + 4.5)
            } else {
                mood = .sleep
                spawn(.zzz, count: 1)
            }
        }

        if mood == .walk && !isDragging, let panel, let screen = panel.screen ?? preferredDesktopScreen() {
            let vf = screen.visibleFrame
            var o = panel.frame.origin
            o.x += strollDir * 2.2
            let visComps = min(6, config.companions.count)
            let stepSp: CGFloat = visComps <= 2 ? (petSize * 0.78) : (petSize * 0.64)
            let outerMult: CGFloat = visComps == 0 ? 0 : (visComps <= 2 ? 1.0 : (visComps <= 4 ? 1.88 : 2.74))
            let halfDrawnSpan = outerMult * stepSp + petSize * 0.52 + 10
            let minX = vf.minX - panel.frame.width / 2.0 + halfDrawnSpan
            let maxX = vf.maxX - panel.frame.width / 2.0 - halfDrawnSpan
            if minX <= maxX {
                if o.x < minX { o.x = minX; strollDir = 1; facingLeft = false }
                if o.x > maxX { o.x = maxX; strollDir = -1; facingLeft = true }
            }
            panel.setFrameOrigin(o)
            if Date().timeIntervalSince(lastActivityAt) > timeout {
                strollDir = 0
                mood = .sleep
                spawn(.zzz, count: 1)
            }
        }

        renderFrame()
        syncTimer()
    }

    private func renderFrame() {
        guard let canvas else { return }
        var bSX: CGFloat = 1.0, bSY: CGFloat = 1.0, tilt: CGFloat = 0, exHop: CGFloat = 0
        let slowFactor: Double = (config.vitalityLink && metrics?.vitality == .focused) ? 0.72 : 1.0

        switch mood {
        case .idle:
            let b = CGFloat(sin(elapsed * 2.3 * slowFactor))
            bSY = 1.0 + b * 0.024; bSX = 1.0 - b * 0.014
        case .walk:
            exHop = CGFloat(abs(sin(elapsed * 8.2))) * 4.2
            tilt = CGFloat(sin(elapsed * 8.2)) * 0.05
        case .awaiting:
            exHop = CGFloat(abs(sin(elapsed * 7.5))) * 5.8
            tilt = CGFloat(sin(elapsed * 7.5)) * 0.07
        case .dragged:
            tilt = CGFloat(sin(elapsed * 7.0)) * 0.12
        case .working:
            let w = CGFloat(sin(elapsed * 15.0))
            bSY = 1.0 + w * 0.02; bSX = 1.0 - w * 0.01
        default:
            break
        }

        canvas.hopOffset = hopOffset + exHop
        canvas.squashX = squashX * bSX
        canvas.squashY = squashY * bSY
        canvas.tiltRad = tilt
        canvas.particles = particles
        var compDraws: [(image: CGImage, xOffset: CGFloat, hopScale: CGFloat)] = []
        let desktopComps = Array(config.companions.prefix(6))
        let stepSpacing: CGFloat = desktopComps.count <= 2 ? (petSize * 0.78) : (petSize * 0.64)
        let sideSlots: [CGFloat] = [
            -stepSpacing, stepSpacing,
            -stepSpacing * 1.88, stepSpacing * 1.88,
            -stepSpacing * 2.74, stepSpacing * 2.74,
        ]
        for (idx, cSp) in desktopComps.enumerated() {
            let compMood: PetMood
            if mood == .working {
                compMood = (idx % 2 == 0) ? .reading : .working
            } else if mood == .sleep && config.vitalityLink && metrics?.vitality == .stuffed {
                compMood = .idle
            } else {
                compMood = mood
            }
            let compFacingLeft = (mood == .walk) ? facingLeft : (sideSlots[idx] > 0)
            if let cg = SpriteCoordinator.shared.image(
                species: cSp,
                mood: compMood,
                tier: config.detailTier,
                phase: (tick + idx * 2) / 3,
                facingLeft: compFacingLeft,
                artStyle: config.artStyle
            ) {
                compDraws.append((cg, sideSlots[idx], max(0.58, 0.85 - CGFloat(idx) * 0.05)))
            }
        }
        canvas.companionSprites = compDraws
        if !config.mainCustomPetId.isEmpty,
           let customCG = SpriteCoordinator.shared.customImage(skinId: config.mainCustomPetId, mood: mood, facingLeft: facingLeft) {
            canvas.spriteCGImage = customCG
        } else {
            canvas.spriteCGImage = SpriteCoordinator.shared.image(
                species: config.species,
                mood: mood,
                tier: config.detailTier,
                phase: tick / 3,
                facingLeft: facingLeft,
                artStyle: config.artStyle
            )
        }
        canvas.commitFrame()
    }
}
