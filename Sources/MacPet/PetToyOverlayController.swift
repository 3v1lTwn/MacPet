import AppKit
import MacPetCore

@MainActor
private final class PetToyView: NSView {
    var kind: PetToyKind = .ball
    var rotation: CGFloat = 0
    var squashY: CGFloat = 1.0
    var heightAboveFloor: CGFloat = 0

    var onDragBegan: (() -> Void)?
    var onDragMoved: ((CGPoint, Double) -> Void)?
    var onDragEnded: (() -> Void)?

    private var isDragging = false
    private var dragOffset: NSPoint = .zero
    private var lastTimestamp: TimeInterval = 0

    override var isOpaque: Bool { false }
    override func acceptsFirstMouse(for event: NSEvent?) -> Bool { true }

    func update(rotation: CGFloat, squashY: CGFloat, heightAboveFloor: CGFloat) {
        self.rotation = rotation
        self.squashY = squashY
        self.heightAboveFloor = heightAboveFloor
        needsDisplay = true
    }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill()

        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        // Soft floor contact shadow when close to ground
        if heightAboveFloor < 60 {
            let factor = max(0, 1.0 - heightAboveFloor / 60.0)
            let shadowW = bounds.width * (0.48 * factor + 0.16)
            let shadowH: CGFloat = 6 * factor + 2
            NSColor.black.withAlphaComponent(0.24 * factor).setFill()
            NSBezierPath(ovalIn: NSRect(
                x: bounds.midX - shadowW / 2,
                y: 2,
                width: shadowW,
                height: shadowH
            )).fill()
        }

        let sy = max(0.65, min(1.25, squashY))
        let sx = max(0.75, min(1.30, 1.0 / sqrt(sy)))

        ctx.saveGState()
        ctx.translateBy(x: bounds.midX, y: bounds.midY + 3)
        ctx.scaleBy(x: sx, y: sy)
        ctx.rotate(by: rotation)
        ctx.translateBy(x: -bounds.midX, y: -(bounds.midY + 3))

        switch kind {
        case .ball:
            drawTennisBall(in: ctx, center: CGPoint(x: bounds.midX, y: bounds.midY + 3), radius: 14.5)
        case .treat:
            drawTreatBone(in: ctx, center: CGPoint(x: bounds.midX, y: bounds.midY + 3), scale: 1.0)
        }
        ctx.restoreGState()
    }

    private func drawTennisBall(in ctx: CGContext, center: CGPoint, radius: CGFloat) {
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let ballRect = CGRect(
            x: center.x - radius,
            y: center.y - radius,
            width: radius * 2,
            height: radius * 2
        )

        ctx.saveGState()
        ctx.addEllipse(in: ballRect)
        ctx.clip()

        // 3D-lit radial tennis ball felt shading
        let colors = [
            CGColor(srgbRed: 0.90, green: 1.00, blue: 0.42, alpha: 1.0),
            CGColor(srgbRed: 0.68, green: 0.90, blue: 0.16, alpha: 1.0),
            CGColor(srgbRed: 0.38, green: 0.58, blue: 0.08, alpha: 1.0)
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 0.55, 1.0]) {
            ctx.drawRadialGradient(
                grad,
                startCenter: CGPoint(x: center.x - radius * 0.32, y: center.y + radius * 0.36),
                startRadius: 1,
                endCenter: center,
                endRadius: radius * 1.08,
                options: [.drawsAfterEndLocation]
            )
        }

        // Authentic curved white tennis ball seam lines
        ctx.setStrokeColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.88))
        ctx.setLineWidth(2.1)
        ctx.addArc(center: CGPoint(x: center.x - radius * 0.92, y: center.y), radius: radius * 0.85, startAngle: -0.9, endAngle: 0.9, clockwise: false)
        ctx.strokePath()
        ctx.addArc(center: CGPoint(x: center.x + radius * 0.92, y: center.y), radius: radius * 0.85, startAngle: .pi - 0.9, endAngle: .pi + 0.9, clockwise: false)
        ctx.strokePath()

        // Soft specular highlight
        ctx.setFillColor(CGColor(srgbRed: 1, green: 1, blue: 1, alpha: 0.30))
        ctx.fillEllipse(in: CGRect(x: center.x - radius * 0.52, y: center.y + radius * 0.22, width: radius * 0.48, height: radius * 0.32))
        ctx.restoreGState()

        // Crisp subtle rim
        ctx.setStrokeColor(CGColor(srgbRed: 0.22, green: 0.36, blue: 0.04, alpha: 0.55))
        ctx.setLineWidth(1.0)
        ctx.strokeEllipse(in: ballRect)
    }

    private func drawTreatBone(in ctx: CGContext, center: CGPoint, scale: CGFloat) {
        let cs = CGColorSpace(name: CGColorSpace.sRGB)!
        let w: CGFloat = 24 * scale
        let h: CGFloat = 9 * scale
        let knobR: CGFloat = 5.4 * scale

        let path = CGMutablePath()
        let shaft = CGRect(x: center.x - w / 2, y: center.y - h / 2, width: w, height: h)
        path.addRoundedRect(in: shaft, cornerWidth: 3, cornerHeight: 3)
        let knobs: [CGPoint] = [
            CGPoint(x: center.x - w / 2, y: center.y - h * 0.42),
            CGPoint(x: center.x - w / 2, y: center.y + h * 0.42),
            CGPoint(x: center.x + w / 2, y: center.y - h * 0.42),
            CGPoint(x: center.x + w / 2, y: center.y + h * 0.42)
        ]
        for k in knobs {
            path.addEllipse(in: CGRect(x: k.x - knobR, y: k.y - knobR, width: knobR * 2, height: knobR * 2))
        }

        ctx.saveGState()
        ctx.addPath(path)
        ctx.clip()

        let colors = [
            CGColor(srgbRed: 0.96, green: 0.80, blue: 0.54, alpha: 1.0),
            CGColor(srgbRed: 0.82, green: 0.58, blue: 0.30, alpha: 1.0)
        ] as CFArray
        if let grad = CGGradient(colorsSpace: cs, colors: colors, locations: [0.0, 1.0]) {
            ctx.drawLinearGradient(
                grad,
                start: CGPoint(x: center.x, y: center.y + 10),
                end: CGPoint(x: center.x, y: center.y - 10),
                options: []
            )
        }

        // Baked biscuit texture speckles
        ctx.setFillColor(CGColor(srgbRed: 0.58, green: 0.36, blue: 0.14, alpha: 0.35))
        for dx in [-6, 0, 5] as [CGFloat] {
            ctx.fillEllipse(in: CGRect(x: center.x + dx - 1, y: center.y + (dx == 0 ? 1.5 : -1.2), width: 2.2, height: 2.2))
        }
        ctx.restoreGState()

        ctx.addPath(path)
        ctx.setStrokeColor(CGColor(srgbRed: 0.52, green: 0.32, blue: 0.12, alpha: 0.65))
        ctx.setLineWidth(1.0)
        ctx.strokePath()
    }

    override func mouseDown(with event: NSEvent) {
        isDragging = true
        dragOffset = event.locationInWindow
        lastTimestamp = event.timestamp
        onDragBegan?()
    }

    override func mouseDragged(with event: NSEvent) {
        guard isDragging else { return }
        let screenPoint = NSEvent.mouseLocation
        let dt = max(0.001, event.timestamp - lastTimestamp)
        lastTimestamp = event.timestamp
        let origin = CGPoint(
            x: screenPoint.x - dragOffset.x,
            y: screenPoint.y - dragOffset.y
        )
        onDragMoved?(origin, dt)
    }

    override func mouseUp(with event: NSEvent) {
        guard isDragging else { return }
        isDragging = false
        onDragEnded?()
    }
}

/// Manages an active interactive desktop toy (throwable bouncing ball or pet treat) in a floating transparent panel.
@MainActor
final class PetToyOverlayController {
    private var panel: NSPanel?
    private var toyView: PetToyView?
    private var engine: PetToyEngine?

    var activeToyInfo: (location: CGPoint, kind: PetToyKind)? {
        guard let engine, engine.isActive else { return nil }
        return (engine.center, engine.kind)
    }

    func updatePerchSurfaces(_ surfaces: [CGRect]) {
        engine?.perchSurfaces = surfaces
    }

    func spawn(kind: PetToyKind, in screenBounds: CGRect) {
        dismiss()

        let size: CGFloat = 44
        let startX = screenBounds.minX + screenBounds.width * CGFloat.random(in: 0.22...0.78)
        let startY = screenBounds.minY + min(screenBounds.height * 0.62, 420)
        let initialVx: CGFloat = (kind == .ball) ? CGFloat.random(in: -320...320) : CGFloat.random(in: -40...40)
        let initialVy: CGFloat = (kind == .ball) ? 220 : 40

        let eng = PetToyEngine(
            kind: kind,
            position: CGPoint(x: startX, y: startY),
            velocity: CGVector(dx: initialVx, dy: initialVy),
            screenBounds: screenBounds,
            size: size
        )
        self.engine = eng

        let view = PetToyView(frame: NSRect(x: 0, y: 0, width: size, height: size))
        view.kind = kind
        view.onDragBegan = { [weak self] in
            self?.engine?.beginDrag()
        }
        view.onDragMoved = { [weak self] origin, dt in
            guard let self else { return }
            self.engine?.updateDrag(to: origin, dt: dt)
            if let pos = self.engine?.position {
                self.panel?.setFrameOrigin(pos)
            }
        }
        view.onDragEnded = { [weak self] in
            self?.engine?.endDrag()
        }
        self.toyView = view

        let pnl = NSPanel(
            contentRect: NSRect(x: eng.position.x, y: eng.position.y, width: size, height: size),
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )
        pnl.isOpaque = false
        pnl.backgroundColor = .clear
        pnl.hasShadow = false
        pnl.level = .floating
        pnl.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        // Balls are interactive so users can grab & fling them with their mouse!
        pnl.ignoresMouseEvents = (kind != .ball)
        pnl.hidesOnDeactivate = false
        pnl.contentView = view
        pnl.orderFrontRegardless()
        self.panel = pnl
    }

    func tick(dt: Double) {
        guard var eng = engine else { return }
        _ = eng.step(dt: dt)
        self.engine = eng

        if !eng.isActive {
            dismiss()
            return
        }

        panel?.setFrameOrigin(eng.position)
        toyView?.update(
            rotation: eng.rotation,
            squashY: eng.squashY,
            heightAboveFloor: eng.heightAboveFloor
        )
    }

    func handlePetCatch(petFacing: PetFacing) {
        guard var eng = engine, eng.canBeCaughtByPet else { return }
        eng.handlePetCatch(petFacing: petFacing)
        self.engine = eng
        if !eng.isActive {
            dismiss()
        }
    }

    func dismiss() {
        panel?.orderOut(nil)
        panel = nil
        toyView = nil
        engine = nil
    }
}
