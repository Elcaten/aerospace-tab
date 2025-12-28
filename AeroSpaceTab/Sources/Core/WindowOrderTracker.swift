import Foundation

/// Tracks the most recently used order of windows.
/// Uses a simple list where most recent is at the front.
public final class WindowOrderTracker: @unchecked Sendable {

    public static let shared = WindowOrderTracker()

    private var orderedWindowIds: [Int] = []
    private let lock = NSLock()

    public init() {}

    // MARK: - Public API

    /// Records a window as most recently used (moves it to front of order)
    public func recordWindowFocused(_ windowId: Int) {
        lock.lock()
        defer { lock.unlock() }

        // Remove if already exists
        orderedWindowIds.removeAll { $0 == windowId }
        // Insert at front (most recent)
        orderedWindowIds.insert(windowId, at: 0)
    }

    /// Records multiple windows as focused, with the last one being most recent
    public func recordWindowsFocused(_ windowIds: [Int]) {
        for windowId in windowIds {
            recordWindowFocused(windowId)
        }
    }

    /// Returns the order rank for a window (lower = more recent, nil = never seen)
    public func orderRank(for windowId: Int) -> Int? {
        lock.lock()
        defer { lock.unlock() }

        return orderedWindowIds.firstIndex(of: windowId)
    }

    /// Sorts windows by most recently used order.
    /// Windows not in tracking list are placed at the end (sorted by windowId for stability).
    public func sortByLastUsed(_ windows: [WindowInfo]) -> [WindowInfo] {
        lock.lock()
        let currentOrder = orderedWindowIds
        lock.unlock()

        return windows.sorted { window1, window2 in
            let rank1 = currentOrder.firstIndex(of: window1.windowId)
            let rank2 = currentOrder.firstIndex(of: window2.windowId)

            switch (rank1, rank2) {
            case let (.some(r1), .some(r2)):
                // Both have ranks - lower rank (more recent) comes first
                return r1 < r2
            case (.some, .none):
                // window1 has rank, window2 doesn't - window1 comes first
                return true
            case (.none, .some):
                // window2 has rank, window1 doesn't - window2 comes first
                return false
            case (.none, .none):
                // Neither has rank - sort by windowId for stability
                return window1.windowId < window2.windowId
            }
        }
    }

    /// Clears all tracking data
    public func clear() {
        lock.lock()
        defer { lock.unlock() }

        orderedWindowIds.removeAll()
    }

    /// Removes windows that are no longer present
    public func pruneStaleWindows(activeWindowIds: Set<Int>) {
        lock.lock()
        defer { lock.unlock() }

        orderedWindowIds.removeAll { !activeWindowIds.contains($0) }
    }

    /// Returns the current count of tracked windows
    public var trackedCount: Int {
        lock.lock()
        defer { lock.unlock() }

        return orderedWindowIds.count
    }

    /// Returns a copy of the current order (for testing)
    public var currentOrder: [Int] {
        lock.lock()
        defer { lock.unlock() }

        return orderedWindowIds
    }
}
