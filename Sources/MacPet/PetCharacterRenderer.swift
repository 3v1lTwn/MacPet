import AppKit
import CoreGraphics
import MacPetCore

/// A single rendered pose sample, optionally carrying a brief crossfade into the next frame
/// for silky transitions between photorealistic or 3D sprite poses.
@MainActor
struct PoseRenderSample {
    let primary: NSImage
    let secondary: NSImage?
    let blend: CGFloat
}

/// Holds the active pet's base image and sliced multi-pose sprite frames for 60 FPS desktop animation.
@MainActor
final class PetCharacterAsset {
    let baseImage: NSImage
    let poseImages: [PetPose: NSImage]
    /// Shared reference bounds (max width × max height across all poses) so every frame
    /// renders at the exact same physical scale instead of pulsing between wide and narrow strides.
    let referenceCanvasSize: NSSize

    private let orderedWalkFrames: [NSImage]
    private let orderedRunFrames: [NSImage]

    var hasPosePack: Bool {
        !poseImages.isEmpty
    }

    init(baseImage: NSImage, poseImages: [PetPose: NSImage] = [:]) {
        self.baseImage = baseImage
        self.poseImages = poseImages

        let walkFrames = PetPose.walkCyclePoses.compactMap { poseImages[$0] }
        self.orderedWalkFrames = walkFrames

        let runFrames = PetPose.runCyclePoses.compactMap { poseImages[$0] }
        self.orderedRunFrames = runFrames

        if poseImages.isEmpty {
            self.referenceCanvasSize = baseImage.size
        } else {
            var maxW: CGFloat = 1
            var maxH: CGFloat = 1
            for img in poseImages.values {
                maxW = max(maxW, img.size.width)
                maxH = max(maxH, img.size.height)
            }
            self.referenceCanvasSize = NSSize(width: maxW, height: maxH)
        }
    }

    /// Selects the primary pose frame for hit-testing and simple queries.
    func activeImage(
        for state: PetState,
        phase: Double,
        gaitPhase: Double = 0,
        speedRatio: CGFloat = 0
    ) -> NSImage {
        activePoseSample(
            for: state,
            phase: phase,
            gaitPhase: gaitPhase,
            speedRatio: speedRatio
        ).primary
    }

    /// Selects the active pose frame (plus an optional subtle transition blend) driven by
    /// distance-based `gaitPhase` so legs never slide across the desktop floor.
    func activePoseSample(
        for state: PetState,
        phase: Double,
        gaitPhase: Double,
        speedRatio: CGFloat
    ) -> PoseRenderSample {
        guard hasPosePack else {
            return PoseRenderSample(primary: baseImage, secondary: nil, blend: 0)
        }

        let idleFallback = poseImages[.idle] ?? baseImage

        switch state {
        case .idle:
            if let idleAlt = poseImages[.idle2] {
                // Gently shift between primary idle and alert idle every ~9 seconds
                let cycle = phase.truncatingRemainder(dividingBy: 9.0)
                if cycle > 5.8 && cycle < 8.4 {
                    if cycle < 6.1 {
                        let t = smoothstep(CGFloat((cycle - 5.8) / 0.3))
                        return PoseRenderSample(primary: idleFallback, secondary: idleAlt, blend: t)
                    } else if cycle > 8.1 {
                        let t = smoothstep(CGFloat((cycle - 8.1) / 0.3))
                        return PoseRenderSample(primary: idleAlt, secondary: idleFallback, blend: t)
                    }
                    return PoseRenderSample(primary: idleAlt, secondary: nil, blend: 0)
                }
            }
            return PoseRenderSample(primary: idleFallback, secondary: nil, blend: 0)

        case .walking:
            guard !orderedWalkFrames.isEmpty else {
                return PoseRenderSample(primary: idleFallback, secondary: nil, blend: 0)
            }
            return sampleCycle(frames: orderedWalkFrames, cyclePhase: gaitPhase, crossfadeWindow: 0.12)

        case .chasingCursor:
            if orderedRunFrames.count >= 2 && speedRatio > 1.02 {
                return sampleCycle(frames: orderedRunFrames, cyclePhase: gaitPhase * 1.15, crossfadeWindow: 0.10)
            }
            guard !orderedWalkFrames.isEmpty else {
                return PoseRenderSample(primary: idleFallback, secondary: nil, blend: 0)
            }
            return sampleCycle(frames: orderedWalkFrames, cyclePhase: gaitPhase, crossfadeWindow: 0.10)

        case .happy:
            let img = poseImages[.happy]
                ?? poseImages[.petted]
                ?? idleFallback
            return PoseRenderSample(primary: img, secondary: nil, blend: 0)

        case .eating:
            let img = poseImages[.petted]
                ?? poseImages[.happy]
                ?? idleFallback
            return PoseRenderSample(primary: img, secondary: nil, blend: 0)

        case .sleeping:
            let img = poseImages[.sleeping] ?? idleFallback
            return PoseRenderSample(primary: img, secondary: nil, blend: 0)

        case .climbing:
            // Cycle walking/playful paws smoothly while scrambling up a window edge
            if !orderedWalkFrames.isEmpty {
                return sampleCycle(frames: orderedWalkFrames, cyclePhase: gaitPhase, crossfadeWindow: 0.12)
            }
            let img = poseImages[.jump] ?? idleFallback
            return PoseRenderSample(primary: img, secondary: nil, blend: 0)

        case .dragged, .falling:
            let img = poseImages[.jump]
                ?? poseImages[.happy]
                ?? idleFallback
            return PoseRenderSample(primary: img, secondary: nil, blend: 0)
        }
    }

    private func sampleCycle(
        frames: [NSImage],
        cyclePhase: Double,
        crossfadeWindow: Double
    ) -> PoseRenderSample {
        guard frames.count > 1 else {
            return PoseRenderSample(primary: frames[0], secondary: nil, blend: 0)
        }

        let normalized = cyclePhase - floor(cyclePhase)
        let scaled = normalized * Double(frames.count)
        let idx = Int(floor(scaled)) % frames.count
        let frac = scaled - floor(scaled)
        let nextIdx = (idx + 1) % frames.count

        let threshold = 1.0 - crossfadeWindow
        if frac > threshold && crossfadeWindow > 0 {
            let t = smoothstep(CGFloat((frac - threshold) / crossfadeWindow))
            return PoseRenderSample(primary: frames[idx], secondary: frames[nextIdx], blend: t)
        }
        return PoseRenderSample(primary: frames[idx], secondary: nil, blend: 0)
    }

    private func smoothstep(_ t: CGFloat) -> CGFloat {
        let x = max(0, min(1, t))
        return x * x * (3 - 2 * x)
    }
}

/// Renders smooth 60 FPS multi-pose desktop pet animation with distance-synced biomechanics,
/// smooth acceleration lean, natural turn-around, organic breathing, and a soft radial ground contact shadow.
@MainActor
enum PetCharacterRenderer {
    struct RenderInput {
        let asset: PetCharacterAsset
        let state: PetState
        let facing: PetFacing
        let phase: Double
        let gaitPhase: Double
        let speedRatio: CGFloat
        let turnProgress: CGFloat
        let horizontalAcceleration: CGFloat
        let squashY: CGFloat
        let lookVector: CGVector
        let petBox: NSRect
        let bounds: NSRect
        let bottomPadding: CGFloat
        let petSize: CGFloat
    }

    static func draw(in ctx: CGContext, input: RenderInput) {
        let sample = input.asset.activePoseSample(
            for: input.state,
            phase: input.phase,
            gaitPhase: input.gaitPhase,
            speedRatio: input.speedRatio
        )

        var bobY: CGFloat = 0
        var bodyTilt: CGFloat = 0
        var breatheScaleY: CGFloat = 1.0
        var strideShearX: CGFloat = 0

        let dirSign: CGFloat = (input.facing == .right) ? 1.0 : -1.0
        let gaitRad = input.gaitPhase * 2.0 * .pi
        let motionFactor = min(1.35, max(0, input.speedRatio))

        switch input.state {
        case .idle:
            // Organic dual-harmonic breathing + subtle gaze tilt toward mouse cursor
            breatheScaleY = 1.0
                + 0.018 * CGFloat(sin(input.phase * 2.1))
                + 0.006 * CGFloat(sin(input.phase * 0.85))
            bodyTilt = dirSign * max(-0.045, min(0.045, input.lookVector.dy * 0.032))
            strideShearX = max(-0.018, min(0.018, input.lookVector.dx * 0.015))

        case .walking:
            // Two smooth vertical oscillations per full 4-phase stride cycle:
            // trough centered on Contact A/B (0.125, 0.625), peak centered on Passing A/B (0.375, 0.875).
            let bounceWave = CGFloat(0.5 - 0.5 * sin(gaitRad * 2.0))
            bobY = bounceWave * 3.8 * motionFactor
            breatheScaleY = 1.0 - (1.0 - bounceWave) * 0.024 * motionFactor
            let forwardLean = -dirSign * min(0.04, motionFactor * 0.022)
            let accelLean = max(-0.035, min(0.035, -input.horizontalAcceleration * 0.00005))
            let stridePitch = dirSign * CGFloat(cos(gaitRad * 2.0)) * 0.016 * motionFactor
            bodyTilt = forwardLean + accelLean + stridePitch
            strideShearX = dirSign * CGFloat(cos(gaitRad * 2.0)) * 0.012 * motionFactor

        case .chasingCursor:
            let bounceWave = CGFloat(0.5 - 0.5 * sin(gaitRad * 2.0))
            bobY = bounceWave * 5.6 * motionFactor
            breatheScaleY = 1.0 - (1.0 - bounceWave) * 0.032 * motionFactor
            let forwardLean = -dirSign * min(0.065, motionFactor * 0.036)
            let accelLean = max(-0.045, min(0.045, -input.horizontalAcceleration * 0.00006))
            let stridePitch = dirSign * CGFloat(cos(gaitRad * 2.0)) * 0.024 * motionFactor
            bodyTilt = forwardLean + accelLean + stridePitch
            strideShearX = dirSign * CGFloat(cos(gaitRad * 2.0)) * 0.018 * motionFactor

        case .happy:
            bobY = abs(CGFloat(sin(input.phase * 13.0))) * 8.5
            bodyTilt = CGFloat(sin(input.phase * 14.0)) * 0.07

        case .eating:
            // Cute gentle nibbling bob while eating a treat
            breatheScaleY = 0.95 + 0.04 * CGFloat(abs(sin(input.phase * 10.5)))
            bodyTilt = CGFloat(sin(input.phase * 10.5)) * 0.04

        case .sleeping:
            breatheScaleY = 0.98 + 0.024 * CGFloat(sin(input.phase * 1.4))

        case .climbing:
            // Tilt upward along the vertical window edge with energetic paw-scramble wobble
            let climbSign: CGFloat = (input.facing == .right) ? 1.0 : -1.0
            bodyTilt = climbSign * (0.48 + CGFloat(sin(gaitRad * 2.0)) * 0.08)
            bobY = abs(CGFloat(sin(gaitRad))) * 3.0

        case .dragged:
            bodyTilt = CGFloat(sin(input.phase * 7.5)) * 0.065

        case .falling:
            bodyTilt = input.facing == .right ? -0.07 : 0.07
        }

        // Soft radial contact shadow on the desktop floor
        if input.state != .dragged && input.state != .falling && input.state != .climbing {
            let shadowShiftX = -bodyTilt * 18.0
            drawSoftContactShadow(
                in: ctx,
                centerX: input.bounds.midX + shadowShiftX,
                floorY: input.bottomPadding + 2,
                width: input.petSize * (0.64 - min(0.16, bobY / 90.0)),
                height: 14,
                opacity: max(0.10, 0.28 - bobY * 0.012)
            )
        }

        let totalScaleY = max(0.68, min(1.32, input.squashY * breatheScaleY))
        let totalScaleX = max(0.76, min(1.28, 1.0 / sqrt(totalScaleY)))

        // Smooth turn-around scale remapped to [minTurnWidth, 1.0] so the pet never flattens or stalls
        let minTurnWidth: CGFloat = 0.20
        let turnMag = min(1.0, abs(input.turnProgress))
        let smoothTurnMag = turnMag * turnMag * (3.0 - 2.0 * turnMag)
        let remappedTurnWidth = minTurnWidth + (1.0 - minTurnWidth) * smoothTurnMag
        let turnScaleX: CGFloat = input.turnProgress >= 0 ? remappedTurnWidth : -remappedTurnWidth

        let anchorX = input.petBox.midX
        let anchorY = input.petBox.minY + bobY

        ctx.saveGState()
        ctx.translateBy(x: anchorX, y: anchorY)
        ctx.rotate(by: bodyTilt)
        if abs(strideShearX) > 0.001 {
            ctx.concatenate(CGAffineTransform(a: 1, b: 0, c: strideShearX, d: 1, tx: 0, ty: 0))
        }
        ctx.scaleBy(x: turnScaleX * totalScaleX, y: totalScaleY)
        ctx.translateBy(x: -anchorX, y: -anchorY)

        let primaryRect = uniformBottomAlignedRect(
            imageSize: sample.primary.size,
            referenceSize: input.asset.referenceCanvasSize,
            in: input.petBox,
            bobY: bobY
        )

        if let secondary = sample.secondary, sample.blend > 0.01 {
            let secondaryRect = uniformBottomAlignedRect(
                imageSize: secondary.size,
                referenceSize: input.asset.referenceCanvasSize,
                in: input.petBox,
                bobY: bobY
            )
            // Composite linearly inside an isolated transparency layer so (1 - t)*A + t*B
            // preserves 100% solid body opacity instead of dipping to 75% alpha mid-transition.
            ctx.beginTransparencyLayer(auxiliaryInfo: nil)
            sample.primary.draw(
                in: primaryRect,
                from: NSRect(origin: .zero, size: sample.primary.size),
                operation: .sourceOver,
                fraction: 1.0 - sample.blend,
                respectFlipped: true,
                hints: [.interpolation: NSImageInterpolation.high]
            )
            secondary.draw(
                in: secondaryRect,
                from: NSRect(origin: .zero, size: secondary.size),
                operation: .plusLighter,
                fraction: sample.blend,
                respectFlipped: true,
                hints: [.interpolation: NSImageInterpolation.high]
            )
            ctx.endTransparencyLayer()
        } else {
            sample.primary.draw(
                in: primaryRect,
                from: NSRect(origin: .zero, size: sample.primary.size),
                operation: .sourceOver,
                fraction: 1.0,
                respectFlipped: true,
                hints: [.interpolation: NSImageInterpolation.high]
            )
        }

        ctx.restoreGState()
    }

    /// Computes a bottom-centered draw rect using the pet's shared `referenceSize` scale factor
    /// so every pose keeps its exact physical proportions without growing/shrinking between frames.
    static func uniformBottomAlignedRect(
        imageSize: NSSize,
        referenceSize: NSSize,
        in box: NSRect,
        bobY: CGFloat = 0
    ) -> NSRect {
        guard imageSize.width > 0, imageSize.height > 0 else { return box }
        let refW = max(referenceSize.width, imageSize.width)
        let refH = max(referenceSize.height, imageSize.height)
        let scale = min(box.width / refW, box.height / refH)
        let w = imageSize.width * scale
        let h = imageSize.height * scale
        return NSRect(
            x: box.midX - w / 2,
            y: box.minY + bobY,
            width: w,
            height: h
        )
    }

    private static func drawSoftContactShadow(
        in ctx: CGContext,
        centerX: CGFloat,
        floorY: CGFloat,
        width: CGFloat,
        height: CGFloat,
        opacity: CGFloat
    ) {
        guard width > 4, height > 2,
              let colorSpace = CGColorSpace(name: CGColorSpace.sRGB),
              let gradient = CGGradient(
                  colorsSpace: colorSpace,
                  colors: [
                      CGColor(srgbRed: 0, green: 0, blue: 0, alpha: opacity),
                      CGColor(srgbRed: 0, green: 0, blue: 0, alpha: opacity * 0.45),
                      CGColor(srgbRed: 0, green: 0, blue: 0, alpha: 0.0)
                  ] as CFArray,
                  locations: [0.0, 0.55, 1.0]
              )
        else { return }

        ctx.saveGState()
        ctx.translateBy(x: centerX, y: floorY)
        ctx.scaleBy(x: 1.0, y: height / max(1, width))
        ctx.drawRadialGradient(
            gradient,
            startCenter: .zero,
            startRadius: 0,
            endCenter: .zero,
            endRadius: width * 0.5,
            options: []
        )
        ctx.restoreGState()
    }
}
