// swift-tools-version: 6.0

import Foundation
import PackageDescription

// You can enable/disable Datadog for debugging by overriding the boolean.
// open --env ENABLE_DATADOG=true --env ENABLE_COUNTLY=true wire-ios-mono.xcworkspace
// Nova E2E: keine Analytics/Telemetrie an Dritte. Datadog und Countly sind fest deaktiviert und
// ihre SDKs werden nicht mehr eingebunden; es werden nur die Dummy-Implementierungen gebaut.
let isDatadogEnabled = false
let isCountlyEnabled = false

let package = Package(
    name: "WireAnalytics",
    platforms: [.iOS(.v17), .macOS(.v12)],
    products: [
        .library(name: "WireAnalytics", targets: ["WireAnalytics"]),
        .library(name: "WireAnalyticsSupport", targets: ["WireAnalyticsSupport"]),
        .library(name: "WireCountly", targets: ["WireCountly"]),
        .library(name: "WireDatadog", targets: ["WireDatadog"])
    ],
    dependencies: [
        .package(path: "../WireFoundation"),
        .package(path: "../WireLogging"),
        .package(path: "../WirePlugins")
    ],
    targets: [
        .target(
            name: "WireAnalytics",
            dependencies: [
                .product(name: "WireFoundation", package: "WireFoundation"),
                .product(name: "WireLogging", package: "WireLogging"),
            ]
        ),
        .target(
            name: "WireAnalyticsSupport",
            dependencies: ["WireAnalytics", "WireFoundation"],
            plugins: [.plugin(name: "SourceryPlugin", package: "WirePlugins")]
        ),
        .testTarget(
            name: "WireAnalyticsTests",
            dependencies: ["WireAnalytics", "WireAnalyticsSupport", "WireFoundation"]
        ),

        .target(
            name: "WireCountly",
            dependencies: countlyDependencies() + ["WireAnalytics"],
            sources: countlyFiles()
        ),

        .target(
            name: "WireDatadog",
            dependencies: datadogDependencies() + ["WireLogging"],
            sources: datadogFiles()
        ),

    ]
)

// MARK: - Countly

func countlyDependencies() -> [Target.Dependency] {
    []
}

func countlyFiles() -> [String] {
    if isCountlyEnabled {
        ["CountlyWrapper.swift"]
    } else {
        ["CountlyDummy.swift"]
    }
}

// MARK: - Datadog

func datadogDependencies() -> [Target.Dependency] {
    []
}

func datadogFiles() -> [String] {
    if isDatadogEnabled {
        ["WireDatadog.swift"]
    } else {
        ["WireFakeDatadog.swift"]
    }
}

// MARK: -

func hasEnvironmentVariable(_ name: String, _ value: String? = nil) -> Bool {
    if let value {
        ProcessInfo.processInfo.environment[name] == value
    } else {
        ProcessInfo.processInfo.environment[name] != nil
    }
}

for target in package.targets {
    target.swiftSettings = (target.swiftSettings ?? []) + [
        .enableUpcomingFeature("InternalImportsByDefault"),
        .enableUpcomingFeature("ExistentialAny")
    ]
}
