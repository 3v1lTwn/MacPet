import CoreGraphics
import Foundation
import ImageIO
import UniformTypeIdentifiers

public enum SpriteSheetLayout: String, CaseIterable, Codable, Sendable, Identifiable {
    case grid3x2
    case grid2x2

    public var id: String { rawValue }

    public var columns: Int {
        switch self {
        case .grid3x2: return 3
        case .grid2x2: return 2
        }
    }

    public var rows: Int { 2 }

    public var displayName: String {
        switch self {
        case .grid3x2: return "3×2 (6 Poses)"
        case .grid2x2: return "2×2 (4 Poses)"
        }
    }

    /// Ordered row-by-row from top-left to bottom-right.
    public var posesInOrder: [PetPose] {
        switch self {
        case .grid3x2:
            return [.idle, .walk1, .walk2, .happy, .petted, .sleeping]
        case .grid2x2:
            return [.idle, .walk1, .walk2, .sleeping]
        }
    }
}

public enum PetCharacterStyle: String, CaseIterable, Codable, Sendable, Identifiable {
    case photorealistic
    case studio3D
    case pixelArt

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .photorealistic: return "Photorealistic"
        case .studio3D: return "3D Character"
        case .pixelArt: return "Pixel Art"
        }
    }
}

/// Generates copy-ready prompts that users can paste into Gemini, ChatGPT, Claude, or any AI image generator
/// along with their pet photo to produce a clean, full-body multi-pose sprite sheet.
public enum SpriteSheetPromptBuilder {
    public static func prompt(
        style: PetCharacterStyle = .photorealistic,
        layout: SpriteSheetLayout = .grid3x2
    ) -> String {
        let styleDescription: String
        switch style {
        case .photorealistic:
            styleDescription = "ultra-realistic real-life studio photograph (NOT cartoon, NOT 3D render, NOT illustration), preserving exact real fur/feather texture, breed, markings, colors, eye color, and face"
        case .studio3D:
            styleDescription = "high-end Pixar-style 3D animated character with realistic soft fur/feather detail and warm studio lighting, faithfully matching the exact breed, markings, colors, and face of my pet"
        case .pixelArt:
            styleDescription = "crisp high-detail 64-bit pixel art desktop pet sprite with clean edges, faithfully matching the exact breed, markings, colors, and face of my pet"
        }

        let gridSpec: String
        switch layout {
        case .grid3x2:
            gridSpec = """
            Arrange exactly 6 equal-sized poses in a clean 3 columns × 2 rows grid (16:9 landscape aspect ratio):
            - Top-Left (Row 1, Col 1): Standing or sitting calmly alert, facing RIGHT, full body visible.
            - Top-Center (Row 1, Col 2): Mid-stride walking/trotting to the RIGHT (front-right leg forward, back-left leg extended), side profile.
            - Top-Right (Row 1, Col 3): Opposite walking/trotting stride to the RIGHT (front-left leg forward, back-right leg extended), side profile.
            - Bottom-Left (Row 2, Col 1): Playful excited pose facing RIGHT — joyfully hopping or batting playfully with a raised front paw as if chasing a ball, ears perked up (do NOT draw a ball, only the pet).
            - Bottom-Center (Row 2, Col 2): Happily eating/nibbling a treat on the ground facing RIGHT — head lowered slightly, contented happy eyes, enjoying food (do NOT draw a bowl or food prop, only the pet).
            - Bottom-Right (Row 2, Col 3): Curled up peacefully asleep on the floor, eyes closed, facing RIGHT.
            """
        case .grid2x2:
            gridSpec = """
            Arrange exactly 4 equal-sized poses in a clean 2 columns × 2 rows grid (1:1 square aspect ratio):
            - Top-Left: Standing or sitting calmly alert, facing RIGHT, full body visible.
            - Top-Right: Mid-stride walking to the RIGHT (front-right leg forward, back-left leg extended), side profile.
            - Bottom-Left: Opposite walking stride to the RIGHT (front-left leg forward, back-right leg extended), side profile.
            - Bottom-Right: Curled up peacefully asleep on the floor, eyes closed, facing RIGHT.
            """
        }

        return """
        Turn my pet in this photo into a desktop companion sprite sheet in \(styleDescription).

        IMPORTANT RULES:
        1. Even if my reference photo is cropped or only shows part of my pet, reconstruct the COMPLETE full body from head to paws/feet and tail naturally.
        2. Keep the exact same pet identity, proportions, and consistent size across every cell.
        3. Pure flat solid white background (#FFFFFF) everywhere — NO grid lines, NO borders, NO frames, NO text labels, NO numbers, NO floor shadows, NO props.
        4. Leave clean white breathing room around each pose so poses never touch or overlap each other.

        \(gridSpec)
        """
    }
}

public enum SpriteSheetError: Error, LocalizedError, Equatable {
    case unreadableImage
    case slicingFailed

    public var errorDescription: String? {
        switch self {
        case .unreadableImage:
            return "Could not read the sprite sheet image. Please choose a valid PNG, JPG, HEIC, or WebP file."
        case .slicingFailed:
            return "Failed to slice the sprite sheet into individual poses."
        }
    }
}

public struct SlicedSpriteSheet: Sendable {
    public let poses: [PetPose: Data]
    public let idlePNGData: Data

    public init(poses: [PetPose: Data], idlePNGData: Data) {
        self.poses = poses
        self.idlePNGData = idlePNGData
    }
}

/// Slices a grid-arranged multi-pose sprite sheet (3×2 or 2×2) into individual transparent PNG poses
/// using Apple Vision background removal on each cell.
public struct SpriteSheetSlicer: Sendable {
    private let processor: PetImageProcessor

    public init(maxDimension: CGFloat = 512) {
        self.processor = PetImageProcessor(maxDimension: maxDimension)
    }

    public func slice(
        imageData: Data,
        layout: SpriteSheetLayout,
        removeBackground: Bool = true
    ) throws -> SlicedSpriteSheet {
        guard !imageData.isEmpty,
              let source = CGImageSourceCreateWithData(imageData as CFData, nil),
              CGImageSourceGetCount(source) > 0,
              let cgImage = decodeFullImage(from: source)
        else {
            throw SpriteSheetError.unreadableImage
        }

        let cols = layout.columns
        let rows = layout.rows
        let cellW = CGFloat(cgImage.width) / CGFloat(cols)
        let cellH = CGFloat(cgImage.height) / CGFloat(rows)
        guard cellW >= 16, cellH >= 16 else {
            throw SpriteSheetError.slicingFailed
        }

        // Small 3% inset avoids accidental thin borders or divider lines drawn by AI generators
        let insetX = floor(cellW * 0.03)
        let insetY = floor(cellH * 0.03)

        let orderedPoses = layout.posesInOrder
        var results: [PetPose: Data] = [:]

        for row in 0..<rows {
            for col in 0..<cols {
                let index = row * cols + col
                guard index < orderedPoses.count else { continue }
                let pose = orderedPoses[index]

                // CGImage.cropping(to:) uses top-left origin: row 0 is the top row!
                let cropRect = CGRect(
                    x: floor(CGFloat(col) * cellW) + insetX,
                    y: floor(CGFloat(row) * cellH) + insetY,
                    width: max(8, floor(cellW) - insetX * 2),
                    height: max(8, floor(cellH) - insetY * 2)
                )

                guard let cellCG = cgImage.cropping(to: cropRect),
                      let cellRawPNG = encodePNG(cellCG)
                else {
                    continue
                }

                let processed = try processor.process(
                    imageData: cellRawPNG,
                    removeBackground: removeBackground
                )
                results[pose] = processed.pngData
            }
        }

        guard let idleData = results[.idle] ?? results.values.first else {
            throw SpriteSheetError.slicingFailed
        }

        return SlicedSpriteSheet(poses: results, idlePNGData: idleData)
    }

    private func decodeFullImage(from source: CGImageSource) -> CGImage? {
        let options: [CFString: Any] = [
            kCGImageSourceCreateThumbnailFromImageAlways: true,
            kCGImageSourceCreateThumbnailWithTransform: true,
            kCGImageSourceThumbnailMaxPixelSize: 2400,
            kCGImageSourceShouldCacheImmediately: true
        ]
        if let oriented = CGImageSourceCreateThumbnailAtIndex(source, 0, options as CFDictionary) {
            return oriented
        }
        return CGImageSourceCreateImageAtIndex(source, 0, nil)
    }

    private func encodePNG(_ cgImage: CGImage) -> Data? {
        let mutableData = NSMutableData()
        guard let dest = CGImageDestinationCreateWithData(
            mutableData,
            UTType.png.identifier as CFString,
            1,
            nil
        ) else { return nil }
        CGImageDestinationAddImage(dest, cgImage, nil)
        guard CGImageDestinationFinalize(dest) else { return nil }
        return mutableData as Data
    }
}
