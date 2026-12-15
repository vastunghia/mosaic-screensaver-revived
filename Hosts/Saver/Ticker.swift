import Foundation
import MosaicEngine
import QuartzCore

/// Drives one engine from a thread of its own, off the main thread.
///
/// With a mosaic on more than one screen, each view's display link on the
/// main run loop, which belongs to legacyScreenSaver, left the screens other
/// than the main one ticking at about 30 Hz for cycles at a time (PLAN, "Più
/// schermi", 2026-12-15). Here each screen's display link runs on a run loop
/// of its own, and the engine is called from there alone; the few calls the
/// view still makes on the main thread (a resize, the statistics at the end)
/// take the same lock.
final class Ticker: NSObject, @unchecked Sendable {
    /// Let go of at the stop, whatever still holds the ticker.
    private var engine: MosaicEngine?
    private let lock = NSLock()
    private var time: TimeInterval = 0
    private var lastTimestamp: CFTimeInterval?
    private var link: CADisplayLink?
    private var thread: Thread?
    private var stopped = false

    init(engine: MosaicEngine) {
        self.engine = engine
    }

    /// `makeLink` makes the view's display link with this ticker as its
    /// target; it is called on the main thread, and the link then runs on
    /// the ticker's own.
    @MainActor
    func start(name: String, makeLink: (Ticker, Selector) -> CADisplayLink) {
        link = makeLink(self, #selector(tick(_:)))
        // Set before the thread starts, and from then on touched only there.
        let thread = Thread { [self] in
            link?.add(to: .current, forMode: .common)
            while !isStopped {
                // Woken at least once a second to look again: a run loop
                // need not return when its last source goes.
                RunLoop.current.run(mode: .default, before: Date(timeIntervalSinceNow: 1))
            }
            // Here, not from stop(): the link holds its target, and a wake-up
            // queued for this thread can come after the loop has ended.
            link?.invalidate()
            link = nil
        }
        thread.name = "mosaic.tick.\(name)"
        thread.qualityOfService = .userInteractive
        self.thread = thread
        thread.start()
    }

    /// Stops ticking; the thread wakes, invalidates the link and ends.
    func stop() {
        lock.lock()
        stopped = true
        engine = nil
        lock.unlock()
        guard let thread else { return }
        perform(#selector(wake), on: thread, with: nil, waitUntilDone: false)
    }

    /// For the view's calls on the main thread; nil once stopped.
    func withEngine<T>(_ body: (MosaicEngine) -> T) -> T? {
        lock.lock()
        defer { lock.unlock() }
        return engine.map(body)
    }

    private var isStopped: Bool {
        lock.lock()
        defer { lock.unlock() }
        return stopped
    }

    @objc private func wake() {}

    @objc private func tick(_ link: CADisplayLink) {
        let now = link.timestamp
        lock.lock()
        defer { lock.unlock() }
        guard !stopped, let engine else { return }
        let delta = lastTimestamp.map { now - $0 } ?? 0
        // The clock holds while the engine is not ready for the instant it
        // would move to, exactly as the app's does: a pause at a join, never
        // a frame drawn wrong.
        let next = time + min(delta, 0.25)
        guard engine.isReady(at: next) else {
            lastTimestamp = nil
            if engine.isReady(at: time) { engine.advance(to: time) }
            return
        }
        time = next
        lastTimestamp = now
        engine.advance(to: time)
    }
}
