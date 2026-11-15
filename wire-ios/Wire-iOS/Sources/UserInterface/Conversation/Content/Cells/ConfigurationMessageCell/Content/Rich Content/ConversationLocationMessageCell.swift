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
// Der Standort wird nur als Text angezeigt; Tippen öffnet die externe Karten-App.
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
    private let addressLabel = UILabel()
    private var recognizer: UITapGestureRecognizer?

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

        addressLabel.numberOfLines = 0

        recognizer = UITapGestureRecognizer(target: self, action: #selector(openInMaps))
        containerView.addGestureRecognizer(recognizer!)
        addSubview(containerView)
        [addressContainerView, obfuscationView].forEach(containerView.addSubview)
        addressContainerView.addSubview(addressLabel)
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
        addressLabel.fitIn(view: addressContainerView, insets: UIEdgeInsets(top: 12, left: 12, bottom: 12, right: 12))

        NSLayoutConstraint.activate([
            // containerView
            containerView.heightAnchor.constraint(greaterThanOrEqualToConstant: 56)
        ])
    }

    func configure(with object: Configuration, animated: Bool) {
        lastConfiguration = object
        recognizer?.isEnabled = !object.isObfuscated
        obfuscationView.isHidden = !object.isObfuscated
        addressContainerView.isHidden = object.isObfuscated

        let text = object.location.displayText
        addressLabel.text = text
        containerView.accessibilityLabel = object.isObfuscated ? nil : text
    }

    @objc
    private func openInMaps() {
        guard let location = lastConfiguration?.location else { return }
        Message.openInMaps(location)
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
