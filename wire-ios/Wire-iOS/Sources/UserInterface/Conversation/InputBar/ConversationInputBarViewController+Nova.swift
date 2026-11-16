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
import UniformTypeIdentifiers
import WireDesign

/// Nova E2E: „+“-Menü und runde Tasten der Nachrichtenleiste (`NovaComposer`).
/// Jeder Menüeintrag löst die bisherige Taste aus, damit alle Funktionen genau wie vorher arbeiten.
extension ConversationInputBarViewController {

    func novaStyleRightButtons() {
        for (button, symbol) in [(audioButton, "mic.fill"), (sendButton, "arrow.up")] {
            NovaComposer.styleSilverButton(button)
            for state in [UIControl.State.normal, .highlighted, .selected, .disabled] {
                button.setBackgroundImageColor(.clear, for: state)
                // das Wire-Symbol bleibt unsichtbar, darüber liegt das dunkle Nova-Symbol
                button.setIconColor(.clear, for: state)
                button.setBorderColor(UIColor(white: 1, alpha: 0.16), for: state)
            }
            NovaComposer.setSilverSymbol(symbol, on: button)
        }
    }

    @objc
    func novaPlusTapped() {
        if novaMenu != nil {
            closeNovaMenu()
        } else {
            openNovaMenu()
        }
    }

    private func novaMenuItems() -> [NovaInputMenuView.Item] {
        let sichtbar = Set(inputBarButtons.map(ObjectIdentifier.init))
        let config = UIImage.SymbolConfiguration(pointSize: 15, weight: .medium)
        func eintrag(_ button: IconButton, _ titel: String, _ symbol: String) -> NovaInputMenuView.Item? {
            guard sichtbar.contains(ObjectIdentifier(button)) else { return nil }
            return .init(title: titel, icon: UIImage(systemName: symbol, withConfiguration: config), isEnabled: button.isEnabled) {
                button.sendActions(for: .touchUpInside)
            }
        }
        // Bild direkt aus der Mediathek (System-Auswahl außerhalb der App: schnell und ohne Mediathek-Berechtigung;
        // die Kamera-Tastatur fragte erst Kamera und Mediathek an und startete die Kamera – langsam, Joe 16.11.)
        let bildAusMediathek: NovaInputMenuView.Item? = sichtbar.contains(ObjectIdentifier(photoButton))
            ? .init(
                title: "Bild hinzufügen",
                icon: UIImage(systemName: "photo", withConfiguration: config),
                isEnabled: photoButton.isEnabled
            ) { [weak self] in
                self?.novaOpenPhotoLibrary()
            }
            : nil
        // Foto direkt mit der Kamera (in der alten Leiste über die Kamera-Tastatur erreichbar)
        let kamera: NovaInputMenuView.Item? = sichtbar.contains(ObjectIdentifier(photoButton))
            ? .init(
                title: "Foto aufnehmen",
                icon: UIImage(systemName: "camera", withConfiguration: config),
                isEnabled: photoButton.isEnabled
            ) { [weak self] in
                self?.novaOpenCamera()
            }
            : nil
        // Reihenfolge und Namen der ersten vier wie im Web-Menü, danach alle übrigen Funktionen der alten Leiste
        // (auch die aus dem alten „…“: Ping, Datei, Video, Standort)
        var liste: [NovaInputMenuView.Item?] = [
            bildAusMediathek,
            eintrag(uploadFileButton, "Datei senden", "paperclip"),
            eintrag(pingButton, "Ping", "rays"),
            eintrag(hourglassButton, "Selbstlöschende Nachricht", "stopwatch"),
            kamera,
            eintrag(videoButton, "Video aufnehmen", "video"),
            eintrag(sketchButton, "Zeichnen", "scribble"),
            eintrag(mentionButton, "Jemanden erwähnen", "at"),
            eintrag(locationButton, "Standort teilen", "location")
        ]
        // Formatierung (Aa) bleibt wählbar
        liste.append(.init(
            title: inputBar.isMarkingDown ? "Formatierung ausblenden" : "Formatierung",
            icon: UIImage(systemName: "textformat", withConfiguration: config),
            isEnabled: markdownButton.isEnabled
        ) { [weak self] in
            self?.markdownButton.sendActions(for: .touchUpInside)
        })
        return liste.compactMap { $0 }
    }

    private func novaOpenPhotoLibrary() {
        let checker = PrivacyWarningChecker(conversation: conversation) { [weak self] in
            guard let self else { return }
            shouldRefocusKeyboardAfterImagePickerDismiss = inputBar.textView.isFirstResponder
            presentImagePicker(
                sourceType: .photoLibrary,
                mediaTypes: [UTType.movie.identifier, UTType.image.identifier],
                allowsEditing: false,
                pointToView: novaPlusButton
            )
        }
        checker.performAction()
    }

    /// Kamera im Vollbild für Foto oder Video (derselbe Weg wie „Kamera“ in der Kamera-Tastatur)
    private func novaOpenCamera() {
        let checker = PrivacyWarningChecker(conversation: conversation) { [weak self] in
            guard let self else { return }
            UIApplication.wr_requestVideoAccess { [weak self] _ in
                guard let self else { return }
                shouldRefocusKeyboardAfterImagePickerDismiss = inputBar.textView.isFirstResponder
                presentImagePicker(
                    sourceType: .camera,
                    mediaTypes: [UTType.movie.identifier, UTType.image.identifier],
                    allowsEditing: false,
                    pointToView: novaPlusButton
                )
            }
        }
        checker.performAction()
    }

    private func openNovaMenu() {
        guard let host = parent?.view ?? view.superview else { return }

        let hintergrund = UIControl()
        hintergrund.addAction(UIAction { [weak self] _ in self?.closeNovaMenu() }, for: .touchUpInside)
        hintergrund.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(hintergrund)

        let menu = NovaInputMenuView(items: novaMenuItems()) { [weak self] in self?.closeNovaMenu() }
        menu.translatesAutoresizingMaskIntoConstraints = false
        host.addSubview(menu)

        NSLayoutConstraint.activate([
            hintergrund.topAnchor.constraint(equalTo: host.topAnchor),
            hintergrund.bottomAnchor.constraint(equalTo: host.bottomAnchor),
            hintergrund.leadingAnchor.constraint(equalTo: host.leadingAnchor),
            hintergrund.trailingAnchor.constraint(equalTo: host.trailingAnchor),
            // 10 pt über der Leiste, 4 pt neben ihrem linken Rand (Web: bottom 100 % + 10 px, left 4 px)
            menu.leadingAnchor.constraint(equalTo: inputBar.leadingAnchor, constant: NovaComposer.dockInset + 4),
            menu.bottomAnchor.constraint(equalTo: novaPlusButton.topAnchor, constant: -(9 + 10)),
            menu.style == .list
                ? menu.trailingAnchor.constraint(lessThanOrEqualTo: host.trailingAnchor, constant: -12)
                : menu.trailingAnchor.constraint(equalTo: inputBar.trailingAnchor, constant: -(NovaComposer.dockInset + 4))
        ])

        novaMenu = menu
        novaMenuBackdrop = hintergrund
        novaPlusButton.accessibilityValue = "geöffnet"
        novaSetPlusSymbol("xmark")

        let bewegung = !UIAccessibility.isReduceMotionEnabled
        menu.alpha = 0
        if bewegung {
            menu.transform = CGAffineTransform(translationX: 0, y: 8).scaledBy(x: 0.96, y: 0.96)
        }
        UIView.animate(withDuration: bewegung ? 0.2 : 0, delay: 0, options: .curveEaseOut) {
            menu.alpha = 1
            menu.transform = .identity
        }
        UIAccessibility.post(notification: .screenChanged, argument: menu)
    }

    /// offen „✕“, geschlossen „+“ (Web: das Plus dreht sich um 45°)
    private func novaSetPlusSymbol(_ name: String) {
        let config = UIImage.SymbolConfiguration(pointSize: name == "plus" ? 18 : 16, weight: .medium)
        UIView.transition(
            with: novaPlusButton,
            duration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.2,
            options: .transitionCrossDissolve
        ) {
            self.novaPlusButton.setImage(UIImage(systemName: name, withConfiguration: config), for: .normal)
        }
    }

    func closeNovaMenu() {
        guard let menu = novaMenu else { return }
        novaMenu = nil
        novaMenuBackdrop?.removeFromSuperview()
        novaMenuBackdrop = nil
        novaPlusButton.accessibilityValue = nil
        novaSetPlusSymbol("plus")
        UIView.animate(withDuration: UIAccessibility.isReduceMotionEnabled ? 0 : 0.15) {
            menu.alpha = 0
        } completion: { _ in
            menu.removeFromSuperview()
        }
    }
}
