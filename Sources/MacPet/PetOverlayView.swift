import AppKit
import MacPetCore

/// Renders the desktop pet, contact shadow, animations, and floating particles,
/// while handling direct mouse interactions (click, drag/toss, hover-petting, right-click menu).
@MainActor
final class PetOverlayView: NSView {
    struct Particle {
        let symbol: String
        var position: CGPoint
        var velocity: CGVector
        var age: Double
        let lifetime: Double
        let fontSize: CGFloat
    }

    var characterAsset: PetCharacterAsset {
        didSet { needsDisplay = true }
    }

    var petSize: CGFloat = 128
    var petState: PetState = .idle
    var facing: PetFacing = .right
    var animationPhase: Double = 0
    var gaitPhase: Double = 0
    var speedRatio: CGFloat = 0
    var turnProgress: CGFloat = 1.0
    var horizontalAcceleration: CGFloat = 0
    var squashY: CGFloat = 1.0
    var lookVector: CGVector = .zero
    var showParticles: Bool = true

    var onClicked: (() -> Void)?
    var onPetted: (() -> Void)?
    var onDragBegan: (() -> Void)?
    var onDragMoved: ((CGPoint, Double) -> Void)?
    var onDragEnded: (() -> Void)?
    var contextMenuProvider: (() -> NSMenu)?

    private var particles: [Particle] = []
    private var pettingDetector = PettingDetector()
    private var trackingArea: NSTrackingArea?

    private var isPointerDown = false
    private var isDragging = false
    private var dragMouseOffsetInWindow: NSPoint = .zero
    private var mouseDownScreenPoint: NSPoint = .zero
    private var lastDragTimestamp: TimeInterval = 0

    static let horizontalPadding: CGFloat = 16
    static let topParticlePadding: CGFloat = 46
    static let bottomPadding: CGFloat = 8

    init(asset: PetCharacterAsset, petSize: CGFloat) {
        self.characterAsset = asset
        self.petSize = petSize
        let size = Self.canvasSize(for: petSize)
        super.init(frame: NSRect(origin: .zero, size: size))
        wantsLayer = true
        layer?.backgroundColor = NSColor.clear.cgColor
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    static func canvasSize(for petSize: CGFloat) -> NSSize {
        NSSize(
            width: petSize + horizontalPadding * 2,
            height: petSize + topParticlePadding + bottomPadding
        )
    }

    override var isOpaque: Bool { false }

    override func acceptsFirstMouse(for event: NSEvent?) -> Bool {
        true
    }

    /// The visible bounding box of the pet inside this view's canvas (excluding particle & margin padding).
    var petInteractionRect: NSRect {
        let activeImage = characterAsset.activeImage(
            for: petState,
            phase: animationPhase,
            gaitPhase: gaitPhase,
            speedRatio: speedRatio
        )
        return PetCharacterRenderer.uniformBottomAlignedRect(
            imageSize: activeImage.size,
            referenceSize: characterAsset.referenceCanvasSize,
            in: petBoxRect
        )
    }

    private var petBoxRect: NSRect {
        NSRect(
            x: Self.horizontalPadding,
            y: Self.bottomPadding,
            width: petSize,
            height: petSize
        )
    }

    override func hitTest(_ point: NSPoint) -> NSView? {
        if isPointerDown || isDragging {
            return self
        }
        let localPoint = convert(point, from: superview)
        guard petInteractionRect.insetBy(dx: -4, dy: -4).contains(localPoint) else {
            return nil
        }
        return super.hitTest(point)
    }

    override func updateTrackingAreas() {
        super.updateTrackingAreas()
        if let trackingArea {
            removeTrackingArea(trackingArea)
        }
        let area = NSTrackingArea(
            rect: bounds,
            options: [.mouseMoved, .mouseEnteredAndExited, .activeAlways, .inVisibleRect],
            owner: self,
            userInfo: nil
        )
        addTrackingArea(area)
        trackingArea = area
    }

    func updateAnimation(
        state: PetState,
        facing: PetFacing,
        phase: Double,
        gaitPhase: Double,
        speedRatio: CGFloat,
        turnProgress: CGFloat,
        horizontalAcceleration: CGFloat,
        squashY: CGFloat,
        lookVector: CGVector,
        dt: Double
    ) {
        self.petState = state
        self.facing = facing
        self.animationPhase = phase
        self.gaitPhase = gaitPhase
        self.speedRatio = speedRatio
        self.turnProgress = turnProgress
        self.horizontalAcceleration = horizontalAcceleration
        self.squashY = squashY
        self.lookVector = lookVector

        if !particles.isEmpty {
            let fdt = CGFloat(dt)
            particles = particles.compactMap { particle in
                var p = particle
                p.age += dt
                guard p.age < p.lifetime else { return nil }
                p.position.x += p.velocity.dx * fdt
                p.position.y += p.velocity.dy * fdt
                return p
            }
        }

        needsDisplay = true
    }

    func spawnParticle(for event: PetInteractionEvent) {
        guard showParticles else { return }
        let baseX = bounds.midX + CGFloat.random(in: -18...18)
        let baseY = Self.bottomPadding + petSize * 0.85

        switch event {
        case .heart:
            let symbols = ["❤️", "💖", "✨"]
            particles.append(
                Particle(
                    symbol: symbols.randomElement() ?? "❤️",
                    position: CGPoint(x: baseX, y: baseY),
                    velocity: CGVector(dx: CGFloat.random(in: -16...16), dy: 42),
                    age: 0,
                    lifetime: 1.15,
                    fontSize: 18
                )
            )
        case .sleepZ:
            particles.append(
                Particle(
                    symbol: "💤",
                    position: CGPoint(x: baseX + 10, y: baseY - 6),
                    velocity: CGVector(dx: 10, dy: 24),
                    age: 0,
                    lifetime: 1.8,
                    fontSize: 16
                )
            )
        case .ateTreat:
            particles.append(
                Particle(
                    symbol: "😋",
                    position: CGPoint(x: baseX, y: baseY),
                    velocity: CGVector(dx: CGFloat.random(in: -16...16), dy: 44),
                    age: 0,
                    lifetime: 1.2,
                    fontSize: 19
                )
            )
        case .caughtToy:
            particles.append(
                Particle(
                    symbol: "✨",
                    position: CGPoint(x: baseX, y: baseY),
                    velocity: CGVector(dx: CGFloat.random(in: -22...22), dy: 52),
                    age: 0,
                    lifetime: 1.0,
                    fontSize: 20
                )
            )
        case .landed, .clicked:
            break
        }
    }

    // MARK: - Drawing

    override func draw(_ dirtyRect: NSRect) {
        NSColor.clear.setFill()
        dirtyRect.fill()

        guard let ctx = NSGraphicsContext.current?.cgContext else { return }

        PetCharacterRenderer.draw(
            in: ctx,
            input: PetCharacterRenderer.RenderInput(
                asset: characterAsset,
                state: petState,
                facing: facing,
                phase: animationPhase,
                gaitPhase: gaitPhase,
                speedRatio: speedRatio,
                turnProgress: turnProgress,
                horizontalAcceleration: horizontalAcceleration,
                squashY: squashY,
                lookVector: lookVector,
                petBox: petBoxRect,
                bounds: bounds,
                bottomPadding: Self.bottomPadding,
                petSize: petSize
            )
        )

        // Draw floating particles
        for particle in particles {
            let progress = particle.age / particle.lifetime
            let alpha = max(0.0, 1.0 - progress)
            let attributes: [NSAttributedString.Key: Any] = [
                .font: NSFont.systemFont(ofSize: particle.fontSize),
                .foregroundColor: NSColor.labelColor.withAlphaComponent(alpha)
            ]
            let attributed = NSAttributedString(string: particle.symbol, attributes: attributes)
            let textSize = attributed.size()
            let drawPoint = NSPoint(
                x: particle.position.x - textSize.width / 2,
                y: particle.position.y - textSize.height / 2
            )
            attributed.draw(at: drawPoint)
        }
    }

    // MARK: - Mouse Interactions

    override func mouseMoved(with event: NSEvent) {
        let localPoint = convert(event.locationInWindow, from: nil)
        guard petInteractionRect.contains(localPoint) else {
            pettingDetector.reset()
            return
        }
        if pettingDetector.recordHover(at: localPoint, timestamp: event.timestamp) {
            onPetted?()
        }
    }

    override func mouseExited(with event: NSEvent) {
        pettingDetector.reset()
    }

    override func mouseDown(with event: NSEvent) {
        guard window != nil else { return }
        isPointerDown = true
        isDragging = false
        dragMouseOffsetInWindow = event.locationInWindow
        mouseDownScreenPoint = NSEvent.mouseLocation
        lastDragTimestamp = event.timestamp
    }

    override func mouseDragged(with event: NSEvent) {
        guard isPointerDown else { return }
        let currentScreen = NSEvent.mouseLocation

        if !isDragging {
            let moved = hypot(
                currentScreen.x - mouseDownScreenPoint.x,
                currentScreen.y - mouseDownScreenPoint.y
            )
            if moved >= 4 {
                isDragging = true
                onDragBegan?()
            } else {
                return
            }
        }

        let dt = max(0.001, event.timestamp - lastDragTimestamp)
        lastDragTimestamp = event.timestamp

        let desiredOrigin = CGPoint(
            x: currentScreen.x - dragMouseOffsetInWindow.x + Self.horizontalPadding,
            y: currentScreen.y - dragMouseOffsetInWindow.y + Self.bottomPadding
        )
        onDragMoved?(desiredOrigin, dt)
    }

    override func mouseUp(with event: NSEvent) {
        guard isPointerDown else { return }
        isPointerDown = false
        if isDragging {
            isDragging = false
            onDragEnded?()
        } else {
            onClicked?()
        }
    }

    override func rightMouseDown(with event: NSEvent) {
        guard let menu = contextMenuProvider?() else {
            super.rightMouseDown(with: event)
            return
        }
        NSMenu.popUpContextMenu(menu, with: event, for: self)
    }
}
