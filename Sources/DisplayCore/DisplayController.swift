import CoreGraphics
import Foundation

public enum DisplayMode: Int, CaseIterable, Sendable {
    // The app saves these numbers for each monitor. Do not change them.
    case both = 0, externalOnly = 1, mirror = 2
}

public enum DisplayError: LocalizedError {
    case unavailable, timeout

    public var errorDescription: String? {
        switch self {
        case .unavailable: "This mode needs the MacBook display and an external display."
        case .timeout: "The MacBook display did not turn on in time. Try again."
        }
    }
}

@MainActor
public final class DisplayController {
    static let disabledKey = "disabledBuiltInDisplayID"

    public let saved: SavedDisplays
    private let system: any DisplaySystem
    private let defaults: UserDefaults
    private let timeout: Duration
    private var isBusy = false
    /// The arrangement to go back to after mirror or external-only mode.
    private var layout: [Display] = []
    /// The external displays that were on when the MacBook display was turned off.
    private var neededExternals: Set<String> = []
    /// The external displays that already got their mode since they connected.
    private var handledExternals: Set<String> = []
    /// The last size that `keepNotchHidden` tried to set. Stops endless tries if macOS does not keep it.
    private var triedSize: CGSize?

    public init(system: any DisplaySystem, defaults: UserDefaults = .standard, timeout: Duration = .seconds(5)) {
        self.system = system
        self.defaults = defaults
        saved = SavedDisplays(defaults: defaults)
        self.timeout = timeout
        // At the start, only a display with a saved mode gets its mode. Other connected displays stay as they are.
        handledExternals = externalIDs.subtracting(saved.modes.keys)
    }

    /// Saved to disk because macOS does not list a disabled display, so a restarted app could not find it.
    private var disabledID: CGDirectDisplayID? {
        get { (defaults.object(forKey: Self.disabledKey) as? NSNumber)?.uint32Value }
        set { defaults.set(newValue.map { NSNumber(value: $0) }, forKey: Self.disabledKey) }
    }

    private var builtIn: Display? { system.onlineDisplays().first(where: \.isBuiltIn) }
    private var externals: [Display] { system.onlineDisplays().filter { !$0.isBuiltIn } }

    private var externalIDs: Set<String> { Set(externals.map(\.stableID)) }

    /// All saved and connected external displays. Connected displays come first.
    public var rememberedDisplays: [RememberedDisplay] {
        let (names, modes, connected) = (saved.names, saved.modes, externalIDs)
        return connected.union(names.keys).union(modes.keys)
            .map { RememberedDisplay(id: $0, name: names[$0], mode: modes[$0], isConnected: connected.contains($0)) }
            .sorted { ($0.isConnected ? 0 : 1, $0.name ?? "", $0.id) < ($1.isConnected ? 0 : 1, $1.name ?? "", $1.id) }
    }

    public var currentMode: DisplayMode {
        guard let builtIn else { return disabledID == nil ? .both : .externalOnly }
        return externals.contains { $0.mirrors == builtIn.id } ? .mirror : .both
    }

    public func isAvailable(_ mode: DisplayMode) -> Bool {
        guard !isBusy, builtIn != nil || disabledID != nil else { return false }
        return mode == .both || !externals.isEmpty
    }

    /// Changes the mode and saves it for each connected external display.
    public func select(_ mode: DisplayMode) async throws {
        try await change(to: mode)
        for id in externalIDs { saved.setMode(mode, for: id) }
    }

    private func change(to mode: DisplayMode) async throws {
        guard isAvailable(mode) else { throw DisplayError.unavailable }
        isBusy = true
        defer { isBusy = false }

        let before = system.onlineDisplays()
        let wasMirrored = before.contains { $0.mirrors != nil }
        if before.contains(where: \.isBuiltIn), !wasMirrored { layout = before }

        let wasDisabled = builtIn == nil
        if wasDisabled {
            if mode == .externalOnly {
                neededExternals = externalIDs
                return
            }
            restoreBuiltIn()
            try await waitForBuiltIn()
            disabledID = nil
        }
        if wasMirrored {
            try system.apply(before.filter { $0.mirrors != nil }.map { .mirror($0.id, of: nil) })
        }
        if mode != .mirror, wasDisabled || wasMirrored { try restoreLayout() }

        // Read the displays again: the user can unplug one during the steps above.
        guard mode != .both else { return }
        guard let builtIn, !externals.isEmpty else { throw DisplayError.unavailable }
        if mode == .mirror {
            try system.apply(
                [.place(builtIn.id, at: .zero, mode: nil)] + externals.map { .mirror($0.id, of: builtIn.id) })
        } else {
            neededExternals = externalIDs
            disabledID = builtIn.id
            try system.apply([.setEnabled(builtIn.id, false)])
        }
    }

    /// Turns the MacBook display on again if no external display from external-only mode is left.
    /// After a crash `neededExternals` is empty, so the next start also turns the display on.
    /// Sets the saved mode for an external display that was plugged in, or the mode for new displays.
    public func checkExternalDisplays() async throws {
        guard !isBusy else { return }
        if saved.hidesNotch { keepNotchHidden() }
        let connected = externalIDs
        handledExternals.formIntersection(connected)
        if disabledID != nil, neededExternals.isDisjoint(with: connected) {
            guard builtIn != nil else { return restoreBuiltIn() }
            disabledID = nil
        }

        for display in externals {
            if let name = display.name { saved.setName(name, for: display.stableID) }
        }

        // With the lid closed no mode is available. The display then gets its mode when the lid opens.
        let added = connected.subtracting(handledExternals)
        guard !added.isEmpty, isAvailable(.mirror) else { return }
        handledExternals.formUnion(added)
        let modes = saved.modes
        try await change(to: added.sorted().compactMap { modes[$0] }.first ?? saved.newDisplayMode)
    }

    /// `false` if the MacBook display is off or has no notch.
    public var canHideNotch: Bool {
        !isBusy && (notchPartner(hidden: true) != nil || notchPartner(hidden: false) != nil)
    }

    /// Moves the picture below the notch, or uses the full display again. Saves the choice.
    public func setNotchHidden(_ isHidden: Bool) throws {
        guard !isBusy, let builtIn else { throw DisplayError.unavailable }
        if let mode = notchPartner(hidden: isHidden) {
            try system.apply([.place(builtIn.id, at: builtIn.origin, mode: mode)])
        }
        // Without this, the next change to both displays brings the old size back.
        let modes = system.modes(of: builtIn.id)
        for index in layout.indices where layout[index].isBuiltIn {
            if let mode = layout[index].mode?.partner(notchHidden: isHidden, in: modes) { layout[index].mode = mode }
        }
        triedSize = nil
        saved.hidesNotch = isHidden
    }

    private func notchPartner(hidden: Bool) -> ScreenMode? {
        guard let builtIn else { return nil }
        return builtIn.mode?.partner(notchHidden: hidden, in: system.modes(of: builtIn.id))
    }

    /// macOS brings the notch area back after a restart, and can do so when a display connects.
    private func keepNotchHidden() {
        guard let builtIn else { return }
        guard let mode = notchPartner(hidden: true) else {
            triedSize = nil
            return
        }
        let size = CGSize(width: mode.width, height: mode.height)
        guard size != triedSize else { return }
        triedSize = size
        try? system.apply([.place(builtIn.id, at: builtIn.origin, mode: mode)])
    }

    /// Turns the MacBook display on if this app turned it off. The saved ID stays until the display is on.
    public func restoreBuiltIn() {
        guard let disabledID else { return }
        try? system.apply([.setEnabled(disabledID, true)])
    }

    private func waitForBuiltIn() async throws {
        let deadline = ContinuousClock.now + timeout
        while builtIn == nil {
            guard ContinuousClock.now < deadline else { throw DisplayError.timeout }
            try await Task.sleep(for: .milliseconds(100))
        }
    }

    private func restoreLayout() throws {
        let online = Set(system.onlineDisplays().map(\.id))
        guard !layout.isEmpty, online == Set(layout.map(\.id)) else { return }
        try system.apply(layout.map { .place($0.id, at: $0.origin, mode: $0.mode) })
    }
}
