// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "Arch",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(name: "ArchCore", targets: ["ArchCore"]),
        .executable(name: "Arch", targets: ["Arch"]),
        .executable(name: "ArchCheck", targets: ["ArchCheck"])
    ],
    targets: [
        .target(
            name: "ArchCore",
            path: "Sources/ArchCore",
            linkerSettings: [
                .linkedFramework("AppKit"),
                .linkedFramework("NaturalLanguage"),
                .linkedFramework("Translation"),
                .linkedFramework("WebKit")
            ]
        ),
        .executableTarget(
            name: "Arch",
            dependencies: ["ArchCore"],
            path: "Sources/Arch"
        ),
        .executableTarget(
            name: "ArchCheck",
            dependencies: ["ArchCore"],
            path: "Sources/ArchCheck"
        )
    ]
)
