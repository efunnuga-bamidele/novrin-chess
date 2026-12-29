import ChessCore
import Foundation

/// The one engine of the app and the thread it thinks on. One piece of work at a time: a new one ends the last.
@MainActor final class Thinker {
    final class Job {
        let stop = Stop()
        fileprivate(set) var isCancelled = false
        /// Ends it, and nothing comes of it.
        func cancel() { isCancelled = true; stop.now() }
        /// Ends it with what was found so far.
        func hurry() { stop.now() }
    }
    private final class Room: @unchecked Sendable { let lock = NSLock(); lazy var engine = Engine(megabytes: 32) }
    private let room = Room()
    private(set) var job: Job?
    var isBusy: Bool { job != nil }

    @discardableResult func start<T: Sendable>(_ quality: QualityOfService = .userInitiated, _ work: @escaping @Sendable (Engine, Stop) -> T, done: @escaping @MainActor (T) -> Void) -> Job {
        job?.cancel()
        let j = Job(), stop = j.stop, room = room
        job = j
        // Kept on the main thread, only carried through the other one
        nonisolated(unsafe) let carried = j
        let t = Thread {
            let found = room.lock.withLock { work(room.engine, stop) }
            Task { @MainActor [weak self] in
                guard !carried.isCancelled else { return }
                if self?.job === carried { self?.job = nil }
                done(found)
            }
        }
        t.stackSize = 16 << 20
        t.qualityOfService = quality
        t.name = "Engine"
        t.start()
        return j
    }
    func cancel() { job?.cancel(); job = nil }
}
