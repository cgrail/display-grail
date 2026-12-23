import AppKit
import DisplayCore

/// All menu icons are centered in this width. The space on the right keeps them away from the titles.
private let iconWidth: CGFloat = 52
private let titleGap: CGFloat = 6

extension DisplayMode {
    /// A picture of the displays that are on in this mode. Screens with the same color show the same desktop.
    var graphic: NSImage {
        menuIcon(height: 42) {
            switch self {
            case .both:
                drawExternalDisplay(x: 0, color: .systemBlue, behindMacBook: true)
                drawMacBook(color: .systemOrange)
            case .externalOnly:
                drawExternalDisplay(x: 4, color: .systemBlue, behindMacBook: false)
            case .mirror:
                drawExternalDisplay(x: 0, color: .systemOrange, behindMacBook: true)
                drawMacBook(color: .systemOrange)
            }
        }
    }
}

func menuSymbol(_ name: String) -> NSImage? {
    guard let symbol = NSImage(systemSymbolName: name, accessibilityDescription: nil)?
        .withSymbolConfiguration(.init(pointSize: 18, weight: .regular)) else { return nil }
    let (size, height) = (symbol.size, CGFloat(32))
    let image = menuIcon(height: height) {
        symbol.draw(in: NSRect(
            x: (iconWidth - size.width) / 2, y: (height - size.height) / 2, width: size.width, height: size.height))
    }
    image.isTemplate = true
    return image
}

private func menuIcon(height: CGFloat, draw: @escaping () -> Void) -> NSImage {
    let image = NSImage(size: NSSize(width: iconWidth + titleGap, height: height), flipped: false) { _ in
        draw()
        return true
    }
    // The menu title already says the same to VoiceOver.
    image.accessibilityDescription = ""
    return image
}

private func drawExternalDisplay(x: CGFloat, color: NSColor, behindMacBook: Bool) {
    NSGraphicsContext.saveGraphicsState()
    defer { NSGraphicsContext.restoreGraphicsState() }
    if behindMacBook {
        // Leaves a clear edge around the MacBook on every menu background.
        let visible = NSBezierPath(rect: NSRect(x: 0, y: 0, width: iconWidth, height: 42))
        visible.appendRoundedRect(NSRect(x: 23, y: 0, width: 40, height: 22), xRadius: 4, yRadius: 4)
        visible.windingRule = .evenOdd
        visible.addClip()
    }
    fill(NSRect(x: x + 19, y: 5, width: 6, height: 7), radius: 0)
    fill(NSRect(x: x + 13, y: 3, width: 18, height: 2.5), radius: 1.25)
    drawScreen(NSRect(x: x, y: 11, width: 44, height: 28), color: color)
}

private func drawMacBook(color: NSColor) {
    drawScreen(NSRect(x: 27, y: 4.5, width: 22, height: 15), color: color)
    fill(NSRect(x: 24, y: 3, width: 28, height: 2.5), radius: 1.25)
}

private func drawScreen(_ frame: NSRect, color: NSColor) {
    fill(frame, radius: 3.5)
    color.setFill()
    NSBezierPath(roundedRect: frame.insetBy(dx: 1.5, dy: 1.5), xRadius: 2, yRadius: 2).fill()
}

/// Draws a part of the case. Middle gray is visible on light, dark and selected menu rows.
private func fill(_ rect: NSRect, radius: CGFloat) {
    NSColor.systemGray.setFill()
    NSBezierPath(roundedRect: rect, xRadius: radius, yRadius: radius).fill()
}
