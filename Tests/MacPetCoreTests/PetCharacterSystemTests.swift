import CoreGraphics
import Foundation
import ImageIO
import MacPetCore
import Testing
import UniformTypeIdentifiers

@Suite("PetCharacterSystem Tests")
struct PetCharacterSystemTests {
    @Test("PetStorage saves, loads, and cleans up multi-pose packs")
    func storagePosePackRoundTrip() throws {
        let tempDir = FileManager.default.temporaryDirectory
            .appendingPathComponent("MacPetPoseTests-\(UUID().uuidString)", isDirectory: true)
        defer { try? FileManager.default.removeItem(at: tempDir) }

        let storage = PetStorage(baseDirectory: tempDir)
        let basePNG = try makeSolidPNG(width: 64, height: 64)

        let created = try storage.addPet(
            name: "Luna",
            pngData: basePNG,
            backgroundRemoved: true
        )
        #expect(created.hasPosePack == false)

        let walkData = Data([0x89, 0x50, 0x4E, 0x47, 0x01])
        let sleepData = Data([0x89, 0x50, 0x4E, 0x47, 0x02])
        let updated = try storage.savePosePack(
            for: created.id,
            poses: [.walk1: walkData, .sleeping: sleepData]
        )
        #expect(updated.hasPosePack == true)
        #expect(storage.loadPoseImageData(for: updated, pose: .walk1) == walkData)
        #expect(storage.loadPoseImageData(for: updated, pose: .sleeping) == sleepData)
        #expect(storage.loadPoseImageData(for: updated, pose: .happy) == nil)

        let walkFile = updated.fileName(for: .walk1)!
        let walkURL = storage.imagesDirectory.appendingPathComponent(walkFile)
        #expect(FileManager.default.fileExists(atPath: walkURL.path))

        try storage.deletePet(id: created.id)
        #expect(!FileManager.default.fileExists(atPath: walkURL.path))
    }

    @Test("SpriteSheetPromptBuilder builds clear prompts for all styles and layouts")
    func spriteSheetPrompts() {
        let p1 = SpriteSheetPromptBuilder.prompt(style: .photorealistic, layout: .grid3x2)
        #expect(p1.contains("3 columns"))
        #expect(p1.localizedCaseInsensitiveContains("ultra-realistic"))
        #expect(p1.localizedCaseInsensitiveContains("NO grid lines"))

        let p2 = SpriteSheetPromptBuilder.prompt(style: .studio3D, layout: .grid2x2)
        #expect(p2.contains("2 columns"))
        #expect(p2.localizedCaseInsensitiveContains("Pixar"))

        let p3 = SpriteSheetPromptBuilder.prompt(style: .pixelArt, layout: .grid3x2)
        #expect(p3.localizedCaseInsensitiveContains("pixel art"))
    }

    @Test("SpriteSheetSlicer slices 3x2 and 2x2 grids into individual pose PNGs")
    func spriteSheetSlicing() throws {
        let slicer = SpriteSheetSlicer(maxDimension: 128)
        let sheet3x2 = try makeSolidPNG(width: 300, height: 200)
        let sliced3x2 = try slicer.slice(imageData: sheet3x2, layout: .grid3x2, removeBackground: false)
        #expect(sliced3x2.poses.count == 6)
        #expect(sliced3x2.poses[.idle] != nil)
        #expect(sliced3x2.poses[.walk1] != nil)
        #expect(sliced3x2.poses[.walk2] != nil)
        #expect(sliced3x2.poses[.happy] != nil)
        #expect(sliced3x2.poses[.petted] != nil)
        #expect(sliced3x2.poses[.sleeping] != nil)

        let sheet2x2 = try makeSolidPNG(width: 200, height: 200)
        let sliced2x2 = try slicer.slice(imageData: sheet2x2, layout: .grid2x2, removeBackground: false)
        #expect(sliced2x2.poses.count == 4)
        #expect(sliced2x2.poses[.idle] != nil)
        #expect(sliced2x2.poses[.sleeping] != nil)
    }

    private func makeSolidPNG(width: Int, height: Int) throws -> Data {
        let colorSpace = CGColorSpace(name: CGColorSpace.sRGB)!
        let ctx = CGContext(
            data: nil,
            width: width,
            height: height,
            bitsPerComponent: 8,
            bytesPerRow: width * 4,
            space: colorSpace,
            bitmapInfo: CGImageAlphaInfo.premultipliedLast.rawValue
        )!
        ctx.setFillColor(CGColor(srgbRed: 0.7, green: 0.5, blue: 0.3, alpha: 1.0))
        ctx.fill(CGRect(x: 0, y: 0, width: width, height: height))
        let cgImage = ctx.makeImage()!

        let data = NSMutableData()
        let dest = CGImageDestinationCreateWithData(data, UTType.png.identifier as CFString, 1, nil)!
        CGImageDestinationAddImage(dest, cgImage, nil)
        CGImageDestinationFinalize(dest)
        return data as Data
    }
}
