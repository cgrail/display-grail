import CoreGraphics

public struct Display {
    /// macOS can change this number each time the display connects.
    public let id: CGDirectDisplayID
    /// Stays the same for one monitor after a reconnect or a restart.
    public let stableID: String
    /// `nil` if macOS does not give a name, for example while the display is mirrored.
    public let name: String?
    public let isBuiltIn: Bool
    /// The display that this display copies, if it is mirrored.
    public var mirrors: CGDirectDisplayID?
    public var origin: CGPoint
    public var mode: ScreenMode?

    public init(
        id: CGDirectDisplayID, stableID: String, name: String? = nil, isBuiltIn: Bool,
        mirrors: CGDirectDisplayID? = nil, origin: CGPoint, mode: ScreenMode? = nil
    ) {
        self.id = id
        self.stableID = stableID
        self.name = name
        self.isBuiltIn = isBuiltIn
        self.mirrors = mirrors
        self.origin = origin
        self.mode = mode
    }
}

public enum DisplayChange {
    case setEnabled(CGDirectDisplayID, Bool)
    case mirror(CGDirectDisplayID, of: CGDirectDisplayID?)
    case place(CGDirectDisplayID, at: CGPoint, mode: ScreenMode?)
}

@MainActor
public protocol DisplaySystem {
    /// All connected displays that are turned on, mirrored displays included.
    func onlineDisplays() -> [Display]
    /// All modes that the display can use.
    func modes(of id: CGDirectDisplayID) -> [ScreenMode]
    /// Applies all changes together, or none of them.
    func apply(_ changes: [DisplayChange]) throws
}
