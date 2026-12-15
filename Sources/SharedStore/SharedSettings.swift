import Foundation

/// M11: the settings the app chooses and the .saver uses.
///
/// Settings live only in the app (milestone 5): the saver has no preferences of
/// its own, and its options sheet only points at the app. The app writes this
/// file next to the index whenever they change; the saver reads it once per
/// run, as it does the index. Only what the effect needs travels: `R` and `T`,
/// the two knobs the original exposed, and the screens that show it (SPEC § 10).
public struct SharedSettings: Codable, Equatable, Sendable {
    /// `R`: rows, columns and the zoom factor (SPEC § 4).
    public var rows: Int
    /// `T`: seconds per cycle.
    public var cycleDuration: Double
    /// Which screens show the mosaic: one each, independent (SPEC § 10).
    public var displays: DisplaySelection

    /// The ranges the app offers. The saver clamps to them too, so a file
    /// written by another version, or by hand, cannot ask for anything else.
    public static let rowRange = 60...120
    public static let durationRange: ClosedRange<Double> = 10...60

    public static let standard = SharedSettings(rows: 90, cycleDuration: 25)

    public init(rows: Int, cycleDuration: Double, displays: DisplaySelection = .standard) {
        self.displays = displays
        self.rows = min(max(rows, Self.rowRange.lowerBound), Self.rowRange.upperBound)
        self.cycleDuration = cycleDuration.isFinite
            ? min(max(cycleDuration, Self.durationRange.lowerBound), Self.durationRange.upperBound)
            : Self.standard.cycleDuration
    }

    public init(from decoder: Decoder) throws {
        let container = try decoder.container(keyedBy: CodingKeys.self)
        self.init(
            rows: try container.decode(Int.self, forKey: .rows),
            cycleDuration: try container.decode(Double.self, forKey: .cycleDuration),
            // Written before there was a choice: the main screen, as then.
            displays: try container.decodeIfPresent(DisplaySelection.self, forKey: .displays) ?? .standard
        )
    }

    /// Nil when there is no file yet or it cannot be read: the saver then runs
    /// with the standard settings, never not at all.
    public static func read(from url: URL = SharedLocations.settingsFile) -> SharedSettings? {
        guard let data = try? Data(contentsOf: url) else { return nil }
        return try? JSONDecoder().decode(SharedSettings.self, from: data)
    }

    /// Atomic, as everything the saver may be reading while the app writes.
    public func write(to url: URL = SharedLocations.settingsFile) throws {
        try FileManager.default.createDirectory(
            at: url.deletingLastPathComponent(), withIntermediateDirectories: true
        )
        let encoder = JSONEncoder()
        encoder.outputFormatting = [.prettyPrinted, .sortedKeys]
        try encoder.encode(self).write(to: url, options: .atomic)
    }
}

/// The screens that show the mosaic, each its own (SPEC § 10).
///
/// The main screen is a role, not a screen: the one with the menu bar,
/// whichever it is, as it was before there was a choice. The others are
/// remembered by the UUID CoreGraphics gives them, which outlives restarts
/// and reconnections, also while they are not connected.
public struct DisplaySelection: Codable, Equatable, Sendable {
    /// The screen with the menu bar.
    public var main: Bool
    /// The UUIDs of the other screens that show it too.
    public var others: [String]

    public static let standard = DisplaySelection(main: true, others: [])

    public init(main: Bool, others: [String]) {
        self.main = main
        self.others = others
    }

    /// Whether `display` is chosen, as a switch shows it.
    public func isChosen(_ display: String, isMain: Bool) -> Bool {
        isMain ? main : others.contains(display)
    }

    /// `display`'s switch, turned on or off.
    public func choosing(_ display: String, isMain: Bool, _ on: Bool) -> DisplaySelection {
        var copy = self
        if isMain {
            copy.main = on
        } else {
            copy.others.removeAll { $0 == display }
            if on { copy.others.append(display) }
        }
        return copy
    }

    /// Whether `display` shows the mosaic, `main` being the main screen and
    /// `connected` all the screens there are. Never black everywhere: with
    /// none of those connected chosen, the main screen shows it.
    public func shows(_ display: String, main mainDisplay: String, connected: [String]) -> Bool {
        if isChosen(display, isMain: display == mainDisplay) { return true }
        return display == mainDisplay
            && !connected.contains { isChosen($0, isMain: $0 == mainDisplay) }
    }
}
