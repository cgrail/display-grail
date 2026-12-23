import Combine
import DisplayCore
import SwiftUI

struct SettingsView: View {
    let controller: DisplayController
    @State private var displays: [RememberedDisplay] = []
    @State private var newDisplayMode = DisplayMode.mirror
    @State private var startsAtLogin = false
    @State private var loginError: String?

    var body: some View {
        Form {
            Section {
                Toggle("Start at Login", isOn: Binding(get: { startsAtLogin }, set: setStartAtLogin))
                if let loginError { Text(loginError).foregroundStyle(.red) }
                Picker("Mode for New Displays", selection: Binding(
                    get: { newDisplayMode },
                    set: { controller.saved.newDisplayMode = $0; refresh() }
                )) {
                    modeOptions
                }
            }
            Section {
                if displays.isEmpty { Text("No displays yet").foregroundStyle(.secondary) }
                ForEach(displays, content: row)
            } header: {
                Text("Remembered Displays")
            } footer: {
                Text("The app sets the mode when you connect the display. To change the mode now, use the menu bar.")
                    .foregroundStyle(.secondary)
            }
        }
        .formStyle(.grouped)
        .frame(minWidth: 540, minHeight: 340)
        .onAppear(perform: refresh)
        .onReceive(changes(of: UserDefaults.didChangeNotification)) { _ in refresh() }
        .onReceive(changes(of: NSApplication.didChangeScreenParametersNotification)) { _ in refresh() }
        .onReceive(changes(of: NSApplication.didBecomeActiveNotification)) { _ in refresh() }
    }

    private var modeOptions: some View {
        ForEach(DisplayMode.allCases, id: \.self) { Text($0.title).tag($0) }
    }

    private func row(_ display: RememberedDisplay) -> some View {
        let name = display.name ?? "External Display"
        return HStack {
            VStack(alignment: .leading) {
                Text(name)
                Text("\(display.isConnected ? "Connected" : "Not connected") · ID \(display.id)")
                    .font(.caption)
                    .foregroundStyle(.secondary)
                    .textSelection(.enabled)
            }
            Spacer()
            Picker("Mode for \(name)", selection: Binding(
                get: { display.mode },
                set: { controller.saved.setMode($0, for: display.id); refresh() }
            )) {
                Text("Same as New Displays").tag(DisplayMode?.none)
                ForEach(DisplayMode.allCases, id: \.self) { Text($0.title).tag(DisplayMode?.some($0)) }
            }
            .labelsHidden()
            .fixedSize()
            Button("Forget \(name)", systemImage: "trash") {
                controller.saved.forget(display.id)
                refresh()
            }
            .labelStyle(.iconOnly)
            .disabled(display.isConnected)
            .help(display.isConnected ? "Disconnect the display to forget it" : "Forget this display")
        }
    }

    private func setStartAtLogin(_ isOn: Bool) {
        do {
            try StartAtLogin.set(isOn)
            loginError = nil
        } catch {
            loginError = error.localizedDescription
        }
        refresh()
    }

    private func refresh() {
        displays = controller.rememberedDisplays
        newDisplayMode = controller.saved.newDisplayMode
        startsAtLogin = StartAtLogin.isOn
    }

    private func changes(of name: Notification.Name) -> some Publisher<Notification, Never> {
        NotificationCenter.default.publisher(for: name).receive(on: RunLoop.main)
    }
}
