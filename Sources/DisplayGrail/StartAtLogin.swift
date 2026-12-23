import Foundation
import ServiceManagement

enum StartAtLogin {
    static var isOn: Bool { SMAppService.mainApp.status == .enabled }

    static func set(_ isOn: Bool) throws {
        let service = SMAppService.mainApp
        if !isOn {
            try service.unregister()
        } else if service.status == .requiresApproval {
            // The user turned the app off in System Settings, and only the user can turn it on there.
            SMAppService.openSystemSettingsLoginItems()
        } else {
            try service.register()
        }
    }

    /// Turns on start at login one time only, so that the app respects a user who turns it off.
    /// A build that runs from Xcode does not count, because its folder can go away.
    static func turnOnAfterInstall() throws {
        let key = "didSetStartAtLogin"
        guard Bundle.main.bundlePath.hasPrefix("/Applications/"), !UserDefaults.standard.bool(forKey: key) else { return }
        UserDefaults.standard.set(true, forKey: key)
        try set(true)
    }
}
