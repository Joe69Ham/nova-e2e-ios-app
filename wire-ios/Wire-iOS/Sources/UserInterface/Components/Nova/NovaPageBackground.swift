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
import WireDesign

/// Nova E2E (Joe, Build-12-Test): Alle vier Tabs (Chats, Anrufe, Kontakte, Einstellungen) haben denselben Hintergrund:
/// ruhige Fläche `ColorTheme.Backgrounds.surface`, darauf die Zeichen-Quallen, wenn der Schalter „Quallen in der
/// Chatliste“ an ist (aus im Stromsparmodus und bei „Bewegung reduzieren“). Ausgeschaltet wird die Quallen-Ansicht
/// entfernt, damit nichts im Hintergrund weiterläuft.
final class NovaPageBackground: UIView {

    private var quallen: NovaWebJelliesView?

    /// Legt den Hintergrund ganz nach hinten in `view` und hält ihn aktuell
    @discardableResult
    static func install(in view: UIView) -> NovaPageBackground {
        let hintergrund = NovaPageBackground()
        hintergrund.translatesAutoresizingMaskIntoConstraints = false
        view.insertSubview(hintergrund, at: 0)
        NSLayoutConstraint.activate([
            hintergrund.topAnchor.constraint(equalTo: view.topAnchor),
            hintergrund.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            hintergrund.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            hintergrund.trailingAnchor.constraint(equalTo: view.trailingAnchor)
        ])
        view.backgroundColor = ColorTheme.Backgrounds.surface
        return hintergrund
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        backgroundColor = ColorTheme.Backgrounds.surface
        isUserInteractionEnabled = false
        accessibilityElementsHidden = true
        for name in [
            NovaChatListJellies.didChange,
            Notification.Name.NSProcessInfoPowerStateDidChange,
            UIAccessibility.reduceMotionStatusDidChangeNotification
        ] {
            NotificationCenter.default.addObserver(self, selector: #selector(aktualisieren), name: name, object: nil)
        }
        aktualisieren()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    @objc
    private func aktualisieren() {
        DispatchQueue.main.async { [weak self] in
            guard let self else { return }
            if NovaChatListJellies.shouldShow {
                guard quallen == nil else { return }
                let neu = NovaWebJelliesView(mode: .list)
                neu.translatesAutoresizingMaskIntoConstraints = false
                addSubview(neu)
                NSLayoutConstraint.activate([
                    neu.topAnchor.constraint(equalTo: topAnchor),
                    neu.bottomAnchor.constraint(equalTo: bottomAnchor),
                    neu.leadingAnchor.constraint(equalTo: leadingAnchor),
                    neu.trailingAnchor.constraint(equalTo: trailingAnchor)
                ])
                quallen = neu
            } else {
                quallen?.removeFromSuperview()
                quallen = nil
            }
        }
    }
}
