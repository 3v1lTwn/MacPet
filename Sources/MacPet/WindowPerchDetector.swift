import AppKit
import CoreGraphics

/// Discovers visible normal-layer application window frames in AppKit screen coordinates
/// so desktop pets can land, sit, and walk along the top edges of open windows.
@MainActor
enum WindowPerchDetector {
    /// Returns visible window rectangles in AppKit screen space (bottom-left origin),
    /// excluding MacPet's own windows and tiny/offscreen utility windows.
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

        var results: [CGRect] = []
        results.reserveCapacity(16)

        for info in infoList {
            guard let layer = info[kCGWindowLayer as String] as? Int, layer == 0 else {
                continue
            }
            if let ownerPID = info[kCGWindowOwnerPID as String] as? pid_t, ownerPID == excludingPID {
                continue
            }
            if let alpha = info[kCGWindowAlpha as String] as? Double, alpha < 0.2 {
                continue
            }
            guard let boundsDict = info[kCGWindowBounds as String] as? NSDictionary,
                  let cgRect = CGRect(dictionaryRepresentation: boundsDict),
                  cgRect.width >= 160,
                  cgRect.height >= 100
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
            results.append(appKitRect)
        }

        return results
    }
}
