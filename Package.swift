// swift-tools-version: 5.9

import PackageDescription

let package = Package(
    name: "VFDecryptAssetExtractor",
    platforms: [
        .macOS(.v13)
    ],
    products: [
        .executable(name: "VFDecryptAssetExtractor", targets: ["VFDecryptAssetExtractor"])
    ],
    targets: [
        .executableTarget(
            name: "VFDecryptAssetExtractor"
        )
    ]
)
