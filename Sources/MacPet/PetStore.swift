import AppKit
import Combine
import Foundation
import MacPetCore

/// Central observable state for MacPet, bridging local persistence, sprite sheet slicing, and UI.
@MainActor
final class PetStore: ObservableObject {
    @Published private(set) var profiles: [PetProfile]
    @Published var settings: PetSettings {
        didSet {
            if settings != oldValue {
                persistSettings()
                onSettingsChanged?(settings)
            }
        }
    }
    @Published private(set) var activePetImage: NSImage
    @Published private(set) var activeCharacterAsset: PetCharacterAsset
    @Published var isProcessingUpload: Bool = false
    @Published var statusMessage: String?
    @Published var errorMessage: String?

    let storage: PetStorage
    private let spriteSlicer = SpriteSheetSlicer(maxDimension: 512)
    private let defaultCatImage: NSImage
    private var imageCache: [UUID: NSImage] = [:]
    private var assetCache: [UUID: PetCharacterAsset] = [:]

    var onSettingsChanged: ((PetSettings) -> Void)?
    var onActiveCharacterChanged: ((PetCharacterAsset) -> Void)?

    init(storage: PetStorage = PetStorage()) {
        self.storage = storage
        let loadedProfiles = storage.loadProfiles()
        var loadedSettings = storage.loadSettings()

        if !loadedProfiles.contains(where: { $0.id == loadedSettings.selectedPetID }) {
            loadedSettings.selectedPetID = PetProfile.builtInDefaultID
        }

        let fallbackCat = DefaultPetRenderer.renderDefaultCat()
        let fallbackAsset = PetCharacterAsset(baseImage: fallbackCat, poseImages: [:])

        self.defaultCatImage = fallbackCat
        self.profiles = loadedProfiles
        self.settings = loadedSettings
        self.activePetImage = fallbackCat
        self.activeCharacterAsset = fallbackAsset

        let resolvedAsset = resolveCharacterAsset(for: selectedProfile)
        self.activeCharacterAsset = resolvedAsset
        self.activePetImage = resolvedAsset.poseImages[.idle] ?? resolvedAsset.baseImage
    }

    var selectedProfile: PetProfile {
        profiles.first(where: { $0.id == settings.selectedPetID }) ?? PetProfile.builtInDefault
    }

    func selectPet(_ profile: PetProfile) {
        settings.selectedPetID = profile.id
        var active = settings.resolvedActivePetIDs
        if !active.contains(profile.id) {
            if active.count <= 1 {
                active = [profile.id]
            } else {
                active.append(profile.id)
            }
            settings.activePetIDs = active
        }
        let asset = resolveCharacterAsset(for: profile)
        activeCharacterAsset = asset
        activePetImage = asset.poseImages[.idle] ?? asset.baseImage
        onActiveCharacterChanged?(asset)
    }

    func isActiveOnDesktop(_ profile: PetProfile) -> Bool {
        settings.resolvedActivePetIDs.contains(profile.id)
    }

    func toggleDesktopPresence(_ profile: PetProfile) {
        var active = settings.resolvedActivePetIDs
        if let idx = active.firstIndex(of: profile.id) {
            guard active.count > 1 else { return }
            active.remove(at: idx)
            if settings.selectedPetID == profile.id, let first = active.first {
                settings.selectedPetID = first
            }
        } else {
            active.append(profile.id)
            settings.selectedPetID = profile.id
        }
        settings.activePetIDs = active
        let asset = resolveCharacterAsset(for: selectedProfile)
        activeCharacterAsset = asset
        activePetImage = asset.poseImages[.idle] ?? asset.baseImage
        onActiveCharacterChanged?(asset)
    }

    func characterAsset(for profile: PetProfile) -> PetCharacterAsset {
        resolveCharacterAsset(for: profile)
    }

    func exportPetArchive(for profile: PetProfile, to url: URL) {
        do {
            let data = try MacPetArchive.exportData(for: profile, storage: storage)
            try data.write(to: url, options: .atomic)
            statusMessage = "Exported \(profile.name) to \(url.lastPathComponent)!"
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    func importPetArchive(from url: URL) async {
        guard !isProcessingUpload else { return }
        isProcessingUpload = true
        errorMessage = nil

        let storage = self.storage
        do {
            let imported = try await Task.detached(priority: .userInitiated) {
                let didAccess = url.startAccessingSecurityScopedResource()
                defer {
                    if didAccess { url.stopAccessingSecurityScopedResource() }
                }
                let data = try Data(contentsOf: url)
                return try MacPetArchive.importData(data, into: storage)
            }.value

            profiles = storage.loadProfiles()
            selectPet(imported)
            statusMessage = "Imported \(imported.name) from .macpet archive!"
        } catch {
            errorMessage = error.localizedDescription
        }

        isProcessingUpload = false
    }

    func image(for profile: PetProfile) -> NSImage {
        let asset = resolveCharacterAsset(for: profile)
        return asset.poseImages[.idle] ?? asset.baseImage
    }

    func poseImages(for profile: PetProfile) -> [PetPose: NSImage] {
        resolveCharacterAsset(for: profile).poseImages
    }

    /// Imports a multi-pose sprite sheet (4×2, 4×3, 3×2, or 2×2), slices each pose, removes backgrounds on-device with Apple Vision,
    /// and immediately launches the animated multi-pose pet on the desktop.
    func importSpriteSheet(from url: URL, layout: SpriteSheetLayout, customName: String?) async {
        guard !isProcessingUpload else { return }
        isProcessingUpload = true
        errorMessage = nil
        statusMessage = "Slicing \(layout.posesInOrder.count) poses and removing backgrounds…"

        let slicer = self.spriteSlicer
        let removeBg = settings.autoRemoveBackground

        do {
            let sliced = try await Task.detached(priority: .userInitiated) {
                let didAccess = url.startAccessingSecurityScopedResource()
                defer {
                    if didAccess {
                        url.stopAccessingSecurityScopedResource()
                    }
                }
                let rawData = try Data(contentsOf: url)
                return try slicer.slice(imageData: rawData, layout: layout, removeBackground: removeBg)
            }.value

            let fallbackName = url.deletingPathExtension().lastPathComponent
            try finishSpriteSheetImport(
                sliced: sliced,
                suggestedName: fallbackName,
                customName: customName
            )
        } catch {
            errorMessage = error.localizedDescription
            statusMessage = nil
        }

        isProcessingUpload = false
    }

    func importSpriteSheet(
        imageData: Data,
        layout: SpriteSheetLayout,
        suggestedName: String = "My Pet",
        customName: String?
    ) async {
        guard !isProcessingUpload else { return }
        isProcessingUpload = true
        errorMessage = nil
        statusMessage = "Slicing \(layout.posesInOrder.count) poses and removing backgrounds…"

        let slicer = self.spriteSlicer
        let removeBg = settings.autoRemoveBackground

        do {
            let sliced = try await Task.detached(priority: .userInitiated) {
                try slicer.slice(imageData: imageData, layout: layout, removeBackground: removeBg)
            }.value

            try finishSpriteSheetImport(
                sliced: sliced,
                suggestedName: suggestedName,
                customName: customName
            )
        } catch {
            errorMessage = error.localizedDescription
            statusMessage = nil
        }

        isProcessingUpload = false
    }

    private func finishSpriteSheetImport(
        sliced: SlicedSpriteSheet,
        suggestedName: String,
        customName: String?
    ) throws {
        let nameToUse: String
        if let customName, !customName.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty {
            nameToUse = customName
        } else {
            let trimmedFallback = suggestedName.trimmingCharacters(in: .whitespacesAndNewlines)
            nameToUse = trimmedFallback.isEmpty ? "My Pet" : trimmedFallback
        }

        let created = try storage.addPet(
            name: nameToUse,
            pngData: sliced.idlePNGData,
            backgroundRemoved: settings.autoRemoveBackground
        )

        let updated = try storage.savePosePack(
            for: created.id,
            poses: sliced.poses
        )

        imageCache.removeValue(forKey: updated.id)
        assetCache.removeValue(forKey: updated.id)
        profiles = storage.loadProfiles()
        selectPet(updated)
        statusMessage = "Imported \(updated.name) with \(sliced.poses.count) animated poses!"
    }

    func deletePet(_ profile: PetProfile) {
        guard !profile.isBuiltIn else { return }
        do {
            try storage.deletePet(id: profile.id)
            imageCache.removeValue(forKey: profile.id)
            assetCache.removeValue(forKey: profile.id)
            profiles = storage.loadProfiles()
            var active = settings.resolvedActivePetIDs.filter { $0 != profile.id }
            if active.isEmpty {
                active = [PetProfile.builtInDefaultID]
            }
            settings.activePetIDs = active
            if settings.selectedPetID == profile.id {
                let fallback = profiles.first(where: { $0.id == active[0] }) ?? PetProfile.builtInDefault
                selectPet(fallback)
            } else {
                onActiveCharacterChanged?(activeCharacterAsset)
            }
            statusMessage = "Removed \(profile.name)."
            errorMessage = nil
        } catch {
            errorMessage = error.localizedDescription
        }
    }

    private func resolveCharacterAsset(for profile: PetProfile) -> PetCharacterAsset {
        if let cached = assetCache[profile.id] {
            return cached
        }

        let baseImage = resolveBaseImage(for: profile)
        var loadedPoses: [PetPose: NSImage] = [:]
        if profile.hasPosePack {
            for pose in PetPose.allCases {
                if let data = storage.loadPoseImageData(for: profile, pose: pose),
                   let img = NSImage(data: data) {
                    loadedPoses[pose] = img
                }
            }
        }

        let asset = PetCharacterAsset(baseImage: baseImage, poseImages: loadedPoses)
        assetCache[profile.id] = asset
        return asset
    }

    private func resolveBaseImage(for profile: PetProfile) -> NSImage {
        if profile.isBuiltIn {
            return defaultCatImage
        }
        if let cached = imageCache[profile.id] {
            return cached
        }
        if let data = storage.loadImageData(for: profile),
           let image = NSImage(data: data) {
            imageCache[profile.id] = image
            return image
        }
        return defaultCatImage
    }

    private func persistSettings() {
        try? storage.saveSettings(settings)
    }
}
