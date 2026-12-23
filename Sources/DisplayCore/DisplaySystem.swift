import CoreGraphics

public struct Display {
    public let id: CGDirectDisplayID
    public let isBuiltIn: Bool
    /// The display that this display copies, if it is mirrored.
    public var mirrors: CGDirectDisplayID?
    public var origin: CGPoint
    public var mode: CGDisplayMode?

    public init(
        id: CGDirectDisplayID, isBuiltIn: Bool, mirrors: CGDirectDisplayID? = nil,
        origin: CGPoint, mode: CGDisplayMode? = nil
    ) {
        self.id = id
        self.isBuiltIn = isBuiltIn
        self.mirrors = mirrors
        self.origin = origin
        self.mode = mode
    }
}

public enum DisplayChange {
    case setEnabled(CGDirectDisplayID, Bool)
    case mirror(CGDirectDisplayID, of: CGDirectDisplayID?)
    case place(CGDirectDisplayID, at: CGPoint, mode: CGDisplayMode?)
}

@MainActor
public protocol DisplaySystem {
    /// All connected displays that are turned on, mirrored displays included.
    func onlineDisplays() -> [Display]
    /// Applies all changes together, or none of them.
    func apply(_ changes: [DisplayChange]) throws
}
