// swift-tools-version: 6.0
import PackageDescription

// Fast also in a debug build: the tests look at many millions of positions
let quick: [SwiftSetting] = [.unsafeFlags(["-O"], .when(configuration: .debug))]
let package = Package(
    name: "novrin-chess",
    platforms: [.macOS(.v14)],
    dependencies: [.package(path: "../../novrin-kit")],
    targets: [
        .target(name: "ChessCore", swiftSettings: quick),
        .executableTarget(name: "NovrinChess", dependencies: [
            "ChessCore", .product(name: "NovrinKit", package: "novrin-kit"), .product(name: "NovrinUI", package: "novrin-kit"),
        ], swiftSettings: quick),
        // Matches between levels and making puzzles. Not part of the app
        .executableTarget(name: "ChessLab", dependencies: ["ChessCore", "PlainChess"]),
        // The rules a second time, to check the first. Not part of the app
        .target(name: "PlainChess", swiftSettings: quick),
        .testTarget(name: "ChessCoreTests", dependencies: ["ChessCore", "PlainChess"], swiftSettings: quick),
        .testTarget(name: "NovrinChessTests", dependencies: ["NovrinChess", "ChessCore"]),
    ],
    swiftLanguageModes: [.v6]
)
