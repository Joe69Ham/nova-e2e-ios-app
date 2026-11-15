//
// Wire
// Copyright (C) 2026 Wire Swiss GmbH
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

import SwiftUI

/// Nova E2E: Wortmarke der Web-App mit „END-TO-END ENCRYPTED“ (`NovaLogo.tsx`, Variante `full`,
/// `novae2e-wordmark.png`, Seitenverhältnis 345 : 1000). Auf dem Telefon ist sie in der Web-App 230 pt breit.
/// Mit `useWebWordmark = false` wieder das bisherige Logo (abgeschaltet, nicht gelöscht).
enum NovaAuthLogo {
    static let useWebWordmark = true
    static let width: CGFloat = 230
}

struct NovaWebWordmark: View {
    var body: some View {
        Image(ImageResource(name: "nova-wortmarke-voll", bundle: .module))
            .resizable()
            .scaledToFit()
            .frame(width: NovaAuthLogo.width, height: NovaAuthLogo.width * 0.345)
            .accessibilityLabel(Text(verbatim: "Nova E²E"))
    }
}

struct Logo: View {
    var body: some View {
        GeometryReader { geometry in
            Image(ImageResource(name: "logo", bundle: .module))
                .resizable()
                .scaledToFit()
                .padding(.all, min(geometry.size.height, geometry.size.width) / 3)
        }
    }
}

#Preview {
    Logo()
        .frame(height: 95)
}
