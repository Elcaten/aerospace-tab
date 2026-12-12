import XCTest
@testable import AeroSpaceTabCore

final class WindowOrderTrackerTests: XCTestCase {

    var sut: WindowOrderTracker!

    override func setUp() {
        super.setUp()
        sut = WindowOrderTracker()
    }

    override func tearDown() {
        sut.clear()
        sut = nil
        super.tearDown()
    }

    // MARK: - Initial State Tests

    func test_initialState_hasNoTrackedWindows() {
        XCTAssertEqual(sut.trackedCount, 0)
    }

    func test_initialState_currentOrderIsEmpty() {
        XCTAssertTrue(sut.currentOrder.isEmpty)
    }

    // MARK: - recordWindowFocused Tests

    func test_recordWindowFocused_singleWindow_addsToOrder() {
        sut.recordWindowFocused(100)

        XCTAssertEqual(sut.trackedCount, 1)
        XCTAssertEqual(sut.currentOrder, [100])
    }

    func test_recordWindowFocused_multipleWindows_mostRecentFirst() {
        sut.recordWindowFocused(100)
        sut.recordWindowFocused(200)
        sut.recordWindowFocused(300)

        XCTAssertEqual(sut.currentOrder, [300, 200, 100])
    }

    func test_recordWindowFocused_sameWindowTwice_movesToFront() {
        sut.recordWindowFocused(100)
        sut.recordWindowFocused(200)
        sut.recordWindowFocused(300)
        sut.recordWindowFocused(100) // Focus 100 again

        XCTAssertEqual(sut.currentOrder, [100, 300, 200])
    }

    func test_recordWindowFocused_sameWindowMultipleTimes_noDuplicates() {
        sut.recordWindowFocused(100)
        sut.recordWindowFocused(100)
        sut.recordWindowFocused(100)

        XCTAssertEqual(sut.trackedCount, 1)
        XCTAssertEqual(sut.currentOrder, [100])
    }

    func test_recordWindowFocused_reorderingSequence() {
        // Simulate a typical usage pattern
        sut.recordWindowFocused(1)
        sut.recordWindowFocused(2)
        sut.recordWindowFocused(3)
        XCTAssertEqual(sut.currentOrder, [3, 2, 1])

        sut.recordWindowFocused(1) // Switch back to 1
        XCTAssertEqual(sut.currentOrder, [1, 3, 2])

        sut.recordWindowFocused(2) // Switch to 2
        XCTAssertEqual(sut.currentOrder, [2, 1, 3])

        sut.recordWindowFocused(3) // Switch to 3
        XCTAssertEqual(sut.currentOrder, [3, 2, 1])
    }

    // MARK: - recordWindowsFocused Tests

    func test_recordWindowsFocused_emptyArray_noChange() {
        sut.recordWindowsFocused([])

        XCTAssertEqual(sut.trackedCount, 0)
    }

    func test_recordWindowsFocused_multipleWindows_lastIsMostRecent() {
        sut.recordWindowsFocused([100, 200, 300])

        // Last one (300) should be most recent
        XCTAssertEqual(sut.currentOrder, [300, 200, 100])
    }

    func test_recordWindowsFocused_withDuplicates_noDuplicatesInResult() {
        sut.recordWindowsFocused([100, 200, 100, 300, 200])

        XCTAssertEqual(sut.trackedCount, 3)
        // Final order: 200 (last), 300, 100
        XCTAssertEqual(sut.currentOrder, [200, 300, 100])
    }

    // MARK: - orderRank Tests

    func test_orderRank_unknownWindow_returnsNil() {
        XCTAssertNil(sut.orderRank(for: 999))
    }

    func test_orderRank_singleWindow_returnsZero() {
        sut.recordWindowFocused(100)

        XCTAssertEqual(sut.orderRank(for: 100), 0)
    }

    func test_orderRank_multipleWindows_correctRanks() {
        sut.recordWindowFocused(100)
        sut.recordWindowFocused(200)
        sut.recordWindowFocused(300)

        // Order: [300, 200, 100]
        XCTAssertEqual(sut.orderRank(for: 300), 0) // Most recent
        XCTAssertEqual(sut.orderRank(for: 200), 1)
        XCTAssertEqual(sut.orderRank(for: 100), 2) // Least recent
    }

    func test_orderRank_afterReordering_updatedRanks() {
        sut.recordWindowFocused(100)
        sut.recordWindowFocused(200)
        sut.recordWindowFocused(300)

        // Order: [300, 200, 100]
        XCTAssertEqual(sut.orderRank(for: 100), 2)

        sut.recordWindowFocused(100) // Focus 100 again

        // Order: [100, 300, 200]
        XCTAssertEqual(sut.orderRank(for: 100), 0)
        XCTAssertEqual(sut.orderRank(for: 300), 1)
        XCTAssertEqual(sut.orderRank(for: 200), 2)
    }

    // MARK: - sortByLastUsed Tests

    func test_sortByLastUsed_emptyWindows_returnsEmpty() {
        sut.recordWindowFocused(100)

        let result = sut.sortByLastUsed([])

        XCTAssertTrue(result.isEmpty)
    }

    func test_sortByLastUsed_noTrackedWindows_sortsByWindowId() {
        let windows = [
            WindowInfo(windowId: 300, appName: "App C", windowTitle: nil),
            WindowInfo(windowId: 100, appName: "App A", windowTitle: nil),
            WindowInfo(windowId: 200, appName: "App B", windowTitle: nil)
        ]

        let result = sut.sortByLastUsed(windows)

        // No tracking data, so sorted by windowId
        XCTAssertEqual(result.map { $0.windowId }, [100, 200, 300])
    }

    func test_sortByLastUsed_allWindowsTracked_sortsByRecency() {
        sut.recordWindowFocused(100)
        sut.recordWindowFocused(200)
        sut.recordWindowFocused(300)
        // Order: [300, 200, 100]

        let windows = [
            WindowInfo(windowId: 100, appName: "App A", windowTitle: nil),
            WindowInfo(windowId: 200, appName: "App B", windowTitle: nil),
            WindowInfo(windowId: 300, appName: "App C", windowTitle: nil)
        ]

        let result = sut.sortByLastUsed(windows)

        XCTAssertEqual(result.map { $0.windowId }, [300, 200, 100])
    }

    func test_sortByLastUsed_someWindowsTracked_trackedFirst() {
        sut.recordWindowFocused(200)
        sut.recordWindowFocused(400)
        // Order: [400, 200]

        let windows = [
            WindowInfo(windowId: 100, appName: "App A", windowTitle: nil),
            WindowInfo(windowId: 200, appName: "App B", windowTitle: nil),
            WindowInfo(windowId: 300, appName: "App C", windowTitle: nil),
            WindowInfo(windowId: 400, appName: "App D", windowTitle: nil)
        ]

        let result = sut.sortByLastUsed(windows)

        // Tracked windows first (by recency), then untracked (by windowId)
        XCTAssertEqual(result.map { $0.windowId }, [400, 200, 100, 300])
    }

    func test_sortByLastUsed_preservesOriginalWindowInfo() {
        sut.recordWindowFocused(100)

        let window = WindowInfo(windowId: 100, appName: "Safari", windowTitle: "Apple Homepage")
        let result = sut.sortByLastUsed([window])

        XCTAssertEqual(result.count, 1)
        XCTAssertEqual(result[0].windowId, 100)
        XCTAssertEqual(result[0].appName, "Safari")
        XCTAssertEqual(result[0].windowTitle, "Apple Homepage")
    }

    func test_sortByLastUsed_stableSortForEqualRanks() {
        // Windows with no tracking data should be sorted by windowId for stability
        let windows = [
            WindowInfo(windowId: 500, appName: "App", windowTitle: nil),
            WindowInfo(windowId: 100, appName: "App", windowTitle: nil),
            WindowInfo(windowId: 300, appName: "App", windowTitle: nil)
        ]

        let result1 = sut.sortByLastUsed(windows)
        let result2 = sut.sortByLastUsed(windows)

        // Results should be identical (stable sort)
        XCTAssertEqual(result1.map { $0.windowId }, result2.map { $0.windowId })
        XCTAssertEqual(result1.map { $0.windowId }, [100, 300, 500])
    }

    // MARK: - clear Tests

    func test_clear_removesAllTrackedWindows() {
        sut.recordWindowFocused(100)
        sut.recordWindowFocused(200)
        sut.recordWindowFocused(300)

        sut.clear()

        XCTAssertEqual(sut.trackedCount, 0)
        XCTAssertTrue(sut.currentOrder.isEmpty)
    }

    func test_clear_afterClear_canAddNewWindows() {
        sut.recordWindowFocused(100)
        sut.clear()
        sut.recordWindowFocused(200)

        XCTAssertEqual(sut.trackedCount, 1)
        XCTAssertEqual(sut.currentOrder, [200])
    }

    // MARK: - pruneStaleWindows Tests

    func test_pruneStaleWindows_removesInactiveWindows() {
        sut.recordWindowFocused(100)
        sut.recordWindowFocused(200)
        sut.recordWindowFocused(300)

        // Only 100 and 300 are still active
        sut.pruneStaleWindows(activeWindowIds: Set([100, 300]))

        XCTAssertEqual(sut.trackedCount, 2)
        XCTAssertEqual(sut.currentOrder, [300, 100])
        XCTAssertNil(sut.orderRank(for: 200))
    }

    func test_pruneStaleWindows_emptyActiveSet_clearsAll() {
        sut.recordWindowFocused(100)
        sut.recordWindowFocused(200)

        sut.pruneStaleWindows(activeWindowIds: Set())

        XCTAssertEqual(sut.trackedCount, 0)
    }

    func test_pruneStaleWindows_allWindowsActive_noChange() {
        sut.recordWindowFocused(100)
        sut.recordWindowFocused(200)
        sut.recordWindowFocused(300)

        sut.pruneStaleWindows(activeWindowIds: Set([100, 200, 300]))

        XCTAssertEqual(sut.trackedCount, 3)
        XCTAssertEqual(sut.currentOrder, [300, 200, 100])
    }

    func test_pruneStaleWindows_preservesOrder() {
        sut.recordWindowFocused(100)
        sut.recordWindowFocused(200)
        sut.recordWindowFocused(300)
        sut.recordWindowFocused(400)
        sut.recordWindowFocused(500)
        // Order: [500, 400, 300, 200, 100]

        // Remove 400 and 200
        sut.pruneStaleWindows(activeWindowIds: Set([100, 300, 500]))

        // Order should be: [500, 300, 100] (preserving relative order)
        XCTAssertEqual(sut.currentOrder, [500, 300, 100])
    }

    // MARK: - Thread Safety Tests

    func test_concurrentAccess_doesNotCrash() {
        let expectation = expectation(description: "Concurrent access completes")
        expectation.expectedFulfillmentCount = 100

        let queue = DispatchQueue(label: "test.concurrent", attributes: .concurrent)
        let tracker: WindowOrderTracker = sut

        for i in 0..<100 {
            queue.async {
                tracker.recordWindowFocused(i)
                _ = tracker.orderRank(for: i)
                _ = tracker.trackedCount
                _ = tracker.currentOrder
                expectation.fulfill()
            }
        }

        wait(for: [expectation], timeout: 5.0)
    }

    func test_concurrentReadWrite_doesNotCrash() {
        let expectation = expectation(description: "Concurrent read/write completes")
        expectation.expectedFulfillmentCount = 200

        let queue = DispatchQueue(label: "test.concurrent", attributes: .concurrent)
        let tracker: WindowOrderTracker = sut

        // Writers
        for i in 0..<100 {
            queue.async {
                tracker.recordWindowFocused(i)
                expectation.fulfill()
            }
        }

        // Readers
        for _ in 0..<100 {
            queue.async {
                let windows = [
                    WindowInfo(windowId: 1, appName: "App", windowTitle: nil),
                    WindowInfo(windowId: 2, appName: "App", windowTitle: nil)
                ]
                _ = tracker.sortByLastUsed(windows)
                expectation.fulfill()
            }
        }

        wait(for: [expectation], timeout: 5.0)
    }

    // MARK: - Shared Instance Tests

    func test_shared_returnsSameInstance() {
        let instance1 = WindowOrderTracker.shared
        let instance2 = WindowOrderTracker.shared

        XCTAssertTrue(instance1 === instance2)
    }

    // MARK: - Integration Tests

    func test_typicalUsagePattern_altTabBehavior() {
        // Simulate typical alt-tab usage:
        // User has windows A, B, C open
        // User switches A -> B -> C -> B -> A

        sut.recordWindowFocused(1) // Open A
        sut.recordWindowFocused(2) // Switch to B
        sut.recordWindowFocused(3) // Switch to C
        sut.recordWindowFocused(2) // Switch back to B
        sut.recordWindowFocused(1) // Switch back to A

        // Order should be: [A, B, C] = [1, 2, 3]
        XCTAssertEqual(sut.currentOrder, [1, 2, 3])

        let windows = [
            WindowInfo(windowId: 1, appName: "App A", windowTitle: nil),
            WindowInfo(windowId: 2, appName: "App B", windowTitle: nil),
            WindowInfo(windowId: 3, appName: "App C", windowTitle: nil)
        ]

        let sorted = sut.sortByLastUsed(windows)

        // First item should be most recently used (window 1)
        XCTAssertEqual(sorted[0].windowId, 1)
        // Second should be previous (window 2)
        XCTAssertEqual(sorted[1].windowId, 2)
        // Third should be oldest (window 3)
        XCTAssertEqual(sorted[2].windowId, 3)
    }

    func test_newWindowAppears_sortedAfterTracked() {
        // Existing windows being tracked
        sut.recordWindowFocused(100)
        sut.recordWindowFocused(200)

        // New window appears that we haven't seen before
        let windows = [
            WindowInfo(windowId: 100, appName: "App A", windowTitle: nil),
            WindowInfo(windowId: 200, appName: "App B", windowTitle: nil),
            WindowInfo(windowId: 300, appName: "App C", windowTitle: nil) // New!
        ]

        let sorted = sut.sortByLastUsed(windows)

        // Tracked windows first, new window last
        XCTAssertEqual(sorted[0].windowId, 200) // Most recent tracked
        XCTAssertEqual(sorted[1].windowId, 100) // Second tracked
        XCTAssertEqual(sorted[2].windowId, 300) // Untracked (new)
    }

    func test_windowClosed_prunedFromTracking() {
        sut.recordWindowFocused(100)
        sut.recordWindowFocused(200)
        sut.recordWindowFocused(300)

        // Window 200 was closed
        let remainingWindows = [
            WindowInfo(windowId: 100, appName: "App A", windowTitle: nil),
            WindowInfo(windowId: 300, appName: "App C", windowTitle: nil)
        ]

        sut.pruneStaleWindows(activeWindowIds: Set([100, 300]))
        let sorted = sut.sortByLastUsed(remainingWindows)

        // Should only have 2 windows, 300 most recent
        XCTAssertEqual(sorted.count, 2)
        XCTAssertEqual(sorted[0].windowId, 300)
        XCTAssertEqual(sorted[1].windowId, 100)
    }
}
