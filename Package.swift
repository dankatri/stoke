// swift-tools-version: 6.0
import PackageDescription

let package = Package(
    name: "StokeUSB",
    platforms: [
        .macOS(.v14)
    ],
    products: [
        .library(name: "KindleMTP", targets: ["KindleMTP"]),
        .executable(name: "StokeUSB", targets: ["StokeUSB"])
    ],
    targets: [
        .systemLibrary(
            name: "CMTP",
            pkgConfig: "libmtp",
            providers: [
                .brew(["libmtp"])
            ]
        ),
        .target(
            name: "KindleMTP",
            dependencies: ["CMTP"],
            linkerSettings: [
                .linkedFramework("IOKit")
            ]
        ),
        .executableTarget(
            name: "StokeUSB",
            dependencies: ["KindleMTP"]
        ),
        .testTarget(
            name: "KindleMTPTests",
            dependencies: ["KindleMTP"]
        )
    ]
)
