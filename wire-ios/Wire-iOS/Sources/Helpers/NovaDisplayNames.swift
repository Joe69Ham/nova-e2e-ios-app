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
import UIKit
import WireDataModel
import WireDesign

/// Nova E2E: Anzeige-Abzeichen einzelner Konten wie in der Web-App (`util/novaDisplayName.ts`).
///
/// Die Web-App liest den Deploy-Wert `NOVA_DISPLAY_NAMES` (JSON, Schlüssel „<user id>@<domain>“, Wert `{name?, badge?}`).
/// Die App trägt denselben Wert fest ein (gleicher Stand wie Vorschau und Live am 15.11.2026, nur gelesen vom Server);
/// geändert wird er zusammen mit dem Web-Deploy-Wert. Übernommen wird nur das Abzeichen; Namen auf dem Server bleiben unverändert.
/// Mit `showBadges = false` abgeschaltet.
enum NovaDisplayNames {

    static let showBadges = true

    /// Wortgleich mit `NOVA_DISPLAY_NAMES` der Web-App
    private static let konfiguration = #"{"ac2f98af-e9ff-4091-b7f1-c77efb60f693@e2e.novaos.cloud":{"name":"JØɆ Ⱨ₳₥₥ØɄĐ","badge":"admin"}}"#

    private struct Eintrag {
        let domain: String
        let admin: Bool
    }

    private static let eintraege: [String: Eintrag] = {
        guard
            let daten = konfiguration.data(using: .utf8),
            let json = try? JSONSerialization.jsonObject(with: daten) as? [String: Any]
        else { return [:] }
        var ergebnis: [String: Eintrag] = [:]
        for (schluessel, wert) in json {
            guard let wert = wert as? [String: Any] else { continue }
            let teile = schluessel.trimmingCharacters(in: .whitespaces).lowercased().split(separator: "@", maxSplits: 1)
            guard let id = teile.first, !id.isEmpty else { continue }
            ergebnis[String(id)] = Eintrag(
                domain: teile.count > 1 ? String(teile[1]) : "",
                admin: (wert["badge"] as? String) == "admin"
            )
        }
        return ergebnis
    }()

    /// Wie `getNovaDisplayOverride` im Web: gleiche ID, Domain gleich oder auf einer Seite leer.
    static func isAdmin(_ user: UserType?) -> Bool {
        guard showBadges, let user, let id = user.remoteIdentifier?.uuidString.lowercased(),
              let eintrag = eintraege[id], eintrag.admin else { return false }
        let domain = user.domain?.lowercased() ?? ""
        return eintrag.domain.isEmpty || domain.isEmpty || eintrag.domain == domain
    }

    /// Abzeichen als Textanhang (16 pt wie im Web), oder nichts
    static func badge(for user: UserType?, font: UIFont) -> NSAttributedString? {
        isAdmin(user) ? NovaAdminBadge.attachment(for: font) : nil
    }

}
