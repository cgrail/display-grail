import AppKit
import DisplayCore

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let controller = DisplayController(system: MacDisplaySystem())
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.button?.image = NSImage(systemSymbolName: "display.2", accessibilityDescription: "Display Grail")
        let menu = NSMenu()
        menu.autoenablesItems = false
        menu.delegate = self
        statusItem.menu = menu

        NotificationCenter.default.addObserver(
            self, selector: #selector(checkDisplays),
            name: NSApplication.didChangeScreenParametersNotification, object: nil)
        // Safety net: with every display off, the user cannot recover from a missed notification.
        let timer = Timer(
            timeInterval: 2, target: self, selector: #selector(checkDisplays), userInfo: nil, repeats: true)
        timer.tolerance = 1
        RunLoop.main.add(timer, forMode: .common)
        checkDisplays()
    }

    func applicationWillTerminate(_ notification: Notification) {
        controller.restoreBuiltIn()
    }

    func menuNeedsUpdate(_ menu: NSMenu) {
        menu.removeAllItems()
        let current = controller.currentMode
        for mode in DisplayMode.allCases {
            let item = NSMenuItem(
                title: mode.title, action: #selector(selectMode), keyEquivalent: "\(mode.rawValue + 1)")
            item.keyEquivalentModifierMask = []
            item.image = NSImage(systemSymbolName: mode.symbol, accessibilityDescription: nil)
            item.target = self
            item.tag = mode.rawValue
            item.state = mode == current ? .on : .off
            item.isEnabled = controller.isAvailable(mode)
            menu.addItem(item)
        }
        menu.addItem(.separator())
        menu.addItem(
            withTitle: "Quit Display Grail", action: #selector(NSApplication.terminate), keyEquivalent: "q")
    }

    @objc private func checkDisplays() {
        controller.checkExternalDisplays()
    }

    @objc private func selectMode(_ item: NSMenuItem) {
        guard let mode = DisplayMode(rawValue: item.tag) else { return }
        Task {
            do {
                try await controller.select(mode)
            } catch {
                NSApp.activate()
                NSAlert(error: error).runModal()
            }
        }
    }
}

extension DisplayMode {
    var title: String {
        switch self {
        case .both: "Both Displays"
        case .externalOnly: "External Display Only"
        case .mirror: "Mirror MacBook to External Display"
        }
    }

    var symbol: String {
        switch self {
        case .both: "display.2"
        case .externalOnly: "display"
        case .mirror: "rectangle.on.rectangle"
        }
    }
}

let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
