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
import WireDesign
import WireLocators

final class CallHeaderBar: UIView {
    private let verticalStackView = UIStackView(axis: .vertical)
    private let titleLabel = DynamicFontLabel(fontSpec: .normalSemiboldFont, color: SemanticColors.Label.textDefault)
    private let timeLabel = DynamicFontLabel(fontSpec: .smallRegularFont, color: SemanticColors.Label.textDefault)
    private let bitrateLabel = BitRateLabel(
        fontSpec: .smallRegularFont,
        color: SemanticColors.Label.textCollectionSecondary
    )
    let minimalizeButton = UIButton()

    // Variante D · laufendes Video: Kopfzeile liegt über dem Vollbild-Video, Name/Zeit/E2E oben links.
    private let novaEncryptionLabel = UILabel()
    private let novaScrim = CAGradientLayer()
    private var novaCenteredConstraints: [NSLayoutConstraint] = []
    private var novaLeadingConstraints: [NSLayoutConstraint] = []
    private var isNovaEstablished = false

    var novaOverlayStyle = false {
        didSet {
            guard novaOverlayStyle != oldValue else { return }
            applyNovaStyle()
        }
    }

    init() {
        super.init(frame: .zero)
        setupViews()
        setupConstraints()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupViews() {
        backgroundColor = SemanticColors.View.backgroundDefault
        minimalizeButton.setImage(UIImage(systemName: "chevron.down"), for: .normal)
        minimalizeButton.tintColor = SemanticColors.View.backgroundDefaultBlack
        minimalizeButton.accessibilityLabel = L10n.Accessibility.Calling.HeaderBar.description
        minimalizeButton.accessibilityIdentifier = Locators.OngoingCallPage.minimizeCall.rawValue
        [minimalizeButton, titleLabel].forEach { $0.translatesAutoresizingMaskIntoConstraints = false }
        verticalStackView.translatesAutoresizingMaskIntoConstraints = false
        addSubview(minimalizeButton)
        addSubview(verticalStackView)
        titleLabel.accessibilityTraits = .header
        verticalStackView.alignment = .center
        verticalStackView.spacing = 0.0
        verticalStackView.addArrangedSubview(titleLabel)
        verticalStackView.addArrangedSubview(timeLabel)
        verticalStackView.addArrangedSubview(bitrateLabel)
        verticalStackView.addArrangedSubview(novaEncryptionLabel)

        let lock = NSTextAttachment(image: UIImage(systemName: "lock.fill") ?? UIImage())
        lock.bounds = CGRect(x: 0, y: -1, width: 10, height: 11)
        let encryption = NSMutableAttributedString(attachment: lock)
        encryption.append(NSAttributedString(string: " " + L10n.Localizable.Call.Status.endToEndEncrypted))
        encryption.addAttributes(
            [.font: UIFont.systemFont(ofSize: 12, weight: .medium), .foregroundColor: UIColor(white: 1, alpha: 0.7)],
            range: NSRange(location: 0, length: encryption.length)
        )
        novaEncryptionLabel.attributedText = encryption
        novaEncryptionLabel.accessibilityLabel = L10n.Localizable.Call.Status.endToEndEncrypted
        novaEncryptionLabel.isHidden = true
        novaScrim.colors = [UIColor(white: 0, alpha: 0.55).cgColor, UIColor(white: 0, alpha: 0).cgColor]
        novaScrim.isHidden = true
        layer.insertSublayer(novaScrim, at: 0)

        bitrateLabel.accessibilityIdentifier = "bitrate-indicator"
        timeLabel.accessibilityIdentifier = Locators.OngoingCallPage.timeLabel.rawValue
    }

    private func setupConstraints() {
        novaCenteredConstraints = [verticalStackView.centerXAnchor.constraint(equalTo: centerXAnchor)]
        novaLeadingConstraints = [
            verticalStackView.leadingAnchor.constraint(equalTo: minimalizeButton.trailingAnchor, constant: 10),
            verticalStackView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor, constant: -140)
        ]
        NSLayoutConstraint.activate(novaCenteredConstraints)
        NSLayoutConstraint.activate([
            verticalStackView.topAnchor.constraint(equalTo: safeAreaLayoutGuide.topAnchor, constant: 10.0),
            verticalStackView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -6.0),
            minimalizeButton.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 20.0),
            minimalizeButton.centerYAnchor.constraint(equalTo: centerYAnchor),
            minimalizeButton.widthAnchor.constraint(equalToConstant: 32.0),
            minimalizeButton.heightAnchor.constraint(equalToConstant: 32.0),
            verticalStackView.leadingAnchor.constraint(
                greaterThanOrEqualTo: minimalizeButton.trailingAnchor,
                constant: 6.0
            ),
            verticalStackView.heightAnchor.constraint(greaterThanOrEqualToConstant: 32.0)
        ])
    }

    func updateConfiguration(configuration: CallStatusViewInputType) {
        titleLabel.text = configuration.title
        timeLabel.text = configuration.displayString
        bitrateLabel.isHidden = !configuration.shouldShowBitrateLabel
        bitrateLabel.bitRateStatus = BitRateStatus(configuration.isConstantBitRate)
        if case .established = configuration.state { isNovaEstablished = true } else { isNovaEstablished = false }
        applyNovaTimeColor()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        CATransaction.begin()
        CATransaction.setDisableActions(true)
        novaScrim.frame = bounds.insetBy(dx: 0, dy: -bounds.height * 0.5).offsetBy(dx: 0, dy: bounds.height * 0.5)
        CATransaction.commit()
    }

    private func applyNovaStyle() {
        let overlay = novaOverlayStyle
        backgroundColor = overlay ? .clear : SemanticColors.View.backgroundDefault
        novaScrim.isHidden = !overlay
        novaEncryptionLabel.isHidden = !overlay
        verticalStackView.alignment = overlay ? .leading : .center
        NSLayoutConstraint.deactivate(overlay ? novaCenteredConstraints : novaLeadingConstraints)
        NSLayoutConstraint.activate(overlay ? novaLeadingConstraints : novaCenteredConstraints)
        titleLabel.textColor = overlay ? .white : SemanticColors.Label.textDefault
        minimalizeButton.tintColor = overlay ? .white : SemanticColors.View.backgroundDefaultBlack
        applyNovaTimeColor()
    }

    private func applyNovaTimeColor() {
        if novaOverlayStyle {
            timeLabel.textColor = isNovaEstablished ? IconLabelButton.novaTurquoise : .white
        } else {
            timeLabel.textColor = SemanticColors.Label.textDefault
        }
    }
}
