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

/// Nova E2E: Unterseite „Open-Source-Lizenzen“ unter „Über Nova E²E“ (Joe, 15.11.2026, Text freigegeben).
/// Hier stehen Copyright Wire Swiss GmbH und die GPL-3.0, damit die Lizenz erfüllt bleibt (vorne nur eine kurze Zeile).
/// Vorerst ohne Quellcode-Link (Joe); vor App Store / externen Testern Repos öffentlich + Link (docs/PLAN.md).
final class NovaLicensesViewController: UIViewController {

    override func viewDidLoad() {
        super.viewDidLoad()
        title = String(localized: "nova.licenses.title", defaultValue: "Open-source licenses")
        view.backgroundColor = SemanticColors.View.backgroundDefault

        let scroll = UIScrollView()
        let stack = UIStackView()
        stack.axis = .vertical
        stack.spacing = 8
        stack.isLayoutMarginsRelativeArrangement = true
        stack.directionalLayoutMargins = .init(top: 24, leading: 20, bottom: 32, trailing: 20)
        view.addSubview(scroll)
        scroll.addSubview(stack)
        scroll.translatesAutoresizingMaskIntoConstraints = false
        stack.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            scroll.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            scroll.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            scroll.topAnchor.constraint(equalTo: view.topAnchor),
            scroll.bottomAnchor.constraint(equalTo: view.bottomAnchor),
            stack.leadingAnchor.constraint(equalTo: scroll.contentLayoutGuide.leadingAnchor),
            stack.trailingAnchor.constraint(equalTo: scroll.contentLayoutGuide.trailingAnchor),
            stack.topAnchor.constraint(equalTo: scroll.contentLayoutGuide.topAnchor),
            stack.bottomAnchor.constraint(equalTo: scroll.contentLayoutGuide.bottomAnchor),
            stack.widthAnchor.constraint(equalTo: scroll.frameLayoutGuide.widthAnchor)
        ])

        let blocks: [(String, String)] = [
            ("Nova E²E", "© 2026 AVEGANDO AI LABS LLC"),
            ("Wire", String(localized: "nova.licenses.wire", defaultValue: "Nova E²E is based on Wire, © Wire Swiss GmbH.")),
            (String(localized: "nova.licenses.license.title", defaultValue: "License"), String(localized: "nova.licenses.license.body"))
        ]
        for (index, block) in blocks.enumerated() {
            stack.addArrangedSubview(label(block.0, font: .systemFont(ofSize: 15, weight: .semibold)))
            let body = label(block.1, font: .systemFont(ofSize: 15))
            stack.addArrangedSubview(body)
            stack.setCustomSpacing(index == blocks.count - 1 ? 20 : 22, after: body)
        }

        var config = UIButton.Configuration.plain()
        config.title = String(localized: "nova.licenses.gpl_text", defaultValue: "GPL-3.0 license text")
        config.image = UIImage(systemName: "chevron.right")
        config.imagePlacement = .trailing
        config.imagePadding = 6
        config.contentInsets = .zero
        config.baseForegroundColor = SemanticColors.Label.textDefault
        let gplButton = UIButton(configuration: config, primaryAction: UIAction { [weak self] _ in
            self?.navigationController?.pushViewController(NovaGPLTextViewController(), animated: true)
        })
        gplButton.contentHorizontalAlignment = .leading
        stack.addArrangedSubview(gplButton)
    }

    private func label(_ text: String, font: UIFont) -> UILabel {
        let label = UILabel()
        label.text = text
        label.font = font
        label.numberOfLines = 0
        label.textColor = SemanticColors.Label.textDefault
        return label
    }

}

/// Nova E2E: vollständiger Text der GNU General Public License, Version 3 (aus der Datei LICENSE des Repos, in der App enthalten)
final class NovaGPLTextViewController: UIViewController {

    override func viewDidLoad() {
        super.viewDidLoad()
        title = "GPL-3.0"
        view.backgroundColor = SemanticColors.View.backgroundDefault
        let textView = UITextView()
        textView.isEditable = false
        textView.backgroundColor = .clear
        textView.textColor = SemanticColors.Label.textDefault
        textView.font = .monospacedSystemFont(ofSize: 12, weight: .regular)
        textView.textContainerInset = .init(top: 16, left: 14, bottom: 32, right: 14)
        if let url = Bundle.main.url(forResource: "nova-gpl-3.0", withExtension: "txt"),
           let text = try? String(contentsOf: url, encoding: .utf8) {
            textView.text = text
        } else {
            textView.text = "GNU General Public License, Version 3 – https://www.gnu.org/licenses/gpl-3.0.html"
        }
        view.addSubview(textView)
        textView.translatesAutoresizingMaskIntoConstraints = false
        NSLayoutConstraint.activate([
            textView.leadingAnchor.constraint(equalTo: view.leadingAnchor),
            textView.trailingAnchor.constraint(equalTo: view.trailingAnchor),
            textView.topAnchor.constraint(equalTo: view.topAnchor),
            textView.bottomAnchor.constraint(equalTo: view.bottomAnchor)
        ])
    }

}
