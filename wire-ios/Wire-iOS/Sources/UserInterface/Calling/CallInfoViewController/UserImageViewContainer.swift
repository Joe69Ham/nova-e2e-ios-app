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
import WireSyncEngine

enum NovaCallLayout {
    /// iPad and an unfolded foldable report a regular width. A compact split stays at the phone size.
    static func prefersLarge(_ traits: UITraitCollection) -> Bool {
        switch traits.horizontalSizeClass {
        case .regular:
            true
        case .compact:
            false
        default:
            UIDevice.current.userInterfaceIdiom == .pad
        }
    }
}

final class UserImageViewContainer: UIView {
    private let userImageView: UserImageView
    /// Nova E2E (Variante D · Halo+Orbit): Verlaufsring, Lichthof und ASCII-Punktringe statt der alten Pulsringe.
    private let halo = NovaHaloView()
    private let compactMaxSize: CGFloat
    private let yOffset: CGFloat
    private var centerYConstraint: NSLayoutConstraint!
    private var wrapTopConstraint: NSLayoutConstraint!
    private var wrapBottomConstraint: NSLayoutConstraint!
    private var maxWidthConstraint: NSLayoutConstraint!
    private var maxHeightConstraint: NSLayoutConstraint!
    private var largeWidthConstraint: NSLayoutConstraint!
    private var squareConstraint: NSLayoutConstraint!
    private var preferredWidthConstraint: NSLayoutConstraint!
    private var pulseWanted = false
    private var wrapsImage = false
    private var usesLargeLayout = false

    static let novaPadMaxSize: CGFloat = 420
    /// Joe 01.12.2026: Profilkreis überall 40 % der Breite (iPad höchstens 420 pt), wie auf dem iPhone.
    static let novaPadHeroFraction: CGFloat = 0.40
    /// Nova E2E (01.12., Joe): ein Maß für alle vier Anrufzustände (Audio/Video, ein-/ausgehend):
    /// 40 % der kürzeren Bildschirmseite. Auf dem iPad bleibt dieser Festwert 208 pt nur für Aufrufer
    /// ohne Fenster (Endbildschirm). Das schmale Fenster nimmt `phoneHeroDiameter(fitting:)`.
    static var novaPhoneHeroSize: CGFloat {
        guard UIDevice.current.userInterfaceIdiom == .phone else { return 208 }
        let bounds = UIScreen.main.bounds
        return (min(bounds.width, bounds.height) * 0.40).rounded()
    }

    /// Joe 05.12.: iPhone bleibt bei der Bildschirmseite. iPad im kompakten Fenster: 40 % der kürzeren
    /// Fensterseite, keine 208-pt-Sonderform. Das volle iPad nutzt den großen Zweig, nicht diese Funktion.
    static func phoneHeroDiameter(fitting view: UIView) -> CGFloat {
        if UIDevice.current.userInterfaceIdiom == .phone {
            return novaPhoneHeroSize
        }
        let windowBounds = view.window?.bounds ?? .zero
        let shorter: CGFloat
        if windowBounds.width > 1, windowBounds.height > 1 {
            shorter = min(windowBounds.width, windowBounds.height)
        } else {
            let screen = UIScreen.main.bounds
            shorter = min(screen.width, screen.height)
        }
        return (shorter * 0.40).rounded()
    }

    var user: UserType? {
        didSet {
            userImageView.user = user
        }
    }

    func showFallbackInitials(_ initials: String) {
        userImageView.novaShowFallbackInitials(initials)
    }

    var onHeroImageChange: ((UIImage?) -> Void)? {
        didSet { userImageView.onAvatarContentChange = onHeroImageChange }
    }

    init(
        size: UserImageView.Size,
        maxSize: CGFloat,
        yOffset: CGFloat,
        userSession: UserSession?
    ) {
        self.userImageView = UserImageView(size: size)
        self.compactMaxSize = maxSize
        self.yOffset = yOffset
        super.init(frame: .zero)
        setupViews()
        createConstraints()
        userImageView.onAvatarContentChange = { [weak self] image in
            self?.onHeroImageChange?(image)
        }

        userImageView.userSession = userSession
        NotificationCenter.default.addObserver(
            self,
            selector: #selector(reduceMotionChanged),
            name: UIAccessibility.reduceMotionStatusDidChangeNotification,
            object: nil
        )
    }

    @available(*, unavailable)
    required init?(coder aDecoder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    private func setupViews() {
        clipsToBounds = false
        userImageView.isAccessibilityElement = false
        userImageView.translatesAutoresizingMaskIntoConstraints = false
        userImageView.initialsColor = .white
        halo.translatesAutoresizingMaskIntoConstraints = false
        addSubview(halo)
        addSubview(userImageView)

        let priority: Float = 249
        userImageView.setContentHuggingPriority(UILayoutPriority(rawValue: priority), for: .vertical)
        userImageView.setContentHuggingPriority(UILayoutPriority(rawValue: priority), for: .horizontal)
        userImageView.setContentCompressionResistancePriority(UILayoutPriority(rawValue: priority), for: .vertical)
        userImageView.setContentCompressionResistancePriority(UILayoutPriority(rawValue: priority), for: .horizontal)

        userImageView.setImageConstraint(resistance: priority, hugging: priority)
    }

    private func createConstraints() {
        centerYConstraint = userImageView.centerYAnchor.constraint(equalTo: centerYAnchor, constant: yOffset)
        wrapTopConstraint = userImageView.topAnchor.constraint(equalTo: topAnchor, constant: 8)
        wrapBottomConstraint = userImageView.bottomAnchor.constraint(equalTo: bottomAnchor, constant: -8)
        maxWidthConstraint = userImageView.widthAnchor.constraint(lessThanOrEqualToConstant: compactMaxSize)
        maxHeightConstraint = userImageView.heightAnchor.constraint(lessThanOrEqualToConstant: compactMaxSize)
        largeWidthConstraint = userImageView.widthAnchor.constraint(equalTo: widthAnchor, multiplier: Self.novaPadHeroFraction)
        largeWidthConstraint.priority = .defaultHigh
        squareConstraint = userImageView.heightAnchor.constraint(equalTo: userImageView.widthAnchor)
        preferredWidthConstraint = userImageView.widthAnchor.constraint(equalToConstant: Self.novaPhoneHeroSize)
        preferredWidthConstraint.priority = .defaultHigh
        wrapTopConstraint.isActive = false
        wrapBottomConstraint.isActive = false
        largeWidthConstraint.isActive = false
        squareConstraint.isActive = false
        preferredWidthConstraint.isActive = false

        NSLayoutConstraint.activate([
            centerYConstraint,
            userImageView.centerXAnchor.constraint(equalTo: centerXAnchor),
            userImageView.leadingAnchor.constraint(greaterThanOrEqualTo: leadingAnchor),
            userImageView.topAnchor.constraint(greaterThanOrEqualTo: topAnchor),
            userImageView.trailingAnchor.constraint(lessThanOrEqualTo: trailingAnchor),
            userImageView.bottomAnchor.constraint(lessThanOrEqualTo: bottomAnchor),
            maxWidthConstraint,
            maxHeightConstraint,
            halo.centerXAnchor.constraint(equalTo: userImageView.centerXAnchor),
            halo.centerYAnchor.constraint(equalTo: userImageView.centerYAnchor),
            // Punktringe laufen bis 1,45× Radius nach außen – Fläche größer als der Kreis, ohne das Layout zu verändern.
            halo.widthAnchor.constraint(equalTo: userImageView.widthAnchor, multiplier: 1.7),
            halo.heightAnchor.constraint(equalTo: userImageView.heightAnchor, multiplier: 1.7)
        ])
    }

    /// Rings while the call is ringing. Stays off when the system asks to reduce motion.
    func setPulseEnabled(_ enabled: Bool) {
        pulseWanted = enabled
        updatePulse()
    }

    /// Regular width (iPad, unfolded foldable): 40 % of the width, at most 420 pt. Phone stays the hero size.
    func applyLargeLayout(_ large: Bool) {
        guard wrapsImage else { return }
        usesLargeLayout = large
        largeWidthConstraint.isActive = large
        squareConstraint.isActive = true
        preferredWidthConstraint.isActive = !large
        let phone = Self.phoneHeroDiameter(fitting: self)
        preferredWidthConstraint.constant = phone
        maxWidthConstraint.constant = large ? Self.novaPadMaxSize : max(compactMaxSize, phone)
        maxHeightConstraint.constant = large ? Self.novaPadMaxSize : max(compactMaxSize, phone)
        userImageView.initialsFont = .systemFont(ofSize: large ? 72 : 44, weight: .semibold)
    }

    /// Kompaktes Fenster: Kreis aus der aktuellen Fenstergröße. Der große iPad-Zweig hängt an der Breite.
    func refreshCompactDiameter() {
        guard wrapsImage, !usesLargeLayout else { return }
        let phone = Self.phoneHeroDiameter(fitting: self)
        guard abs(preferredWidthConstraint.constant - phone) > 0.5 else { return }
        preferredWidthConstraint.constant = phone
        let cap = max(compactMaxSize, phone)
        maxWidthConstraint.constant = cap
        maxHeightConstraint.constant = cap
    }

    /// The container hugs the photo so the name can sit directly underneath.
    func setWrapsImage(_ wraps: Bool) {
        wrapsImage = wraps
        centerYConstraint.isActive = !wraps
        wrapTopConstraint.isActive = wraps
        wrapBottomConstraint.isActive = wraps
        guard wraps else {
            squareConstraint.isActive = false
            preferredWidthConstraint.isActive = false
            largeWidthConstraint.isActive = false
            return
        }
    }

    override func layoutSubviews() {
        refreshCompactDiameter()
        super.layoutSubviews()
        halo.circleDiameter = userImageView.bounds.width
        updatePulse()
    }

    func setCallChrome(enabled: Bool) {
        userImageView.container.layer.borderWidth = 0 // Variante D: Verlaufsring (NovaHaloView) statt weißem Rand
        userImageView.container.layer.borderColor = UIColor(white: 1, alpha: 0.88).cgColor
        if enabled {
            userImageView.initialsColor = .white
        }
    }

    @objc
    private func reduceMotionChanged() {
        updatePulse()
    }

    private func updatePulse() {
        // Reduce Motion behandelt NovaHaloView selbst (nur stehender Ring).
        halo.mode = pulseWanted ? .ringing : .active
    }
}

/// Concentric rings that grow and fade around the profile photo.
private final class CallPulseRingsView: UIView {

    private let replicator = CAReplicatorLayer()
    private let ring = CAShapeLayer()
    private var animating = false

    override init(frame: CGRect) {
        super.init(frame: frame)
        isUserInteractionEnabled = false
        clipsToBounds = false
        replicator.instanceCount = 3
        replicator.instanceDelay = 0.55
        ring.fillColor = nil
        ring.strokeColor = UIColor(white: 1, alpha: 0.55).cgColor
        ring.lineWidth = 1.5
        ring.opacity = 0
        replicator.addSublayer(ring)
        layer.addSublayer(replicator)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        replicator.frame = bounds
        ring.frame = bounds
        let inset = ring.lineWidth / 2
        ring.path = UIBezierPath(ovalIn: bounds.insetBy(dx: inset, dy: inset)).cgPath
    }

    func setActive(_ active: Bool) {
        guard active, bounds.width > 1 else {
            animating = false
            ring.removeAnimation(forKey: "pulse")
            ring.opacity = 0
            isHidden = !active
            return
        }
        if animating, ring.animation(forKey: "pulse") != nil {
            isHidden = false
            return
        }
        animating = true
        isHidden = false
        let scale = CABasicAnimation(keyPath: "transform.scale")
        scale.fromValue = 1
        scale.toValue = 1.22
        let opacity = CABasicAnimation(keyPath: "opacity")
        opacity.fromValue = 0.5
        opacity.toValue = 0
        let group = CAAnimationGroup()
        group.animations = [scale, opacity]
        group.duration = 1.7
        group.repeatCount = .infinity
        group.timingFunction = CAMediaTimingFunction(name: .easeOut)
        ring.opacity = 0.5
        ring.add(group, forKey: "pulse")
    }
}
