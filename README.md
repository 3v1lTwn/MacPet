# MacPet 🐾

**Turn your real pet into an animated, interactive macOS desktop companion — 100% free, 100% offline, and zero API keys required.**

<p align="center">
  <a href="https://github.com/3v1lTwn/MacPet/releases/latest">
    <img src="https://img.shields.io/badge/Download-MacPet.app%20(macOS%2014%2B)-007AFF?style=for-the-badge&logo=apple&logoColor=white" alt="Download MacPet.app" />
  </a>
  <a href="https://github.com/sponsors/3v1lTwn">
    <img src="https://img.shields.io/badge/Sponsor-GitHub%20Sponsors-EA4AAA?style=for-the-badge&logo=githubsponsors&logoColor=white" alt="GitHub Sponsors" />
  </a>
  <a href="https://buymeacoffee.com/3v1lTwn">
    <img src="https://img.shields.io/badge/Buy%20Me%20a%20Coffee-Support-FFDD00?style=for-the-badge&logo=buymeacoffee&logoColor=black" alt="Buy Me a Coffee" />
  </a>
</p>

<p align="center">
  <a href="https://github.com/3v1lTwn/MacPet/actions/workflows/ci.yml">
    <img src="https://github.com/3v1lTwn/MacPet/actions/workflows/ci.yml/badge.svg" alt="CI" />
  </a>
  <img src="https://img.shields.io/badge/macOS-14.0%2B-black?logo=apple" alt="macOS 14.0+" />
  <img src="https://img.shields.io/badge/Swift-6.0-F05138?logo=swift&logoColor=white" alt="Swift 6.0" />
  <img src="https://img.shields.io/badge/API%20Keys-None-22c55e" alt="Zero API Keys" />
  <img src="https://img.shields.io/badge/License-MIT-blue" alt="MIT License" />
</p>

<p align="center">
  <img src="docs/demo.gif" alt="MacPet macOS Desktop Demo" width="760" />
</p>

MacPet is a lightweight, native Swift macOS menu bar app that lets you bring your own cat, dog, bird, or any pet onto your desktop. Generate a multi-pose sprite sheet of your pet using any free AI tool you already have (**Gemini**, **ChatGPT**, **Claude**, etc.), drop the image into MacPet, and watch it automatically slice every pose, remove the background on-device with Apple Vision, and walk, hop, sleep, and interact with your mouse across your screen.

---

## ✨ Features

- **Zero API Keys & 100% Offline**: No accounts, no API keys, no subscriptions, and **zero network requests** inside the app. Everything runs natively on your Mac.
- **Works with Any AI Image Generator**: Built-in 1-click prompt generator designed for **Gemini**, **ChatGPT**, **Claude**, or any AI tool that supports image-to-image generation.
- **3 Visual Styles**: Generate your pet as **Photorealistic**, **3D Character (Pixar-style)**, or **Pixel Art** while keeping their exact fur/feather colors, markings, and face.
- **Automatic On-Device Slicing & 12-Pose Animation**: Uses Apple Vision (`VNGenerateForegroundInstanceMaskRequest`) to cleanly isolate every pose from the standard **`4×3` (12-Pose)** sprite sheet (Walk 1–4, Run 1–2, Jump, Idle Alert, Idle, Play, Eat, Sleeping — with backward support for `4×2`, `3×2`, and `2×2`), with shared body-height scaling, 100%-opacity crossfade blending, and distance-driven gait phase (zero foot sliding or moonwalking).
- **Interactive Desktop Companion**:
  | Gesture | Reaction |
  |---|---|
  | **Click** | Makes your pet hop happily with floating hearts |
  | **Rub / Hover Back & Forth** | Pets your companion (supports 120Hz ProMotion displays!) |
  | **Drag & Toss** | Pick your pet up across single or multi-monitor setups and toss them — they fall with gravity and land with squash-and-stretch |
  | **Follow Mouse Mode** | Playfully trots toward your cursor while stopping at a polite distance so it never blocks your clicks |
  | **Right-Click** | Quick context menu (Studio, movement mode, nap/wake, hide, quit) |
- **Living Mode, Smart Window Climbing & Occlusion**: Toggle **Living Mode** in the top bar and watch your pet come alive — it leaps onto floating window corners, climbs up their edges onto title bars, walks across visible foreground windows (automatically ignoring hidden background windows), and hops back down whenever a toy, treat, or cursor calls it below.
- **Seamless Multi-Monitor Crossing**: Pets walk naturally from one display to another across multi-monitor setups without needing to drag them.
- **Throwable Toys & Biscuit Treats**: Throw a shaded bouncing tennis ball (`🎾`) — grab and toss it with your mouse off open windows — or drop a biscuit treat (`🦴`) from the menu bar, Studio, or right-click menu.
- **Multi-Pet Desktop Mode**: Have more than one pet? Show multiple pets on your desktop simultaneously, each roaming independently.
- **Trackpad Haptics & Launch at Login**: Subtle MacBook trackpad haptic feedback on click, petting, and landing, plus native macOS Launch at Login (`SMAppService`).
- **Shareable `.macpet` Archives**: Export any animated pet as a single `.macpet` file to share with friends or the community, and import `.macpet` files in one click.
- **Menu Bar App (`LSUIElement`)**: Lives quietly in your macOS menu bar (`pawprint.fill`) without cluttering the Dock, and floats cleanly across Spaces and full-screen apps.
- **Multiple Pets & Persistence**: Save as many pets as you like, switch between them anytime, and customize pet size, walking speed, movement mode, and particles. Includes **Mochi**, a built-in default cat, so it works immediately on first launch.

---

## 🚀 How It Works (3 Simple Steps)

1. **Copy the Prompt in MacPet Studio**
   - Open **MacPet Studio**, pick your preferred style (**Photorealistic**, **3D Character**, or **Pixel Art**) for the standard **4×3 (12 Poses)** sprite sheet.
   - Click **Copy Prompt** and open **Gemini**, **ChatGPT**, or **Claude** (or any AI image tool).

2. **Generate Your Pet's Sprite Sheet**
   - Upload a photo of your pet along with the copied prompt.
   - Download the generated grid image.

3. **Drop It Into MacPet**
   - Drag & drop the sprite sheet image into **MacPet Studio**.
   - MacPet automatically slices all poses, removes the white background on-device with Apple Vision, normalizes body scale across every frame, and puts your animated pet straight onto your desktop!

<details>
<summary><strong>📋 Example 3×2 Photorealistic Prompt (built into the app)</strong></summary>

```text
Turn my pet in this photo into a desktop companion sprite sheet in ultra-realistic real-life studio photograph (NOT cartoon, NOT 3D render, NOT illustration), preserving exact real fur/feather texture, breed, markings, colors, eye color, and face.

IMPORTANT RULES:
1. Even if my reference photo is cropped or only shows part of my pet, reconstruct the COMPLETE full body from head to paws/feet and tail naturally.
2. Keep the exact same pet identity, proportions, and consistent size across every cell.
3. Pure flat solid white background (#FFFFFF) everywhere — NO grid lines, NO borders, NO frames, NO text labels, NO numbers, NO floor shadows, NO props.
4. Leave clean white breathing room around each pose so poses never touch or overlap each other.

Arrange exactly 6 equal-sized poses in a clean 3 columns × 2 rows grid (16:9 landscape aspect ratio):
- Top-Left (Row 1, Col 1): Standing or sitting calmly alert, facing RIGHT, full body visible.
- Top-Center (Row 1, Col 2): Mid-stride walking/trotting to the RIGHT (front-right leg forward, back-left leg extended), side profile.
- Top-Right (Row 1, Col 3): Opposite walking/trotting stride to the RIGHT (front-left leg forward, back-right leg extended), side profile.
- Bottom-Left (Row 2, Col 1): Playful excited pose facing RIGHT — joyfully hopping or batting playfully with a raised front paw as if chasing a ball, ears perked up (do NOT draw a ball, only the pet).
- Bottom-Center (Row 2, Col 2): Happily eating/nibbling a treat on the ground facing RIGHT — head lowered slightly, contented happy eyes, enjoying food (do NOT draw a bowl or food prop, only the pet).
- Bottom-Right (Row 2, Col 3): Curled up peacefully asleep on the floor, eyes closed, facing RIGHT.
```

</details>

---

## 💻 Requirements

- **macOS 14.0 (Sonoma)** or later (Apple Silicon or Intel)
- **Swift 6.0+** / **Xcode 16+** (to build from source)

---

## 🛠️ Quick Start

### Option 1: Download Prebuilt `MacPet.app` (Easiest)

1. Click **[Download MacPet.app](https://github.com/3v1lTwn/MacPet/releases/latest)** and unzip `MacPet-v2.1.0-macOS.zip`.
2. Drag `MacPet.app` into your `/Applications` folder.
3. On first launch (unsigned open-source build), **Right-Click → Open** on `MacPet.app`.

### Option 2: Build from Source (`MacPet.app` bundle)

```bash
git clone https://github.com/3v1lTwn/MacPet.git
cd MacPet
chmod +x scripts/build-app.sh
./scripts/build-app.sh
open dist/MacPet.app
```

### Option 3: Run directly with Swift Package Manager

```bash
swift run MacPet
```

### Run Unit Tests

```bash
swift test
```

---

## 🔒 Privacy & Zero-Network Guarantee

MacPet is designed to be **100% local and private**:
- **Zero API keys** — MacPet never asks for or stores any AI API keys.
- **Zero network requests** — MacPet does not contain any HTTP/networking client (`URLSession`), analytics, or telemetry.
- **100% on-device image processing** — Sprite slicing and background removal run locally via Apple's built-in `Vision` and `CoreGraphics` frameworks.
- All saved pets and settings live strictly in `~/Library/Application Support/MacPet/`.

---

## 🗂️ Project Structure

```text
MacPet/
├── Package.swift
├── Sources/
│   ├── MacPetCore/                  # Platform-independent testable core library
│   │   ├── BackgroundRemover.swift  # Apple Vision foreground cutout, defringing & border trimming
│   │   ├── MacPetArchive.swift      # Shareable .macpet multi-pose archive export/import
│   │   ├── PetBehaviorEngine.swift  # 60 FPS state machine, Living Mode, window climbing & physics
│   │   ├── PetProfile.swift         # Pet & 12-pose PetPose data models
│   │   ├── PetSettings.swift        # Sanitized user preferences
│   │   ├── PetStorage.swift         # Local JSON + pose PNG persistence
│   │   ├── PetToyEngine.swift       # Throwable ball & treat physics with window bouncing
│   │   ├── PettingDetector.swift    # 120Hz-safe 2D rubbing gesture detector
│   │   └── SpriteSheetSlicer.swift  # 4×3 (12-pose) sprite sheet slicer & AI prompt builder
│   └── MacPet/                      # Native macOS AppKit + SwiftUI app
│       ├── DefaultPetRenderer.swift # Built-in default cat ("Mochi")
│       ├── MacPetApp.swift          # Menu bar app, multi-pet orchestration & Studio lifecycle
│       ├── PetCharacterRenderer.swift # 60 FPS zero-dip crossfade renderer & contact shadow
│       ├── PetManagerView.swift     # MacPet Studio (Copy Prompt, Living Mode, .macpet import/export)
│       ├── PetOverlayController.swift # Floating NSPanel & seamless multi-monitor crossing
│       ├── PetOverlayView.swift     # Mouse click, hover-petting, drag/toss & particles
│       ├── PetStore.swift           # Observable app state & image cache
│       ├── PetToyOverlayController.swift # Shaded draggable/throwable ball & biscuit treat overlay
│       └── WindowPerchDetector.swift # Front-to-back occluded visible window edge detection
├── Tests/
│   └── MacPetCoreTests/             # Swift Testing unit test suite (44 tests)
├── scripts/
│   ├── build-app.sh                 # Builds & ad-hoc signs a standalone dist/MacPet.app bundle
│   └── generate-icon.swift          # Pure Swift AppIcon.icns generator
├── .github/workflows/ci.yml         # Automated macOS Swift build & test workflow
└── LICENSE                          # MIT License
```

---

## 💖 Support MacPet

MacPet is 100% free and open-source with zero API keys or subscriptions. If your pet makes you smile on your desktop, consider supporting development:

<p>
  <a href="https://github.com/sponsors/3v1lTwn">
    <img src="https://img.shields.io/badge/Sponsor-GitHub%20Sponsors-EA4AAA?style=for-the-badge&logo=githubsponsors&logoColor=white" alt="GitHub Sponsors" />
  </a>
  <a href="https://buymeacoffee.com/3v1lTwn">
    <img src="https://img.shields.io/badge/Buy%20Me%20a%20Coffee-Support-FFDD00?style=for-the-badge&logo=buymeacoffee&logoColor=black" alt="Buy Me a Coffee" />
  </a>
</p>

## 🤝 Contributing

Contributions, bug reports, new animation poses, and feature ideas are very welcome!
Feel free to open an issue or submit a pull request.

## 📄 License

MIT License — see [LICENSE](LICENSE) for full details.
