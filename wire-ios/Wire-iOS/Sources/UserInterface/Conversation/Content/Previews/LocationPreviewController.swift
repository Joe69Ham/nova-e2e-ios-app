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

/// Displays the preview of a location message.
/// Nova E2E: Nur Textdarstellung, keine MKMapView (keine Kartenkacheln von Apple-Servern).
final class LocationPreviewController: UIViewController {

    let message: ZMConversationMessage
    private var actionController: ConversationMessageActionController!

    private let containerView = UIView()
    private let addressContainerView = UIView()
    private let addressLabel = UILabel()

    let labelFont = UIFont.normalFont
    let labelTextColor = SemanticColors.Label.textDefault
    let containerColor = SemanticColors.View.backgroundCollectionCell

    // MARK: - Initialization

    init(message: ZMConversationMessage, actionResponder: MessageActionResponder) {
        self.message = message
        super.init(nibName: nil, bundle: nil)
        self.actionController = ConversationMessageActionController(
            responder: actionResponder,
            message: message,
            context: .content,
            view: view
        )
        containerView.translatesAutoresizingMaskIntoConstraints = false
        containerView.backgroundColor = SemanticColors.View.backgroundCollectionCell

        configureViews()
        createConstraints()
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    // MARK: - Configuration

    private func configureViews() {
        view.addSubview(containerView)
        containerView.addSubview(addressContainerView)
        addressContainerView.addSubview(addressLabel)

        guard let locationData = message.locationMessageData else { return }

        addressLabel.text = locationData.displayText
        addressLabel.numberOfLines = 0

        addressLabel.font = labelFont
        addressLabel.textColor = labelTextColor
        addressContainerView.backgroundColor = containerColor
    }

    private func createConstraints() {
        [view, containerView, addressContainerView, addressLabel].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
        }

        NSLayoutConstraint.activate([
            containerView.topAnchor.constraint(equalTo: view.topAnchor),
            containerView.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            containerView.leftAnchor.constraint(equalTo: view.leftAnchor),
            containerView.rightAnchor.constraint(equalTo: view.rightAnchor),

            addressContainerView.leftAnchor.constraint(equalTo: containerView.leftAnchor),
            addressContainerView.centerYAnchor.constraint(equalTo: containerView.centerYAnchor),
            addressContainerView.rightAnchor.constraint(equalTo: containerView.rightAnchor),
            addressContainerView.topAnchor.constraint(equalTo: addressLabel.topAnchor, constant: -12),
            addressLabel.bottomAnchor.constraint(equalTo: addressContainerView.bottomAnchor, constant: -12),
            addressLabel.leftAnchor.constraint(equalTo: addressContainerView.leftAnchor, constant: 12),
            addressLabel.rightAnchor.constraint(equalTo: addressContainerView.rightAnchor, constant: -12)
        ])
    }

    // MARK: - Preview

    @available(
        iOS,
        introduced: 9.0,
        deprecated: 13.0,
        message: "UIViewControllerPreviewing is deprecated. Please use UIContextMenuInteraction."
    )
    override var previewActionItems: [UIPreviewActionItem] {
        actionController.previewActionItems
    }

}
