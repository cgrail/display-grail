import AppKit
import DisplayCore

/// Looks for new versions, and shows the update in the menu. Only for the app from GitHub:
/// the App Store updates its own apps, and an app in the App Sandbox cannot replace itself.
@MainActor
final class Updater: NSObject {
    static let isSandboxed = ProcessInfo.processInfo.environment["APP_SANDBOX_CONTAINER_ID"] != nil

    private let version = Bundle.main.infoDictionary?["CFBundleShortVersionString"] as? String ?? ""
    private lazy var update = AppUpdate(app: Bundle.main.bundleURL, currentVersion: version)
    /// The new version that is ready to install.
    private var readyVersion: String?
    private var isChecking = false
    private var isInstalling = false

    /// Looks for a new version at the start and every 6 hours, and downloads it.
    /// shortcut: it stops when a version is ready, so a still newer one comes only after the restart.
    func start() {
        Task {
            while readyVersion == nil {
                // Without a network, the next check tries it again.
                try? await prepare()
                try? await Task.sleep(for: .seconds(6 * 3600))
            }
        }
    }

    var menuItem: NSMenuItem {
        let (title, action) =
            if isInstalling {
                ("Updating…", #selector(install))
            } else if let readyVersion {
                ("Update to \(readyVersion) and Restart", #selector(install))
            } else {
                (isChecking ? "Checking for Updates…" : "Check for Updates…", #selector(check))
            }
        let item = NSMenuItem(title: title, action: action, keyEquivalent: "")
        item.target = self
        item.image = menuSymbol("arrow.down.circle")
        item.isEnabled = !isChecking && !isInstalling
        return item
    }

    /// One check at a time, because all checks download to the same folder.
    private func prepare() async throws {
        guard !isChecking else { return }
        isChecking = true
        defer { isChecking = false }
        readyVersion = try await update.prepare()
    }

    @objc private func check() {
        Task {
            guard await update.canUpdate() else {
                show(
                    "Display Grail cannot update itself.",
                    "Move the app to the Applications folder, or install the new version by hand.")
                return
            }
            do {
                try await prepare()
                // A check that started in the meantime shows its result in the menu.
                guard !isChecking else { return }
                guard let readyVersion else {
                    show("You have the newest version.", "The version is \(version).")
                    return
                }
                if show(
                    "Display Grail \(readyVersion) is ready to install.", "The app starts again after the update.",
                    buttons: ["Update and Restart", "Later"]) == .alertFirstButtonReturn
                {
                    install()
                }
            } catch {
                show("The check for updates failed.", error.localizedDescription)
            }
        }
    }

    /// Replaces the app, quits it and starts the new version.
    @objc private func install() {
        guard !isInstalling else { return }
        isInstalling = true
        Task {
            do {
                try await update.install()
                try startAgainAfterQuit()
                NSApp.terminate(nil)
            } catch {
                isInstalling = false
                show("The update failed.", error.localizedDescription)
            }
        }
    }

    /// A shell waits until this app is gone, because `open` only shows an app that still runs.
    private func startAgainAfterQuit() throws {
        let process = Process()
        process.executableURL = URL(fileURLWithPath: "/bin/sh")
        process.arguments = [
            "-c", #"while kill -0 "$1" 2>/dev/null; do sleep 0.2; done; exec open "$2""#, "sh",
            String(ProcessInfo.processInfo.processIdentifier), Bundle.main.bundlePath,
        ]
        try process.run()
    }

    @discardableResult
    private func show(_ title: String, _ text: String, buttons: [String] = ["OK"]) -> NSApplication.ModalResponse {
        let alert = NSAlert()
        alert.messageText = title
        alert.informativeText = text
        buttons.forEach { alert.addButton(withTitle: $0) }
        NSApp.activate()
        return alert.runModal()
    }
}
