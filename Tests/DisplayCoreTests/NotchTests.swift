import Foundation
import Testing

@testable import DisplayCore

@MainActor
final class NotchTests {
    let system = FakeSystem()
    let suite = "NotchTests-\(UUID().uuidString)"
    let controller: DisplayController
    let full = ScreenMode(width: 1512, height: 982, pixelWidth: 3024, refreshRate: 120)

    init() {
        system.modes = [
            ScreenMode(width: 1512, height: 945, pixelWidth: 1512, refreshRate: 120),
            ScreenMode(width: 1512, height: 945, pixelWidth: 3024, refreshRate: 60),
            ScreenMode(width: 1512, height: 850, pixelWidth: 3024, refreshRate: 120),
            ScreenMode(width: 1512, height: 945, pixelWidth: 3024, refreshRate: 120),
            full,
        ]
        system.displays[0].mode = full
        controller = DisplayController(system: system, defaults: UserDefaults(suiteName: suite)!)
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    private var mode: ScreenMode? { system.display(1)?.mode }

    @Test func hidingTheNotchChangesOnlyTheHeightAndCanBeUndone() throws {
        try controller.setNotchHidden(true)
        #expect(mode?.height == 945)
        #expect(mode?.pixelWidth == 3024)
        #expect(mode?.refreshRate == 120)
        #expect(system.display(1)?.origin == CGPoint(x: 700, y: 1269))
        #expect(controller.saved.hidesNotch)
        #expect(controller.canHideNotch)
        try controller.setNotchHidden(false)
        #expect(mode?.height == 982)
        #expect(!controller.saved.hidesNotch)
    }

    @Test func theNotchIsHiddenAgainAfterMacOSBringsItBack() async throws {
        try controller.setNotchHidden(true)
        for _ in 1...2 {
            system.displays[0].mode = full
            try await controller.checkExternalDisplays()
            #expect(mode?.height == 945)
            try await controller.checkExternalDisplays()
        }
    }

    @Test func aModeThatMacOSDoesNotKeepIsTriedOnlyOneTime() async throws {
        controller.saved.hidesNotch = true
        system.ignoresMode = true
        for _ in 1...3 { try await controller.checkExternalDisplays() }
        #expect(system.placeCount == 1)
    }

    @Test func theNotchChoiceStaysWhenMirrorModeEnds() async throws {
        try controller.setNotchHidden(true)
        try await controller.select(.mirror)
        try controller.setNotchHidden(false)
        try await controller.select(.both)
        #expect(mode?.height == 982)
    }

    @Test func aDisplayWithoutANotchOrTurnedOffCannotHideIt() async throws {
        #expect(controller.canHideNotch)
        try await controller.select(.externalOnly)
        #expect(!controller.canHideNotch)
        #expect(throws: DisplayError.unavailable) { try self.controller.setNotchHidden(true) }
        try await controller.select(.both)
        system.modes = [full]
        #expect(!controller.canHideNotch)
    }
}
