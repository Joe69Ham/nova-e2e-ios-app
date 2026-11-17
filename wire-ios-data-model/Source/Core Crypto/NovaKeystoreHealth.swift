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
import WireFoundation
import WireLogging

/// Nova E2E (Joe, 17.11.2026): Zustand des core-crypto-Speichers je Konto.
///
/// - „geöffnet“: der Speicher wurde auf diesem Gerät mindestens einmal erfolgreich geöffnet (= vollständig migriert).
///   Ein solcher Speicher kann Schlüssel enthalten und wird NIE umbenannt.
/// - „hängt“: das Öffnen scheitert mit einem halb angewendeten Schema-Schritt (core-crypto 10.5.3 schreibt Änderung
///   und „erledigt“-Vermerk getrennt). Nur wenn der Speicher noch nie geöffnet wurde, darf die App – nach Zustimmung
///   des Nutzers – ihn umbenennen (Quarantäne, nicht löschen) und neu einrichten.
public enum NovaKeystoreHealth {

    static func openedKey(_ userID: UUID) -> String { "nova.keystore.opened.\(userID.uuidString)" }
    static func stuckKey(_ userID: UUID) -> String { "nova.keystore.stuck.\(userID.uuidString)" }

    /// Fehlertexte eines halb angewendeten Schema-Schritts (SQLite)
    static func isHalfAppliedMigration(_ error: Error) -> Bool {
        let text = String(describing: error)
        return text.contains("duplicate column name") || text.contains("already exists")
    }

    public static func markOpened(userID: UUID, in defaults: UserDefaultsProtocol) {
        defaults.set(true, forKey: openedKey(userID))
        defaults.removeObject(forKey: stuckKey(userID))
    }

    public static func recordOpenFailure(_ error: Error, userID: UUID, in defaults: UserDefaultsProtocol) {
        guard isHalfAppliedMigration(error) else { return }
        let wasOpened = defaults.bool(forKey: openedKey(userID))
        WireLogger.coreCrypto.error(
            "keystore migration half applied (opened before: \(wasOpened))",
            attributes: .safePublic
        )
        // Nur ein nie erfolgreich geöffneter Speicher gilt als reparierbar
        if !wasOpened {
            defaults.set(true, forKey: stuckKey(userID))
        }
    }

    /// Darf die App dem Nutzer „Gerät neu einrichten“ anbieten?
    public static func canOfferRecovery(userID: UUID, in defaults: UserDefaultsProtocol) -> Bool {
        defaults.bool(forKey: stuckKey(userID)) && !defaults.bool(forKey: openedKey(userID))
    }

    /// Benennt den hängenden Speicher um (Quarantäne, nichts wird gelöscht). Nur in der App aufrufen, nie in einer
    /// Erweiterung, und nur nach ausdrücklicher Zustimmung des Nutzers.
    /// - Returns: die neuen Dateinamen
    @discardableResult
    public static func quarantine(
        userID: UUID,
        sharedContainerURL: URL,
        in defaults: UserDefaultsProtocol,
        now: Date = Date(),
        fileManager: FileManager = .default
    ) throws -> [URL] {
        guard !Bundle.main.bundlePath.hasSuffix(".appex") else {
            throw QuarantineError.notInExtension
        }
        guard canOfferRecovery(userID: userID, in: defaults) else {
            throw QuarantineError.notAllowed
        }
        let accountDirectory = CoreDataStack.accountDataFolder(
            accountIdentifier: userID,
            applicationContainer: sharedContainerURL
        )
        let datum = ISO8601DateFormatter().string(from: now).replacingOccurrences(of: ":", with: "-")
        var umbenannt: [URL] = []
        for suffix in ["", "-wal", "-shm"] {
            let alt = accountDirectory.appendingPathComponent("corecrypto" + suffix)
            guard fileManager.fileExists(atPath: alt.path) else { continue }
            let neu = accountDirectory.appendingPathComponent("corecrypto.quarantine-\(datum)" + suffix)
            try fileManager.moveItem(at: alt, to: neu)
            umbenannt.append(neu)
        }
        defaults.removeObject(forKey: stuckKey(userID))
        WireLogger.coreCrypto.warn(
            "stuck keystore moved to quarantine (\(umbenannt.count) files), will be set up again",
            attributes: .safePublic
        )
        return umbenannt
    }

    public enum QuarantineError: Error, Equatable {
        case notInExtension
        case notAllowed
    }
}
