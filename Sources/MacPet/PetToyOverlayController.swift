import AppKit
import MacPetCore

@MainActor
private final class PetToyView: NSView {
    var symbol: String = "🎾"
    var rotation: CGFloat = 0 {
        didSet { needsDisplay = true }
    }

    override var isOpaque: Bool { false }

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill()

        guard let ctx = NSGraphicsContext.current?.cgContext else { return }
        ctx.saveGState()
        ctx.translateBy(x: bounds.midX, y: bounds.midY)
        ctx.rotate(by: rotation)
        ctx.translateBy(x: -bounds.midX, y: -bounds.midY)

        let attrs: [NSAttributedString.Key: Any] = [
            .font: NSFont.systemFont(ofSize: 28)
        ]
        let str = NSAttributedString(string: symbol, attributes: attrs)
        let sz = str.size()
        str.draw(at: NSPoint(x: bounds.midX - sz.width / 2, y: bounds.midY - sz.height / 2))
        ctx.restoreGState()
    }
}

/// Manages an active interactive desktop toy (ball or treat) in its own floating transparent panel.
@MainActor
final class PetToyOverlayController {
    private var panel: NSPanel?
    private var toyView: PetToyView?
    private var engine: PetToyEngine?

    var activeToyInfo: (location: CGPoint, kind: PetToyKind)? {
        guard let engine, engine.isActive else { return nil }
        return (engine.center, engine.kind)
    }

    func spawn(kind: PetToyKind, in screenBounds: CGRect) {
        dismiss()

        let size: CGFloat = 40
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
        view.symbol = kind.symbol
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
        pnl.ignoresMouseEvents = true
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
        toyView?.rotation = eng.rotation
    }

    func handlePetCatch(petFacing: PetFacing) {
        guard var eng = engine, eng.isActive else { return }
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
