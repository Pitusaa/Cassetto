// swift-tools-version: 6.0

import PackageDescription

let package = Package(
    name: "Cassetto",
    platforms: [
        .macOS(.v15)
    ],
    products: [
        .library(
            name: "CassettoCore",
            targets: ["CassettoCore"]
        ),
        .library(
            name: "CassettoDevTools",
            targets: ["CassettoDevTools"]
        ),
        .library(
            name: "CassettoPDFTools",
            targets: ["CassettoPDFTools"]
        ),
        .library(
            name: "CassettoMCP",
            targets: ["CassettoMCP"]
        ),
        .executable(
            name: "cassetto",
            targets: ["CassettoCLI"]
        ),
        .executable(
            name: "CassettoApp",
            targets: ["CassettoApp"]
        ),
    ],
    targets: [
        .target(
            name: "CassettoCore"
        ),
        .target(
            name: "CassettoDevTools",
            dependencies: ["CassettoCore"]
        ),
        .target(
            name: "CassettoPDFTools",
            dependencies: ["CassettoCore"]
        ),
        .target(
            name: "CassettoMCP",
            dependencies: ["CassettoCore"]
        ),
        .executableTarget(
            name: "CassettoCLI",
            dependencies: ["CassettoCore", "CassettoDevTools", "CassettoPDFTools", "CassettoMCP"]
        ),
        .executableTarget(
            name: "CassettoApp",
            dependencies: ["CassettoCore", "CassettoDevTools", "CassettoPDFTools", "CassettoMCP"]
        ),
        .testTarget(
            name: "CassettoCoreTests",
            dependencies: ["CassettoCore"]
        ),
        .testTarget(
            name: "CassettoDevToolsTests",
            dependencies: ["CassettoCore", "CassettoDevTools"]
        ),
        .testTarget(
            name: "CassettoPDFToolsTests",
            dependencies: ["CassettoCore", "CassettoPDFTools"]
        ),
        .testTarget(
            name: "CassettoMCPTests",
            dependencies: ["CassettoCore", "CassettoMCP"]
        ),
    ]
)
