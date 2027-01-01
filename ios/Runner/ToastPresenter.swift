import UIKit

/// Non-interactive status messages above the keyboard and the schedule's bottom bar.
final class ToastPresenter {
  private let stack = UIStackView()

  func show(_ message: String, longDuration: Bool, in controller: UIViewController) {
    let host = controller.view!
    if stack.superview !== host { attach(to: host) }
    let bubble = makeBubble(message)
    stack.insertArrangedSubview(bubble, at: 0)
    stack.layoutIfNeeded()
    let animate = !UIAccessibility.isReduceMotionEnabled
    bubble.alpha = 0
    if animate { bubble.transform = CGAffineTransform(scaleX: 0.85, y: 0.85) }
    UIView.animate(
      withDuration: animate ? 0.34 : 0.15, delay: 0, usingSpringWithDamping: 0.78,
      initialSpringVelocity: 0, options: .allowUserInteraction
    ) {
      bubble.alpha = 1
      bubble.transform = .identity
    }
    UIAccessibility.post(notification: .announcement, argument: message)
    DispatchQueue.main.asyncAfter(deadline: .now() + (longDuration ? 3.5 : 2)) { [stack] in
      UIView.animate(withDuration: 0.22, delay: 0, options: .allowUserInteraction) {
        bubble.alpha = 0
        if animate { bubble.transform = CGAffineTransform(scaleX: 0.9, y: 0.9) }
      } completion: { _ in
        bubble.removeFromSuperview()
        if stack.arrangedSubviews.isEmpty { stack.removeFromSuperview() }
      }
    }
  }

  private func attach(to host: UIView) {
    stack.axis = .vertical
    stack.alignment = .center
    stack.spacing = 8
    stack.isUserInteractionEnabled = false
    stack.translatesAutoresizingMaskIntoConstraints = false
    host.addSubview(stack)
    let safe = host.safeAreaLayoutGuide
    let bottom = stack.bottomAnchor.constraint(equalTo: host.bottomAnchor, constant: -100)
    bottom.priority = .defaultHigh
    NSLayoutConstraint.activate([
      stack.centerXAnchor.constraint(equalTo: safe.centerXAnchor),
      stack.leadingAnchor.constraint(greaterThanOrEqualTo: safe.leadingAnchor, constant: 12),
      stack.topAnchor.constraint(greaterThanOrEqualTo: safe.topAnchor, constant: 8),
      stack.bottomAnchor.constraint(lessThanOrEqualTo: host.keyboardLayoutGuide.topAnchor, constant: -8),
      bottom
    ])
  }

  private func makeBubble(_ message: String) -> UIView {
    let bubble: UIView
    let content: UIView
    let text = UILabel()
    if #available(iOS 26.0, *), !UIAccessibility.isReduceTransparencyEnabled {
      let glass = UIVisualEffectView(effect: UIGlassEffect())
      bubble = glass
      content = glass.contentView
    } else {
      bubble = UIView()
      bubble.backgroundColor = UIColor(white: 0, alpha: 0.82)
      content = bubble
      text.textColor = .white
    }
    bubble.clipsToBounds = true
    bubble.layer.cornerRadius = 16
    bubble.layer.cornerCurve = .continuous
    text.text = message
    text.font = UIFontMetrics(forTextStyle: .subheadline).scaledFont(for: .systemFont(ofSize: 14))
    text.adjustsFontForContentSizeCategory = true
    text.numberOfLines = 0
    text.textAlignment = .center
    text.translatesAutoresizingMaskIntoConstraints = false
    content.addSubview(text)
    NSLayoutConstraint.activate([
      text.widthAnchor.constraint(lessThanOrEqualToConstant: 252),
      text.leadingAnchor.constraint(equalTo: content.leadingAnchor, constant: 14),
      text.trailingAnchor.constraint(equalTo: content.trailingAnchor, constant: -14),
      text.topAnchor.constraint(equalTo: content.topAnchor, constant: 10),
      text.bottomAnchor.constraint(equalTo: content.bottomAnchor, constant: -10)
    ])
    return bubble
  }
}
