import Foundation

public struct RememberedDisplay: Identifiable, Equatable {
    public let id: String
    public let name: String?
    /// `nil` means that the display uses the mode for new displays.
    public let mode: DisplayMode?
    public let isConnected: Bool
}

/// The settings on disk. Each display is saved by its `stableID`.
public struct SavedDisplays {
    static let modesKey = "displayModes"
    static let namesKey = "displayNames"
    static let newDisplayModeKey = "newDisplayMode"
    static let hidesNotchKey = "hidesNotch"

    let defaults: UserDefaults

    public var newDisplayMode: DisplayMode {
        get { (defaults.object(forKey: Self.newDisplayModeKey) as? Int).flatMap(DisplayMode.init) ?? .mirror }
        nonmutating set { defaults.set(newValue.rawValue, forKey: Self.newDisplayModeKey) }
    }

    public internal(set) var hidesNotch: Bool {
        get { defaults.bool(forKey: Self.hidesNotchKey) }
        nonmutating set { defaults.set(newValue, forKey: Self.hidesNotchKey) }
    }

    var modes: [String: DisplayMode] {
        (defaults.dictionary(forKey: Self.modesKey) as? [String: Int] ?? [:]).compactMapValues(DisplayMode.init)
    }

    var names: [String: String] {
        defaults.dictionary(forKey: Self.namesKey) as? [String: String] ?? [:]
    }

    public func setMode(_ mode: DisplayMode?, for id: String) {
        var modes = modes
        modes[id] = mode
        defaults.set(modes.mapValues(\.rawValue), forKey: Self.modesKey)
    }

    func setName(_ name: String?, for id: String) {
        var names = names
        guard names[id] != name else { return }
        names[id] = name
        defaults.set(names, forKey: Self.namesKey)
    }

    public func forget(_ id: String) {
        setMode(nil, for: id)
        setName(nil, for: id)
    }
}
