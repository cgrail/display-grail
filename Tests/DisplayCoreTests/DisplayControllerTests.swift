import CoreGraphics
import Foundation
import Testing

@testable import DisplayCore

@MainActor
final class FakeSystem: DisplaySystem {
    var displays = [
        Display(id: 1, stableID: "macbook", isBuiltIn: true, origin: CGPoint(x: 700, y: 1269)),
        Display(id: 2, stableID: "dell", name: "Dell", isBuiltIn: false, origin: .zero),
    ]
    var disabled: [Display] = []
    var ignoresEnable = false
    var ignoresMode = false
    var modes: [ScreenMode] = []
    var placeCount = 0

    func onlineDisplays() -> [Display] { displays }
    func modes(of id: CGDirectDisplayID) -> [ScreenMode] { modes }

    func apply(_ changes: [DisplayChange]) throws {
        for change in changes {
            switch change {
            case .setEnabled(let id, true):
                if ignoresEnable { continue }
                displays += disabled.filter { $0.id == id }.map {
                    Display(id: $0.id, stableID: $0.stableID, isBuiltIn: $0.isBuiltIn, origin: CGPoint(x: -99, y: 0))
                }
                disabled.removeAll { $0.id == id }
            case .setEnabled(let id, false):
                disabled += displays.filter { $0.id == id }
                displays.removeAll { $0.id == id }
            case .mirror(let id, let source):
                update(id) { $0.mirrors = source }
            case .place(let id, let origin, let mode):
                placeCount += 1
                update(id) {
                    $0.origin = origin
                    if let mode, !ignoresMode { $0.mode = mode }
                }
            }
        }
    }

    func display(_ id: CGDirectDisplayID) -> Display? { displays.first { $0.id == id } }

    private func update(_ id: CGDirectDisplayID, _ change: (inout Display) -> Void) {
        for index in displays.indices where displays[index].id == id { change(&displays[index]) }
    }
}

@MainActor
final class DisplayControllerTests {
    let system = FakeSystem()
    let suite = "DisplayControllerTests-\(UUID().uuidString)"
    let defaults: UserDefaults
    var controller: DisplayController

    init() {
        defaults = UserDefaults(suiteName: suite)!
        controller = DisplayController(system: system, defaults: defaults, timeout: .milliseconds(20))
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    @Test func externalOnlyTurnsOffTheBuiltInDisplay() async throws {
        try await controller.select(.externalOnly)
        #expect(system.displays.map(\.id) == [2])
        #expect(controller.currentMode == .externalOnly)
        try await controller.select(.externalOnly)
        #expect(system.displays.map(\.id) == [2])
    }

    @Test func mirrorMakesTheBuiltInDisplayTheMainSource() async throws {
        try await controller.select(.mirror)
        #expect(system.display(2)?.mirrors == 1)
        #expect(system.display(1)?.origin == .zero)
        #expect(controller.currentMode == .mirror)
    }

    @Test func bothBringsBackTheArrangementAfterOtherModes() async throws {
        try await controller.select(.externalOnly)
        try await controller.select(.mirror)
        #expect(controller.currentMode == .mirror)
        try await controller.select(.both)
        #expect(controller.currentMode == .both)
        #expect(system.display(1)?.origin == CGPoint(x: 700, y: 1269))
        #expect(system.display(2)?.origin == .zero)
    }

    @Test func mirrorToExternalOnlyStopsTheMirrorFirst() async throws {
        try await controller.select(.mirror)
        try await controller.select(.externalOnly)
        #expect(system.displays.map(\.id) == [2])
        #expect(system.display(2)?.mirrors == nil)
    }

    @Test func unplugTurnsTheBuiltInDisplayOn() async throws {
        try await controller.select(.externalOnly)
        try await controller.checkExternalDisplays()
        #expect(system.displays.map(\.id) == [2])
        // macOS can add a placeholder display when no real display is left.
        system.displays = [Display(id: 99, stableID: "placeholder", isBuiltIn: false, origin: .zero)]
        try await controller.checkExternalDisplays()
        #expect(system.display(1) != nil)
        try await controller.checkExternalDisplays()
        #expect(defaults.object(forKey: DisplayController.disabledKey) == nil)
    }

    @Test func unplugTriesAgainUntilTheBuiltInDisplayIsOn() async throws {
        try await controller.select(.externalOnly)
        system.displays = []
        system.ignoresEnable = true
        try await controller.checkExternalDisplays()
        #expect(system.displays.isEmpty)
        system.ignoresEnable = false
        try await controller.checkExternalDisplays()
        #expect(system.display(1) != nil)
    }

    @Test func startAfterACrashTurnsTheBuiltInDisplayOn() async throws {
        try await controller.select(.externalOnly)
        try await DisplayController(system: system, defaults: defaults).checkExternalDisplays()
        #expect(system.display(1) != nil)
    }

    @Test func builtInDisplayOffForAnotherReasonStaysOff() async throws {
        system.displays.removeFirst()
        try await controller.checkExternalDisplays()
        controller.restoreBuiltIn()
        #expect(system.displays.map(\.id) == [2])
        #expect(!controller.isAvailable(.both))
    }

    @Test func withoutAnExternalDisplayTheBuiltInDisplayStaysOn() async {
        system.displays.removeLast()
        #expect(controller.isAvailable(.both))
        await #expect(throws: DisplayError.unavailable) { try await self.controller.select(.externalOnly) }
        #expect(system.display(1) != nil)
    }

    @Test func aBuiltInDisplayThatDoesNotTurnOnGivesAnError() async throws {
        try await controller.select(.externalOnly)
        system.ignoresEnable = true
        await #expect(throws: DisplayError.timeout) { try await self.controller.select(.both) }
        #expect(controller.isAvailable(.both))
        #expect(controller.currentMode == .externalOnly)
    }

    /// Each connection gets a new `id`, as macOS can do.
    private func plugIn(_ stableID: String, id: CGDirectDisplayID) async throws {
        system.displays.append(Display(id: id, stableID: stableID, isBuiltIn: false, origin: .zero))
        try await controller.checkExternalDisplays()
    }

    /// Two checks: the first turns the MacBook display on, the second sees that it is on.
    private func unplugAll() async throws {
        system.displays.removeAll { !$0.isBuiltIn }
        try await controller.checkExternalDisplays()
        try await controller.checkExternalDisplays()
    }

    @Test func aNewExternalDisplayGetsMirrorMode() async throws {
        try await unplugAll()
        try await plugIn("projector", id: 5)
        #expect(controller.currentMode == .mirror)
        #expect(system.display(5)?.mirrors == 1)
    }

    @Test(arguments: DisplayMode.allCases)
    func aKnownExternalDisplayGetsItsSavedMode(mode: DisplayMode) async throws {
        try await controller.select(mode)
        try await unplugAll()
        #expect(system.displays.map(\.id) == [1])
        try await plugIn("dell", id: 7)
        #expect(controller.currentMode == mode)
    }

    @Test func eachExternalDisplayKeepsItsOwnModeAfterARestart() async throws {
        try await controller.select(.externalOnly)
        try await unplugAll()
        try await plugIn("projector", id: 5)
        try await controller.select(.both)
        try await unplugAll()
        controller = DisplayController(system: system, defaults: defaults)
        try await plugIn("projector", id: 6)
        #expect(controller.currentMode == .both)
        try await unplugAll()
        try await plugIn("dell", id: 7)
        #expect(controller.currentMode == .externalOnly)
    }

    @Test func aStartDoesNotChangeADisplayWithoutASavedMode() async throws {
        try await controller.checkExternalDisplays()
        #expect(controller.currentMode == .both)
    }

    @Test func aStartSetsTheSavedModeOfAConnectedDisplay() async throws {
        controller.saved.setMode(.externalOnly, for: "dell")
        controller = DisplayController(system: system, defaults: defaults)
        try await controller.checkExternalDisplays()
        #expect(controller.currentMode == .externalOnly)
    }

    @Test func aDisplayPluggedInWithTheLidClosedGetsItsModeWhenTheLidOpens() async throws {
        try await unplugAll()
        let macBook = system.displays.removeFirst()
        try await plugIn("projector", id: 5)
        #expect(system.display(5)?.mirrors == nil)
        system.displays.append(macBook)
        try await controller.checkExternalDisplays()
        #expect(controller.currentMode == .mirror)
    }

    @Test func externalOnlyStaysOnWhenOneOfTwoExternalDisplaysGoes() async throws {
        try await controller.select(.externalOnly)
        try await plugIn("projector", id: 5)
        try await controller.select(.externalOnly)
        system.displays.removeAll { $0.id == 5 }
        try await controller.checkExternalDisplays()
        #expect(controller.currentMode == .externalOnly)
        // The projector now has a saved mode, so the MacBook display stays off when it returns.
        try await plugIn("projector", id: 6)
        system.displays.removeAll { $0.id == 2 }
        try await controller.checkExternalDisplays()
        #expect(controller.currentMode == .externalOnly)
    }

    @Test func everyErrorHasAMessage() {
        #expect(DisplayError.unavailable.errorDescription != nil)
        #expect(DisplayError.timeout.errorDescription != nil)
    }
}
