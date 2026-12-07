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
import WireSyncEngine

/// Ob eine Sprachnachricht endet, weil der Nutzer die Unterhaltung verlässt (Joe 03.12.).
/// Spielend und pausiert gelten gleich: der Zustand kommt hier nicht vor.
enum NovaSprachabbruch {

    /// Dieselbe Prüfung wie die Chatliste: `sourceMessage.conversationLike === conversation`.
    static func gehoertZurUnterhaltung(
        spielerUnterhaltung: AnyObject?,
        verlasseneUnterhaltung: AnyObject?
    ) -> Bool {
        guard let spielerUnterhaltung, let verlasseneUnterhaltung else { return false }
        return spielerUnterhaltung === verlasseneUnterhaltung
    }

    /// Wirkliches Verlassen: diese Ansicht, ihr Elternteil oder die Navigation geht aus der Hierarchie.
    /// Ein modales Overlay (Bild, Teilen) und der Hintergrund zählen nicht. Ein darübergeschobener
    /// Bildschirm lässt die Unterhaltung im Stapel und setzt keines der Weg-Flags.
    static func verlaesstWirklich(
        selbstWeg: Bool,
        elternteilWeg: Bool,
        navigationWeg: Bool,
        zeigtModalesOverlay: Bool,
        appIstImHintergrund: Bool
    ) -> Bool {
        let gehtAusDerHierarchie = selbstWeg || elternteilWeg || navigationWeg
        return gehtAusDerHierarchie && !zeigtModalesOverlay && !appIstImHintergrund
    }

    static func sollBeenden(
        spielerUnterhaltung: AnyObject?,
        verlasseneUnterhaltung: AnyObject?,
        selbstWeg: Bool,
        elternteilWeg: Bool,
        navigationWeg: Bool,
        zeigtModalesOverlay: Bool,
        appIstImHintergrund: Bool
    ) -> Bool {
        gehoertZurUnterhaltung(
            spielerUnterhaltung: spielerUnterhaltung,
            verlasseneUnterhaltung: verlasseneUnterhaltung
        ) && verlaesstWirklich(
            selbstWeg: selbstWeg,
            elternteilWeg: elternteilWeg,
            navigationWeg: navigationWeg,
            zeigtModalesOverlay: zeigtModalesOverlay,
            appIstImHintergrund: appIstImHintergrund
        )
    }

    /// Anruf übernimmt den Ton (Joe 07.12.). Danach läuft die Nachricht nicht weiter.
    /// Kein Anruf und das Ende eines Anrufs ändern die Wiedergabe hier nicht:
    /// Bildschirm aus im selben Chat bleibt der bisherige Hintergrund-Lauf.
    static func sollWegenAnrufStoppen(_ zustand: CallState) -> Bool {
        switch zustand {
        case .incoming, .outgoing, .answered, .established, .establishedDataChannel:
            true
        case .none, .terminating, .mediaStopped, .unknown:
            false
        }
    }
}
