import CoreGraphics
import Foundation

public enum DisplayMode: Int, CaseIterable {
    case both, externalOnly, mirror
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

    private let system: any DisplaySystem
    private let defaults: UserDefaults
    private let timeout: Duration
    private var isBusy = false
    /// The arrangement to go back to after mirror or external-only mode.
    private var layout: [Display] = []
    /// The external displays that were on when the MacBook display was turned off.
    private var neededExternals: Set<CGDirectDisplayID> = []

    public init(system: any DisplaySystem, defaults: UserDefaults = .standard, timeout: Duration = .seconds(5)) {
        self.system = system
        self.defaults = defaults
        self.timeout = timeout
    }

    /// Saved to disk because macOS does not list a disabled display, so a restarted app could not find it.
    private var disabledID: CGDirectDisplayID? {
        get { (defaults.object(forKey: Self.disabledKey) as? NSNumber)?.uint32Value }
        set { defaults.set(newValue.map { NSNumber(value: $0) }, forKey: Self.disabledKey) }
    }

    private var builtIn: Display? { system.onlineDisplays().first(where: \.isBuiltIn) }
    private var externals: [Display] { system.onlineDisplays().filter { !$0.isBuiltIn } }

    public var currentMode: DisplayMode {
        guard let builtIn else { return disabledID == nil ? .both : .externalOnly }
        return externals.contains { $0.mirrors == builtIn.id } ? .mirror : .both
    }

    public func isAvailable(_ mode: DisplayMode) -> Bool {
        guard !isBusy, builtIn != nil || disabledID != nil else { return false }
        return mode == .both || !externals.isEmpty
    }

    public func select(_ mode: DisplayMode) async throws {
        guard isAvailable(mode) else { throw DisplayError.unavailable }
        isBusy = true
        defer { isBusy = false }

        let before = system.onlineDisplays()
        let wasMirrored = before.contains { $0.mirrors != nil }
        if before.contains(where: \.isBuiltIn), !wasMirrored { layout = before }

        let wasDisabled = builtIn == nil
        if wasDisabled {
            if mode == .externalOnly { return }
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
            neededExternals = Set(externals.map(\.id))
            disabledID = builtIn.id
            try system.apply([.setEnabled(builtIn.id, false)])
        }
    }

    /// Turns the MacBook display on again if no external display from external-only mode is left.
    /// After a crash `neededExternals` is empty, so the next start also turns the display on.
    public func checkExternalDisplays() {
        guard !isBusy, disabledID != nil,
            neededExternals.isDisjoint(with: externals.map(\.id))
        else { return }
        if builtIn == nil { restoreBuiltIn() } else { disabledID = nil }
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
