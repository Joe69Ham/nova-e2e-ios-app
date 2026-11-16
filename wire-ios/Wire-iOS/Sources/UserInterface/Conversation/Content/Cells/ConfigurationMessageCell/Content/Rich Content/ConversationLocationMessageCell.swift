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

import UIKit
import WireDataModel
import WireDesign
import WireLocators
import WireSyncEngine

// Nova E2E: Keine MKMapView, da Kartenkacheln von Apple-Servern geladen würden.
// Der Standort wird als Koordinaten angezeigt; erst der bewusste Tipp auf „In Karten öffnen“ öffnet die Karten-App
// (Joe, Entscheidung 16.11., Übergabe Aufgabe 12).
final class ConversationLocationMessageCell: UIView, ConversationMessageCell, ContextMenuDelegate {

    struct Configuration: Equatable {
        var location: LocationMessageData
        var message: ZMConversationMessage
        var isObfuscated: Bool

        static func == (lhs: Configuration, rhs: Configuration) -> Bool {
            lhs.message == rhs.message &&
                lhs.message == rhs.message &&
                lhs.isObfuscated == rhs.isObfuscated
        }

    }

    private var lastConfiguration: Configuration?

    private let containerView = UIView()
    private let obfuscationView = ObfuscationView(icon: .locationPin)
    private let addressContainerView = UIView()
    /// Nova E2E (Joe, Build-13-Test): Koordinaten per langem Drücken markier- und kopierbar (Textfeld nur lesbar)
    private let addressLabel = UITextView()
    private let openButton = UIButton(type: .system)
    private var contentStack: UIStackView?

    weak var delegate: ConversationMessageCellDelegate?
    weak var message: ZMConversationMessage?
    weak var actionController: ConversationMessageActionController?

    var labelFont: UIFont? = .normalFont
    var labelTextColor: UIColor? = SemanticColors.Label.textDefault
    var containerColor: UIColor? = SemanticColors.View.backgroundCollectionCell
    var containerHeightConstraint: NSLayoutConstraint!

    var isSelected: Bool = false

    var selectionView: UIView? {
        containerView
    }

    override init(frame: CGRect) {
        super.init(frame: frame)
        configureViews()
        createConstraints()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func configureViews() {
        containerView.translatesAutoresizingMaskIntoConstraints = false
        containerView.layer.cornerRadius = ConversationMessageContainerView.bubbleCornerRadius
        containerView.clipsToBounds = true
        containerView.layer.borderWidth = 1
        containerView.layer.borderColor = SemanticColors.View.borderCollectionCell.cgColor
        containerView.backgroundColor = SemanticColors.View.backgroundCollectionCell
        containerView.isAccessibilityElement = true
        containerView.accessibilityIdentifier = Locators.ActiveConversationPage.locationMap.rawValue

        addressLabel.isEditable = false
        addressLabel.isSelectable = true
        addressLabel.isScrollEnabled = false
        addressLabel.backgroundColor = .clear
        addressLabel.textContainerInset = .zero
        addressLabel.textContainer.lineFragmentPadding = 0
        addressLabel.dataDetectorTypes = []

        var knopf = UIButton.Configuration.plain()
        knopf.title = String(localized: "nova.location.open_in_maps", defaultValue: "Open in Maps")
        knopf.image = UIImage(systemName: "map")
        knopf.imagePadding = 6
        knopf.contentInsets = .zero
        knopf.baseForegroundColor = SemanticColors.Label.textDefault
        openButton.configuration = knopf
        openButton.contentHorizontalAlignment = .leading
        openButton.addTarget(self, action: #selector(openInMaps), for: .touchUpInside)
        addSubview(containerView)
        [addressContainerView, obfuscationView].forEach(containerView.addSubview)
        let inhalt = UIStackView(arrangedSubviews: [addressLabel, openButton])
        inhalt.axis = .vertical
        inhalt.alignment = .leading
        inhalt.spacing = 8
        inhalt.translatesAutoresizingMaskIntoConstraints = false
        addressContainerView.addSubview(inhalt)
        contentStack = inhalt
        obfuscationView.isHidden = true

        guard let font = labelFont, let color = labelTextColor, let containerColor else { return }
        addressLabel.font = font
        addressLabel.textColor = color
        addressContainerView.backgroundColor = containerColor
    }

    private func createConstraints() {
        containerView.translatesAutoresizingMaskIntoConstraints = false
        obfuscationView.translatesAutoresizingMaskIntoConstraints = false
        addressContainerView.translatesAutoresizingMaskIntoConstraints = false
        addressLabel.translatesAutoresizingMaskIntoConstraints = false

        containerView.fitIn(view: self, insets: .zero)
        addressContainerView.fitIn(view: containerView)
        obfuscationView.fitIn(view: containerView)
        if let inhalt = contentStack {
            inhalt.fitIn(view: addressContainerView, insets: UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12))
        }
        openButton.heightAnchor.constraint(greaterThanOrEqualToConstant: 32).isActive = true

        NSLayoutConstraint.activate([
            // containerView
            containerView.heightAnchor.constraint(greaterThanOrEqualToConstant: 56)
        ])
    }

    func configure(with object: Configuration, animated: Bool) {
        lastConfiguration = object
        openButton.isEnabled = !object.isObfuscated
        // nur wenn auf diesem Gerät erlaubt (Datenschutz → „Standort in Karten öffnen erlauben“)
        openButton.isHidden = !NovaLocationPrivacy.allowsOpenInMaps
        obfuscationView.isHidden = !object.isObfuscated
        addressContainerView.isHidden = object.isObfuscated

        // immer die Koordinaten; einen mitgeschickten Namen (ältere Clients) darüber
        let koordinaten = NovaLocationText.coordinates(
            latitude: object.location.coordinate.latitude,
            longitude: object.location.coordinate.longitude
        )
        let text = if let name = object.location.name, !name.isEmpty { "\(name)\n\(koordinaten)" } else { koordinaten }
        addressLabel.text = text
        containerView.accessibilityLabel = object.isObfuscated ? nil : text
    }

    @objc
    private func openInMaps() {
        guard NovaLocationPrivacy.allowsOpenInMaps, let location = lastConfiguration?.location else { return }
        NovaLocationPrivacy.confirmOpen(from: self) {
            Message.openInMaps(location)
        }
    }

}

final class ConversationLocationMessageCellDescription: ConversationMessageCellDescription {
    typealias View = ConversationLocationMessageCell

    var configuration: View.Configuration

    var message: ZMConversationMessage? {
        didSet {
            if let message, let locationMessageData = message.locationMessageData {
                configuration.location = locationMessageData
                configuration.isObfuscated = message.isObfuscated
            }
        }
    }

    weak var delegate: ConversationMessageCellDelegate?
    weak var actionController: ConversationMessageActionController?

    let supportsActions: Bool = true
    let containsHighlightableContent: Bool = true
    let shouldAlignMessageContentForBubbles = true

    var accessibilityIdentifier: String? {
        configuration.isObfuscated ? "ObfuscatedLocationCell" : Locators.ActiveConversationPage.locationCell.rawValue
    }

    let accessibilityLabel: String? = nil

    init(message: ZMConversationMessage, location: LocationMessageData) {
        self.configuration = View
            .Configuration(
                location: location,
                message: message,
                isObfuscated: message.isObfuscated
            )
    }
}
