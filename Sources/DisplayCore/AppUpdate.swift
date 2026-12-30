import Foundation

/// Updates the app from its GitHub releases. `prepare` downloads a new version in the background,
/// and `install` puts it in the place of the running app.
public struct AppUpdate: Sendable {
    typealias Run = @Sendable (_ tool: String, _ arguments: [String]) async throws -> String

    static let bundleID = "de.grails.display-grail"
    static let releases = "https://github.com/cgrail/display-grail/releases/download"
    static let latestRelease = "https://api.github.com/repos/cgrail/display-grail/releases/latest"
    /// Only a release of the developer: this app, with the Developer ID certificate of the team.
    static let requirement = "identifier \"\(bundleID)\" and anchor apple generic"
        + " and certificate 1[field.1.2.840.113635.100.6.2.6] and certificate leaf[subject.OU] = \"3Z7QAPFM7G\""

    let app: URL
    let currentVersion: String
    let folder: URL
    let run: Run

    private var newApp: URL { folder.appendingPathComponent("Display Grail.app") }
    private var oldApp: URL { folder.appendingPathComponent("Old.app") }

    /// `app` is the running app.
    public init(app: URL, currentVersion: String) {
        self.init(
            app: app, currentVersion: currentVersion,
            folder: .applicationSupportDirectory.appendingPathComponent("\(Self.bundleID)/update"), run: runCommand)
    }

    /// `folder` holds the download and belongs only to the update.
    init(app: URL, currentVersion: String, folder: URL, run: @escaping Run) {
        self.app = app
        self.currentVersion = currentVersion
        self.folder = folder
        self.run = run
    }

    /// `false` for an app that is not a release, like a build from Xcode, or that the user cannot replace.
    public func canUpdate() async -> Bool {
        guard FileManager.default.isWritableFile(atPath: app.deletingLastPathComponent().path) else { return false }
        return (try? await verify(app)) != nil
    }

    /// Downloads the newest release if it is newer than the app. Returns its version when it is ready to install.
    /// Without `canUpdate`, there is no update.
    public func prepare() async throws -> String? {
        guard await canUpdate() else { return nil }
        let release = try await run("curl", ["-fsSL", "--max-time", "60", Self.latestRelease])
        guard let version = Self.version(inRelease: Data(release.utf8)),
            version.compare(currentVersion, options: .numeric) == .orderedDescending
        else {
            // The last update left the old app here.
            try? FileManager.default.removeItem(at: folder)
            return nil
        }
        // An earlier start of the app downloaded it already.
        if Self.version(of: newApp) == version, (try? await verify(newApp)) != nil { return version }
        try await download(version)
        try await verify(newApp)
        return Self.version(of: newApp) == version ? version : nil
    }

    /// Replaces the app with the prepared version. The running app continues until it quits. If it fails, the app stays.
    public func install() async throws {
        try await verify(newApp)
        let files = FileManager.default
        if files.fileExists(atPath: oldApp.path) { try files.removeItem(at: oldApp) }
        try files.moveItem(at: app, to: oldApp)
        do {
            try files.moveItem(at: newApp, to: app)
        } catch {
            // A move from another disk is a copy, which can stop in the middle.
            try? files.removeItem(at: app)
            try files.moveItem(at: oldApp, to: app)
            throw error
        }
    }

    private func download(_ version: String) async throws {
        let mount = folder.appendingPathComponent("mount")
        let dmg = folder.appendingPathComponent("DisplayGrail.dmg")
        try? FileManager.default.removeItem(at: folder)
        try FileManager.default.createDirectory(at: mount, withIntermediateDirectories: true)
        _ = try await run(
            "curl", ["-fsSL", "--max-time", "1800", "-o", dmg.path, "\(Self.releases)/v\(version)/DisplayGrail.dmg"])
        _ = try await run("hdiutil", ["attach", "-nobrowse", "-readonly", "-mountpoint", mount.path, dmg.path])
        let detach = ["detach", "-force", mount.path]
        do {
            _ = try await run("ditto", [mount.appendingPathComponent("Display Grail.app").path, newApp.path])
        } catch {
            _ = try? await run("hdiutil", detach)
            throw error
        }
        _ = try? await run("hdiutil", detach)
        try? FileManager.default.removeItem(at: dmg)
    }

    private func verify(_ app: URL) async throws {
        _ = try await run("codesign", ["--verify", "--deep", "--strict", "-R=\(Self.requirement)", app.path])
    }

    /// The version of a release tag like `v1.2`. The version goes into a URL, so it has only digits and dots.
    static func version(inRelease data: Data) -> String? {
        guard let json = try? JSONSerialization.jsonObject(with: data) as? [String: Any],
            let tag = json["tag_name"] as? String,
            let match = tag.wholeMatch(of: #/v([0-9]+(\.[0-9]+)*)/#)
        else { return nil }
        return String(match.1)
    }

    private static func version(of app: URL) -> String? {
        NSDictionary(contentsOf: app.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"] as? String
    }
}
