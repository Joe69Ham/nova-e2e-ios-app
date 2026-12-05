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
    /// Variante D · Halo+Orbit (Joe 01.12.2026): wie im Audioanruf – Verlaufsring, Lichthof, ASCII-Punktringe beim Klingeln.
    private let halo = NovaHaloView()
    /// Nova E2E (01.12.): Kreis wie im Audioanruf. Telefon und schmales iPad-Fenster: 40 % der kürzeren Seite.
    /// Groß: 40 % der Breite, höchstens 420 pt.
    private lazy var profileImageWidthConstraint = profileImageView.widthAnchor
        .constraint(equalToConstant: UserImageViewContainer.novaPhoneHeroSize).withPriority(.defaultHigh - 1.0)
    /// Gemessen am Audio-Anrufbildschirm (Simulator iPhone 17 Pro: Kreismitte 353 pt, Mitte des sicheren Bereichs 451 pt).
    static let novaAudioHeroCenterOffset: CGFloat = -98
    private var initials: (text: String, color: UIColor?)?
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
        halo.translatesAutoresizingMaskIntoConstraints = false
        halo.mode = .ringing // nur vor dem Verbinden sichtbar
        addSubview(halo)
        addSubview(profileImageView)
        // Ein geladenes Foto darf den Kreis nicht über seine Eigengröße aufblähen (Codex 30.11.).
        profileImageView.setContentCompressionResistancePriority(.defaultLow, for: .horizontal)
        profileImageView.setContentCompressionResistancePriority(.defaultLow, for: .vertical)
        profileImageView.setContentHuggingPriority(.defaultLow, for: .horizontal)
        profileImageView.setContentHuggingPriority(.defaultLow, for: .vertical)
        [titleLabel, callStateLabel, spaceView].forEach(stackView.addArrangedSubview)
        profileImageView.layer.cornerRadius = UserImageViewContainer.novaPhoneHeroSize / 2
        profileImageView.layer.masksToBounds = true
        profileImageView.contentMode = .scaleAspectFill
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        if referenceHeroCenter == nil {
            let size = novaHeroSize
            if abs(profileImageWidthConstraint.constant - size) > 0.5 {
                applyHeroSize()
            }
        }
        profileImageView.layer.cornerRadius = profileImageView.bounds.width / 2.0
        halo.circleDiameter = profileImageView.bounds.width
    }

    override func traitCollectionDidChange(_ previousTraitCollection: UITraitCollection?) {
        super.traitCollectionDidChange(previousTraitCollection)
        guard traitCollection.horizontalSizeClass != previousTraitCollection?.horizontalSizeClass else { return }
        applyHeroSize()
    }

    private var novaHeroSize: CGFloat {
        guard NovaCallLayout.prefersLarge(traitCollection) else {
            return UserImageViewContainer.phoneHeroDiameter(fitting: self)
        }
        let width = bounds.width > 0 ? bounds.width : UIScreen.main.bounds.width
        return min(width * UserImageViewContainer.novaPadHeroFraction, UserImageViewContainer.novaPadMaxSize)
    }

    private func applyHeroSize() {
        profileImageWidthConstraint.constant = novaHeroSize
        if let initials { setInitials(initials.text, color: initials.color) }
    }

    private lazy var defaultHeroCenter = profileImageView.centerYAnchor.constraint(
        equalTo: safeAreaLayoutGuide.centerYAnchor,
        constant: Self.novaAudioHeroCenterOffset
    ).withPriority(.defaultHigh - 1.0)
    private lazy var heroTop = profileImageView.topAnchor.constraint(
        greaterThanOrEqualTo: stackView.bottomAnchor, constant: 16
    )
    private lazy var heroBottom = profileImageView.bottomAnchor.constraint(
        lessThanOrEqualTo: bottomAnchor, constant: -20
    )
    private var referenceHeroCenter: NSLayoutConstraint?

    /// Nova E2E (01.12., Grok): Beim Ausrichten zählt nur der Abstand unter Name/Status (ohne den Abstandhalter) – der ist
    /// Pflicht, damit der Kreis auf kleinen iPhones/großer Schrift nie Name oder Status überdeckt; dort sitzt er dann etwas tiefer.
    private lazy var heroTopAligned = profileImageView.topAnchor.constraint(
        greaterThanOrEqualTo: callStateLabel.bottomAnchor, constant: 16
    )

    func alignPhoneHero(to reference: UIView, size: CGFloat) {
        NSLayoutConstraint.deactivate([defaultHeroCenter, heroTop, heroBottom, profileImageWidthConstraint])
        profileImageWidthConstraint.constant = size
        profileImageWidthConstraint.priority = .required - 1
        heroBottom.priority = .required
        let center = profileImageView.centerYAnchor.constraint(equalTo: reference.centerYAnchor)
            .withPriority(.required - 1)
        NSLayoutConstraint.activate([center, heroTopAligned, heroBottom, profileImageWidthConstraint])
        referenceHeroCenter = center
        if let initials { setInitials(initials.text, color: initials.color, side: size) }
    }

    func restoreHeroPlacement() {
        guard let center = referenceHeroCenter else { return }
        NSLayoutConstraint.deactivate([center, heroTopAligned, heroBottom, profileImageWidthConstraint])
        profileImageWidthConstraint.priority = .defaultHigh - 1.0
        heroTop.priority = .required
        heroBottom.priority = .required
        referenceHeroCenter = nil
        applyHeroSize()
        NSLayoutConstraint.activate([defaultHeroCenter, heroTop, heroBottom, profileImageWidthConstraint])
    }

    private func setupConstraints() {
        let spacerHeight = (UIScreen.main.bounds.height / 9.0) - 20.0
        NSLayoutConstraint.activate([
            stackView.topAnchor.constraint(greaterThanOrEqualTo: topAnchor).withPriority(.required),
            stackView.topAnchor.constraint(equalTo: topAnchor, constant: 6.0).withPriority(.defaultLow),
            stackView.leadingAnchor.constraint(equalTo: leadingAnchor),
            stackView.trailingAnchor.constraint(equalTo: trailingAnchor),
            profileImageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            halo.centerXAnchor.constraint(equalTo: profileImageView.centerXAnchor),
            halo.centerYAnchor.constraint(equalTo: profileImageView.centerYAnchor),
            halo.widthAnchor.constraint(equalTo: profileImageView.widthAnchor, multiplier: 1.7),
            halo.heightAnchor.constraint(equalTo: profileImageView.heightAnchor, multiplier: 1.7),
            profileImageWidthConstraint,
            profileImageView.heightAnchor.constraint(equalTo: profileImageView.widthAnchor),

            defaultHeroCenter,
            heroTop,
            heroBottom,
            spaceView.heightAnchor.constraint(equalToConstant: spacerHeight)
        ])
    }

    func setTitle(title: String) {
        titleLabel.text = title
    }

    func setProfileImage(image: UIImage?) {
        initials = nil // ein Foto ersetzt die Initialen dauerhaft
        profileImageView.image = image
    }

    /// Nova E2E (30.11.): Ohne Profilfoto blieb der Kreis leer (früher lag dahinter die Kamera-Vorschau). Initialen wie im
    /// Chat-Kopf (z. B. „N3“) auf der Akzentfarbe zeigen; ein geladenes Foto ersetzt sie.
    func setInitials(_ initials: String, color: UIColor?, side explicitSide: CGFloat? = nil) {
        self.initials = (initials, color)
        // = Kreisgröße der Constraints (Eigengröße darf nicht größer sein); Schrift wie im Audio-Kreis (44 / groß 72).
        let large = NovaCallLayout.prefersLarge(traitCollection)
        let side = explicitSide ?? (referenceHeroCenter != nil ? profileImageWidthConstraint.constant : novaHeroSize)
        let size = CGSize(width: side, height: side)
        let image = UIGraphicsImageRenderer(size: size).image { _ in
            (color ?? .darkGray).setFill()
            UIBezierPath(rect: CGRect(origin: .zero, size: size)).fill()
            let text = NSAttributedString(
                string: initials.localizedUppercase,
                attributes: [
                    .font: UIFont.systemFont(ofSize: large ? 72 : 44, weight: .semibold),
                    .foregroundColor: UIColor.white
                ]
            )
            let textSize = text.size()
            text.draw(at: CGPoint(x: (size.width - textSize.width) / 2, y: (size.height - textSize.height) / 2))
        }
        profileImageView.image = image
    }

    func updateState(state: CallStatusViewState) {
        callStateLabel.text = state.displayString
        // Grok NIEDRIG 12: Orbit nur beim Klingeln/Verbinden, danach ruhiger Ring.
        switch state {
        case .ringingIncoming, .ringingOutgoing, .connecting:
            halo.mode = .ringing
        case .terminating:
            halo.mode = .dimmed
        default:
            halo.mode = .active
        }
    }

    func setProfileImage(hidden: Bool) {
        profileImageView.isHidden = hidden
        halo.isHidden = hidden
    }

}

// MARK: - Helper

private let callDurationFormatter: DateComponentsFormatter = {
    let formatter = DateComponentsFormatter()
    formatter.allowedUnits = [.minute, .second]
    formatter.zeroFormattingBehavior = .pad
    return formatter
}()
