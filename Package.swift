// swift-tools-version:5.10
import PackageDescription

let package = Package(
    name: "FluidUnlock",
    platforms: [.macOS(.v14)],
    targets: [
        .executableTarget(
            name: "FluidUnlock",
            path: "Sources/FluidUnlock",
            swiftSettings: [.unsafeFlags(["-Onone"], .when(configuration: .debug))],
            linkerSettings: [
                .linkedFramework("IOBluetooth"),
                .linkedFramework("CoreWLAN"),
                .linkedFramework("OpenDirectory"),
                .linkedFramework("CoreMIDI"),
                .linkedFramework("IOKit"),
                .linkedFramework("ServiceManagement"),
                .linkedFramework("LocalAuthentication"),
                .linkedFramework("Speech"),
            ]
        )
    ]
)
