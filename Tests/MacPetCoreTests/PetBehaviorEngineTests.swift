import CoreGraphics
import Testing
@testable import MacPetCore

@Suite("PetBehaviorEngine Tests")
struct PetBehaviorEngineTests {
    let defaultBounds = CGRect(x: 0, y: 40, width: 1440, height: 860)

    @Test("Starts grounded and centered within screen bounds")
    func initialPlacement() {
        let engine = PetBehaviorEngine(screenBounds: defaultBounds, petSize: 120)
        #expect(engine.position.y == defaultBounds.minY)
        #expect(engine.position.x >= defaultBounds.minX)
        #expect(engine.position.x <= engine.maxX)
        #expect(engine.state == .idle)
    }

    @Test("Roam mode transitions to walking and remains within bounds")
    func roamTransitionsAndClamps() {
        var engine = PetBehaviorEngine(
            screenBounds: defaultBounds,
            petSize: 128,
            behaviorMode: .roam,
            movementSpeed: 150,
            seed: 42
        )

        var sawWalking = false
        for _ in 0..<240 {
            engine.step(dt: 0.05)
            if engine.state == .walking {
                sawWalking = true
            }
            #expect(engine.position.x >= defaultBounds.minX)
            #expect(engine.position.x <= engine.maxX)
            #expect(engine.position.y == defaultBounds.minY)
        }
        #expect(sawWalking)
    }

    @Test("Follow mouse mode chases cursor and stops at stop distance")
    func followMouseBehavior() {
        var engine = PetBehaviorEngine(
            screenBounds: defaultBounds,
            petSize: 100,
            behaviorMode: .followMouse,
            movementSpeed: 120
        )

        let targetCursor = CGPoint(x: 1200, y: 200)
        let startX = engine.position.x

        for _ in 0..<120 {
            engine.step(dt: 0.05, cursorLocation: targetCursor)
        }

        #expect(engine.position.x > startX)
        #expect(abs(engine.petCenter.x - targetCursor.x) <= PetBehaviorEngine.cursorStopDistance + 15)
        #expect(engine.state == .idle)
        #expect(engine.facing == .right)
    }

    @Test("Stay put mode does not move horizontally but faces cursor")
    func stayPutBehavior() {
        var engine = PetBehaviorEngine(
            screenBounds: defaultBounds,
            petSize: 100,
            behaviorMode: .stayPut
        )
        let initialX = engine.position.x

        engine.step(dt: 0.05, cursorLocation: CGPoint(x: 10, y: 200))
        #expect(engine.position.x == initialX)
        #expect(engine.facing == .left)

        engine.step(dt: 0.05, cursorLocation: CGPoint(x: 1300, y: 200))
        #expect(engine.position.x == initialX)
        #expect(engine.facing == .right)
    }

    @Test("Click wakes sleeping pet, hops, and emits clicked + heart events")
    func clickInteraction() {
        var engine = PetBehaviorEngine(screenBounds: defaultBounds, petSize: 100)
        engine.toggleSleep()
        #expect(engine.state == .sleeping)

        let events = engine.handleClick()
        #expect(events.contains(.clicked))
        #expect(events.contains(.heart))
        #expect(engine.state == .happy)
        #expect(engine.velocity.dy > 0)

        // Advance simulation until hop lands and happy state finishes
        for _ in 0..<60 {
            engine.step(dt: 0.05)
        }
        #expect(engine.position.y == defaultBounds.minY)
        #expect(engine.state == .idle)
    }

    @Test("Petting wakes sleeping pet and emits heart event")
    func pettingInteraction() {
        var engine = PetBehaviorEngine(screenBounds: defaultBounds, petSize: 100)
        engine.toggleSleep()

        let events = engine.handlePetted()
        #expect(events == [.heart])
        #expect(engine.state == .happy)
    }

    @Test("Drag and release above floor triggers gravity fall and landing event")
    func dragAndFallPhysics() {
        var engine = PetBehaviorEngine(screenBounds: defaultBounds, petSize: 100)
        engine.beginDrag()
        #expect(engine.state == .dragged)

        engine.updateDrag(to: CGPoint(x: 500, y: 400), dt: 0.05)
        #expect(engine.position.y == 400)

        engine.endDrag()
        #expect(engine.state == .falling)

        var landed = false
        for _ in 0..<120 {
            let events = engine.step(dt: 0.03)
            if events.contains(.landed) {
                landed = true
                break
            }
        }

        #expect(landed)
        #expect(engine.position.y == defaultBounds.minY)
        #expect(engine.state == .idle)
    }

    @Test("Handles invalid dt and extreme screen bounds without NaN or crashes")
    func edgeCases() {
        var engine = PetBehaviorEngine(screenBounds: defaultBounds, petSize: 128)
        let before = engine.position

        #expect(engine.step(dt: 0).isEmpty)
        #expect(engine.step(dt: -1.0).isEmpty)
        #expect(engine.step(dt: .nan).isEmpty)
        #expect(engine.step(dt: .infinity).isEmpty)
        #expect(engine.position == before)

        // Screen smaller than pet size should clamp safely without crashing
        engine.screenBounds = CGRect(x: 100, y: 50, width: 40, height: 40)
        engine.step(dt: 0.05)
        #expect(engine.position.x.isFinite)
        #expect(engine.position.y.isFinite)
    }

    @Test("Holding pet stationary during drag decays stale toss velocity before release")
    func dragPauseDecaysVelocity() {
        var engine = PetBehaviorEngine(screenBounds: defaultBounds, petSize: 100)
        engine.beginDrag()
        // Fast drag to the right and upward
        engine.updateDrag(to: CGPoint(x: 500, y: 300), dt: 0.02)
        engine.updateDrag(to: CGPoint(x: 560, y: 340), dt: 0.02)
        #expect(engine.velocity.dx > 200)

        // Hold stationary in mid-air for 0.4s without moving mouse
        for _ in 0..<24 {
            engine.step(dt: 1.0 / 60.0)
        }
        #expect(abs(engine.velocity.dx) < 10)
        #expect(abs(engine.velocity.dy) < 10)

        let releaseX = engine.position.x
        engine.endDrag()
        #expect(engine.state == .falling)

        // Should fall nearly straight down rather than launching sideways
        var landed = false
        for _ in 0..<120 {
            let events = engine.step(dt: 0.02)
            if events.contains(.landed) {
                landed = true
                break
            }
        }
        #expect(landed)
        #expect(abs(engine.position.x - releaseX) < 10)
        #expect(engine.position.y == defaultBounds.minY)
    }

    @Test("Follow mouse mode stops idling instead of running against screen edge for large pets")
    func followMouseStopsAtScreenEdge() {
        var engine = PetBehaviorEngine(
            screenBounds: defaultBounds,
            petSize: 220,
            behaviorMode: .followMouse,
            movementSpeed: 150
        )

        // Put cursor at the extreme left edge where petCenter (x=110) cannot get within 65pt
        let edgeCursor = CGPoint(x: 5, y: 200)
        for _ in 0..<180 {
            engine.step(dt: 0.05, cursorLocation: edgeCursor)
        }

        #expect(engine.position.x == defaultBounds.minX)
        #expect(engine.state == .idle)
        #expect(engine.velocity.dx == 0)
    }
}
