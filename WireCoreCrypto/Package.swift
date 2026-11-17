// swift-tools-version: 6.0

import Foundation
import PackageDescription

// Temporary local package replacing integration of CoreCrypto via Carthage
let package = Package(
    name: "WireCoreCrypto",
    platforms: [.iOS(.v17), .macOS(.v12)],
    products: [
        .library(
            name: "WireCoreCrypto",
            targets: ["WireCoreCrypto"]
        ),
        .library(
            name: "WireCoreCryptoUniffi",
            targets: ["WireCoreCryptoUniffi"]
        )
    ],
    dependencies: [],
    targets: [
        // Nova E2E (Joe, 17.11.2026): eigener Bau von core-crypto v10.5.3 mit der Upstream-Korrektur
        // „Migrationen gruppiert“ (wireapp/core-crypto d60b0e7e32, enthalten ab v11.0.0). Ohne sie blieb ein beim ersten
        // Öffnen abgebrochener Schlüsselspeicher dauerhaft gesperrt („duplicate column name“). Abbruch-Test: ohne Korrektur
        // 42/500 dauerhaft kaputt, mit Korrektur 0/1000. Quelle: Zweig nova/grouped-migrations (v10.5.3-1-g67ddc5c).
        // Schnittstelle identisch zur offiziellen 10.5.3. Slices: ios-arm64 (Gerät) und ios-x86_64-simulator (Intel-Mac).
        .binaryTarget(
            name: "WireCoreCrypto",
            path: "NovaCoreCrypto-10.5.3-grouped/WireCoreCrypto.xcframework"
        ),
        // this is an internal dependency to WireCoreCrypto but currently needs to explicitly
        // added as a dependency due to limitations of Swift packages.
        .binaryTarget(
            name: "WireCoreCryptoUniffi",
            path: "NovaCoreCrypto-10.5.3-grouped/WireCoreCryptoUniffi.xcframework"
        )
    ]
)
