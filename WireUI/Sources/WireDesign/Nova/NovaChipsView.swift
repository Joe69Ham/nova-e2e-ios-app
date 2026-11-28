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

/// Nova E2E: Filter-Chips der Chatliste wie in der Web-Vorschau (`NovaListTop.tsx`, `.nova-chips` / `.nova-chip`):
/// Höhe 32, Abstand 6, Innenabstand 13, Radius 16, Glas mit feinem Rand; inaktiv rgba(222, 228, 234, 0.74) 13,5 pt mittel,
/// aktiv weiß, halbfett, hellerer Verlauf, Rand 0,26 und sanfter Schein. Waagerecht scrollbar ohne Scrollbalken.
public final class NovaChipsView: UIView {

    public struct Item {
        public let title: String
        public let isActive: Bool
        public let action: () -> Void

        public init(title: String, isActive: Bool, action: @escaping () -> Void) {
            self.title = title
            self.isActive = isActive
            self.action = action
        }
    }

    private let scroll = UIScrollView()
    private let stack = UIStackView()

    public init(items: [Item]) {
        super.init(frame: .zero)
        scroll.showsHorizontalScrollIndicator = false
        scroll.clipsToBounds = false
        addSubview(scroll)
        stack.axis = .horizontal
        stack.spacing = 6
        stack.alignment = .center
        scroll.addSubview(stack)

        for item in items {
            stack.addArrangedSubview(NovaChip(item: item))
        }

        scroll.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: trailingAnchor),
            scroll.topAnchor.constraint(equalTo: topAnchor),
            scroll.bottomAnchor.constraint(equalTo: bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor, constant: 2),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor, constant: -2),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor, constant: 2),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor, constant: -2),
            stack.heightAnchor.constraint(equalTo: scroll.frameLayoutGuide.heightAnchor, constant: -4),
            heightAnchor.constraint(equalToConstant: 36)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

}

private final class NovaChip: UIControl {

    private let label = UILabel()
    private let verlauf = CAGradientLayer()
    private let action: () -> Void

    init(item: NovaChipsView.Item) {
        action = item.action
        super.init(frame: .zero)

        layer.cornerRadius = 16
        layer.cornerCurve = .continuous
        layer.borderWidth = 1
        let borderAlpha: CGFloat = item.isActive ? 0.26 : 0.12
        let gradientAlphas: [CGFloat] = item.isActive ? [0.28, 0.1] : [0.08, 0.02]
        updateNovaLayerColors { [weak self] traits in
            guard let self else { return }
            layer.borderColor = NovaWebColors.glass(alpha: borderAlpha).resolvedColor(with: traits).cgColor
            verlauf.colors = gradientAlphas.map {
                let alpha = traits.userInterfaceStyle == .dark ? $0 : $0 * 0.5
                return NovaWebColors.glass(alpha: alpha).resolvedColor(with: traits).cgColor
            }
        }
        layer.shadowColor = UIColor(red: 235 / 255, green: 240 / 255, blue: 245 / 255, alpha: 1).cgColor
        layer.shadowOpacity = item.isActive ? 0.2 : 0
        layer.shadowRadius = 8
        layer.shadowOffset = .zero

        verlauf.cornerRadius = 16
        verlauf.cornerCurve = .continuous
        layer.insertSublayer(verlauf, at: 0)

        label.text = item.title
        label.font = .systemFont(ofSize: 13.5, weight: item.isActive ? .semibold : .medium)
        label.textColor = item.isActive
            ? NovaWebColors.adaptive(light: 0x24292E, dark: 0xFFFFFF)
            : NovaWebColors.secondaryForeground(darkAlpha: 0.74)
        addSubview(label)
        label.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            label.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 13),
            label.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -13),
            label.centerYAnchor.constraint(equalTo: centerYAnchor),
            heightAnchor.constraint(equalToConstant: 32)
        ])

        isAccessibilityElement = true
        accessibilityLabel = item.title
        accessibilityTraits = item.isActive ? [.button, .selected] : .button
        addAction(UIAction { [weak self] _ in self?.action() }, for: .touchUpInside)
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        verlauf.frame = bounds
    }

    override var isHighlighted: Bool {
        didSet { transform = isHighlighted ? CGAffineTransform(scaleX: 0.97, y: 0.97) : .identity }
    }

}
