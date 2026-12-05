import AppKit
import CoreGraphics

/// Discovers genuinely visible, unoccluded normal-layer application window frames in AppKit screen coordinates
/// so desktop pets only perch on or climb windows that are actually visible on screen (never hidden background windows).
@MainActor
enum WindowPerchDetector {
    /// Returns visible window rectangles in AppKit screen space (bottom-left origin),
    /// excluding MacPet's own windows, tiny utility windows, and any window whose top edge is covered by a window in front of it.
    static func visibleWindowRects(excludingPID: pid_t = ProcessInfo.processInfo.processIdentifier) -> [CGRect] {
        guard let primaryScreenHeight = NSScreen.screens.first(where: { $0.frame.origin == .zero })?.frame.height
            ?? NSScreen.main?.frame.height
        else {
            return []
        }

        let options: CGWindowListOption = [.optionOnScreenOnly, .excludeDesktopElements]
        guard let infoList = CGWindowListCopyWindowInfo(options, kCGNullWindowID) as? [[String: Any]] else {
            return []
        }

        // `CGWindowListCopyWindowInfo` returns windows ordered strictly front-to-back.
        var frontRects: [CGRect] = []
        var visiblePerches: [CGRect] = []
        visiblePerches.reserveCapacity(8)

        for info in infoList {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0 else {
                continue
            }
            if let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t, ownerPID == excludingPID {
                continue
            }
            if let alpha = info[kCGWindowAlpha as String] as? Double, alpha < 0.25 {
                continue
            }
            guard let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let cgRect = CGRect(dictionaryRepresentation: boundsDict),
                  cgRect.width >= 180,
                  cgRect.height >= 120
            else {
                continue
            }

            // Convert CGWindow top-left global coordinates to AppKit bottom-left global coordinates
            let appKitY = primaryScreenHeight - (cgRect.origin.y + cgRect.height)
            let appKitRect = CGRect(
                x: cgRect.origin.x,
                y: appKitY,
                width: cgRect.width,
                height: cgRect.height
            )

            // Check if the window's top edge is actually visible (not hidden behind a window in front of it)
            let sampleY = appKitRect.maxY - 8
            let sampleXs = [
                appKitRect.minX + appKitRect.width * 0.25,
                appKitRect.midX,
                appKitRect.minX + appKitRect.width * 0.75
            ]
            let visibleSampleCount = sampleXs.filter { sx in
                let pt = CGPoint(x: sx, y: sampleY)
                return !frontRects.contains(where: { $0.contains(pt) })
            }.count

            if visibleSampleCount >= 2 {
                visiblePerches.append(appKitRect)
            }

            // Record this window as an occluder for windows behind it
            frontRects.append(appKitRect)
        }

        return visiblePerches
    }
}
