import Foundation

/// Up to version 1.2, the app from GitHub ran in the App Sandbox. macOS keeps the settings of such an app in its own folder.
public enum SandboxSettings {
    static let movedKey = "didMoveSandboxSettings"

    public static let file = FileManager.default.homeDirectoryForCurrentUser.appendingPathComponent(
        "Library/Containers/\(AppUpdate.bundleID)/Data/Library/Preferences/\(AppUpdate.bundleID).plist")

    /// Copies the old settings one time only, so that they never replace newer ones.
    public static func move(from file: URL = file, to defaults: UserDefaults = .standard) {
        guard !defaults.bool(forKey: movedKey) else { return }
        defaults.set(true, forKey: movedKey)
        for case let (key as String, value) in NSDictionary(contentsOf: file) ?? [:] { defaults.set(value, forKey: key) }
    }
}
