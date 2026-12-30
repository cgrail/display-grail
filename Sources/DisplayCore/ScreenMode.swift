import CoreGraphics

/// The size and refresh rate of a display.
public struct ScreenMode {
    public let width: Int
    public let height: Int
    let pixelWidth: Int
    let refreshRate: Double
    /// `nil` only in tests, because only macOS can make this object.
    public let native: CGDisplayMode?

    init(width: Int, height: Int, pixelWidth: Int, refreshRate: Double) {
        (self.width, self.height, self.pixelWidth, self.refreshRate) = (width, height, pixelWidth, refreshRate)
        native = nil
    }

    public init(_ native: CGDisplayMode) {
        (width, height, pixelWidth) = (native.width, native.height, native.pixelWidth)
        refreshRate = native.refreshRate
        self.native = native
    }

    /// The same mode without the notch area, or with it. `nil` if there is no such mode.
    /// A MacBook with a notch has each mode two times: the one without the notch area is about 4% less high.
    func partner(notchHidden: Bool, in modes: [ScreenMode]) -> ScreenMode? {
        modes.first {
            $0.width == width && $0.pixelWidth == pixelWidth && $0.refreshRate == refreshRate
                && (notchHidden ? $0.height < height : $0.height > height)
                && abs($0.height - height) * 20 < height
        }
    }
}
