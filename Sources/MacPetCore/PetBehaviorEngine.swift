import CoreGraphics
import Foundation

public enum PetState: String, Equatable, Sendable {
    case idle
    case walking
    case chasingCursor
    case dragged
    case falling
    case happy
    case eating
    case sleeping
}

public enum PetFacing: String, Codable, Equatable, Sendable {
    case left
    case right
}

public enum PetInteractionEvent: Equatable, Sendable {
    case heart
    case sleepZ
    case landed
    case clicked
    case caughtToy
    case ateTreat
}

/// Deterministic, UI-independent state machine and 2D physics engine for the desktop pet.
/// Coordinates follow macOS AppKit screen space (bottom-left origin, `screenBounds.minY` is the floor).
public struct PetBehaviorEngine: Sendable {
    public private(set) var position: CGPoint
    public private(set) var velocity: CGVector = .zero
    public private(set) var state: PetState = .idle
    public private(set) var facing: PetFacing = .right
    public private(set) var animationPhase: Double = 0
    /// Vertical stretch factor: 1.0 = neutral, < 1.0 = squashed, > 1.0 = stretched.
    public private(set) var squashY: CGFloat = 1.0

    public var petSize: CGFloat {
        didSet {
            petSize = max(32, petSize.isFinite ? petSize : 128)
            clampToScreen()
        }
    }

    public var screenBounds: CGRect {
        didSet {
            clampToScreen()
        }
    }

    public var behaviorMode: PetBehaviorMode
    public var movementSpeed: CGFloat
    /// Visible window rectangles in AppKit screen space whose top edges (`maxY`) can act as perch surfaces.
    public var perchSurfaces: [CGRect] = []
    public var perchOnWindows: Bool = true

    private var stateTimer: Double = 0
    private var stateDuration: Double = 2.5
    private var sleepParticleTimer: Double = 0
    private var dragIdleTime: Double = 0
    private var walkTargetX: CGFloat?
    private var idleStreak: Int = 0
    private var rngState: UInt64

    public static let gravity: CGFloat = 1500
    public static let cursorStopDistance: CGFloat = 65
    public static let maxTossSpeed: CGFloat = 900

    public init(
        screenBounds: CGRect,
        petSize: CGFloat = 128,
        behaviorMode: PetBehaviorMode = .roam,
        movementSpeed: CGFloat = 110,
        seed: UInt64 = 0x5EED_CAFE_1234
    ) {
        let safeSize = max(32, petSize.isFinite ? petSize : 128)
        self.screenBounds = screenBounds
        self.petSize = safeSize
        self.behaviorMode = behaviorMode
        self.movementSpeed = max(20, movementSpeed.isFinite ? movementSpeed : 110)
        self.rngState = seed == 0 ? 1 : seed

        let startX = screenBounds.midX - safeSize / 2
        let startY = screenBounds.minY
        self.position = CGPoint(x: startX, y: startY)
        clampToScreen()
    }

    /// Floor Y coordinate in AppKit screen space.
    public var floorY: CGFloat {
        screenBounds.minY
    }

    /// Maximum allowed X coordinate so the pet stays inside `screenBounds`.
    public var maxX: CGFloat {
        max(screenBounds.minX, screenBounds.maxX - petSize)
    }

    /// Maximum allowed Y coordinate so the pet stays inside `screenBounds`.
    public var maxY: CGFloat {
        max(screenBounds.minY, screenBounds.maxY - petSize)
    }

    public var petCenter: CGPoint {
        CGPoint(x: position.x + petSize / 2, y: position.y + petSize / 2)
    }

    /// Advances simulation by `dt` seconds.
    @discardableResult
    public mutating func step(
        dt rawDt: Double,
        cursorLocation: CGPoint? = nil,
        toyLocation: CGPoint? = nil,
        toyKind: PetToyKind = .ball
    ) -> [PetInteractionEvent] {
        guard rawDt.isFinite, rawDt > 0 else { return [] }
        // Cap dt so sleep/wake or frame drops never cause teleportation
        let dt = min(rawDt, 0.1)
        var events: [PetInteractionEvent] = []

        animationPhase += dt
        // Smoothly recover squash/stretch toward 1.0
        squashY += (1.0 - squashY) * min(1.0, CGFloat(dt) * 10.0)

        switch state {
        case .dragged:
            // Position is driven directly by `updateDrag`, but decay stale toss velocity if held stationary.
            squashY = 1.08
            dragIdleTime += dt
            if dragIdleTime > 0.06 {
                let decay = max(0, 1.0 - CGFloat(dt) * 18.0)
                velocity.dx *= decay
                velocity.dy *= decay
                if hypot(velocity.dx, velocity.dy) < 5 {
                    velocity = .zero
                }
            }
            return events

        case .falling:
            stepFalling(dt: dt, events: &events)

        case .sleeping:
            velocity = .zero
            if let perch = activePerchSurface() {
                position.y = perch.maxY
            } else if position.y > floorY + 1 {
                state = .falling
                stepFalling(dt: dt, events: &events)
            } else {
                position.y = floorY
            }
            sleepParticleTimer += dt
            if sleepParticleTimer >= 1.8 {
                sleepParticleTimer = 0
                events.append(.sleepZ)
            }

        case .happy:
            stepHappy(dt: dt)

        case .eating:
            stateTimer += dt
            velocity = .zero
            if stateTimer >= stateDuration {
                state = .idle
                stateTimer = 0
                stateDuration = 2.0
            }

        case .idle, .walking, .chasingCursor:
            let support = activePerchSurface()
            let supportY = support?.maxY ?? floorY
            if position.y > supportY + 2 {
                state = .falling
                stepFalling(dt: dt, events: &events)
            } else {
                position.y = supportY
                if let toy = toyLocation {
                    stepChasingToy(dt: dt, toyLocation: toy, toyKind: toyKind, support: support, events: &events)
                } else {
                    stepGrounded(dt: dt, cursorLocation: cursorLocation, support: support)
                }
            }
        }

        clampToScreen()
        return events
    }

    @discardableResult
    public mutating func handleClick() -> [PetInteractionEvent] {
        if state == .sleeping {
            wakeUp()
        }
        state = .happy
        stateTimer = 0
        stateDuration = 1.4
        velocity = CGVector(dx: 0, dy: 260)
        squashY = 1.22
        return [.clicked, .heart]
    }

    @discardableResult
    public mutating func handlePetted() -> [PetInteractionEvent] {
        if state == .sleeping {
            wakeUp()
        }
        state = .happy
        stateTimer = 0
        stateDuration = 1.6
        velocity.dx = 0
        squashY = 0.86
        return [.heart]
    }

    public mutating func beginDrag() {
        state = .dragged
        velocity = .zero
        dragIdleTime = 0
        walkTargetX = nil
        squashY = 1.08
    }

    public mutating func updateDrag(to newPosition: CGPoint, dt: Double) {
        guard state == .dragged else { return }
        dragIdleTime = 0
        if dt.isFinite, dt > 0.001 {
            let clampedDt = CGFloat(min(dt, 0.1))
            let vx = (newPosition.x - position.x) / clampedDt
            let vy = (newPosition.y - position.y) / clampedDt
            let clampedVx = max(-Self.maxTossSpeed, min(Self.maxTossSpeed, vx))
            let clampedVy = max(-Self.maxTossSpeed, min(Self.maxTossSpeed, vy))
            // Exponential smoothing for natural toss feel
            velocity = CGVector(
                dx: velocity.dx * 0.4 + clampedVx * 0.6,
                dy: velocity.dy * 0.4 + clampedVy * 0.6
            )
            if abs(clampedVx) > 25 {
                facing = clampedVx >= 0 ? .right : .left
            }
        }
        position = newPosition
        clampToScreen()
    }

    public mutating func endDrag() {
        guard state == .dragged else { return }
        if position.y > floorY + 1 || velocity.dy > 20 {
            state = .falling
        } else {
            position.y = floorY
            velocity = .zero
            state = .idle
            stateTimer = 0
            stateDuration = 1.8
            squashY = 0.82
        }
    }

    public mutating func toggleSleep() {
        if state == .sleeping {
            wakeUp()
        } else {
            state = .sleeping
            velocity = .zero
            walkTargetX = nil
            position.y = floorY
            sleepParticleTimer = 1.5
            squashY = 0.9
        }
    }

    public mutating func wakeUp() {
        guard state == .sleeping else { return }
        state = .idle
        stateTimer = 0
        stateDuration = 1.8
        idleStreak = 0
        squashY = 1.12
    }

    public mutating func setPosition(_ point: CGPoint) {
        position = point
        clampToScreen()
    }

    public mutating func clampToScreen() {
        guard screenBounds.width > 0, screenBounds.height > 0 else { return }
        if !position.x.isFinite { position.x = screenBounds.minX }
        if !position.y.isFinite { position.y = screenBounds.minY }
        position.x = min(max(position.x, screenBounds.minX), maxX)
        position.y = min(max(position.y, screenBounds.minY), maxY)
    }

    // MARK: - Private Simulation Steps

    private mutating func stepFalling(dt: Double, events: inout [PetInteractionEvent]) {
        let fdt = CGFloat(dt)
        let prevY = position.y
        velocity.dy -= Self.gravity * fdt
        position.x += velocity.dx * fdt
        position.y += velocity.dy * fdt

        // Bounce softly off horizontal screen edges
        if position.x <= screenBounds.minX {
            position.x = screenBounds.minX
            velocity.dx = abs(velocity.dx) * 0.45
            facing = .right
        } else if position.x >= maxX {
            position.x = maxX
            velocity.dx = -abs(velocity.dx) * 0.45
            facing = .left
        }

        // Ceiling clamp
        if position.y >= maxY {
            position.y = maxY
            if velocity.dy > 0 {
                velocity.dy = -velocity.dy * 0.25
            }
        }

        // Window perch landing (only when descending across a window's top edge)
        if perchOnWindows && velocity.dy <= 0 {
            let centerX = petCenter.x
            var landedY: CGFloat?
            for surface in perchSurfaces {
                let topY = surface.maxY
                guard topY > floorY + 8, topY <= maxY else { continue }
                guard centerX >= surface.minX + 12 && centerX <= surface.maxX - 12 else { continue }
                if prevY >= topY - 4 && position.y <= topY {
                    if let existing = landedY {
                        landedY = max(existing, topY)
                    } else {
                        landedY = topY
                    }
                }
            }
            if let perchY = landedY {
                position.y = perchY
                velocity = .zero
                state = .idle
                stateTimer = 0
                stateDuration = 1.8
                squashY = 0.76
                events.append(.landed)
                return
            }
        }

        // Floor landing
        if position.y <= floorY {
            position.y = floorY
            velocity = .zero
            state = .idle
            stateTimer = 0
            stateDuration = 1.5
            squashY = 0.74
            events.append(.landed)
        }
    }

    private mutating func stepHappy(dt: Double) {
        let fdt = CGFloat(dt)
        stateTimer += dt
        let supportY = activePerchSurface()?.maxY ?? floorY

        // Handle playful hop arc if airborne
        if position.y > supportY || velocity.dy > 0 {
            velocity.dy -= Self.gravity * fdt
            position.y += velocity.dy * fdt
            if position.y <= supportY {
                position.y = supportY
                velocity.dy = 0
                squashY = 0.84
            }
        }

        if stateTimer >= stateDuration && position.y <= supportY + 0.5 {
            state = .idle
            stateTimer = 0
            stateDuration = 2.0
        }
    }

    private mutating func stepChasingToy(
        dt: Double,
        toyLocation: CGPoint,
        toyKind: PetToyKind,
        support: CGRect?,
        events: inout [PetInteractionEvent]
    ) {
        let dx = toyLocation.x - petCenter.x
        let dy = toyLocation.y - petCenter.y
        facing = dx >= 0 ? .right : .left

        if abs(dx) <= petSize * 0.42 && abs(dy) <= petSize * 0.75 {
            stateTimer = 0
            if toyKind == .treat {
                state = .eating
                stateDuration = 1.8
                velocity = .zero
                squashY = 0.90
                events.append(.ateTreat)
                events.append(.caughtToy)
                events.append(.heart)
            } else {
                state = .happy
                stateDuration = 1.2
                velocity = CGVector(dx: 0, dy: 210)
                squashY = 1.2
                events.append(.caughtToy)
                events.append(.heart)
            }
            return
        }

        let minBoundX = support.map { max(screenBounds.minX, $0.minX) } ?? screenBounds.minX
        let maxBoundX = support.map { min(maxX, $0.maxX - petSize) } ?? maxX
        let blockedLeft = dx < 0 && position.x <= minBoundX + 0.5
        let blockedRight = dx > 0 && position.x >= maxBoundX - 0.5

        if !blockedLeft && !blockedRight {
            state = .chasingCursor
            let dir: CGFloat = dx >= 0 ? 1 : -1
            let speed = movementSpeed * 1.45
            velocity = CGVector(dx: dir * speed, dy: 0)
            position.x += velocity.dx * CGFloat(dt)
        } else if support != nil && toyLocation.y < position.y - 20 {
            // Hop off the window ledge to chase a toy on the floor!
            position.x += (dx >= 0 ? 1 : -1) * 18
            state = .falling
            velocity = CGVector(dx: (dx >= 0 ? 1 : -1) * 120, dy: 140)
        } else {
            state = .idle
            velocity = .zero
        }
    }

    private mutating func stepGrounded(dt: Double, cursorLocation: CGPoint?, support: CGRect?) {
        let minBoundX = support.map { max(screenBounds.minX, $0.minX) } ?? screenBounds.minX
        let maxBoundX = support.map { min(maxX, max($0.minX, $0.maxX - petSize)) } ?? maxX

        switch behaviorMode {
        case .stayPut:
            state = .idle
            velocity = .zero
            walkTargetX = nil
            if let cursor = cursorLocation {
                facing = cursor.x >= petCenter.x ? .right : .left
            }

        case .followMouse:
            guard let cursor = cursorLocation else {
                state = .idle
                velocity = .zero
                return
            }
            let dx = cursor.x - petCenter.x
            facing = dx >= 0 ? .right : .left
            let blockedLeft = dx < 0 && position.x <= minBoundX + 0.5
            let blockedRight = dx > 0 && position.x >= maxBoundX - 0.5
            if abs(dx) > Self.cursorStopDistance && !blockedLeft && !blockedRight {
                state = .chasingCursor
                let direction: CGFloat = dx >= 0 ? 1 : -1
                let chaseSpeed = movementSpeed * 1.35
                velocity = CGVector(dx: direction * chaseSpeed, dy: 0)
                position.x += velocity.dx * CGFloat(dt)
            } else {
                state = .idle
                velocity = .zero
            }

        case .roam:
            stepRoaming(dt: dt, minBoundX: minBoundX, maxBoundX: maxBoundX)
        }
    }

    private mutating func stepRoaming(dt: Double, minBoundX: CGFloat, maxBoundX: CGFloat) {
        stateTimer += dt

        if state == .walking {
            guard let targetX = walkTargetX else {
                enterIdle()
                return
            }
            let clampedTarget = min(max(targetX, minBoundX), maxBoundX)
            let dx = clampedTarget - position.x
            let stepDist = movementSpeed * CGFloat(dt)
            if abs(dx) <= stepDist {
                position.x = clampedTarget
                enterIdle()
            } else {
                let dir: CGFloat = dx > 0 ? 1 : -1
                facing = dir > 0 ? .right : .left
                velocity = CGVector(dx: dir * movementSpeed, dy: 0)
                position.x += dir * stepDist
            }
        } else {
            state = .idle
            velocity = .zero
            if stateTimer >= stateDuration {
                // Occasionally take a nap after several idle cycles, otherwise pick a new walk target
                if idleStreak >= 4 && nextUnitRandom() < 0.25 {
                    state = .sleeping
                    sleepParticleTimer = 1.2
                    idleStreak = 0
                } else {
                    pickNewWalkTarget(minBoundX: minBoundX, maxBoundX: maxBoundX)
                }
            }
        }
    }

    private func activePerchSurface() -> CGRect? {
        guard perchOnWindows else { return nil }
        let centerX = petCenter.x
        var best: CGRect?
        for surface in perchSurfaces {
            let topY = surface.maxY
            guard topY > floorY + 8, topY <= maxY else { continue }
            guard centerX >= surface.minX + 10 && centerX <= surface.maxX - 10 else { continue }
            if abs(position.y - topY) <= 6 {
                if let existing = best {
                    if topY > existing.maxY { best = surface }
                } else {
                    best = surface
                }
            }
        }
        return best
    }

    private mutating func enterIdle() {
        state = .idle
        velocity = .zero
        walkTargetX = nil
        stateTimer = 0
        stateDuration = 1.5 + nextUnitRandom() * 3.5
        idleStreak += 1
    }

    private mutating func pickNewWalkTarget(minBoundX: CGFloat, maxBoundX: CGFloat) {
        let span = maxBoundX - minBoundX
        guard span > 20 else {
            enterIdle()
            return
        }
        // Pick a destination at least 80pt away when space permits
        var candidate = minBoundX + CGFloat(nextUnitRandom()) * span
        if abs(candidate - position.x) < min(80, span * 0.4) {
            let midX = (minBoundX + maxBoundX) * 0.5
            candidate = position.x < midX ? maxBoundX - 10 : minBoundX + 10
            candidate = min(max(candidate, minBoundX), maxBoundX)
        }
        walkTargetX = candidate
        facing = candidate >= position.x ? .right : .left
        state = .walking
        stateTimer = 0
    }

    private mutating func nextUnitRandom() -> Double {
        // xorshift64*
        rngState ^= rngState >> 12
        rngState ^= rngState << 25
        rngState ^= rngState >> 27
        let result = rngState &* 2685821657736338717
        return Double(result >> 11) / Double(1 << 53)
    }
}
