import AppKit
import DisplayCore
import SwiftUI

@MainActor
final class AppDelegate: NSObject, NSApplicationDelegate, NSMenuDelegate {
    private let controller = DisplayController(system: MacDisplaySystem())
    private let updater = Updater.isSandboxed ? nil : Updater()
    private var settingsWindow: NSWindow?
    private let statusItem = NSStatusBar.system.statusItem(withLength: NSStatusItem.squareLength)

    func applicationDidFinishLaunching(_ notification: Notification) {
        statusItem.button?.image = NSImage(systemSymbolName: "display.2", accessibilityDescription: "Display Grail")
        let menu = NSMenu()
        menu.font = .menuFont(ofSize: 16)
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
        updater?.start()
        run { _ in try StartAtLogin.turnOnAfterInstall() }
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
            item.image = mode.graphic
            item.target = self
            item.tag = mode.rawValue
            item.state = mode == current ? .on : .off
            item.isEnabled = controller.isAvailable(mode)
            menu.addItem(item)
        }
        menu.addItem(.separator())
        if controller.canHideNotch {
            let notch = NSMenuItem(title: "Hide Notch", action: #selector(toggleNotch), keyEquivalent: "")
            notch.target = self
            notch.image = menuSymbol("menubar.rectangle")
            notch.state = controller.saved.hidesNotch ? .on : .off
            menu.addItem(notch)
        }
        let settings = NSMenuItem(title: "Settings…", action: #selector(showSettings), keyEquivalent: ",")
        settings.target = self
        settings.image = menuSymbol("gearshape")
        menu.addItem(settings)
        if let updater { menu.addItem(updater.menuItem) }
        let quit = NSMenuItem(
            title: "Quit Display Grail", action: #selector(NSApplication.terminate), keyEquivalent: "q")
        quit.image = menuSymbol("power")
        menu.addItem(quit)
        // macOS 27 hides menu images by default.
        if #available(macOS 27, *) { menu.items.forEach { $0.preferredImageVisibility = .visible } }
    }

    @objc private func showSettings() {
        if settingsWindow == nil {
            let window = NSWindow(contentViewController: NSHostingController(rootView: SettingsView(controller: controller)))
            window.title = "Display Grail Settings"
            window.isReleasedWhenClosed = false
            settingsWindow = window
        }
        settingsWindow?.center()
        NSApp.activate()
        settingsWindow?.makeKeyAndOrderFront(nil)
    }

    @objc private func checkDisplays() {
        run { try await $0.checkExternalDisplays() }
    }

    @objc private func selectMode(_ item: NSMenuItem) {
        guard let mode = DisplayMode(rawValue: item.tag) else { return }
        run { try await $0.select(mode) }
    }

    @objc private func toggleNotch() {
        run { try $0.setNotchHidden(!$0.saved.hidesNotch) }
    }

    private func run(_ action: @escaping @MainActor (DisplayController) async throws -> Void) {
        Task {
            do {
                try await action(controller)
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
}

// Before the app delegate, which reads the settings.
if !Updater.isSandboxed { SandboxSettings.move() }
let app = NSApplication.shared
let delegate = AppDelegate()
app.delegate = delegate
app.setActivationPolicy(.accessory)
app.run()
