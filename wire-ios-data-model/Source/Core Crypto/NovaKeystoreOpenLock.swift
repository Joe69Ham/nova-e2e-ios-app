//
// Nova E2E
// Copyright (C) 2026 Avegando AI Labs LLC
//
// This program is free software: you can redistribute it and/or modify
// it under the terms of the GNU General Public License as published by
// the Free Software Foundation, either version 3 of the License, or
// (at your option) any later version.
//
// This program is distributed in the hope that it will be useful,
// but WITHOUT ANY WARRANTY; without even the implied warranty of
// MERCHANTABILITY or FITNESS FOR A PARTICULAR PURPOSE. See the
// GNU General Public License for more details.
//
// You should have received a copy of the GNU General Public License
// along with this program. If not, see http://www.gnu.org/licenses/.
//

import Foundation
import WireLogging

/// Nova E2E (Joe, 17.11.2026 – Schlüsselspeicher „duplicate column name: created_at“):
/// App, Push-Erweiterung und Teilen-Erweiterung öffnen denselben core-crypto-Speicher. Beim Öffnen laufen dessen
/// Schema-Migrationen; core-crypto 10.5.3 schreibt Änderung und „erledigt“-Vermerk getrennt. Diese Sperre sorgt dafür,
/// dass immer nur ein Prozess den Speicher öffnet, und bittet iOS währenddessen um Zeit, damit der Prozess nicht
/// mitten in der Migration angehalten wird. Die Sperre gilt nur für das Öffnen, nicht für die spätere Nutzung.
public enum NovaKeystoreOpenLock {

    public enum Failure: Error, Equatable {
        /// Ein anderer Prozess richtet den Speicher gerade ein (Push-Erweiterung gibt nach kurzer Zeit auf)
        case busy
        case cannotCreateLockFile(errno: Int32)
    }

    /// Erweiterungen (Push, Teilen) warten nur kurz, die App länger
    public static var defaultTimeout: TimeInterval {
        Bundle.main.bundlePath.hasSuffix(".appex") ? 3 : 30
    }

    static func lockPath(forDatabaseAt path: String) -> String {
        path + ".open.lock"
    }

    /// Führt `body` aus, während dieser Prozess die Sperre zum Speicher unter `path` hält.
    public static func withLock<T>(
        databasePath path: String,
        timeout: TimeInterval = defaultTimeout,
        _ body: () async throws -> T
    ) async throws -> T {
        let descriptor = open(lockPath(forDatabaseAt: path), O_CREAT | O_RDWR | O_CLOEXEC, 0o600)
        guard descriptor >= 0 else {
            throw Failure.cannotCreateLockFile(errno: errno)
        }
        defer { close(descriptor) }

        let start = Date()
        while flock(descriptor, LOCK_EX | LOCK_NB) != 0 {
            guard Date().timeIntervalSince(start) < timeout else {
                WireLogger.coreCrypto.warn(
                    "keystore is being opened by another process, giving up after \(Int(timeout)) s",
                    attributes: .safePublic
                )
                throw Failure.busy
            }
            try await Task.sleep(nanoseconds: 100_000_000)
        }
        defer { flock(descriptor, LOCK_UN) }

        let waited = Date().timeIntervalSince(start)
        if waited > 0.5 {
            WireLogger.coreCrypto.info(
                "waited \(String(format: "%.1f", waited)) s for keystore open lock",
                attributes: .safePublic
            )
        }

        let activity = ExpiringActivity(reason: "Nova E2E keystore open")
        defer { activity.end() }
        return try await body()
    }
}

/// Bittet iOS (auch in Erweiterungen), den Prozess bis `end()` nicht anzuhalten.
private final class ExpiringActivity: @unchecked Sendable {

    private let done = DispatchSemaphore(value: 0)

    init(reason: String) {
        ProcessInfo.processInfo.performExpiringActivity(withReason: reason) { [done] expired in
            if expired {
                WireLogger.coreCrypto.warn("keystore open: background time expired", attributes: .safePublic)
                return
            }
            done.wait()
        }
    }

    func end() {
        done.signal()
    }
}
