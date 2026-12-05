import AppKit
import MacPetCore
import ServiceManagement
import SwiftUI
import UniformTypeIdentifiers

struct PetManagerView: View {
    @ObservedObject var store: PetStore
    var onToggleSleep: () -> Void
    var onSpawnToy: (PetToyKind) -> Void

    @State private var selectedStyle: PetCharacterStyle = .photorealistic
    private let standardLayout: SpriteSheetLayout = .grid4x3
    @State private var showPromptPreview: Bool = false
    @State private var copiedPromptRecently: Bool = false
    @State private var launchAtLogin: Bool = (SMAppService.mainApp.status == .enabled)

    @State private var petNameInput: String = ""
    @State private var isDropTargeted: Bool = false

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 18) {
                headerSection
                spriteSheetCreatorSection
                activePetPosesSection
                savedPetsSection
                behaviorSection
                tipsSection
            }
            .padding(20)
        }
        .frame(minWidth: 540, minHeight: 650)
    }

    // MARK: - Header

    private var headerSection: some View {
        HStack(spacing: 16) {
            ZStack {
                RoundedRectangle(cornerRadius: 14)
                    .fill(Color.secondary.opacity(0.12))
                    .frame(width: 76, height: 76)
                Image(nsImage: store.activePetImage)
                    .resizable()
                    .scaledToFit()
                    .frame(width: 64, height: 64)
            }

            VStack(alignment: .leading, spacing: 4) {
                Text("MacPet Studio")
                    .font(.title2.bold())
                Text("Active pet: \(store.selectedProfile.name)")
                    .font(.subheadline)
                    .foregroundStyle(.secondary)
                HStack(spacing: 8) {
                    Toggle("Visible", isOn: $store.settings.isVisible)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                    Toggle("Living Mode", isOn: $store.settings.isAutonomousLivingEnabled)
                        .toggleStyle(.switch)
                        .controlSize(.small)
                        .help("Auto-play with toys and hop onto open windows")
                }

                HStack(spacing: 8) {
                    Button("Sleep / Wake") {
                        onToggleSleep()
                    }
                    .controlSize(.small)
                    Button("🎾 Ball") {
                        onSpawnToy(.ball)
                    }
                    .controlSize(.small)
                    Button("🦴 Treat") {
                        onSpawnToy(.treat)
                    }
                    .controlSize(.small)
                }
            }
            Spacer()
        }
    }

    // MARK: - Sprite Sheet Creator

    private var spriteSheetCreatorSection: some View {
        GroupBox("Create Your Animated Desktop Pet (Free • Zero API Keys)") {
            VStack(alignment: .leading, spacing: 14) {
                // Step 1: Pick Style, Copy Prompt & Open Any AI Tool
                VStack(alignment: .leading, spacing: 10) {
                    Text("1. Choose style, copy the 12-pose prompt & generate in any AI tool")
                        .font(.subheadline.weight(.semibold))

                    HStack(spacing: 10) {
                        Picker("Style", selection: $selectedStyle) {
                            ForEach(PetCharacterStyle.allCases) { style in
                                Text(style.displayName).tag(style)
                            }
                        }
                        .pickerStyle(.segmented)
                        .labelsHidden()

                        Button(showPromptPreview ? "Hide Prompt" : "View Prompt") {
                            showPromptPreview.toggle()
                        }
                        .buttonStyle(.link)
                        .font(.caption)
                        .fixedSize()
                    }

                    HStack(spacing: 8) {
                        Button {
                            copyPromptToClipboard()
                        } label: {
                            Label(
                                copiedPromptRecently ? "Copied!" : "Copy Prompt",
                                systemImage: copiedPromptRecently ? "checkmark" : "doc.on.doc"
                            )
                        }
                        .buttonStyle(.borderedProminent)
                        .fixedSize()

                        Button {
                            openExternalURL("https://gemini.google.com")
                        } label: {
                            Label("Gemini", systemImage: "arrow.up.right.square")
                        }
                        .fixedSize()

                        Button {
                            openExternalURL("https://chatgpt.com")
                        } label: {
                            Label("ChatGPT", systemImage: "arrow.up.right.square")
                        }
                        .fixedSize()

                        Button {
                            openExternalURL("https://claude.ai")
                        } label: {
                            Label("Claude", systemImage: "arrow.up.right.square")
                        }
                        .fixedSize()

                        Spacer(minLength: 0)
                    }

                    if showPromptPreview {
                        ScrollView {
                            Text(SpriteSheetPromptBuilder.prompt(style: selectedStyle, layout: standardLayout))
                                .font(.system(.caption, design: .monospaced))
                                .textSelection(.enabled)
                                .frame(maxWidth: .infinity, alignment: .leading)
                                .padding(8)
                        }
                        .frame(maxHeight: 115)
                        .background(
                            RoundedRectangle(cornerRadius: 8)
                                .fill(Color.secondary.opacity(0.08))
                        )
                    }
                }

                Divider()

                // Step 2: Drop the generated sprite sheet
                VStack(alignment: .leading, spacing: 8) {
                    Text("2. Upload your pet photo + prompt to your AI, then drop the result below")
                        .font(.subheadline.weight(.semibold))

                    HStack(spacing: 10) {
                        TextField("Pet name (optional)", text: $petNameInput)
                            .textFieldStyle(.roundedBorder)

                        Button {
                            openFilePicker()
                        } label: {
                            Label("Choose Sprite Sheet…", systemImage: "square.grid.3x2")
                        }
                        .disabled(store.isProcessingUpload)
                    }

                    Toggle("Automatically remove white background (Apple Vision)", isOn: $store.settings.autoRemoveBackground)
                        .font(.caption)

                    ZStack {
                        RoundedRectangle(cornerRadius: 12)
                            .strokeBorder(
                                isDropTargeted ? Color.accentColor : Color.secondary.opacity(0.35),
                                style: StrokeStyle(lineWidth: 2, dash: [6])
                            )
                            .background(
                                RoundedRectangle(cornerRadius: 12)
                                    .fill(isDropTargeted ? Color.accentColor.opacity(0.08) : Color.clear)
                            )
                            .frame(height: 92)

                        if store.isProcessingUpload {
                            HStack(spacing: 10) {
                                ProgressView()
                                    .controlSize(.small)
                                Text("Slicing 12 poses & removing background…")
                                    .foregroundStyle(.secondary)
                            }
                        } else {
                            VStack(spacing: 4) {
                                Image(systemName: "square.grid.3x2.fill")
                                    .font(.title2)
                                    .foregroundStyle(.secondary)
                                Text("Drop your 12-pose (4×3) sprite sheet here (PNG, JPG, HEIC, WebP)")
                                    .font(.callout)
                                    .foregroundStyle(.primary)
                                Text("MacPet slices all 12 poses on-device with zero cloud uploads")
                                    .font(.caption)
                                    .foregroundStyle(.secondary)
                            }
                        }
                    }
                    .onDrop(of: [.fileURL, .image], isTargeted: $isDropTargeted) { providers in
                        handleDrop(providers: providers)
                    }
                }

                if let status = store.statusMessage {
                    Label(status, systemImage: "checkmark.circle.fill")
                        .font(.caption)
                        .foregroundStyle(.green)
                }

                if let error = store.errorMessage {
                    Label(error, systemImage: "exclamationmark.triangle.fill")
                        .font(.caption)
                        .foregroundStyle(.red)
                }
            }
            .padding(10)
        }
    }

    // MARK: - Active Pet Poses

    @ViewBuilder
    private var activePetPosesSection: some View {
        let profile = store.selectedProfile
        let poses = store.poseImages(for: profile)

        if !poses.isEmpty {
            GroupBox("\(profile.name)'s Animated Poses (\(poses.count))") {
                ScrollView(.horizontal, showsIndicators: false) {
                    HStack(spacing: 10) {
                        ForEach(PetPose.allCases) { pose in
                            if let img = poses[pose] {
                                VStack(spacing: 4) {
                                    ZStack {
                                        RoundedRectangle(cornerRadius: 10)
                                            .fill(Color.secondary.opacity(0.08))
                                            .frame(width: 64, height: 64)
                                        Image(nsImage: img)
                                            .resizable()
                                            .scaledToFit()
                                            .frame(width: 54, height: 54)
                                    }
                                    Text(pose.displayName)
                                        .font(.caption2)
                                        .foregroundStyle(.secondary)
                                }
                            }
                        }
                    }
                    .padding(6)
                }
            }
        }
    }

    // MARK: - Saved Pets

    private var savedPetsSection: some View {
        GroupBox {
            VStack(alignment: .leading, spacing: 10) {
                HStack {
                    Text("Click a pet to focus it • Use the desktop toggle to show multiple pets at once")
                        .font(.caption)
                        .foregroundStyle(.secondary)
                    Spacer()
                    Button {
                        openArchiveImportPanel()
                    } label: {
                        Label("Import .macpet…", systemImage: "square.and.arrow.down")
                    }
                    .controlSize(.small)
                }

                LazyVGrid(
                    columns: [GridItem(.adaptive(minimum: 118), spacing: 12)],
                    spacing: 12
                ) {
                    ForEach(store.profiles) { profile in
                        petCard(for: profile)
                    }
                }
            }
            .padding(8)
        } label: {
            Text("Your Pets (\(store.profiles.count)) • \(store.settings.resolvedActivePetIDs.count) on Desktop")
        }
    }

    private func petCard(for profile: PetProfile) -> some View {
        let isOnDesktop = store.isActiveOnDesktop(profile)

        return VStack(spacing: 6) {
            ZStack(alignment: .topTrailing) {
                Image(nsImage: store.image(for: profile))
                    .resizable()
                    .scaledToFit()
                    .frame(width: 64, height: 64)
                    .padding(6)

                if !profile.isBuiltIn {
                    HStack(spacing: 4) {
                        Button {
                            openArchiveExportPanel(for: profile)
                        } label: {
                            Image(systemName: "square.and.arrow.up.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Export \(profile.name) as .macpet")

                        Button {
                            store.deletePet(profile)
                        } label: {
                            Image(systemName: "xmark.circle.fill")
                                .foregroundStyle(.secondary)
                        }
                        .buttonStyle(.plain)
                        .help("Remove \(profile.name)")
                    }
                }
            }

            Text(profile.name)
                .font(.caption.weight(isOnDesktop ? .semibold : .regular))
                .lineLimit(1)

            HStack(spacing: 4) {
                Text(profile.hasPosePack ? "Animated" : "Built-in")
                    .font(.system(size: 9, weight: .medium))
                    .padding(.horizontal, 6)
                    .padding(.vertical, 2)
                    .background(
                        Capsule()
                            .fill(profile.hasPosePack ? Color.purple.opacity(0.16) : Color.secondary.opacity(0.12))
                    )
                    .foregroundStyle(profile.hasPosePack ? .purple : .secondary)

                Button {
                    store.toggleDesktopPresence(profile)
                } label: {
                    Image(systemName: isOnDesktop ? "checkmark.circle.fill" : "plus.circle")
                        .font(.caption)
                        .foregroundStyle(isOnDesktop ? Color.accentColor : Color.secondary)
                }
                .buttonStyle(.plain)
                .help(isOnDesktop ? "Remove from desktop" : "Also show on desktop")
            }
        }
        .padding(8)
        .frame(maxWidth: .infinity)
        .background(
            RoundedRectangle(cornerRadius: 10)
                .fill(isOnDesktop ? Color.accentColor.opacity(0.14) : Color.secondary.opacity(0.07))
        )
        .overlay(
            RoundedRectangle(cornerRadius: 10)
                .stroke(isOnDesktop ? Color.accentColor : Color.clear, lineWidth: 1.5)
        )
        .contentShape(Rectangle())
        .onTapGesture {
            store.selectPet(profile)
        }
    }

    // MARK: - Behavior & Appearance

    private var behaviorSection: some View {
        GroupBox("Behavior & Appearance") {
            VStack(alignment: .leading, spacing: 14) {
                Picker("Movement Mode", selection: $store.settings.behaviorMode) {
                    ForEach(PetBehaviorMode.allCases) { mode in
                        Text(mode.displayName).tag(mode)
                    }
                }
                .pickerStyle(.segmented)

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Pet Size")
                        Spacer()
                        Text("\(Int(store.settings.petSize)) pt")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Slider(
                        value: $store.settings.petSize,
                        in: PetSettings.minPetSize...PetSettings.maxPetSize,
                        step: 4
                    )
                }

                VStack(alignment: .leading, spacing: 4) {
                    HStack {
                        Text("Walking Speed")
                        Spacer()
                        Text("\(Int(store.settings.movementSpeed)) pt/s")
                            .foregroundStyle(.secondary)
                            .monospacedDigit()
                    }
                    Slider(
                        value: $store.settings.movementSpeed,
                        in: PetSettings.minSpeed...PetSettings.maxSpeed,
                        step: 10
                    )
                }

                Toggle("Living Mode (auto-play with toys & hop onto windows)", isOn: $store.settings.isAutonomousLivingEnabled)
                Toggle("Perch & walk on top of open windows", isOn: $store.settings.isPerchOnWindowsEnabled)
                Toggle("Trackpad haptic feedback on click, petting & landing", isOn: $store.settings.isHapticsEnabled)
                Toggle("Show heart & sleep particles", isOn: $store.settings.showParticles)
                Toggle("Launch MacPet at login", isOn: Binding(
                    get: { launchAtLogin },
                    set: { newValue in
                        updateLaunchAtLogin(enabled: newValue)
                    }
                ))
            }
            .padding(8)
        }
    }

    // MARK: - Tips

    private var tipsSection: some View {
        HStack(spacing: 12) {
            Image(systemName: "cursorarrow.click.2")
                .foregroundStyle(.secondary)
            Text("Mouse tips: Click your pet to make it hop • Rub your mouse over it to pet it • Drag & toss anywhere on screen • Right-click for quick actions.")
                .font(.caption)
                .foregroundStyle(.secondary)
        }
        .padding(.horizontal, 4)
    }

    // MARK: - Helpers

    private func openExternalURL(_ string: String) {
        if let url = URL(string: string) {
            NSWorkspace.shared.open(url)
        }
    }

    private func copyPromptToClipboard() {
        let prompt = SpriteSheetPromptBuilder.prompt(style: selectedStyle, layout: standardLayout)
        let pb = NSPasteboard.general
        pb.clearContents()
        pb.setString(prompt, forType: .string)
        copiedPromptRecently = true
        Task {
            try? await Task.sleep(for: .seconds(2.2))
            copiedPromptRecently = false
        }
    }

    private func updateLaunchAtLogin(enabled: Bool) {
        do {
            if enabled {
                try SMAppService.mainApp.register()
            } else {
                try SMAppService.mainApp.unregister()
            }
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
        } catch {
            launchAtLogin = (SMAppService.mainApp.status == .enabled)
            store.errorMessage = "Launch at login requires running MacPet.app from Applications."
        }
    }

    private func openArchiveExportPanel(for profile: PetProfile) {
        let panel = NSSavePanel()
        panel.title = "Export \(profile.name)"
        panel.nameFieldStringValue = "\(profile.name).macpet"
        panel.allowedContentTypes = [UTType(filenameExtension: "macpet") ?? .data]
        if panel.runModal() == .OK, let url = panel.url {
            store.exportPetArchive(for: profile, to: url)
        }
    }

    private func openArchiveImportPanel() {
        let panel = NSOpenPanel()
        panel.title = "Import .macpet Character"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [UTType(filenameExtension: "macpet") ?? .json, .data]
        if panel.runModal() == .OK, let url = panel.url {
            Task {
                await store.importPetArchive(from: url)
            }
        }
    }

    private func openFilePicker() {
        let panel = NSOpenPanel()
        panel.title = "Choose a Sprite Sheet Image"
        panel.canChooseFiles = true
        panel.canChooseDirectories = false
        panel.allowsMultipleSelection = false
        panel.allowedContentTypes = [.image, .png, .jpeg, .heic, .webP, .tiff, .gif]

        if panel.runModal() == .OK, let url = panel.url {
            let name = petNameInput
            petNameInput = ""
            let layout = standardLayout
            Task {
                await store.importSpriteSheet(from: url, layout: layout, customName: name)
            }
        }
    }

    private func handleDrop(providers: [NSItemProvider]) -> Bool {
        guard !store.isProcessingUpload else { return false }
        let layout = standardLayout

        if let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.fileURL.identifier) }) {
            let name = petNameInput
            provider.loadItem(forTypeIdentifier: UTType.fileURL.identifier, options: nil) { item, _ in
                let url: URL?
                if let data = item as? Data {
                    url = URL(dataRepresentation: data, relativeTo: nil)
                } else if let nsURL = item as? URL {
                    url = nsURL
                } else {
                    url = nil
                }

                guard let fileURL = url else { return }
                Task { @MainActor in
                    petNameInput = ""
                    await store.importSpriteSheet(from: fileURL, layout: layout, customName: name)
                }
            }
            return true
        }

        if let provider = providers.first(where: { $0.hasItemConformingToTypeIdentifier(UTType.image.identifier) }) {
            let name = petNameInput
            let suggested = provider.suggestedName ?? "My Pet"
            provider.loadDataRepresentation(forTypeIdentifier: UTType.image.identifier) { data, _ in
                guard let imageData = data, !imageData.isEmpty else { return }
                Task { @MainActor in
                    petNameInput = ""
                    await store.importSpriteSheet(
                        imageData: imageData,
                        layout: layout,
                        suggestedName: suggested,
                        customName: name
                    )
                }
            }
            return true
        }

        return false
    }
}
