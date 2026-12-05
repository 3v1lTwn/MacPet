// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "MacPet",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(
            name: "MacPetCore",
            targets: ["MacPetCore"]
        ),
        .executable(
            name: "MacPet",
            targets: ["MacPet"]
        )
    ],
    targets: [
        .target(
            name: "MacPetCore",
            path: "Sources/MacPetCore"
        ),
        .executableTarget(
            name: "MacPet",
            dependencies: ["MacPetCore"],
            path: "Sources/MacPet"
        ),
        .testTarget(
            name: "MacPetCoreTests",
            dependencies: ["MacPetCore"],
            path: "Tests/MacPetCoreTests"
        )
    ]
)
