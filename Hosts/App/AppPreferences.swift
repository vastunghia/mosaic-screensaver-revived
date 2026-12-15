import Foundation
import MosaicPhotos
import SharedStore

/// The app's preferences, in its own `UserDefaults`.
///
/// They turn into `Options`, so the app runs the effect through exactly the
/// code the harness does. The .saver has no preferences of its own: what it
/// needs, `R`, `T` and the screens that show it, the app hands it as
/// `SharedSettings` (milestone 5, SPEC § 10).
struct AppPreferences: Equatable {
    enum Source: String, CaseIterable, Identifiable {
        case photos, folder
        var id: String { rawValue }
    }

    var source: Source = .photos
    var folder: URL?
    /// Albums and folders. Empty is the whole library (SPEC § 5).
    var collectionIdentifiers: [String] = []
    /// What may be fetched from iCloud (SPEC § 5). Nil until the user has
    /// answered, which fetches nothing: the setup asks, and the window
    /// advises when it turns out to matter (`AppModel.advisesDownloads`).
    var downloads: Downloads?
    var subsetRule = SubsetRule.uniformInTime
    var subsetSize = 2048
    /// Drawn at the first launch, and kept: the indexed subset has to stay
    /// the same from one session to the next, until it is renewed
    /// (`subsetRenewal`), which draws another.
    var subsetSeed: UInt64 = 0
    /// How often the subset is chosen again with a new seed (evolution 2).
    /// The seed changes only once the new subset is ready (`AppModel`).
    var subsetRenewal = SubsetRenewal.standard
    /// Screenshots, utility shots and the weakest tenth left out (evolution 4).
    var leavesOutWeak = true
    var rows = 90
    var cycleDuration: Double = 25
    /// The screens that show the mosaic, each its own (SPEC § 10).
    var displays = DisplaySelection.standard

    /// From nothing to anything the index needs: never a surprise on the
    /// user's disk or bill (Sergio, 2026-10-12).
    enum Downloads: String, CaseIterable, Identifiable {
        /// What this Mac has; close-ups of the rest come from thumbnails.
        case nothing
        /// A 1920 px copy of each photograph that fills the screen and has
        /// none here, within `DownloadLedger`'s caps; never an original.
        case closeUps
        /// Whatever indexing needs, originals included: the last resort.
        case everything

        var id: String { rawValue }
    }

    static let rowRange = SharedSettings.rowRange
    static let durationRange = SharedSettings.durationRange

    private enum Key {
        static let source = "source"
        static let folder = "folder"
        static let albums = "albums"
        /// The switch the three choices replaced: on was `everything`.
        static let allowsDownloads = "allowsDownloads"
        static let downloads = "iCloudDownloads"
        static let rule = "subsetRule"
        static let size = "subsetSize"
        static let seed = "subsetSeed"
        static let renewal = "subsetRenewal"
        static let leavesOutWeak = "leavesOutWeak"
        static let rows = "rows"
        static let duration = "cycleDuration"
        static let displaysMain = "displaysMain"
        static let displaysOthers = "displaysOthers"
    }

    static func load(from defaults: UserDefaults = .standard) -> AppPreferences {
        var preferences = AppPreferences()
        if let raw = defaults.string(forKey: Key.source), let source = Source(rawValue: raw) {
            preferences.source = source
        }
        preferences.folder = defaults.string(forKey: Key.folder).map { URL(fileURLWithPath: $0) }
        preferences.collectionIdentifiers = defaults.stringArray(forKey: Key.albums) ?? []
        if let raw = defaults.string(forKey: Key.downloads) {
            preferences.downloads = Downloads(rawValue: raw)
        } else if defaults.bool(forKey: Key.allowsDownloads) {
            preferences.downloads = .everything
        }
        if let raw = defaults.string(forKey: Key.rule), let rule = SubsetRule(rawValue: raw) {
            preferences.subsetRule = rule
        }
        if let raw = defaults.string(forKey: Key.renewal), let renewal = SubsetRenewal(rawValue: raw) {
            preferences.subsetRenewal = renewal
        }
        if defaults.object(forKey: Key.size) != nil {
            preferences.subsetSize = max(100, defaults.integer(forKey: Key.size))
        }
        if defaults.object(forKey: Key.leavesOutWeak) != nil {
            preferences.leavesOutWeak = defaults.bool(forKey: Key.leavesOutWeak)
        }
        if defaults.object(forKey: Key.rows) != nil {
            preferences.rows = min(max(defaults.integer(forKey: Key.rows), rowRange.lowerBound), rowRange.upperBound)
        }
        if defaults.object(forKey: Key.duration) != nil {
            preferences.cycleDuration = min(max(defaults.double(forKey: Key.duration), durationRange.lowerBound),
                                            durationRange.upperBound)
        }
        if defaults.object(forKey: Key.displaysMain) != nil {
            preferences.displays = DisplaySelection(
                main: defaults.bool(forKey: Key.displaysMain),
                others: defaults.stringArray(forKey: Key.displaysOthers) ?? []
            )
        }

        // A UInt64 does not fit a property list number, so it is kept as text.
        if let text = defaults.string(forKey: Key.seed), let seed = UInt64(text) {
            preferences.subsetSeed = seed
        } else {
            preferences.subsetSeed = UInt64.random(in: .min ... .max)
            defaults.set(String(preferences.subsetSeed), forKey: Key.seed)
        }
        return preferences
    }

    func save(to defaults: UserDefaults = .standard) {
        defaults.set(source.rawValue, forKey: Key.source)
        defaults.set(folder?.path, forKey: Key.folder)
        defaults.set(collectionIdentifiers, forKey: Key.albums)
        defaults.set(downloads?.rawValue, forKey: Key.downloads)
        defaults.removeObject(forKey: Key.allowsDownloads)
        defaults.set(subsetRule.rawValue, forKey: Key.rule)
        defaults.set(subsetSize, forKey: Key.size)
        defaults.set(String(subsetSeed), forKey: Key.seed)
        defaults.set(subsetRenewal.rawValue, forKey: Key.renewal)
        defaults.set(leavesOutWeak, forKey: Key.leavesOutWeak)
        defaults.set(rows, forKey: Key.rows)
        defaults.set(cycleDuration, forKey: Key.duration)
        defaults.set(displays.main, forKey: Key.displaysMain)
        defaults.set(displays.others, forKey: Key.displaysOthers)
    }

    /// What the .saver needs of them.
    var shared: SharedSettings {
        SharedSettings(rows: rows, cycleDuration: cycleDuration, displays: displays)
    }

    /// `rows` for a slider, which moves in doubles.
    var rowsForSlider: Double {
        get { Double(rows) }
        set { rows = Int(newValue.rounded()) }
    }

    /// `cycleDuration` for a slider that moves freely: whole seconds, as the
    /// label beside it says, and the saver rewritten only when one changes.
    var durationForSlider: Double {
        get { cycleDuration }
        set { cycleDuration = newValue.rounded() }
    }

    /// Whether there is anything to index at all.
    var hasSource: Bool {
        source == .photos || folder != nil
    }

    /// The harness's options for these preferences, with a new seed for the
    /// session: no two sessions show the same sequence (SPEC § 5).
    func options() -> Options {
        var options = Options()
        switch source {
        case .photos:
            options.photosLibrary = true
            options.collectionIdentifiers = collectionIdentifiers
            options.allowsDownloads = downloads == .everything
            options.fetchesCloseUps = downloads == .closeUps
            options.subsetRule = subsetRule
            options.subsetSize = subsetSize
            options.subsetSeed = subsetSeed
            options.culls = leavesOutWeak
            // Not in Settings: a way back, should fetching the ring's tiles
            // prove too slow (Sergio, 2026-10-14).
            if let share = UserDefaults.standard.object(forKey: "ringShare") as? Double {
                options.ringShare = min(1, max(0, share))
            }
        case .folder:
            options.folder = folder
        }
        options.rows = rows
        options.cycleDuration = cycleDuration
        options.seed = UInt64.random(in: .min ... .max)
        options.seedIsPerLaunch = true
        return options
    }
}
