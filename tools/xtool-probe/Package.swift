// swift-tools-version: 6.0
// Отдельный пробный пакет для оценки xtool (сборка iOS-приложения на Linux/WSL2).
// НЕ является частью FitnessApp: project.yml и Xcode-сборка его не видят,
// код приложения не импортируется и не меняется.
//
// PROBE_SWIFTDATA=1 включает проверку макросов SwiftData (@Model, @Query).

import Foundation
import PackageDescription

let probeSwiftData = ProcessInfo.processInfo.environment["PROBE_SWIFTDATA"] == "1"

let package = Package(
    name: "FormaProbe",
    platforms: [
        .iOS(.v17),
        .macOS(.v14),
    ],
    products: [
        .library(name: "FormaProbe", targets: ["FormaProbe"]),
    ],
    targets: [
        .target(
            name: "FormaProbe",
            swiftSettings: [
                // Как в project.yml: SWIFT_VERSION 5.0
                .swiftLanguageMode(.v5),
            ] + (probeSwiftData ? [.define("PROBE_SWIFTDATA")] : [])
        ),
    ]
)
