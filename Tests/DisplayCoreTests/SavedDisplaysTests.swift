import Foundation
import Testing

@testable import DisplayCore

@MainActor
final class SavedDisplaysTests {
    let system = FakeSystem()
    let suite = "SavedDisplaysTests-\(UUID().uuidString)"
    let controller: DisplayController

    init() {
        controller = DisplayController(system: system, defaults: UserDefaults(suiteName: suite)!)
    }

    deinit { UserDefaults.standard.removePersistentDomain(forName: suite) }

    @Test func aConnectedDisplayIsListedBeforeItHasAMode() async throws {
        try await controller.checkExternalDisplays()
        #expect(controller.rememberedDisplays == [.init(id: "dell", name: "Dell", mode: nil, isConnected: true)])
    }

    @Test func aDisconnectedDisplayKeepsItsNameAndModeUntilTheUserForgetsIt() async throws {
        try await controller.checkExternalDisplays()
        try await controller.select(.both)
        system.displays = [
            system.displays[0], Display(id: 5, stableID: "projector", isBuiltIn: false, origin: .zero),
        ]
        #expect(
            controller.rememberedDisplays == [
                .init(id: "projector", name: nil, mode: nil, isConnected: true),
                .init(id: "dell", name: "Dell", mode: .both, isConnected: false),
            ])
        controller.saved.forget("dell")
        #expect(controller.rememberedDisplays.map(\.id) == ["projector"])
    }

    @Test func aNewDisplayGetsTheModeForNewDisplays() async throws {
        #expect(controller.saved.newDisplayMode == .mirror)
        controller.saved.newDisplayMode = .externalOnly
        system.displays.append(Display(id: 5, stableID: "projector", isBuiltIn: false, origin: .zero))
        try await controller.checkExternalDisplays()
        #expect(controller.currentMode == .externalOnly)
    }

    @Test func aModeFromTheSettingsAppliesAtTheNextConnection() async throws {
        controller.saved.setMode(.externalOnly, for: "projector")
        #expect(controller.currentMode == .both)
        system.displays.append(Display(id: 5, stableID: "projector", isBuiltIn: false, origin: .zero))
        try await controller.checkExternalDisplays()
        #expect(controller.currentMode == .externalOnly)
    }
}
