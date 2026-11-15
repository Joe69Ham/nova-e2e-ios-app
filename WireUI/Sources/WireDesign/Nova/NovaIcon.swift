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

import UIKit

/// Nova E2E: Strich-Symbole der Web-App (`NovaNav/NovaIcon.tsx`: 24er-Raster, Strich 1,6, runde Enden),
/// als Vektorgrafik in `Resources/NovaIcons.xcassets` (Vorlage-Darstellung, Farbe über `tintColor`).
public enum NovaIcon: String, CaseIterable {
    case chat, chatplus, phone, video, contacts, plus, more, group, personplus, folder, archive, chevron, share

    public var image: UIImage? {
        UIImage(named: "nova-icon-\(rawValue)", in: .module, with: nil)?.withRenderingMode(.alwaysTemplate)
    }
}
