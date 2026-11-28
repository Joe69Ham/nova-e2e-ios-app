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

/// Nova E2E: Schalter für die Navigation wie in der Vorschau-Handy-Ansicht der Web-App (Joe, 15.11.2026).
/// `false` = Wire-Tableiste wie bisher (abgeschaltet, nicht gelöscht).
public enum NovaNavigation {
    public static var useBottomNav = true
    /// Kopfzeile der Chatliste: Vorschau ab 16.11.2026 (Übergabe NovaOS-Agent) EINE Zeile – Profilbild links, Titel mittig,
    /// „…“ rechts; die eigene große Titelzeile entfällt. `true` = große Überschrift wie zuvor (abgeschaltet, nicht gelöscht).
    public static var useLargeListTitle = false
    /// Platz, den die schwebende Leiste unten belegt (Höhe 68 + Abstand 14, `.nova-bottom-nav`)
    static let reservedHeight: CGFloat = 68 + 14
}

/// Nova E2E: schwebende Glas-Leiste unten wie `NovaNav/NovaBottomNav.tsx` und `.nova-bottom-nav*` in novae2e.less:
/// 12 pt vom Rand, 14 pt über dem unteren Rand, Höhe 68, Radius 28, Glas (Unschärfe + Verlauf), heller Rand oben,
/// aktiver Tab weiß mit Lichtschein und Punkt, inaktive Tabs rgba(222, 228, 234, 0.8), Beschriftung 10,5 pt.
/// Einträge links: Chats, Anrufe; rechts: Kontakte, Einstellungen mit eigenem Profilbild (N3/N4).
final class NovaBottomNavView: UIView {

    struct Tab {
        let content: NovaBarTab
        let title: String
        let icon: NovaIcon?
    }

    var onSelect: ((NovaBarTab) -> Void)?

    /// N5: runder „+“-Knopf in der Mulde der Leiste (`.nova-bottom-nav__plus`)
    var onPlus: (() -> Void)?
    var showsPlus = false {
        didSet { plusButton.isHidden = !showsPlus; buildTabs() }
    }
    var isPlusOpen = false {
        didSet {
            UIView.animate(withDuration: 0.22) {
                // offen: das Plus wird zum ✕ (Vorschau); eigenes Bild, weil das Button-Bild beim Drehen verschwand
                self.plusIcon.transform = self.isPlusOpen ? CGAffineTransform(rotationAngle: .pi / 4) : .identity
                self.plusButton.layer.shadowOpacity = self.isPlusOpen ? 0.3 : 0.12
            }
        }
    }
    private let plusButton = UIButton(type: .custom)
    private let plusIcon = UIImageView(image: NovaIcon.plus.image)

    /// Eigenes Profilbild für den Einstellungen-Tab (wie im Web statt eines Symbols)
    var settingsAvatar: UIView? {
        didSet { buildTabs() }
    }

    var tabs: [Tab] = [] {
        didSet { buildTabs() }
    }

    private var active: NovaBarTab?

    private let shade = CAShapeLayer()
    private let blur = UIVisualEffectView(effect: nil)
    private let tint = CAGradientLayer()
    private let glassMask = CAShapeLayer()
    private let rim = CAShapeLayer()
    private let rimLight = CAGradientLayer()
    private let rimLightMask = CAShapeLayer()
    private let glow = UIView()
    private let glowLine = CAGradientLayer()
    private let stack = UIStackView()

    fileprivate static let activeColor = NovaWebColors.adaptive(light: 0x24292E, dark: 0xFFFFFF)
    private static let inactive = NovaWebColors.secondaryForeground(darkAlpha: 0.8)

    init(tabs: [Tab]) {
        super.init(frame: .zero)
        self.tabs = tabs

        layer.addSublayer(shade)
        shade.fillColor = UIColor.black.withAlphaComponent(0.62).cgColor
        shade.shadowColor = UIColor.black.cgColor
        shade.shadowOpacity = 1
        shade.shadowRadius = 13
        shade.shadowOffset = CGSize(width: 0, height: 10)
        shade.opacity = 0.62

        addSubview(blur)
        blur.layer.mask = glassMask
        // background: linear-gradient(180deg, rgba(255,255,255,.16), rgba(255,255,255,.05)), rgba(10,12,15,.7)
        blur.contentView.backgroundColor = NovaWebColors.adaptive(light: 0xF4F6F8, dark: 0x0A0C0F, darkAlpha: 0.7)
        blur.contentView.layer.addSublayer(tint)

        rim.fillColor = nil
        rim.lineWidth = 1
        layer.addSublayer(rim)
        updateNovaLayerColors { [weak self] traits in
            guard let self else { return }
            let isDark = traits.userInterfaceStyle == .dark
            blur.effect = UIBlurEffect(style: isDark ? .systemUltraThinMaterialDark : .systemUltraThinMaterialLight)
            tint.colors = [0.16, 0.05].map {
                NovaWebColors.glass(alpha: $0).resolvedColor(with: traits).cgColor
            }
            rim.strokeColor = NovaWebColors.glass(alpha: 0.14).resolvedColor(with: traits).cgColor
            rimLight.colors = [0.62, 0.16, 0].map {
                NovaWebColors.glass(alpha: $0).resolvedColor(with: traits).cgColor
            }
        }
        rimLight.locations = [0, 0.22, 0.55]
        rimLightMask.fillColor = nil
        rimLightMask.strokeColor = UIColor.white.cgColor
        rimLightMask.lineWidth = 2.2
        rimLight.mask = rimLightMask
        layer.addSublayer(rimLight)

        // Lichtschein des aktiven Tabs (.nova-bottom-nav__glow: 76 × 60, radialer Schein + Lichtstrich oben)
        glow.isUserInteractionEnabled = false
        glow.frame = CGRect(x: 0, y: -4, width: 76, height: 60)
        let schein = CAGradientLayer()
        schein.type = .radial
        schein.colors = [
            UIColor(red: 235 / 255, green: 240 / 255, blue: 245 / 255, alpha: 0.45).cgColor,
            UIColor(red: 235 / 255, green: 240 / 255, blue: 245 / 255, alpha: 0.12).cgColor,
            UIColor.clear.cgColor
        ]
        schein.locations = [0, 0.56, 1]
        schein.startPoint = CGPoint(x: 0.5, y: 0.26)
        schein.endPoint = CGPoint(x: 1, y: 0.86)
        schein.frame = glow.bounds
        glow.layer.addSublayer(schein)
        glowLine.startPoint = CGPoint(x: 0, y: 0.5)
        glowLine.endPoint = CGPoint(x: 1, y: 0.5)
        glowLine.colors = [UIColor.clear.cgColor, UIColor(white: 1, alpha: 0.95).cgColor, UIColor.clear.cgColor]
        glowLine.frame = CGRect(x: 23, y: 4, width: 30, height: 1.5)
        glowLine.shadowColor = UIColor.white.cgColor
        glowLine.shadowOpacity = 0.7
        glowLine.shadowRadius = 4
        glowLine.shadowOffset = .zero
        glow.layer.addSublayer(glowLine)
        addSubview(glow)

        stack.axis = .horizontal
        stack.distribution = .fill
        addSubview(stack)

        // „+“: 56 × 56, 26 pt über der Leiste, Glas mit hellem Rand, weißes Plus (NovaIcon plus, 26)
        plusButton.isHidden = true
        plusButton.layer.cornerRadius = 28
        plusButton.layer.borderWidth = 1
        plusButton.backgroundColor = NovaWebColors.adaptive(light: 0xF4F6F8, dark: 0x0A0C0F, darkAlpha: 0.55)
        let plusGlas = CAGradientLayer()
        plusButton.updateNovaLayerColors { [weak plusButton = self.plusButton] traits in
            plusButton?.layer.borderColor = NovaWebColors.glass(alpha: 0.24).resolvedColor(with: traits).cgColor
            plusGlas.colors = [0.3, 0.09].map {
                let alpha = traits.userInterfaceStyle == .dark ? $0 : $0 * 0.5
                return NovaWebColors.glass(alpha: alpha).resolvedColor(with: traits).cgColor
            }
        }
        plusGlas.frame = CGRect(x: 0, y: 0, width: 56, height: 56)
        plusGlas.cornerRadius = 28
        plusButton.layer.insertSublayer(plusGlas, at: 0)
        plusButton.layer.shadowColor = UIColor(red: 235 / 255, green: 240 / 255, blue: 245 / 255, alpha: 1).cgColor
        plusButton.layer.shadowOpacity = 0.12
        plusButton.layer.shadowRadius = 9
        plusButton.layer.shadowOffset = .zero
        plusIcon.tintColor = Self.activeColor
        plusIcon.contentMode = .scaleAspectFit
        plusIcon.isUserInteractionEnabled = false
        plusIcon.frame = CGRect(x: 15, y: 15, width: 26, height: 26)
        plusButton.addSubview(plusIcon)
        plusButton.accessibilityLabel = String(localized: "nova.plus", bundle: .module)
        plusButton.addAction(UIAction { [weak self] _ in self?.onPlus?() }, for: .touchUpInside)
        addSubview(plusButton)
        buildTabs()
    }

    /// Umriss mit Mulde für das „+“ (`notchPath` in NovaBottomNav.tsx: Radius 28, Mulde 37)
    static func notchPath(width w: CGFloat, height h: CGFloat) -> UIBezierPath {
        let r: CGFloat = 28, notch: CGFloat = 37
        let cx = w / 2, cy0: CGFloat = 2, jy = cy0 + 6
        let dx = sqrt(notch * notch - (jy - cy0) * (jy - cy0))
        let tx = (jy - cy0) / notch, ty = dx / notch
        let k: CGFloat = 9, s = notch + 18
        let path = UIBezierPath()
        path.move(to: CGPoint(x: r, y: 0))
        path.addLine(to: CGPoint(x: cx - s, y: 0))
        path.addCurve(
            to: CGPoint(x: cx - dx, y: jy),
            controlPoint1: CGPoint(x: cx - s + 10, y: 0),
            controlPoint2: CGPoint(x: cx - dx - tx * k, y: jy - ty * k)
        )
        let start = atan2(jy - cy0, -dx), end = atan2(jy - cy0, dx)
        path.addArc(withCenter: CGPoint(x: cx, y: cy0), radius: notch, startAngle: start, endAngle: end, clockwise: false)
        path.addCurve(
            to: CGPoint(x: cx + s, y: 0),
            controlPoint1: CGPoint(x: cx + dx + tx * k, y: jy - ty * k),
            controlPoint2: CGPoint(x: cx + s - 10, y: 0)
        )
        path.addLine(to: CGPoint(x: w - r, y: 0))
        path.addArc(withCenter: CGPoint(x: w - r, y: r), radius: r, startAngle: -.pi / 2, endAngle: 0, clockwise: true)
        path.addLine(to: CGPoint(x: w, y: h - r))
        path.addArc(withCenter: CGPoint(x: w - r, y: h - r), radius: r, startAngle: 0, endAngle: .pi / 2, clockwise: true)
        path.addLine(to: CGPoint(x: r, y: h))
        path.addArc(withCenter: CGPoint(x: r, y: h - r), radius: r, startAngle: .pi / 2, endAngle: .pi, clockwise: true)
        path.addLine(to: CGPoint(x: 0, y: r))
        path.addArc(withCenter: CGPoint(x: r, y: r), radius: r, startAngle: .pi, endAngle: .pi * 1.5, clockwise: true)
        path.close()
        return path
    }

    override func hitTest(_ point: CGPoint, with event: UIEvent?) -> UIView? {
        if !plusButton.isHidden, plusButton.frame.contains(point) {
            return plusButton
        }
        return super.hitTest(point, with: event)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    func setActive(_ content: NovaBarTab?) {
        active = content
        for (index, view) in stack.arrangedSubviews.compactMap({ $0 as? NovaTabButton }).enumerated() {
            view.isActive = tabs[index].content == content
        }
        setNeedsLayout()
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        let path = showsPlus
            ? Self.notchPath(width: bounds.width, height: bounds.height).cgPath
            : UIBezierPath(roundedRect: bounds, cornerRadius: 28).cgPath
        plusButton.frame = CGRect(x: bounds.midX - 28, y: -26, width: 56, height: 56)
        shade.path = path
        shade.shadowPath = path
        blur.frame = bounds
        glassMask.path = path
        tint.frame = bounds
        rim.path = path
        rimLight.frame = bounds
        rimLightMask.path = path
        stack.frame = bounds

        if let index = tabs.firstIndex(where: { $0.content == active }),
           stack.arrangedSubviews.filter({ $0 is NovaTabButton }).indices.contains(index) {
            stack.layoutIfNeeded()
            let tab = stack.arrangedSubviews.filter { $0 is NovaTabButton }[index]
            glow.alpha = 1
            glow.center.x = tab.frame.midX
        } else {
            glow.alpha = 0
        }
    }

    private func buildTabs() {
        stack.arrangedSubviews.forEach { $0.removeFromSuperview() }
        var first: UIView?
        let split = (tabs.count + 1) / 2
        for (index, tab) in tabs.enumerated() {
            if showsPlus, index == split {
                // Lücke für das „+“ (.nova-bottom-nav__gap: 92)
                let gap = UIView()
                gap.isUserInteractionEnabled = false
                gap.widthAnchor.constraint(equalToConstant: 92).isActive = true
                stack.addArrangedSubview(gap)
            }
            let button = NovaTabButton(
                title: tab.title,
                icon: tab.icon?.image,
                customIcon: tab.content == .content(.settings) ? settingsAvatar : nil
            )
            button.addAction(UIAction { [weak self] _ in self?.onSelect?(tab.content) }, for: .touchUpInside)
            button.isActive = tab.content == active
            stack.addArrangedSubview(button)
            if let first {
                button.widthAnchor.constraint(equalTo: first.widthAnchor).isActive = true
            } else {
                first = button
            }
        }
        setNeedsLayout()
    }

}

/// Nova E2E (N3/N4): Identität eines Eintrags der Leiste. Wire-Bereiche bleiben `MainTabBarControllerContent`;
/// Anrufe und Kontakte sind eigene Nova-Seiten (kein neuer Fall im Wire-Enum, das an vielen Stellen ausgewertet wird).
enum NovaBarTab: Equatable {
    case content(MainTabBarControllerContent)
    case calls
    case contacts
}

/// Ein Tab (`.nova-tab`): Symbol 26 × 26 (Strich-Symbol 24), darunter die Beschriftung, aktiv mit Punkt unten.
private final class NovaTabButton: UIControl {

    private let iconView = UIImageView()
    private let label = UILabel()
    private let dot = UIView()
    private var customIcon: UIView?

    var isActive = false {
        didSet { update() }
    }

    init(title: String, icon: UIImage?, customIcon: UIView?) {
        super.init(frame: .zero)
        accessibilityLabel = title
        accessibilityTraits = .button
        isAccessibilityElement = true

        iconView.image = icon
        iconView.contentMode = .scaleAspectFit
        addSubview(iconView)
        if let customIcon {
            customIcon.isUserInteractionEnabled = false
            addSubview(customIcon)
            self.customIcon = customIcon
        }

        label.text = title
        label.textAlignment = .center
        label.adjustsFontSizeToFitWidth = true
        label.minimumScaleFactor = 0.8
        addSubview(label)

        dot.layer.cornerRadius = 2
        dot.backgroundColor = NovaBottomNavView.activeColor
        addSubview(dot)
        update()
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        // padding-top 11, Symbol 26, Abstand 4, Beschriftung; Punkt 4 × 4, 5 pt über dem unteren Rand
        let iconFrame = CGRect(x: (bounds.width - 26) / 2, y: 11, width: 26, height: 26)
        iconView.frame = iconFrame.insetBy(dx: 1, dy: 1)
        customIcon?.frame = iconFrame
        label.frame = CGRect(x: 2, y: iconFrame.maxY + 4, width: bounds.width - 4, height: 13)
        dot.frame = CGRect(x: bounds.midX - 2, y: bounds.height - 9, width: 4, height: 4)
    }

    private func update() {
        let color: UIColor = isActive ? NovaBottomNavView.activeColor : NovaBottomNavView.inactiveColor
        iconView.tintColor = color
        label.textColor = color
        label.font = .systemFont(ofSize: 10.5, weight: isActive ? .semibold : .medium)
        dot.isHidden = !isActive
        // aktives Symbol mit sanftem Schein (drop-shadow 0 0 5px rgba(235,240,245,.55))
        iconView.layer.shadowColor = UIColor(red: 235 / 255, green: 240 / 255, blue: 245 / 255, alpha: 1).cgColor
        iconView.layer.shadowOpacity = isActive ? 0.55 : 0
        iconView.layer.shadowRadius = 2.5
        iconView.layer.shadowOffset = .zero
        if isActive { accessibilityTraits.insert(.selected) } else { accessibilityTraits.remove(.selected) }
    }

}

extension NovaBottomNavView {
    static var inactiveColor: UIColor { inactive }
}
