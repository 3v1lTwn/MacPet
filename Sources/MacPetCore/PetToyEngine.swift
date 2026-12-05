import CoreGraphics
import Foundation

public enum PetToyKind: String, CaseIterable, Codable, Sendable {
    case ball
    case treat

    public var symbol: String {
        switch self {
        case .ball: return "🎾"
        case .treat: return "🦴"
        }
    }

    public var displayName: String {
        switch self {
        case .ball: return "Throw Ball"
        case .treat: return "Drop Treat"
        }
    }
}

public enum PetToyEvent: Equatable, Sendable {
    case bounced
    case expired
}

/// Deterministic 2D physics engine for interactive desktop toys (bouncing ball & pet treat).
public struct PetToyEngine: Sendable {
    public let kind: PetToyKind
    public var position: CGPoint
    public var velocity: CGVector
    public var screenBounds: CGRect
    public var size: CGFloat
    public private(set) var age: Double = 0
    public let maxLifetime: Double
    public private(set) var isActive: Bool = true
    public private(set) var rotation: CGFloat = 0

    public static let gravity: CGFloat = 1350

    public init(
        kind: PetToyKind,
        position: CGPoint,
        velocity: CGVector,
        screenBounds: CGRect,
        size: CGFloat = 34,
        maxLifetime: Double = 18.0
    ) {
        self.kind = kind
        self.position = position
        self.velocity = velocity
        self.screenBounds = screenBounds
        self.size = max(16, size)
        self.maxLifetime = maxLifetime
    }

    public var center: CGPoint {
        CGPoint(x: position.x + size / 2, y: position.y + size / 2)
    }

    @discardableResult
    public mutating func step(dt rawDt: Double) -> [PetToyEvent] {
        guard isActive, rawDt.isFinite, rawDt > 0 else { return [] }
        let dt = min(rawDt, 0.1)
        let fdt = CGFloat(dt)
        var events: [PetToyEvent] = []

        age += dt
        if age >= maxLifetime {
            isActive = false
            events.append(.expired)
            return events
        }

        velocity.dy -= Self.gravity * fdt
        position.x += velocity.dx * fdt
        position.y += velocity.dy * fdt

        if kind == .ball {
            rotation -= (velocity.dx * fdt) / max(1, size * 0.5)
        }

        let maxX = max(screenBounds.minX, screenBounds.maxX - size)
        let maxY = max(screenBounds.minY, screenBounds.maxY - size)
        let restitution: CGFloat = (kind == .ball) ? 0.68 : 0.22

        if position.x <= screenBounds.minX {
            position.x = screenBounds.minX
            velocity.dx = abs(velocity.dx) * restitution
            events.append(.bounced)
        } else if position.x >= maxX {
            position.x = maxX
            velocity.dx = -abs(velocity.dx) * restitution
            events.append(.bounced)
        }

        if position.y >= maxY {
            position.y = maxY
            if velocity.dy > 0 {
                velocity.dy = -velocity.dy * 0.4
            }
        }

        if position.y <= screenBounds.minY {
            position.y = screenBounds.minY
            if abs(velocity.dy) > 95 {
                velocity.dy = -velocity.dy * restitution
                events.append(.bounced)
            } else {
                velocity.dy = 0
                // Rolling / ground friction
                let friction: CGFloat = (kind == .ball) ? 0.92 : 0.72
                velocity.dx *= pow(friction, fdt * 60)
                if abs(velocity.dx) < 8 {
                    velocity.dx = 0
                }
            }
        }

        return events
    }

    /// Called when a pet reaches the toy: treats are consumed; balls get playfully batted into the air!
    public mutating func handlePetCatch(petFacing: PetFacing) {
        switch kind {
        case .treat:
            isActive = false
        case .ball:
            let dir: CGFloat = (petFacing == .right) ? 1 : -1
            velocity = CGVector(dx: dir * 340, dy: 460)
            age = max(0, age - 4.0)
        }
    }
}
