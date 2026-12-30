import Foundation
import Testing

@testable import DisplayCore

/// Records every command. `ditto` writes an app with `dmgVersion`, like a copy from the dmg.
private actor FakeTools {
    var calls: [[String]] = []
    var failing: [String] = []
    var tag = "v1.10"
    var dmgVersion = "1.10"

    func set(tag: String? = nil, dmgVersion: String? = nil, failing: [String]? = nil) {
        self.tag = tag ?? self.tag
        self.dmgVersion = dmgVersion ?? self.dmgVersion
        self.failing = failing ?? self.failing
    }

    func run(_ tool: String, _ arguments: [String]) throws -> String {
        calls.append([tool] + arguments)
        if !failing.isEmpty, failing.allSatisfy(([tool] + arguments).contains) {
            throw CommandError(tool: tool, status: 1, output: "")
        }
        if tool == "ditto" { try writeApp(URL(fileURLWithPath: arguments[1]), version: dmgVersion) }
        return tool == "curl" ? #"{"tag_name": "\#(tag)"}"# : ""
    }
}

private func writeApp(_ app: URL, version: String) throws {
    let contents = app.appendingPathComponent("Contents")
    try FileManager.default.createDirectory(at: contents, withIntermediateDirectories: true)
    try (["CFBundleShortVersionString": version] as NSDictionary)
        .write(to: contents.appendingPathComponent("Info.plist"))
}

final class AppUpdateTests {
    private let root = FileManager.default.temporaryDirectory.appendingPathComponent(UUID().uuidString)
    private let tools = FakeTools()
    private let update: AppUpdate
    private var newApp: URL { update.folder.appendingPathComponent("Display Grail.app") }
    private var oldApp: URL { update.folder.appendingPathComponent("Old.app") }

    init() throws {
        let app = root.appendingPathComponent("Applications/Display Grail.app")
        try writeApp(app, version: "1.9")
        update = AppUpdate(app: app, currentVersion: "1.9", folder: root.appendingPathComponent("update")) {
            [tools] in try await tools.run($0, $1)
        }
    }

    deinit { try? FileManager.default.removeItem(at: root) }

    private var installedVersion: String? {
        NSDictionary(contentsOf: update.app.appendingPathComponent("Contents/Info.plist"))?["CFBundleShortVersionString"]
            as? String
    }

    @Test func aNewerReleaseIsDownloadedOneTimeAndInstalled() async throws {
        #expect(try await update.prepare() == "1.10")
        #expect(try await update.prepare() == "1.10")
        let calls = await tools.calls
        let downloads = calls.filter { $0.contains("-o") }
        #expect(downloads.count == 1)
        #expect(
            downloads.first?.last == "https://github.com/cgrail/display-grail/releases/download/v1.10/DisplayGrail.dmg")
        #expect(calls.contains { $0.starts(with: ["hdiutil", "detach"]) })
        try await update.install()
        #expect(installedVersion == "1.10")
    }

    @Test func withoutANewerReleaseTheOldAppIsDeleted() async throws {
        await tools.set(tag: "v1.9")
        try writeApp(oldApp, version: "1.8")
        #expect(try await update.prepare() == nil)
        #expect(!FileManager.default.fileExists(atPath: update.folder.path))
    }

    @Test func anAppThatIsNotAReleaseGetsNoUpdate() async throws {
        #expect(await update.canUpdate())
        await tools.set(failing: ["codesign"])
        #expect(await !update.canUpdate())
        #expect(try await update.prepare() == nil)
        #expect(await !tools.calls.contains { $0[0] == "curl" })
    }

    @Test func aDownloadWithAnotherVersionIsRefused() async throws {
        await tools.set(dmgVersion: "1.8")
        #expect(try await update.prepare() == nil)
    }

    @Test func aDownloadWithAnotherSignatureIsRefused() async throws {
        await tools.set(failing: ["codesign", "-R=\(AppUpdate.requirement)", newApp.path])
        await #expect(throws: CommandError.self) { try await self.update.prepare() }
        await #expect(throws: CommandError.self) { try await self.update.install() }
        #expect(installedVersion == "1.9")
    }

    @Test func aFailedCopyDetachesTheDmg() async throws {
        await tools.set(failing: ["ditto"])
        await #expect(throws: CommandError.self) { try await self.update.prepare() }
        #expect(await tools.calls.last?.starts(with: ["hdiutil", "detach"]) == true)
    }

    @Test func aFailedInstallKeepsTheApp() async throws {
        // There is no prepared app.
        try writeApp(oldApp, version: "1.8")
        await #expect(throws: (any Error).self) { try await self.update.install() }
        #expect(installedVersion == "1.9")
    }

    @Test(arguments: ["beta-1", "v1/../../evil", "v", "v1."])
    func aTagThatIsNotAPlainVersionIsIgnored(tag: String) {
        #expect(AppUpdate.version(inRelease: Data(#"{"tag_name": "\#(tag)"}"#.utf8)) == nil)
    }

    @Test func aCommandReturnsItsOutputOrThrows() async throws {
        #expect(try await runCommand("printf", ["hello"]) == "hello")
        let error = await #expect(throws: CommandError.self) { try await runCommand("false", []) }
        #expect(error?.errorDescription?.contains("status 1") == true)
    }

    @Test func theOldSettingsAreInTheFolderOfTheSandbox() {
        #expect(
            SandboxSettings.file.path.hasSuffix(
                "/Library/Containers/de.grails.display-grail/Data/Library/Preferences/de.grails.display-grail.plist"))
    }

    @Test func theSettingsOfTheSandboxAreCopiedOneTime() throws {
        let suite = "SandboxSettings-\(UUID().uuidString)"
        let defaults = UserDefaults(suiteName: suite)!
        defer { UserDefaults.standard.removePersistentDomain(forName: suite) }
        let file = root.appendingPathComponent("old.plist")
        try (["hidesNotch": true, "displayModes": ["dell": 1]] as NSDictionary).write(to: file)
        SandboxSettings.move(from: file, to: defaults)
        #expect(SavedDisplays(defaults: defaults).hidesNotch)
        #expect(SavedDisplays(defaults: defaults).modes == ["dell": .externalOnly])
        defaults.set(false, forKey: "hidesNotch")
        SandboxSettings.move(from: file, to: defaults)
        #expect(!SavedDisplays(defaults: defaults).hidesNotch)
    }
}
