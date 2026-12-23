import AppKit
import DisplayCore

extension DisplayMode {
    /// A picture of the external display and the MacBook as they look in this mode.
    var graphic: NSImage {
        let image = NSImage(size: NSSize(width: 70, height: 38), flipped: false) { _ in
            drawExternalDisplay(desktop: self == .mirror ? .macBook : .external)
            drawMacBook(desktop: self == .externalOnly ? .off : .macBook)
            return true
        }
        // The menu title already says the same to VoiceOver.
        image.accessibilityDescription = ""
        return image
    }
}

private enum Desktop {
    case external, macBook, off

    var colors: [NSColor] {
        switch self {
        case .external: [.systemTeal, .systemGreen]
        case .macBook: [.systemOrange, .systemPink]
        case .off: [NSColor(white: 0.18, alpha: 1), NSColor(white: 0.1, alpha: 1)]
        }
    }
}

private func drawExternalDisplay(desktop: Desktop) {
    fill(NSRect(x: 19, y: 4, width: 4, height: 7), radius: 0)
    fill(NSRect(x: 13, y: 3, width: 16, height: 2), radius: 1)
    drawScreen(NSRect(x: 1, y: 10, width: 40, height: 25), desktop: desktop)
}

private func drawMacBook(desktop: Desktop) {
    drawScreen(NSRect(x: 47, y: 5, width: 19, height: 14), desktop: desktop)
    fill(NSRect(x: 44, y: 3, width: 25, height: 2.5), radius: 1.25)
}

private func drawScreen(_ frame: NSRect, desktop: Desktop) {
    fill(frame, radius: 2.5)
    let screen = frame.insetBy(dx: 1.5, dy: 1.5)
    NSGradient(colors: desktop.colors)?.draw(in: NSBezierPath(roundedRect: screen, xRadius: 1.5, yRadius: 1.5), angle: -45)
    guard desktop != .off else { return }
    // A small window, so that two equal screens look like a copy.
    let window = screen.insetBy(dx: screen.width * 0.25, dy: screen.height * 0.25)
    NSColor.white.withAlphaComponent(0.85).setFill()
    NSBezierPath(roundedRect: window, xRadius: 1, yRadius: 1).fill()
}

/// Draws a part of the case. Middle gray is visible on light, dark and selected menu rows.
private func fill(_ rect: NSRect, radius: CGFloat) {
    NSColor.systemGray.setFill()
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
}
