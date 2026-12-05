import AppKit
import CoreGraphics
import MacPetCore

/// Holds the active pet's base image and sliced multi-pose sprite frames for 60 FPS desktop animation.
@MainActor
final class PetCharacterAsset {
    let baseImage: NSImage
    let poseImages: [PetPose: NSImage]

    var hasPosePack: Bool {
        !poseImages.isEmpty
    }

    init(baseImage: NSImage, poseImages: [PetPose: NSImage] = [:]) {
        self.baseImage = baseImage
        self.poseImages = poseImages
    }

    /// Selects the active pose frame for the current behavior state and animation phase.
    func activeImage(for state: PetState, phase: Double) -> NSImage {
        guard hasPosePack else { return baseImage }

        switch state {
        case .idle:
            return poseImages[.idle] ?? baseImage
        case .walking:
            let strideA = sin(phase * 10.0) >= 0
            return (strideA ? poseImages[.walk1] : poseImages[.walk2]) ?? poseImages[.idle] ?? baseImage
        case .chasingCursor:
            let strideA = sin(phase * 13.0) >= 0
            return (strideA ? poseImages[.walk1] : poseImages[.walk2]) ?? poseImages[.idle] ?? baseImage
        case .happy:
            return poseImages[.happy]
                ?? poseImages[.petted]
                ?? poseImages[.idle]
                ?? baseImage
        case .eating:
            return poseImages[.petted]
                ?? poseImages[.happy]
                ?? poseImages[.idle]
                ?? baseImage
        case .sleeping:
            return poseImages[.sleeping] ?? poseImages[.idle] ?? baseImage
        case .dragged, .falling:
            return poseImages[.happy] ?? poseImages[.idle] ?? baseImage
        }
    }
}

/// Renders smooth 60 FPS multi-pose desktop pet animation with organic breathing,
/// stride bounce, squash-and-stretch landing, and a soft radial ground contact shadow.
@MainActor
enum PetCharacterRenderer {
    struct RenderInput {
        let asset: PetCharacterAsset
        let state: PetState
        let facing: PetFacing
        let phase: Double
        let squashY: CGFloat
        let lookVector: CGVector
        let drawRect: NSRect
        let bounds: NSRect
        let bottomPadding: CGFloat
        let petSize: CGFloat
    }

    static func draw(in ctx: CGContext, input: RenderInput) {
        let activeImage = input.asset.activeImage(for: input.state, phase: input.phase)

        var bobY: CGFloat = 0
        var bodyTilt: CGFloat = 0
        var breatheScaleY: CGFloat = 1.0
        var strideShearX: CGFloat = 0

        switch input.state {
        case .idle:
            breatheScaleY = 1.0 + 0.022 * CGFloat(sin(input.phase * 2.4))
            bodyTilt = max(-0.04, min(0.04, input.lookVector.dy * 0.03))
        case .walking:
            bobY = abs(CGFloat(sin(input.phase * 10.0))) * 5.5
            bodyTilt = CGFloat(sin(input.phase * 10.0)) * 0.035
            strideShearX = CGFloat(cos(input.phase * 10.0)) * 0.015
        case .chasingCursor:
            bobY = abs(CGFloat(sin(input.phase * 13.0))) * 7.5
            bodyTilt = CGFloat(sin(input.phase * 13.0)) * 0.05
            strideShearX = CGFloat(cos(input.phase * 13.0)) * 0.02
        case .happy:
            bobY = abs(CGFloat(sin(input.phase * 14.0))) * 9.0
            bodyTilt = CGFloat(sin(input.phase * 15.0)) * 0.08
        case .eating:
            // Cute gentle nibbling bob while eating a treat
            breatheScaleY = 0.94 + 0.045 * CGFloat(abs(sin(input.phase * 11.0)))
            bodyTilt = CGFloat(sin(input.phase * 11.0)) * 0.045
        case .sleeping:
            breatheScaleY = 0.98 + 0.026 * CGFloat(sin(input.phase * 1.5))
        case .dragged:
            bodyTilt = CGFloat(sin(input.phase * 8.0)) * 0.075
        case .falling:
            bodyTilt = input.facing == .right ? -0.07 : 0.07
        }

        // Soft radial contact shadow on the desktop floor
        if input.state != .dragged && input.state != .falling {
            drawSoftContactShadow(
                in: ctx,
                centerX: input.bounds.midX,
                floorY: input.bottomPadding + 2,
                width: input.petSize * (0.64 - min(0.16, bobY / 100)),
                height: 14,
                opacity: max(0.10, 0.28 - bobY * 0.01)
            )
        }

        var shiftedRect = input.drawRect
        shiftedRect.origin.y += bobY

        let totalScaleY = max(0.68, min(1.32, input.squashY * breatheScaleY))
        let totalScaleX = max(0.76, min(1.28, 1.0 / sqrt(totalScaleY)))
        let flipX: CGFloat = (input.facing == .left) ? -1.0 : 1.0

        ctx.saveGState()
        let anchorX = shiftedRect.midX
        let anchorY = shiftedRect.minY
        ctx.translateBy(x: anchorX, y: anchorY)
        ctx.rotate(by: bodyTilt)
        if abs(strideShearX) > 0.001 {
            ctx.concatenate(CGAffineTransform(a: 1, b: 0, c: strideShearX * flipX, d: 1, tx: 0, ty: 0))
        }
        ctx.scaleBy(x: flipX * totalScaleX, y: totalScaleY)
        ctx.translateBy(x: -anchorX, y: -anchorY)

        activeImage.draw(
            in: shiftedRect,
            from: NSRect(origin: .zero, size: activeImage.size),
            operation: .sourceOver,
            fraction: 1.0,
            respectFlipped: true,
            hints: [.interpolation: NSImageInterpolation.high]
        )
        ctx.restoreGState()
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
