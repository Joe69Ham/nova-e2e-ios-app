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
import WireCommonComponents
import WireDataModel
import WireDesign

extension CallStatusViewState {
    typealias CallStatus = L10n.Localizable.Call.Status

    var isIncoming: Bool {
        switch self {
        case .ringingIncoming: true
        default: false
        }
    }

    var requiresShowingStatusView: Bool {
        switch self {
        case .none, .established: false
        default: true
        }
    }

    var displayString: String {
        switch self {
        case .none: ""
        case .connecting: CallStatus.connecting
        case let .ringingIncoming(name: name?): CallStatus.Incoming.user("\(name)")
        case .ringingIncoming(name: nil): CallStatus.incoming
        case .ringingOutgoing: CallStatus.outgoing
        case let .established(duration: duration): callDurationFormatter.string(from: duration) ?? ""
        case .reconnecting: CallStatus.reconnecting
        case .terminating: CallStatus.terminating
        }
    }
}

final class EstablishingCallStatusView: UIView {

    private let titleLabel = DynamicFontLabel(
        text: "",
        fontSpec: .largeSemiboldFont,
        color: SemanticColors.Label.textDefault
    )

    private let callStateLabel = DynamicFontLabel(
        text: L10n.Localizable.Voice.Calling.title,
        fontSpec: .mediumRegularFont,
        color: SemanticColors.Label.textDefault
    )

    private let spaceView = UIView()
    private let profileImageView = UIImageView()
    private let stackView = UIStackView(axis: .vertical)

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
        [stackView, profileImageView, spaceView].forEach { $0.translatesAutoresizingMaskIntoConstraints = false }
        stackView.alignment = .center
        stackView.spacing = 8
        addSubview(stackView)
        // Nova E2E (30.11.): Kreis als Geschwister unter dem Stack, wie es die Constraints beschreiben. Als Teil des Stacks
        // war „top >= stack.bottom + 16“ unlösbar, der Kreis schrumpfte auf 0×0 (fiel bisher nicht auf, weil das Bild im
        // Videoanruf hinter der Kamera-Vorschau ausgeblendet war).
        addSubview(profileImageView)
        // Ein geladenes Foto darf den 128-pt-Kreis nicht über seine Eigengröße aufblähen (Codex 30.11.).
        profileImageView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        profileImageView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        profileImageView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        profileImageView.setContentHuggingPriority(.defaultLow, for: .vertical)
        [titleLabel, callStateLabel, spaceView].forEach(stackView.addArrangedSubview)
        profileImageView.layer.cornerRadius = 64.0
        profileImageView.layer.masksToBounds = true
        profileImageView.contentMode = .scaleAspectFill
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        profileImageView.layer.cornerRadius = profileImageView.bounds.width / 2.0
    }

    private func setupConstraints() {
        let spacerHeight = (UIScreen.main.bounds.height / 9.0) - 20.0
        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(greaterThanOrEqualTo: topAnchor).withPriority(.required),
            stackView.topAnchor.constraint(equalTo: topAnchor, constant: 6.0).withPriority(.defaultLow),
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor),
            profileImageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            profileImageView.widthAnchor.constraint(equalToConstant: 128.0).withPriority(.defaultHigh - 1.0),
            profileImageView.heightAnchor.constraint(equalTo: profileImageView.widthAnchor),

            profileImageView.centerYAnchor.constraint(equalTo: centerYAnchor).withPriority(.defaultLow + 1.0),
            profileImageView.topAnchor.constraint(greaterThanOrEqualTo: stackView.bottomAnchor, constant: 16.0)
                .withPriority(.required),
            profileImageView.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor, constant: -20.0)
                .withPriority(.required),
            spaceView.heightAnchor.constraint(equalToConstant: spacerHeight)
        ])
    }

    func setTitle(title: String) {
        titleLabel.text = title
    }

    func setProfileImage(image: UIImage?) {
        profileImageView.image = image
    }

    /// Nova E2E (30.11.): Ohne Profilfoto blieb der Kreis leer (früher lag dahinter die Kamera-Vorschau). Initialen wie im
    /// Chat-Kopf (z. B. „N3“) auf der Akzentfarbe zeigen; ein geladenes Foto ersetzt sie.
    func setInitials(_ initials: String, color: UIColor?) {
        let size = CGSize(width: 128, height: 128) // = Kreisgröße der Constraints (Eigengröße darf nicht größer sein)
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            (color ?? .darkGray).setFill()
            UIBezierPath(rect: CGRect(origin: .zero, size: size)).fill()
            let text = NSAttributedString(
                string: initials.localizedUppercase,
                attributes: [.font: UIFont.systemFont(ofSize: 48, weight: .semibold), .foregroundColor: UIColor.white]
            )
            let textSize = text.size()
            text.draw(at: CGPoint(x: (size.width - textSize.width) / 2, y: (size.height - textSize.height) / 2))
        }
        profileImageView.image = image
    }

    func updateState(state: CallStatusViewState) {
        callStateLabel.text = state.displayString
    }

    func setProfileImage(hidden: Bool) {
        profileImageView.isHidden = hidden
    }

}

// MARK: - Helper

private let callDurationFormatter: DateComponentsFormatter = {
    let formatter = DateComponentsFormatter()
    formatter.allowedUnits = [.minute, .second]
    formatter.zeroFormattingBehavior = .pad
    return formatter
}()
