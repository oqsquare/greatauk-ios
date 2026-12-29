import UIKit

/// The same calm look as the rest of Great Auk, for the few screens the iPhone draws itself.
@MainActor
enum Look {
    static func mark() -> UIView {
        let v = UIImageView(image: UIImage(named: "LaunchMark"))
        v.contentMode = .scaleAspectFit
        v.isAccessibilityElement = false
        v.heightAnchor.constraint(equalToConstant: 96).isActive = true
        return v
    }

    static func title(_ text: String) -> UILabel { label(text, .title2, .label, bold: true) }
    static func note(_ text: String) -> UILabel { label(text, .body, .secondaryLabel, bold: false) }

    private static func label(_ text: String, _ style: UIFont.TextStyle, _ color: UIColor, bold: Bool) -> UILabel {
        let l = UILabel()
        l.text = text
        l.textColor = color
        l.numberOfLines = 0
        l.textAlignment = .center
        l.adjustsFontForContentSizeCategory = true
        let f = UIFont.preferredFont(forTextStyle: style)
        l.font = bold ? UIFontMetrics(forTextStyle: style).scaledFont(for: .systemFont(ofSize: 22, weight: .semibold)) : f
        return l
    }

    static func button(_ text: String, _ tap: @escaping () -> Void) -> UIButton {
        var c = UIButton.Configuration.filled()
        c.title = text
        c.baseBackgroundColor = UIColor(named: "Auk")
        c.baseForegroundColor = .white
        c.cornerStyle = .large
        c.contentInsets = .init(top: 14, leading: 26, bottom: 14, trailing: 26)
        return UIButton(configuration: c, primaryAction: UIAction { _ in tap() })
    }

    static func centre(_ views: [UIView], in view: UIView) {
        let s = UIStackView(arrangedSubviews: views)
        s.axis = .vertical
        s.alignment = .center
        s.spacing = 18
        s.translatesAutoresizingMaskIntoConstraints = false
        view.addSubview(s)
        NSLayoutConstraint.activate([
            s.centerYAnchor.constraint(equalTo: view.centerYAnchor),
            s.leadingAnchor.constraint(equalTo: view.leadingAnchor, constant: 32),
            s.trailingAnchor.constraint(equalTo: view.trailingAnchor, constant: -32),
        ])
    }
}

/// Shown instead of a blank page when there is no connection.
final class OfflineView: UIView {
    init(retry: @escaping () -> Void) {
        super.init(frame: .zero)
        backgroundColor = UIColor(named: "Paper")
        Look.centre([Look.mark(), Look.title("No connection"), Look.note("Great Auk opens again by itself when you are back online."), Look.button("Try again", retry)], in: self)
    }
    required init?(coder: NSCoder) { fatalError("not used") }
}
