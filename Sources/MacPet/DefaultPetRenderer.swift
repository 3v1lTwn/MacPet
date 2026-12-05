import AppKit

/// Procedurally renders the built-in default cat ("Mochi") so MacPet works immediately out of the box.
@MainActor
enum DefaultPetRenderer {
    static func renderDefaultCat(size: CGFloat = 256) -> NSImage {
        let image = NSImage(size: NSSize(width: size, height: size))
        image.lockFocus()
        defer { image.unlockFocus() }

        guard let ctx = NSGraphicsContext.current?.cgContext else {
            return image
        }

        let s = size / 256.0
        ctx.scaleBy(x: s, y: s)

        // Tail (curled warm orange-cream)
        ctx.saveGState()
        let tailPath = NSBezierPath()
        tailPath.move(to: NSPoint(x: 78, y: 72))
        tailPath.curve(
            to: NSPoint(x: 34, y: 122),
            controlPoint1: NSPoint(x: 42, y: 66),
            controlPoint2: NSPoint(x: 24, y: 95)
        )
        tailPath.lineWidth = 22
        tailPath.lineCapStyle = .round
        NSColor(calibratedRed: 0.96, green: 0.67, blue: 0.36, alpha: 1).setStroke()
        tailPath.stroke()
        ctx.restoreGState()

        // Body
        let bodyRect = NSRect(x: 68, y: 40, width: 126, height: 112)
        let bodyPath = NSBezierPath(roundedRect: bodyRect, xRadius: 56, yRadius: 52)
        NSColor(calibratedRed: 0.99, green: 0.78, blue: 0.48, alpha: 1).setFill()
        bodyPath.fill()

        // Belly patch
        let bellyPath = NSBezierPath(ovalIn: NSRect(x: 102, y: 46, width: 64, height: 58))
        NSColor(calibratedRed: 1.0, green: 0.94, blue: 0.84, alpha: 1).setFill()
        bellyPath.fill()

        // Left & right paws
        NSColor(calibratedRed: 1.0, green: 0.95, blue: 0.87, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: 84, y: 32, width: 32, height: 22)).fill()
        NSBezierPath(ovalIn: NSRect(x: 146, y: 32, width: 32, height: 22)).fill()

        // Head
        let headRect = NSRect(x: 86, y: 112, width: 116, height: 100)
        let headPath = NSBezierPath(ovalIn: headRect)
        NSColor(calibratedRed: 0.99, green: 0.78, blue: 0.48, alpha: 1).setFill()
        headPath.fill()

        // Left ear
        let leftEar = NSBezierPath()
        leftEar.move(to: NSPoint(x: 98, y: 184))
        leftEar.line(to: NSPoint(x: 88, y: 232))
        leftEar.line(to: NSPoint(x: 132, y: 204))
        leftEar.close()
        NSColor(calibratedRed: 0.96, green: 0.67, blue: 0.36, alpha: 1).setFill()
        leftEar.fill()

        let leftInnerEar = NSBezierPath()
        leftInnerEar.move(to: NSPoint(x: 102, y: 192))
        leftInnerEar.line(to: NSPoint(x: 96, y: 220))
        leftInnerEar.line(to: NSPoint(x: 122, y: 204))
        leftInnerEar.close()
        NSColor(calibratedRed: 0.99, green: 0.72, blue: 0.76, alpha: 1).setFill()
        leftInnerEar.fill()

        // Right ear
        let rightEar = NSBezierPath()
        rightEar.move(to: NSPoint(x: 158, y: 204))
        rightEar.line(to: NSPoint(x: 198, y: 232))
        rightEar.line(to: NSPoint(x: 190, y: 184))
        rightEar.close()
        NSColor(calibratedRed: 0.96, green: 0.67, blue: 0.36, alpha: 1).setFill()
        rightEar.fill()

        let rightInnerEar = NSBezierPath()
        rightInnerEar.move(to: NSPoint(x: 166, y: 204))
        rightInnerEar.line(to: NSPoint(x: 190, y: 220))
        rightInnerEar.line(to: NSPoint(x: 184, y: 192))
        rightInnerEar.close()
        NSColor(calibratedRed: 0.99, green: 0.72, blue: 0.76, alpha: 1).setFill()
        rightInnerEar.fill()

        // Forehead stripes
        NSColor(calibratedRed: 0.91, green: 0.56, blue: 0.27, alpha: 1).setStroke()
        for x in [134.0, 144.0, 154.0] {
            let stripe = NSBezierPath()
            stripe.move(to: NSPoint(x: x, y: 208))
            stripe.line(to: NSPoint(x: x, y: 193))
            stripe.lineWidth = 5
            stripe.lineCapStyle = .round
            stripe.stroke()
        }

        // Eyes
        NSColor(calibratedRed: 0.16, green: 0.14, blue: 0.16, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: 116, y: 154, width: 16, height: 18)).fill()
        NSBezierPath(ovalIn: NSRect(x: 162, y: 154, width: 16, height: 18)).fill()

        // Eye sparkles
        NSColor.white.setFill()
        NSBezierPath(ovalIn: NSRect(x: 120, y: 163, width: 6, height: 6)).fill()
        NSBezierPath(ovalIn: NSRect(x: 166, y: 163, width: 6, height: 6)).fill()

        // Rosy cheeks
        NSColor(calibratedRed: 0.99, green: 0.62, blue: 0.67, alpha: 0.55).setFill()
        NSBezierPath(ovalIn: NSRect(x: 102, y: 140, width: 18, height: 11)).fill()
        NSBezierPath(ovalIn: NSRect(x: 174, y: 140, width: 18, height: 11)).fill()

        // Nose
        let nose = NSBezierPath()
        nose.move(to: NSPoint(x: 142, y: 149))
        nose.line(to: NSPoint(x: 152, y: 149))
        nose.line(to: NSPoint(x: 147, y: 143))
        nose.close()
        NSColor(calibratedRed: 0.94, green: 0.48, blue: 0.54, alpha: 1).setFill()
        nose.fill()

        // Cute "w" mouth
        let mouth = NSBezierPath()
        mouth.move(to: NSPoint(x: 137, y: 138))
        mouth.curve(
            to: NSPoint(x: 147, y: 142),
            controlPoint1: NSPoint(x: 140, y: 133),
            controlPoint2: NSPoint(x: 145, y: 133)
        )
        mouth.curve(
            to: NSPoint(x: 157, y: 138),
            controlPoint1: NSPoint(x: 149, y: 133),
            controlPoint2: NSPoint(x: 154, y: 133)
        )
        mouth.lineWidth = 3
        mouth.lineCapStyle = .round
        NSColor(calibratedRed: 0.35, green: 0.22, blue: 0.22, alpha: 1).setStroke()
        mouth.stroke()

        // Whiskers
        NSColor(calibratedRed: 0.45, green: 0.32, blue: 0.24, alpha: 0.65).setStroke()
        let whiskers: [(NSPoint, NSPoint)] = [
            (NSPoint(x: 84, y: 154), NSPoint(x: 106, y: 151)),
            (NSPoint(x: 82, y: 143), NSPoint(x: 106, y: 144)),
            (NSPoint(x: 208, y: 154), NSPoint(x: 186, y: 151)),
            (NSPoint(x: 210, y: 143), NSPoint(x: 186, y: 144))
        ]
        for (start, end) in whiskers {
            let line = NSBezierPath()
            line.move(to: start)
            line.line(to: end)
            line.lineWidth = 2.5
            line.lineCapStyle = .round
            line.stroke()
        }

        // Collar with tiny bell
        let collar = NSBezierPath(roundedRect: NSRect(x: 106, y: 110, width: 76, height: 11), xRadius: 5, yRadius: 5)
        NSColor(calibratedRed: 0.89, green: 0.27, blue: 0.31, alpha: 1).setFill()
        collar.fill()

        NSColor(calibratedRed: 0.99, green: 0.84, blue: 0.25, alpha: 1).setFill()
        NSBezierPath(ovalIn: NSRect(x: 139, y: 101, width: 14, height: 14)).fill()

        return image
    }
}
