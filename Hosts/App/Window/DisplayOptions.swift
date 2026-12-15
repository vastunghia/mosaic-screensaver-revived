import AppKit
import Combine
import SharedStore
import SwiftUI

/// The screens that show the mosaic, one switch each: an independent mosaic
/// on every screen turned on, as the original did (SPEC § 10). Only with more
/// than one screen, and only the screens connected now: the others stay
/// remembered.
struct DisplayOptions: View {
    @ObservedObject var model: AppModel
    @StateObject private var screens = ConnectedScreens()

    var body: some View {
        if screens.all.count > 1 {
            Section {
                ForEach(screens.all) { screen in
                    Toggle(isOn: binding(for: screen)) {
                        Text(screen.name)
                        if screen.isMain {
                            Text("Main display", comment: "Under a screen's name in Settings: the one with the menu bar")
                        }
                    }
                    .disabled(isLastChosen(screen))
                }
            } header: {
                Text("Displays", comment: "Settings section: the screens that show the screen saver")
            } footer: {
                Footnote(Text("Each display turned on shows a mosaic of its own.",
                              comment: "Under the Displays section of Settings"))
            }
        }
    }

    private func binding(for screen: ConnectedScreens.Screen) -> Binding<Bool> {
        Binding(
            get: { model.preferences.displays.isChosen(screen.id, isMain: screen.isMain) },
            set: { on in
                model.preferences.displays = model.preferences.displays.choosing(screen.id, isMain: screen.isMain, on)
            }
        )
    }

    /// The last screen on stays on: with none, the main one would show the
    /// mosaic anyway, and the switches would say otherwise.
    private func isLastChosen(_ screen: ConnectedScreens.Screen) -> Bool {
        let displays = model.preferences.displays
        return displays.isChosen(screen.id, isMain: screen.isMain)
            && screens.all.filter { displays.isChosen($0.id, isMain: $0.isMain) }.count == 1
    }
}

/// The screens connected now, main first, following them as they come and go.
@MainActor
final class ConnectedScreens: ObservableObject {
    struct Screen: Identifiable, Equatable {
        /// The UUID the .saver knows it by (`DisplayIdentity`).
        let id: String
        let name: String
        let isMain: Bool
    }

    @Published private(set) var all: [Screen] = []
    private var changes: AnyCancellable?

    init() {
        refresh()
        changes = NotificationCenter.default
            .publisher(for: NSApplication.didChangeScreenParametersNotification)
            .receive(on: DispatchQueue.main)
            .sink { [weak self] _ in
                MainActor.assumeIsolated { self?.refresh() }
            }
    }

    private func refresh() {
        let screens = NSScreen.screens.enumerated().compactMap { index, screen -> Screen? in
            guard let number = screen.deviceDescription[NSDeviceDescriptionKey("NSScreenNumber")] as? NSNumber,
                  let uuid = DisplayIdentity.uuid(of: CGDirectDisplayID(number.uint32Value))
            else { return nil }
            return Screen(id: uuid, name: screen.localizedName, isMain: index == 0)
        }
        if screens != all { all = screens }
    }
}
