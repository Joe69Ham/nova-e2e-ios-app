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

/// Nova E2E (N5): ein Eintrag im „+“-Menü der Leiste (`plusEntries` in Conversations.tsx)
public struct NovaPlusEntry {
    public let icon: NovaIcon
    public let title: String
    public let hint: String
    public let action: () -> Void

    public init(icon: NovaIcon, title: String, hint: String, action: @escaping () -> Void) {
        self.icon = icon
        self.title = title
        self.hint = hint
        self.action = action
    }
}

/// Nova E2E (N5): Menü über dem „+“ wie `.nova-sheet` / `.nova-sheet-scrim`: abgedunkelter, leicht unscharfer Hintergrund;
/// Glas-Karte 34 pt vom Rand, 108 pt über dem unteren Rand, Radius 26, Innenabstand 8; Einträge mit Perle (40, Symbol 21),
/// Titel 15 pt halbfett #eef1f4, Hinweis 12,5 pt rgba(222, 228, 234, 0.64), Pfeil rgba(222, 228, 234, 0.42).
final class NovaPlusSheetView: UIView {

    var onClose: (() -> Void)?

    private let scrim = UIVisualEffectView(effect: nil)
    private let card = UIView()
    private let cardFill = CAGradientLayer()

    init(entries: [NovaPlusEntry], bottomInset: CGFloat) {
        super.init(frame: .zero)

        scrim.alpha = 0.9
        scrim.contentView.backgroundColor = NovaWebColors.adaptive(
            light: 0x24292E,
            dark: 0x020305,
            lightAlpha: 0.25,
            darkAlpha: 0.52
        )
        scrim.addGestureRecognizer(UITapGestureRecognizer(target: self, action: #selector(close)))
        addSubview(scrim)

        card.layer.cornerRadius = 26
        card.layer.cornerCurve = .continuous
        card.layer.borderWidth = 1
        updateNovaLayerColors { [weak self] traits in
            guard let self else { return }
            let isDark = traits.userInterfaceStyle == .dark
            scrim.effect = UIBlurEffect(style: isDark ? .systemUltraThinMaterialDark : .systemUltraThinMaterialLight)
            card.layer.borderColor = NovaWebColors.glass(alpha: 0.14).resolvedColor(with: traits).cgColor
            cardFill.colors = [
                NovaWebColors.adaptive(light: 0xF4F6F8, dark: 0x2C3036, darkAlpha: 0.86),
                NovaWebColors.adaptive(light: 0xE4E9EE, dark: 0x14161A, darkAlpha: 0.92)
            ].map { $0.resolvedColor(with: traits).cgColor }
        }
        cardFill.cornerRadius = 26
        card.layer.insertSublayer(cardFill, at: 0)
        card.layer.shadowColor = UIColor.black.cgColor
        card.layer.shadowOpacity = 0.6
        card.layer.shadowRadius = 20
        card.layer.shadowOffset = CGSize(width: 0, height: 18)
        addSubview(card)

        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 2
        card.addSubview(stack)
        for entry in entries {
            stack.addArrangedSubview(row(for: entry))
        }

        scrim.translatesAutoresizingMaskIntoConstraints = false
        card.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scrim.leadingAnchor.constraint(equalTo: leadingAnchor),
            scrim.trailingAnchor.constraint(equalTo: trailingAnchor),
            scrim.topAnchor.constraint(equalTo: topAnchor),
            scrim.bottomAnchor.constraint(equalTo: bottomAnchor),
            card.leadingAnchor.constraint(equalTo: leadingAnchor, constant: 34),
            card.trailingAnchor.constraint(equalTo: trailingAnchor, constant: -34),
            card.bottomAnchor.constraint(equalTo: safeAreaLayoutGuide.bottomAnchor, constant: -bottomInset),
            stack.leadingAnchor.constraint(equalTo: card.leadingAnchor, constant: 8),
            stack.trailingAnchor.constraint(equalTo: card.trailingAnchor, constant: -8),
            stack.topAnchor.constraint(equalTo: card.topAnchor, constant: 8),
            stack.bottomAnchor.constraint(equalTo: card.bottomAnchor, constant: -8)
        ])
    }

    @available(*, unavailable)
    required init?(coder: NSCoder) {
        fatalError("init(coder:) has not been implemented")
    }

    override func layoutSubviews() {
        super.layoutSubviews()
        cardFill.frame = card.bounds
    }

    @objc private func close() {
        onClose?()
    }

    private func row(for entry: NovaPlusEntry) -> UIView {
        let button = UIControl()
        button.isAccessibilityElement = true
        button.accessibilityLabel = entry.title
        button.accessibilityHint = entry.hint
        button.accessibilityTraits = .button
        button.addAction(UIAction { [weak self] _ in
            self?.onClose?()
            entry.action()
        }, for: .touchUpInside)

        let pearl = UIView()
        pearl.layer.cornerRadius = 20
        pearl.layer.borderWidth = 1
        pearl.updateNovaLayerColors { [weak pearl] traits in
            pearl?.layer.borderColor = NovaWebColors.glass(alpha: 0.16).resolvedColor(with: traits).cgColor
        }
        pearl.backgroundColor = NovaWebColors.glass(alpha: 0.08)
        pearl.isUserInteractionEnabled = false
        let icon = UIImageView(image: entry.icon.image)
        icon.tintColor = NovaWebColors.foreground
        pearl.addSubview(icon)

        let title = UILabel()
        title.text = entry.title
        title.font = .systemFont(ofSize: 15, weight: .semibold)
        title.textColor = NovaWebColors.foreground
        let hint = UILabel()
        hint.text = entry.hint
        hint.font = .systemFont(ofSize: 12.5)
        hint.numberOfLines = 0
        hint.textColor = NovaWebColors.secondaryForeground(darkAlpha: 0.64)
        let texts = UIStackView(arrangedSubviews: [title, hint])
        texts.axis = .vertical
        texts.spacing = 2
        texts.isUserInteractionEnabled = false

        let chevron = UIImageView(image: NovaIcon.chevron.image)
        chevron.tintColor = NovaWebColors.secondaryForeground(darkAlpha: 0.42)

        [pearl, texts, chevron].forEach {
            $0.translatesAutoresizingMaskIntoConstraints = false
            button.addSubview($0)
        }
        icon.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            pearl.leadingAnchor.constraint(equalTo: button.leadingAnchor, constant: 10),
            pearl.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            pearl.widthAnchor.constraint(equalToConstant: 40),
            pearl.heightAnchor.constraint(equalToConstant: 40),
            icon.centerXAnchor.constraint(equalTo: pearl.centerXAnchor),
            icon.centerYAnchor.constraint(equalTo: pearl.centerYAnchor),
            icon.widthAnchor.constraint(equalToConstant: 21),
            icon.heightAnchor.constraint(equalToConstant: 21),
            texts.leadingAnchor.constraint(equalTo: pearl.trailingAnchor, constant: 12),
            texts.topAnchor.constraint(equalTo: button.topAnchor, constant: 9),
            texts.bottomAnchor.constraint(equalTo: button.bottomAnchor, constant: -9),
            chevron.leadingAnchor.constraint(equalTo: texts.trailingAnchor, constant: 12),
            chevron.trailingAnchor.constraint(equalTo: button.trailingAnchor, constant: -10),
            chevron.centerYAnchor.constraint(equalTo: button.centerYAnchor),
            chevron.widthAnchor.constraint(equalToConstant: 16),
            chevron.heightAnchor.constraint(equalToConstant: 16),
            button.heightAnchor.constraint(greaterThanOrEqualToConstant: 58)
        ])
        return button
    }

}
