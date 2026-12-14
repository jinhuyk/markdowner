// swift-tools-version: 5.9
import PackageDescription

let package = Package(
    name: "MDView",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .executable(name: "MDView", targets: ["MDView"])
    ],
    targets: [
        .executableTarget(
            name: "MDView",
            dependencies: ["Sparkle"],
            path: "Sources/MDView",
            resources: [.copy("Resources/Preview")],
            linkerSettings: [.unsafeFlags(["-Xlinker", "-rpath", "-Xlinker", "@executable_path/../Frameworks"])]
        ),
        .binaryTarget(
            name: "Sparkle",
            url: "https://github.com/sparkle-project/Sparkle/releases/download/2.11.0/Sparkle-for-Swift-Package-Manager.zip",
            checksum: "f5328479d1cc4474e22ee872b4bba05f1db736490aedf9edfa50cf07f98a6c15"
        )
    ]
)
