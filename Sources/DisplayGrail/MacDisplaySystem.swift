import AppKit
import DisplayCore

struct MacDisplayError: LocalizedError {
    let code: CGError
    var errorDescription: String? { "macOS did not accept the display change (error \(code.rawValue))." }
}

struct MacDisplaySystem: DisplaySystem {
    private typealias SetEnabled = @convention(c) (CGDisplayConfigRef, CGDirectDisplayID, Bool) -> CGError

    /// Private macOS function: no public function turns a display off. Looked up at run time so that
    /// the app still starts if a macOS update removes it.
    private let setEnabled: SetEnabled? = {
        let everyLibrary = UnsafeMutableRawPointer(bitPattern: -2)  // RTLD_DEFAULT
        return dlsym(everyLibrary, "CGSConfigureDisplayEnabled").map { unsafeBitCast($0, to: SetEnabled.self) }
    }()

    func onlineDisplays() -> [Display] {
        var ids = [CGDirectDisplayID](repeating: 0, count: 16)
        var count: UInt32 = 0
        guard CGGetOnlineDisplayList(UInt32(ids.count), &ids, &count) == .success else { return [] }
        let screenNumber = NSDeviceDescriptionKey("NSScreenNumber")
        return ids.prefix(Int(count)).map { id in
            let source = CGDisplayMirrorsDisplay(id)
            return Display(
                id: id,
                // shortcut: two equal monitors without a serial number share one setting, add the port if that matters.
                stableID: "\(CGDisplayVendorNumber(id))-\(CGDisplayModelNumber(id))-\(CGDisplaySerialNumber(id))",
                name: NSScreen.screens.first { $0.deviceDescription[screenNumber] as? CGDirectDisplayID == id }?.localizedName,
                isBuiltIn: CGDisplayIsBuiltin(id) != 0,
                mirrors: source == kCGNullDirectDisplay ? nil : source,
                origin: CGDisplayBounds(id).origin, mode: CGDisplayCopyDisplayMode(id).map(ScreenMode.init))
        }
    }

    func modes(of id: CGDirectDisplayID) -> [ScreenMode] {
        // Without this option, macOS leaves out some of the sharp (Retina) modes.
        let options = [kCGDisplayShowDuplicateLowResolutionModes: true] as CFDictionary
        let modes = CGDisplayCopyAllDisplayModes(id, options) as? [CGDisplayMode] ?? []
        return modes.filter { $0.isUsableForDesktopGUI() }.map(ScreenMode.init)
    }

    func apply(_ changes: [DisplayChange]) throws {
        var config: CGDisplayConfigRef?
        try check(CGBeginDisplayConfiguration(&config))
        guard let config else { throw MacDisplayError(code: .failure) }
        do {
            for change in changes { try add(change, to: config) }
        } catch {
            CGCancelDisplayConfiguration(config)
            throw error
        }
        // Session only: a logout or restart brings the user's own arrangement back.
        try check(CGCompleteDisplayConfiguration(config, .forSession))
    }

    private func add(_ change: DisplayChange, to config: CGDisplayConfigRef) throws {
        switch change {
        case .setEnabled(let id, let enabled):
            guard let setEnabled else { throw MacDisplayError(code: .notImplemented) }
            try check(setEnabled(config, id, enabled))
        case .mirror(let id, let source):
            try check(CGConfigureDisplayMirrorOfDisplay(config, id, source ?? kCGNullDirectDisplay))
        case .place(let id, let origin, let mode):
            if let mode = mode?.native { try check(CGConfigureDisplayWithDisplayMode(config, id, mode, nil)) }
            try check(CGConfigureDisplayOrigin(config, id, Int32(origin.x), Int32(origin.y)))
        }
    }

    private func check(_ code: CGError) throws {
        if code != .success { throw MacDisplayError(code: code) }
    }
}
