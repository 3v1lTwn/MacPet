import Foundation

/// Discrete character animation poses sliced from a user's multi-pose sprite sheet.
public enum PetPose: String, CaseIterable, Codable, Sendable, Identifiable {
    case idle
    case walk1
    case walk2
    case happy
    case petted
    case sleeping

    public var id: String { rawValue }

    public var displayName: String {
        switch self {
        case .idle: return "Idle"
        case .walk1: return "Walk A"
        case .walk2: return "Walk B"
        case .happy: return "Play / Happy"
        case .petted: return "Eat / Treat"
        case .sleeping: return "Sleeping"
        }
    }
}

/// Represents a pet saved in MacPet.
public struct PetProfile: Codable, Identifiable, Equatable, Sendable {
    public let id: UUID
    public var name: String
    /// Primary thumbnail/base PNG file name stored in the MacPet images directory. `nil` for the built-in default pet.
    public var imageFileName: String?
    /// Sliced animation pose PNG filenames keyed by `PetPose.rawValue`.
    public var poseFileNames: [String: String]?
    public var createdAt: Date
    public var isBuiltIn: Bool
    public var backgroundRemoved: Bool

    public init(
        id: UUID = UUID(),
        name: String,
        imageFileName: String? = nil,
        poseFileNames: [String: String]? = nil,
        createdAt: Date = Date(),
        isBuiltIn: Bool = false,
        backgroundRemoved: Bool = true
    ) {
        self.id = id
        self.name = name
        self.imageFileName = imageFileName
        self.poseFileNames = poseFileNames
        self.createdAt = createdAt
        self.isBuiltIn = isBuiltIn
        self.backgroundRemoved = backgroundRemoved
    }

    public var hasPosePack: Bool {
        guard let poseFileNames else { return false }
        return !poseFileNames.isEmpty
    }

    public func fileName(for pose: PetPose) -> String? {
        poseFileNames?[pose.rawValue]
    }

    public static let builtInDefaultID = UUID(uuidString: "00000000-0000-0000-0000-000000000001")!

    public static var builtInDefault: PetProfile {
        PetProfile(
            id: builtInDefaultID,
            name: "Mochi",
            imageFileName: nil,
            poseFileNames: nil,
            createdAt: Date(timeIntervalSince1970: 0),
            isBuiltIn: true,
            backgroundRemoved: true
        )
    }
}
