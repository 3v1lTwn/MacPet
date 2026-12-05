import AppKit
import MacPetCore
import SwiftUI

@main
struct MacPetLauncher {
    static func main() {
        let app = NSApplication.shared
        let delegate = AppDelegate()
        app.delegate = delegate
        app.setActivationPolicy(.accessory)
        app.run()
    }
}

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private var store: PetStore!
    private var overlayControllers: [UUID: PetOverlayController] = [:]
    private let toyController = PetToyOverlayController()
    private nonisolated(unsafe) var sharedTimer: Timer?
    private var lastSharedTick: TimeInterval = ProcessInfo.processInfo.systemUptime
    private var perchRefreshAccum: Double = 0
    private var autonomousPlayAccum: Double = 0
    private var nextAutonomousPlayDelay: Double = 36.0

    private var statusItem: NSStatusItem!
    private var statusMenu: NSMenu!
    private var studioWindow: NSWindow?

    func applicationDidFinishLaunching(_ notification: Notification) {
        store = PetStore()

        store.onSettingsChanged = { [weak self] newSettings in
            self?.syncOverlaysWithStore()
            self?.overlayControllers.values.forEach { $0.applySettings(newSettings) }
        }

        store.onActiveCharacterChanged = { [weak self] _ in
            self?.syncOverlaysWithStore()
        }

        syncOverlaysWithStore()
        startSharedEnvironmentLoop()
        setupStatusItem()

        if store.profiles.count <= 1 {
            openStudioWindow()
        }
    }

    func applicationShouldHandleReopen(_ sender: NSApplication, hasVisibleWindows flag: Bool) -> Bool {
        openStudioWindow()
        return true
    }

    deinit {
        sharedTimer?.invalidate()
    }

    // MARK: - Multi-Pet Overlay Sync

    private func syncOverlaysWithStore() {
        let desiredIDs = store.settings.resolvedActivePetIDs
        let desiredSet = Set(desiredIDs)

        // Remove overlays for pets that are no longer active
        for (id, controller) in overlayControllers where !desiredSet.contains(id) {
            controller.hide()
            overlayControllers.removeValue(forKey: id)
        }

        // Create or update overlays for every active pet
        let total = max(1, desiredIDs.count)
        for (index, id) in desiredIDs.enumerated() {
            let profile = store.profiles.first(where: { $0.id == id }) ?? PetProfile.builtInDefault
            let asset = store.characterAsset(for: profile)

            if let existing = overlayControllers[id] {
                existing.updateCharacterAsset(asset)
                existing.applySettings(store.settings)
            } else {
                let frac = total == 1 ? 0.5 : (0.2 + 0.6 * CGFloat(index) / CGFloat(total - 1))
                let seed = UInt64(bitPattern: Int64(id.hashValue)) ^ 0x5EED_CAFE_1234
                let controller = PetOverlayController(
                    initialAsset: asset,
                    settings: store.settings,
                    seed: seed == 0 ? 1 : seed,
                    initialXFraction: frac
                )
                wireOverlayCallbacks(controller)
                overlayControllers[id] = controller
            }
        }
    }

    private func wireOverlayCallbacks(_ controller: PetOverlayController) {
        controller.onOpenStudio = { [weak self] in
            self?.openStudioWindow()
        }
        controller.onSelectBehaviorMode = { [weak self] mode in
            self?.store.settings.behaviorMode = mode
        }
        controller.onToggleVisibility = { [weak self] in
            self?.store.settings.isVisible.toggle()
        }
        controller.onSpawnToy = { [weak self] kind in
            self?.spawnToy(kind)
        }
        controller.toyInfoProvider = { [weak self] in
            self?.toyController.activeToyInfo
        }
        controller.onCaughtToy = { [weak self] facing in
            self?.toyController.handlePetCatch(petFacing: facing)
        }
        controller.onQuit = {
            NSApp.terminate(nil)
        }
    }

    // MARK: - Shared Toy & Window Perch Loop

    private func startSharedEnvironmentLoop() {
        lastSharedTick = ProcessInfo.processInfo.systemUptime
        let timer = Timer(timeInterval: 1.0 / 60.0, repeats: true) { [weak self] _ in
            Task { @MainActor in
                self?.sharedTick()
            }
        }
        RunLoop.main.add(timer, forMode: .common)
        sharedTimer = timer
    }

    private func sharedTick() {
        let now = ProcessInfo.processInfo.systemUptime
        let dt = min(0.1, max(0, now - lastSharedTick))
        lastSharedTick = now

        guard store.settings.isVisible else {
            toyController.dismiss()
            return
        }

        toyController.tick(dt: dt)

        // Autonomous Living Mode: occasionally toss a ball or treat so the pet plays on its own!
        if store.settings.isAutonomousLivingEnabled,
           store.settings.behaviorMode == .roam,
           toyController.activeToyInfo == nil,
           overlayControllers.values.contains(where: { !$0.isSleeping }) {
            autonomousPlayAccum += dt
            if autonomousPlayAccum >= nextAutonomousPlayDelay {
                autonomousPlayAccum = 0
                nextAutonomousPlayDelay = Double.random(in: 35.0...60.0)
                let kind: PetToyKind = (Int.random(in: 0...3) == 0) ? .treat : .ball
                spawnToy(kind)
            }
        } else {
            autonomousPlayAccum = 0
        }

        perchRefreshAccum += dt
        if perchRefreshAccum >= 0.25 {
            perchRefreshAccum = 0
            let surfaces = store.settings.isPerchOnWindowsEnabled
                ? WindowPerchDetector.visibleWindowRects()
                : []
            toyController.updatePerchSurfaces(surfaces)
            for controller in overlayControllers.values {
                controller.updatePerchSurfaces(surfaces)
            }
        }
    }

    private func spawnToy(_ kind: PetToyKind) {
        if !store.settings.isVisible {
            store.settings.isVisible = true
        }
        let bounds = NSScreen.main?.visibleFrame
            ?? NSScreen.screens.first?.visibleFrame
            ?? CGRect(x: 0, y: 0, width: 1440, height: 900)
        toyController.spawn(kind: kind, in: bounds)
        overlayControllers.values.forEach { $0.wakeUp() }
    }

    // MARK: - Status Bar Menu

    private func setupStatusItem() {
        statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)
        if let button = statusItem.button {
            button.image = NSImage(
                systemSymbolName: "pawprint.fill",
                accessibilityDescription: "MacPet"
            )
            button.toolTip = "MacPet"
        }
        statusMenu = NSMenu(title: "MacPet")
        statusMenu.delegate = self
        statusItem.menu = statusMenu
        populateStatusMenu(statusMenu)
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        populateStatusMenu(menu)
    }

    private func populateStatusMenu(_ menu: NSMenu) {
        menu.removeAllItems()

        let activeCount = overlayControllers.count
        let headerTitle = activeCount > 1
            ? "MacPet — \(activeCount) Pets Active"
            : "MacPet — \(store.selectedProfile.name)"
        let titleItem = NSMenuItem(title: headerTitle, action: nil, keyEquivalent: "")
        titleItem.isEnabled = false
        menu.addItem(titleItem)

        menu.addItem(.separator())

        let studioItem = NSMenuItem(
            title: "Open Pet Studio…",
            action: #selector(handleOpenStudio),
            keyEquivalent: ","
        )
        studioItem.target = self
        menu.addItem(studioItem)

        menu.addItem(.separator())

        let ballItem = NSMenuItem(title: "Throw Ball 🎾", action: #selector(handleThrowBall), keyEquivalent: "b")
        ballItem.target = self
        menu.addItem(ballItem)

        let treatItem = NSMenuItem(title: "Drop Treat 🦴", action: #selector(handleDropTreat), keyEquivalent: "t")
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
            item.state = (store.settings.behaviorMode == mode) ? .on : .off
            menu.addItem(item)
        }

        menu.addItem(.separator())

        let livingItem = NSMenuItem(
            title: "Living Mode (Auto-Play)",
            action: #selector(handleToggleLivingMode),
            keyEquivalent: ""
        )
        livingItem.target = self
        livingItem.state = store.settings.isAutonomousLivingEnabled ? .on : .off
        menu.addItem(livingItem)

        let perchItem = NSMenuItem(
            title: "Perch on Windows",
            action: #selector(handleTogglePerch),
            keyEquivalent: ""
        )
        perchItem.target = self
        perchItem.state = store.settings.isPerchOnWindowsEnabled ? .on : .off
        menu.addItem(perchItem)

        let anySleeping = overlayControllers.values.contains(where: { $0.isSleeping })
        let sleepTitle = anySleeping ? "Wake Up" : "Take a Nap"
        let sleepItem = NSMenuItem(
            title: sleepTitle,
            action: #selector(handleToggleSleep),
            keyEquivalent: ""
        )
        sleepItem.target = self
        menu.addItem(sleepItem)

        let visibilityTitle = store.settings.isVisible ? "Hide Pets" : "Show Pets"
        let visibilityItem = NSMenuItem(
            title: visibilityTitle,
            action: #selector(handleToggleVisibility),
            keyEquivalent: ""
        )
        visibilityItem.target = self
        menu.addItem(visibilityItem)

        menu.addItem(.separator())

        let quitItem = NSMenuItem(
            title: "Quit MacPet",
            action: #selector(handleQuit),
            keyEquivalent: "q"
        )
        quitItem.target = self
        menu.addItem(quitItem)
    }

    private func openStudioWindow() {
        if let existing = studioWindow {
            existing.makeKeyAndOrderFront(nil)
            NSApp.activate(ignoringOtherApps: true)
            return
        }

        let rootView = PetManagerView(
            store: store,
            onToggleSleep: { [weak self] in
                self?.overlayControllers.values.forEach { $0.toggleSleep() }
            },
            onSpawnToy: { [weak self] kind in
                self?.spawnToy(kind)
            }
        )
        let hostingController = NSHostingController(rootView: rootView)
        let window = NSWindow(contentViewController: hostingController)
        window.title = "MacPet Studio"
        window.setContentSize(NSSize(width: 560, height: 690))
        window.styleMask = [.titled, .closable, .miniaturizable, .resizable]
        window.isReleasedWhenClosed = false
        window.center()
        window.makeKeyAndOrderFront(nil)
        NSApp.activate(ignoringOtherApps: true)
        studioWindow = window
    }

    @objc private func handleOpenStudio() {
        openStudioWindow()
    }

    @objc private func handleThrowBall() {
        spawnToy(.ball)
    }

    @objc private func handleDropTreat() {
        spawnToy(.treat)
    }

    @objc private func handleBehaviorMode(_ sender: NSMenuItem) {
        guard let raw = sender.representedObject as? String,
              let mode = PetBehaviorMode(rawValue: raw)
        else { return }
        store.settings.behaviorMode = mode
    }

    @objc private func handleTogglePerch() {
        store.settings.isPerchOnWindowsEnabled.toggle()
    }

    @objc private func handleToggleLivingMode() {
        store.settings.isAutonomousLivingEnabled.toggle()
    }

    @objc private func handleToggleSleep() {
        overlayControllers.values.forEach { $0.toggleSleep() }
    }

    @objc private func handleToggleVisibility() {
        store.settings.isVisible.toggle()
    }

    @objc private func handleQuit() {
        NSApp.terminate(nil)
    }
}
