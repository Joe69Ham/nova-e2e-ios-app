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

import CoreData
import Foundation

/// Nova E2E: „Nicht mehr verfügbar“ antippen lädt einmal neu (Joe, 16.11.2026; wie Android).
///
/// Der Server meldet 404 auch bei einem kurzen Ausfall des Dateispeichers. Darum darf ein ausdrückliches Antippen
/// den Download noch einmal anfordern. Automatische Anforderungen (Bildzellen beim Anzeigen) bleiben gesperrt:
/// Die Download-Strategie lässt eine `.notFound`-Nachricht nur durch, wenn sie hier vorgemerkt ist, und nimmt sie
/// dabei wieder heraus. Kommt erneut 404, steht wieder „Nicht mehr verfügbar“ da – keine Schleife.
public enum NovaNotFoundRetry {

    private static let lock = NSLock()
    nonisolated(unsafe) private static var vorgemerkt = Set<NSManagedObjectID>()

    public static func request(_ objectID: NSManagedObjectID) {
        lock.lock()
        defer { lock.unlock() }
        vorgemerkt.insert(objectID)
    }

    /// `true`, wenn die Nachricht vorgemerkt war (sie wird dabei entfernt)
    public static func consume(_ objectID: NSManagedObjectID) -> Bool {
        lock.lock()
        defer { lock.unlock() }
        return vorgemerkt.remove(objectID) != nil
    }

}

public extension ZMAssetClientMessage {

    /// Antippen von „Nicht mehr verfügbar“: einmal neu laden. Gibt `false` zurück, wenn die Datei nicht als fehlend markiert ist.
    @discardableResult
    func novaRetryDownloadIfNotFound() -> Bool {
        guard transferState == .notFound else { return false }
        NovaNotFoundRetry.request(objectID)
        requestFileDownload()
        return true
    }

}
