import AppKit
import MacPetCore

/// Controls the transparent floating desktop panel and drives the 60 FPS pet simulation loop.
@MainActor
final class PetOverlayController {
    private let panel: NSPanel
    private let petView: PetOverlayView
    private var engine: PetBehaviorEngine
    private nonisolated(unsafe) var timer: Timer?
    private var lastTickTime: TimeInterval = ProcessInfo.processInfo.systemUptime
    private nonisolated(unsafe) var screenObserver: NSObjectProtocol?

    var onOpenStudio: (() -> Void)?
    var onSelectBehaviorMode: ((PetBehaviorMode) -> Void)?
    var onToggleVisibility: (() -> Void)?
    var onSpawnToy: ((PetToyKind) -> Void)?
    var onCaughtToy: ((PetFacing) -> Void)?
    var onQuit: (() -> Void)?
    var toyInfoProvider: (() -> (location: CGPoint, kind: PetToyKind)?)?

    private var enableHaptics: Bool = true

    var currentBehaviorMode: PetBehaviorMode {
        engine.behaviorMode
    }

    var isSleeping: Bool {
        engine.state == .sleeping
    }

    init(
        initialAsset: PetCharacterAsset,
        settings: PetSettings,
        seed: UInt64 = 0x5EED_CAFE_1234,
        initialXFraction: CGFloat = 0.5
    ) {
        let screenFrame = Self.activeScreenBounds()
        let size = CGFloat(settings.petSize)

        var newEngine = PetBehaviorEngine(
            screenBounds: screenFrame,
            petSize: size,
            behaviorMode: settings.behaviorMode,
            movementSpeed: CGFloat(settings.movementSpeed),
            seed: seed
        )
        newEngine.perchOnWindows = settings.isPerchOnWindowsEnabled
        newEngine.autonomousLiving = settings.isAutonomousLivingEnabled
        let clampedFrac = min(0.85, max(0.15, initialXFraction))
        let startX = screenFrame.minX + max(0, screenFrame.width - size) * clampedFrac
        newEngine.setPosition(CGPoint(x: startX, y: screenFrame.minY))
        self.engine = newEngine
        self.enableHaptics = settings.isHapticsEnabled

        self.petView = PetOverlayView(asset: initialAsset, petSize: size)
        self.petView.showParticles = settings.showParticles

        let canvasSize = PetOverlayView.canvasSize(for: size)
        let initialRect = NSRect(
            x: engine.position.x - PetOverlayView.horizontalPadding,
            y: engine.position.y - PetOverlayView.bottomPadding,
            width: canvasSize.width,
            height: canvasSize.height
        )

        self.panel = NSPanel(
            contentRect: initialRect,
            styleMask: [.borderless, .nonactivatingPanel],
            backing: .buffered,
            defer: false
        )

        configurePanel()
        wireInteractions()
        observeScreenChanges()

        if settings.isVisible {
            show()
        }
    }

    deinit {
        timer?.invalidate()
        if let screenObserver {
            NotificationCenter.default.removeObserver(screenObserver)
        }
    }

    func updateCharacterAsset(_ asset: PetCharacterAsset) {
        petView.characterAsset = asset
    }

    func applySettings(_ settings: PetSettings) {
        let newSize = CGFloat(settings.petSize)
        if abs(engine.petSize - newSize) > 0.5 {
            engine.petSize = newSize
            petView.petSize = newSize
            let canvasSize = PetOverlayView.canvasSize(for: newSize)
            petView.frame = NSRect(origin: .zero, size: canvasSize)
            panel.setContentSize(canvasSize)
            syncPanelFrame()
        }

        engine.behaviorMode = settings.behaviorMode
        engine.movementSpeed = CGFloat(settings.movementSpeed)
        engine.perchOnWindows = settings.isPerchOnWindowsEnabled
        engine.autonomousLiving = settings.isAutonomousLivingEnabled
        enableHaptics = settings.isHapticsEnabled
        petView.showParticles = settings.showParticles

        if settings.isVisible {
            show()
        } else {
            hide()
        }
    }

    func updatePerchSurfaces(_ surfaces: [CGRect]) {
        engine.perchSurfaces = surfaces
    }

    func wakeUp() {
        engine.wakeUp()
    }

    func show() {
        panel.orderFrontRegardless()
        startSimulation()
    }

    func hide() {
        stopSimulation()
        panel.orderOut(nil)
    }

    func toggleSleep() {
        engine.toggleSleep()
    }

    // MARK: - Private Setup

    private func configurePanel() {
        panel.isOpaque = false
        panel.backgroundColor = .clear
        panel.hasShadow = false
        panel.level = .floating
        panel.collectionBehavior = [.canJoinAllSpaces, .fullScreenAuxiliary, .stationary]
        panel.isMovableByWindowBackground = false
        panel.hidesOnDeactivate = false
        panel.ignoresMouseEvents = false
        panel.contentView = petView
    }

    private func wireInteractions() {
        petView.onClicked = { [weak self] in
            guard let self else { return }
            let events = self.engine.handleClick()
            events.forEach { self.petView.spawnParticle(for: $0) }
            self.triggerHaptic()
        }

        petView.onPetted = { [weak self] in
            guard let self else { return }
            let events = self.engine.handlePetted()
            events.forEach { self.petView.spawnParticle(for: $0) }
            self.triggerHaptic()
        }

        petView.onDragBegan = { [weak self] in
            self?.engine.beginDrag()
        }

        petView.onDragMoved = { [weak self] point, dt in
            guard let self else { return }
            let cursor = NSEvent.mouseLocation
            if let targetScreen = Self.screen(containing: cursor),
               targetScreen.visibleFrame != self.engine.screenBounds {
                self.engine.screenBounds = targetScreen.visibleFrame
            }
            self.engine.updateDrag(to: point, dt: dt)
            self.syncPanelFrame()
        }

        petView.onDragEnded = { [weak self] in
            self?.engine.endDrag()
        }

        petView.contextMenuProvider = { [weak self] in
            self?.buildContextMenu() ?? NSMenu()
        }
    }

    private func observeScreenChanges() {
        screenObserver = NotificationCenter.default.addObserver(
            forName: NSApplication.didChangeScreenParametersNotification,
            object: nil,
            queue: .main
        ) { [weak self] _ in
            Task { @MainActor in
                guard let self else { return }
                let targetBounds = Self.screen(containing: self.engine.petCenter)?.visibleFrame
                    ?? Self.activeScreenBounds()
                self.engine.screenBounds = targetBounds
                self.syncPanelFrame()
            }
        }
    }

    private func startSimulation() {
        guard timer == nil else { return }
        lastTickTime = ProcessInfo.processInfo.systemUptime
        let scheduled = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.tick()
            }
        }
        RunLoop.main.add(scheduled, forMode: .common)
        timer = scheduled
    }

    private func stopSimulation() {
        timer?.invalidate()
        timer = nil
    }

    private func tick() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = now - lastTickTime
        lastTickTime = now

        guard panel.isVisible else { return }

        let cursor = NSEvent.mouseLocation
        let toyInfo = toyInfoProvider?()
        let events = engine.step(
            dt: dt,
            cursorLocation: cursor,
            toyLocation: toyInfo?.location,
            toyKind: toyInfo?.kind ?? .ball
        )
        for event in events {
            petView.spawnParticle(for: event)
            if event == .landed {
                triggerHaptic()
            } else if event == .caughtToy {
                triggerHaptic()
                onCaughtToy?(engine.facing)
            }
        }

        // Seamless multi-monitor roaming: if the pet walks/runs up to a screen edge that borders another monitor,
        // cross over onto the neighboring monitor automatically!
        maybeCrossToAdjacentScreen()

        syncPanelFrame()

        // Compute normalized gaze vector toward cursor (smoothly clamped within 420pt radius)
        let center = engine.petCenter
        let dx = cursor.x - center.x
        let dy = cursor.y - center.y
        let dist = max(1, hypot(dx, dy))
        let strength = min(1.0, dist / 360.0)
        let lookVector = CGVector(dx: (dx / dist) * strength, dy: (dy / dist) * strength)

        petView.updateAnimation(
            state: engine.state,
            facing: engine.facing,
            phase: engine.animationPhase,
            gaitPhase: engine.gaitPhase,
            speedRatio: engine.speedRatio,
            turnProgress: engine.turnProgress,
            horizontalAcceleration: engine.horizontalAcceleration,
            squashY: engine.squashY,
            lookVector: lookVector,
            dt: min(dt, 0.1)
        )
    }

    private func maybeCrossToAdjacentScreen() {
        guard NSScreen.screens.count > 1 else { return }
        guard engine.state == .walking || engine.state == .chasingCursor || engine.state == .falling else { return }

        let bounds = engine.screenBounds
        let probeY = min(max(engine.petCenter.y, bounds.minY + 40), bounds.maxY - 40)

        if engine.facing == .left && engine.position.x <= bounds.minX + 2 {
            let probe = CGPoint(x: bounds.minX - 30, y: probeY)
            if let neighbor = Self.screen(containing: probe), neighbor.visibleFrame != bounds {
                let targetFrame = neighbor.visibleFrame
                engine.screenBounds = targetFrame
                let newY = max(targetFrame.minY, min(engine.position.y, targetFrame.maxY - engine.petSize))
                engine.setPosition(CGPoint(x: targetFrame.maxX - engine.petSize - 8, y: newY))
            }
        } else if engine.facing == .right && engine.position.x >= engine.maxX - 2 {
            let probe = CGPoint(x: bounds.maxX + 30, y: probeY)
            if let neighbor = Self.screen(containing: probe), neighbor.visibleFrame != bounds {
                let targetFrame = neighbor.visibleFrame
                engine.screenBounds = targetFrame
                let newY = max(targetFrame.minY, min(engine.position.y, targetFrame.maxY - engine.petSize))
                engine.setPosition(CGPoint(x: targetFrame.minX + 8, y: newY))
            }
        }
    }

    private func syncPanelFrame() {
        let origin = NSPoint(
            x: engine.position.x - PetOverlayView.horizontalPadding,
            y: engine.position.y - PetOverlayView.bottomPadding
        )
        panel.setFrameOrigin(origin)
    }

    private func buildContextMenu() -> NSMenu {
        let menu = NSMenu(title: "MacPet")

        let studioItem = NSMenuItem(
            title: "Open Pet Studio…",
            action: #selector(handleOpenStudio),
            keyEquivalent: ""
        )
        studioItem.target = self
        menu.addItem(studioItem)

        menu.addItem(.separator())

        let ballItem = NSMenuItem(title: "Throw Ball 🎾", action: #selector(handleThrowBall), keyEquivalent: "")
        ballItem.target = self
        menu.addItem(ballItem)

        let treatItem = NSMenuItem(title: "Drop Treat 🦴", action: #selector(handleDropTreat), keyEquivalent: "")
        treatItem.target = self
        menu.addItem(treatItem)

        menu.addItem(.separator())

        for mode in PetBehaviorMode.allCases {
            let item = NSMenuItem(
                title: mode.displayName,
                action: #selector(handleBehaviorMode(_:)),
                keyEquivalent: ""
            )
            item.target = self
            item.representedObject = mode.rawValue
            item.state = (engine.behaviorMode == mode) ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let sleepTitle = engine.state == .sleeping ? "Wake Up" : "Take a Nap"
        let sleepItem = NSMenuItem(title: sleepTitle, action: #selector(handleToggleSleep), keyEquivalent: "")
        sleepItem.target = self
        menu.addItem(sleepItem)

        let hideItem = NSMenuItem(title: "Hide Pet", action: #selector(handleHide), keyEquivalent: "")
        hideItem.target = self
        menu.addItem(hideItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(title: "Quit MacPet", action: #selector(handleQuit), keyEquivalent: "q")
        quitItem.target = self
        menu.addItem(quitItem)

        return menu
    }

    @objc private func handleOpenStudio() {
        onOpenStudio?()
    }

    @objc private func handleThrowBall() {
        onSpawnToy?(.ball)
    }

    @objc private func handleDropTreat() {
        onSpawnToy?(.treat)
    }

    private func triggerHaptic() {
        guard enableHaptics else { return }
        NSHapticFeedbackManager.defaultPerformer.perform(.alignment, performanceTime: .default)
    }

    @objc private func handleBehaviorMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = PetBehaviorMode(rawValue: raw)
        else { return }
        onSelectBehaviorMode?(mode)
    }

    @objc private func handleToggleSleep() {
        toggleSleep()
    }

    @objc private func handleHide() {
        onToggleVisibility?()
    }

    @objc private func handleQuit() {
        onQuit?()
    }

    private static func screen(containing point: CGPoint) -> NSScreen? {
        NSScreen.screens.first(where: { $0.frame.contains(point) })
    }

    private static func activeScreenBounds() -> CGRect {
        if let main = NSScreen.main {
            return main.visibleFrame
        }
        if let first = NSScreen.screens.first {
            return first.visibleFrame
        }
        return CGRect(x: 0, y: 0, width: 1440, height: 900)
    }
}
