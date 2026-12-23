import CoreGraphics
import Foundation
import Testing

@testable import DisplayCore

@MainActor
final class FakeSystem: DisplaySystem {
    var displays = [
        Display(id: 1, isBuiltIn: true, origin: CGPoint(x: 700, y: 1269)),
        Display(id: 2, isBuiltIn: false, origin: .zero),
    ]
    var disabled: [Display] = []
    var ignoresEnable = false

    func onlineDisplays() -> [Display] { displays }

    func apply(_ changes: [DisplayChange]) throws {
        for change in changes {
            switch change {
            case .setEnabled(let id, true):
                if ignoresEnable { continue }
                displays += disabled.filter { $0.id == id }.map {
                    Display(id: $0.id, isBuiltIn: $0.isBuiltIn, origin: CGPoint(x: -99, y: 0))
                }
                disabled.removeAll { $0.id == id }
            case .setEnabled(let id, false):
                disabled += displays.filter { $0.id == id }
                displays.removeAll { $0.id == id }
            case .mirror(let id, let source):
                update(id) { $0.mirrors = source }
            case .place(let id, let origin, _):
                update(id) { $0.origin = origin }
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
    let controller: DisplayController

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
        controller.checkExternalDisplays()
        #expect(system.displays.map(\.id) == [2])
        // macOS can add a placeholder display when no real display is left.
        system.displays = [Display(id: 99, isBuiltIn: false, origin: .zero)]
        controller.checkExternalDisplays()
        #expect(system.display(1) != nil)
        controller.checkExternalDisplays()
        #expect(defaults.object(forKey: DisplayController.disabledKey) == nil)
    }

    @Test func unplugTriesAgainUntilTheBuiltInDisplayIsOn() async throws {
        try await controller.select(.externalOnly)
        system.displays = []
        system.ignoresEnable = true
        controller.checkExternalDisplays()
        #expect(system.displays.isEmpty)
        system.ignoresEnable = false
        controller.checkExternalDisplays()
        #expect(system.display(1) != nil)
    }

    @Test func startAfterACrashTurnsTheBuiltInDisplayOn() async throws {
        try await controller.select(.externalOnly)
        DisplayController(system: system, defaults: defaults).checkExternalDisplays()
        #expect(system.display(1) != nil)
    }

    @Test func builtInDisplayOffForAnotherReasonStaysOff() {
        system.displays.removeFirst()
        controller.checkExternalDisplays()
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

    @Test func everyErrorHasAMessage() {
        #expect(DisplayError.unavailable.errorDescription != nil)
        #expect(DisplayError.timeout.errorDescription != nil)
    }
}
