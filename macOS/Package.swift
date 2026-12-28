// swift-tools-version: 5.9
import Foundation
import PackageDescription

// Command Line Tools ships the Swift Testing macros plugin outside SwiftPM's
// default search path. Full Xcode discovers it automatically, so only pass
// the explicit loader when the CLT plugin actually exists on this machine.
let cltTestingPlugin = "/Library/Developer/CommandLineTools/usr/lib/swift/host/plugins/testing/libTestingMacros.dylib"
let testingLoaderSettings: [SwiftSetting] = FileManager.default.fileExists(atPath: cltTestingPlugin)
    ? [.unsafeFlags(["-load-plugin-library", cltTestingPlugin])]
    : []

let package = Package(
    name: "vgn-probe",
    platforms: [.macOS(.v13)],
    products: [
        .library(name: "VGNKit", targets: ["VGNKit"]),
        .executable(name: "vgn-probe", targets: ["vgn-probe"]),
        .executable(name: "VGNStudio", targets: ["VGNStudio"]),
    ],
    targets: [
        .target(
            name: "VGNKit",
            path: "Sources/VGNKit",
            linkerSettings: [
                .linkedFramework("IOKit"),
            ]
        ),
        .executableTarget(
            name: "vgn-probe",
            dependencies: ["VGNKit"],
            path: "Sources/vgn-probe",
            linkerSettings: [
                .linkedFramework("IOKit"),
            ]
        ),
        .executableTarget(
            name: "VGNStudio",
            dependencies: ["VGNKit"],
            path: "Sources/VGNStudio",
            linkerSettings: [
                .linkedFramework("SwiftUI"),
                .linkedFramework("AppKit"),
                .linkedFramework("IOKit"),
            ]
        ),
        .testTarget(
            name: "VGNKitTests",
            dependencies: ["VGNKit"],
            path: "Tests/VGNKitTests",
            exclude: ["fixtures"],
            swiftSettings: testingLoaderSettings
        ),
        .testTarget(
            name: "VGNStudioSnapshotTests",
            dependencies: ["VGNStudio", "VGNKit"],
            path: "Tests/VGNStudioSnapshotTests",
            swiftSettings: testingLoaderSettings
        ),
    ]
)
