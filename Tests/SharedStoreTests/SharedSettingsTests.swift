import Foundation
import Testing
@testable import SharedStore

/// The app writes the settings and the .saver reads them: a file either side
/// misreads silently runs the effect with the wrong `R` or `T`.
@Suite("Shared settings")
struct SharedSettingsTests {
    private func temporaryFile() -> URL {
        FileManager.default.temporaryDirectory
            .appendingPathComponent("shared-settings-\(UUID().uuidString)", isDirectory: true)
            .appendingPathComponent("settings.json")
    }

    @Test("what the app writes is what the saver reads")
    func roundTrip() throws {
        let url = temporaryFile()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        let settings = SharedSettings(
            rows: 72, cycleDuration: 40, displays: DisplaySelection(main: false, others: ["A", "B"])
        )
        try settings.write(to: url)
        #expect(SharedSettings.read(from: url) == settings)
    }

    @Test("no file, or one that cannot be read, is nil")
    func unreadable() throws {
        let url = temporaryFile()
        defer { try? FileManager.default.removeItem(at: url.deletingLastPathComponent()) }
        #expect(SharedSettings.read(from: url) == nil)
        try FileManager.default.createDirectory(at: url.deletingLastPathComponent(), withIntermediateDirectories: true)
        try Data("{\"rows\": \"many\"}".utf8).write(to: url)
        #expect(SharedSettings.read(from: url) == nil)
    }

    @Test("values outside the app's ranges are clamped, also when read")
    func clamped() throws {
        #expect(SharedSettings(rows: 4, cycleDuration: 1000) == SharedSettings(rows: 60, cycleDuration: 60))
        let decoded = try JSONDecoder().decode(
            SharedSettings.self, from: Data("{\"rows\": 500, \"cycleDuration\": 2}".utf8)
        )
        #expect(decoded == SharedSettings(rows: 120, cycleDuration: 10))
    }

    @Test("a file from before the choice shows the main screen alone")
    func olderFile() throws {
        let decoded = try JSONDecoder().decode(
            SharedSettings.self, from: Data("{\"rows\": 90, \"cycleDuration\": 25}".utf8)
        )
        #expect(decoded.displays == .standard)
        #expect(decoded.displays.shows("M", main: "M", connected: ["M", "B"]))
        #expect(!decoded.displays.shows("B", main: "M", connected: ["M", "B"]))
    }
}

/// Which screens show the mosaic (SPEC § 10).
@Suite("Display selection")
struct DisplaySelectionTests {
    @Test("the main screen is a role: whichever has the menu bar")
    func mainIsARole() {
        let selection = DisplaySelection.standard
        #expect(selection.shows("A", main: "A", connected: ["A", "B"]))
        #expect(!selection.shows("B", main: "A", connected: ["A", "B"]))
        #expect(selection.shows("B", main: "B", connected: ["A", "B"]))
        #expect(!selection.shows("A", main: "B", connected: ["A", "B"]))
    }

    @Test("other screens by their UUID, alongside the main one or instead of it")
    func others() {
        let both = DisplaySelection(main: true, others: ["B"])
        #expect(both.shows("A", main: "A", connected: ["A", "B", "C"]))
        #expect(both.shows("B", main: "A", connected: ["A", "B", "C"]))
        #expect(!both.shows("C", main: "A", connected: ["A", "B", "C"]))
        let instead = DisplaySelection(main: false, others: ["B"])
        #expect(!instead.shows("A", main: "A", connected: ["A", "B"]))
        #expect(instead.shows("B", main: "A", connected: ["A", "B"]))
    }

    @Test("never black everywhere: with no connected screen chosen, the main one shows it")
    func neverBlack() {
        let gone = DisplaySelection(main: false, others: ["B"])
        #expect(gone.shows("A", main: "A", connected: ["A", "C"]))
        #expect(!gone.shows("C", main: "A", connected: ["A", "C"]))
        let none = DisplaySelection(main: false, others: [])
        #expect(none.shows("A", main: "A", connected: ["A"]))
    }

    @Test("a switch turns one screen on or off, and remembers the others")
    func switches() {
        var selection = DisplaySelection.standard
        selection = selection.choosing("B", isMain: false, true)
        selection = selection.choosing("B", isMain: false, true)
        #expect(selection.others == ["B"])
        selection = selection.choosing("A", isMain: true, false)
        #expect(selection == DisplaySelection(main: false, others: ["B"]))
        #expect(selection.isChosen("B", isMain: false))
        #expect(!selection.isChosen("A", isMain: true))
        selection = selection.choosing("B", isMain: false, false)
        #expect(selection.others.isEmpty)
    }
}
