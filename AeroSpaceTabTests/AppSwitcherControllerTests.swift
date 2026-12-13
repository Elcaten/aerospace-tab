import XCTest

@testable import AeroSpaceTabCore
@testable import AeroSpaceTabFeatures

// Test-specific Settings for isolated testing
final class TestSettings {
    static func reset(defaults: UserDefaults) {
        defaults.removeObject(forKey: "sortOrder")
        defaults.removeObject(forKey: "renderStyle")
        defaults.removeObject(forKey: "isEnabled")
    }
}

/// Mock AeroSpace client for testing
final class MockAeroSpaceClient: AeroSpaceClientProtocol, @unchecked Sendable {
    var listWindowsResult: Result<[WindowInfo], Error> = .success([])
    var listWindowsInWorkspaceResult: Result<[WindowInfo], Error> = .success([])
    var getFocusedWorkspaceResult: Result<String, Error> = .success("1")
    var focusWindowResult: Result<Void, Error> = .success(())
    var listAllWorkspacesResult: Result<[String], Error> = .success(["1", "2", "3"])

    var listWindowsCallCount = 0
    var listWindowsInWorkspaceCallCount = 0
    var getFocusedWorkspaceCallCount = 0
    var focusWindowCallCount = 0
    var listAllWorkspacesCallCount = 0
    var lastFocusedWindowId: Int?
    var lastRequestedWorkspace: String?
    var beforeListWindows: (@Sendable () async -> Void)?

    func listWindows() async throws -> [WindowInfo] {
        listWindowsCallCount += 1
        await beforeListWindows?()
        return try listWindowsResult.get()
    }

    func listWindowsInWorkspace(_ workspace: String) async throws -> [WindowInfo] {
        listWindowsInWorkspaceCallCount += 1
        lastRequestedWorkspace = workspace
        return try listWindowsInWorkspaceResult.get()
    }

    func getFocusedWorkspace() async throws -> String {
        getFocusedWorkspaceCallCount += 1
        return try getFocusedWorkspaceResult.get()
    }

    func focusWindow(windowId: Int) async throws {
        focusWindowCallCount += 1
        lastFocusedWindowId = windowId
        try focusWindowResult.get()
    }

    func listAllWorkspaces() async throws -> [String] {
        listAllWorkspacesCallCount += 1
        return try listAllWorkspacesResult.get()
    }
}

@MainActor
private final class PanelDelay {
    let started = XCTestExpectation(description: "Panel delay started")
    private(set) var deadline: ContinuousClock.Instant?
    private let events: AsyncStream<Void>
    private let continuation: AsyncStream<Void>.Continuation

    init() {
        (events, continuation) = AsyncStream.makeStream()
    }

    func wait(until deadline: ContinuousClock.Instant) async throws {
        self.deadline = deadline
        started.fulfill()
        var iterator = events.makeAsyncIterator()
        _ = await iterator.next()
        try Task.checkCancellation()
    }

    func allowPanel() {
        continuation.finish()
    }
}

final class AppSwitcherControllerTests: XCTestCase {

    // MARK: - Helper

    @MainActor
    private func makeSUT(
        client: MockAeroSpaceClient = MockAeroSpaceClient(),
        windowOrderTracker: WindowOrderTracker = WindowOrderTracker()
    ) -> (AppSwitcherController, MockAeroSpaceClient, WindowOrderTracker) {
        let controller = AppSwitcherController(
            aerospaceClient: client, windowOrderTracker: windowOrderTracker)
        return (controller, client, windowOrderTracker)
    }

    // MARK: - Initial State Tests

    @MainActor
    func test_initialState_isIdle() {
        let (sut, _, _) = makeSUT()
        XCTAssertEqual(sut.currentState, .idle)
        sut.cancel()
    }

    // MARK: - Activate Tests

    @MainActor
    func test_activate_queriesFocusedWorkspace() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil)
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _, _) = makeSUT(client: mockClient)

        await sut.activate(scope: .currentWorkspace)

        XCTAssertEqual(mockClient.getFocusedWorkspaceCallCount, 1)
        sut.cancel()
    }

    @MainActor
    func test_activate_queriesWindowsInFocusedWorkspace() async {
        let mockClient = MockAeroSpaceClient()
        mockClient.getFocusedWorkspaceResult = .success("3")
        let window = WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil)
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _, _) = makeSUT(client: mockClient)

        await sut.activate(scope: .currentWorkspace)

        XCTAssertEqual(mockClient.listWindowsInWorkspaceCallCount, 1)
        XCTAssertEqual(mockClient.lastRequestedWorkspace, "3")
        sut.cancel()
    }

    @MainActor
    func test_activate_inAllWorkspacesQueriesWindowsOnce() async {
        let mockClient = MockAeroSpaceClient()
        mockClient.listWindowsResult = .success([
            WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil, workspace: "1"),
            WindowInfo(windowId: 2, appName: "Terminal", windowTitle: nil, workspace: "Work"),
        ])
        let (sut, _, _) = makeSUT(client: mockClient)
        defer { sut.cancel() }

        await sut.activate(scope: .allWorkspaces)

        XCTAssertEqual(sut.currentState, .active)
        XCTAssertEqual(mockClient.listWindowsCallCount, 1)
        XCTAssertEqual(mockClient.listAllWorkspacesCallCount, 0)
        XCTAssertEqual(mockClient.listWindowsInWorkspaceCallCount, 0)
        XCTAssertEqual(mockClient.getFocusedWorkspaceCallCount, 0)
    }

    @MainActor
    func test_activate_changesStateToActive() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil)
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _, _) = makeSUT(client: mockClient)

        await sut.activate(scope: .currentWorkspace)

        XCTAssertEqual(sut.currentState, .active)
        sut.cancel()
    }

    @MainActor
    func test_activate_withNoWindows_staysIdle() async {
        let mockClient = MockAeroSpaceClient()
        mockClient.listWindowsInWorkspaceResult = .success([])
        let (sut, _, _) = makeSUT(client: mockClient)

        await sut.activate(scope: .currentWorkspace)

        XCTAssertEqual(sut.currentState, .idle)
    }

    @MainActor
    func test_activate_whenAlreadyActive_keepsTheOpeningScope() async {
        let mockClient = MockAeroSpaceClient()
        mockClient.listWindowsInWorkspaceResult = .success([
            WindowInfo(windowId: 1, appName: "Safari", windowTitle: "Tab 1"),
            WindowInfo(windowId: 2, appName: "Safari", windowTitle: "Tab 2"),
        ])
        let (sut, _, _) = makeSUT(client: mockClient)

        await sut.activate(scope: .currentWorkspace)
        await sut.activate(scope: .allWorkspaces)

        XCTAssertEqual(sut.currentState, .active)
        XCTAssertEqual(mockClient.getFocusedWorkspaceCallCount, 1)
        XCTAssertEqual(mockClient.listWindowsCallCount, 0)
        sut.cancel()
    }

    @MainActor
    func test_activate_withError_staysIdle() async {
        let mockClient = MockAeroSpaceClient()
        mockClient.getFocusedWorkspaceResult = .failure(AeroSpaceClientError.socketUnavailable)
        let (sut, _, _) = makeSUT(client: mockClient)

        await sut.activate(scope: .currentWorkspace)

        XCTAssertEqual(sut.currentState, .idle)
    }

    // MARK: - SelectNext Tests

    @MainActor
    func test_selectNext_whenIdle_doesNothing() {
        let (sut, _, _) = makeSUT()

        sut.selectNext()

        XCTAssertEqual(sut.currentState, .idle)
    }

    @MainActor
    func test_selectNext_whenActive_doesNotChangeState() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil)
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _, _) = makeSUT(client: mockClient)
        await sut.activate(scope: .currentWorkspace)

        sut.selectNext()

        XCTAssertEqual(sut.currentState, .active)
        sut.cancel()
    }

    // MARK: - SelectPrevious Tests

    @MainActor
    func test_selectPrevious_whenIdle_doesNothing() {
        let (sut, _, _) = makeSUT()

        sut.selectPrevious()

        XCTAssertEqual(sut.currentState, .idle)
    }

    @MainActor
    func test_selectPrevious_whenActive_doesNotChangeState() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil)
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _, _) = makeSUT(client: mockClient)
        await sut.activate(scope: .currentWorkspace)

        sut.selectPrevious()

        XCTAssertEqual(sut.currentState, .active)
        sut.cancel()
    }

    // MARK: - Commit Tests

    @MainActor
    func test_commit_whenIdle_doesNothing() async {
        let mockClient = MockAeroSpaceClient()
        let (sut, _, _) = makeSUT(client: mockClient)

        await sut.commit()

        XCTAssertEqual(mockClient.focusWindowCallCount, 0)
        XCTAssertEqual(sut.currentState, .idle)
    }

    @MainActor
    func test_commit_whenActive_focusesSelectedWindow() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 42, appName: "Safari", windowTitle: nil)
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _, _) = makeSUT(client: mockClient)
        await sut.activate(scope: .currentWorkspace)

        await sut.commit()

        XCTAssertEqual(mockClient.focusWindowCallCount, 1)
        XCTAssertEqual(mockClient.lastFocusedWindowId, 42)
    }

    @MainActor
    func test_commit_changesStateToIdle() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil)
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _, _) = makeSUT(client: mockClient)
        await sut.activate(scope: .currentWorkspace)
        XCTAssertEqual(sut.currentState, .active)

        await sut.commit()

        XCTAssertEqual(sut.currentState, .idle)
    }

    @MainActor
    func test_commit_withFocusError_stillChangesStateToIdle() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil)
        mockClient.listWindowsInWorkspaceResult = .success([window])
        mockClient.focusWindowResult = .failure(AeroSpaceClientError.commandFailed("focus failed"))
        let (sut, _, _) = makeSUT(client: mockClient)
        await sut.activate(scope: .currentWorkspace)

        await sut.commit()

        XCTAssertEqual(sut.currentState, .idle)
    }

    // MARK: - Cancel Tests

    @MainActor
    func test_cancel_whenIdle_doesNothing() {
        let (sut, _, _) = makeSUT()

        sut.cancel()

        XCTAssertEqual(sut.currentState, .idle)
    }

    @MainActor
    func test_cancel_whenActive_changesStateToIdle() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil)
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _, _) = makeSUT(client: mockClient)
        await sut.activate(scope: .currentWorkspace)
        XCTAssertEqual(sut.currentState, .active)

        sut.cancel()

        XCTAssertEqual(sut.currentState, .idle)
    }

    @MainActor
    func test_cancel_doesNotFocusWindow() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil)
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _, _) = makeSUT(client: mockClient)
        await sut.activate(scope: .currentWorkspace)

        sut.cancel()

        XCTAssertEqual(mockClient.focusWindowCallCount, 0)
    }

    // MARK: - State Enum Tests

    func test_state_isEquatable() {
        XCTAssertEqual(AppSwitcherController.State.idle, AppSwitcherController.State.idle)
        XCTAssertEqual(AppSwitcherController.State.active, AppSwitcherController.State.active)
        XCTAssertNotEqual(AppSwitcherController.State.idle, AppSwitcherController.State.active)
    }

    // MARK: - Window-based Switching Tests

    @MainActor
    func test_activate_withMultipleWindowsFromSameApp_showsAllWindows() async {
        let mockClient = MockAeroSpaceClient()
        let chromeWindow1 = WindowInfo(windowId: 1, appName: "Google Chrome", windowTitle: "Tab 1")
        let chromeWindow2 = WindowInfo(windowId: 2, appName: "Google Chrome", windowTitle: "Tab 2")
        let chromeWindow3 = WindowInfo(windowId: 3, appName: "Google Chrome", windowTitle: "Tab 3")
        mockClient.listWindowsInWorkspaceResult = .success([
            chromeWindow1, chromeWindow2, chromeWindow3,
        ])
        let (sut, _, _) = makeSUT(client: mockClient)

        await sut.activate(scope: .currentWorkspace)

        // Should be active with all 3 windows available for switching
        XCTAssertEqual(sut.currentState, .active)
        sut.cancel()
    }

    @MainActor
    func test_commit_focusesSpecificWindow_notJustApp() async {
        let mockClient = MockAeroSpaceClient()
        let window1 = WindowInfo(windowId: 100, appName: "Safari", windowTitle: "Window 1")
        let window2 = WindowInfo(windowId: 200, appName: "Safari", windowTitle: "Window 2")
        mockClient.listWindowsInWorkspaceResult = .success([window1, window2])
        let (sut, _, _) = makeSUT(client: mockClient)

        await sut.activate(scope: .currentWorkspace)
        // After activate with 2 windows, selection moves to second window
        await sut.commit()

        // Should focus the second window (id: 200), not just the app
        XCTAssertEqual(mockClient.lastFocusedWindowId, 200)
    }

    // MARK: - Full Workflow Tests

    @MainActor
    func test_fullWorkflow_activateSelectCommit() async {
        let mockClient = MockAeroSpaceClient()
        let window1 = WindowInfo(windowId: 1, appName: "Safari", windowTitle: "Tab 1")
        let window2 = WindowInfo(windowId: 2, appName: "Terminal", windowTitle: "bash")
        mockClient.listWindowsInWorkspaceResult = .success([window1, window2])
        let (sut, _, _) = makeSUT(client: mockClient)

        await sut.activate(scope: .currentWorkspace)
        XCTAssertEqual(sut.currentState, .active)

        sut.selectNext()
        XCTAssertEqual(sut.currentState, .active)

        await sut.commit()

        XCTAssertEqual(sut.currentState, .idle)
        XCTAssertEqual(mockClient.focusWindowCallCount, 1)
    }

    @MainActor
    func test_fullWorkflow_activateCancel() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil)
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _, _) = makeSUT(client: mockClient)

        await sut.activate(scope: .currentWorkspace)
        XCTAssertEqual(sut.currentState, .active)

        sut.cancel()

        XCTAssertEqual(sut.currentState, .idle)
        XCTAssertEqual(mockClient.focusWindowCallCount, 0)
    }

    @MainActor
    func test_multipleActivateCycles() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil)
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _, _) = makeSUT(client: mockClient)

        // First cycle
        await sut.activate(scope: .currentWorkspace)
        await sut.commit()
        XCTAssertEqual(sut.currentState, .idle)

        // Second cycle
        await sut.activate(scope: .currentWorkspace)
        sut.cancel()
        XCTAssertEqual(sut.currentState, .idle)

        // Third cycle
        await sut.activate(scope: .currentWorkspace)
        await sut.commit()
        XCTAssertEqual(sut.currentState, .idle)

        XCTAssertEqual(mockClient.getFocusedWorkspaceCallCount, 3)
        XCTAssertEqual(mockClient.focusWindowCallCount, 2)  // Only commit calls focus
    }

    @MainActor
    func test_cycleThroughMultipleWindowsOfSameApp() async {
        let mockClient = MockAeroSpaceClient()
        let window1 = WindowInfo(windowId: 10, appName: "Chrome", windowTitle: "Gmail")
        let window2 = WindowInfo(windowId: 20, appName: "Chrome", windowTitle: "GitHub")
        let window3 = WindowInfo(windowId: 30, appName: "Chrome", windowTitle: "Docs")
        mockClient.listWindowsInWorkspaceResult = .success([window1, window2, window3])
        let (sut, _, _) = makeSUT(client: mockClient)

        await sut.activate(scope: .currentWorkspace)
        // After activate, selection is on window2 (index 1)

        sut.selectNext()
        // Now on window3 (index 2)

        sut.selectNext()
        // Now wraps to window1 (index 0)

        await sut.commit()

        // Should have focused window1 (id: 10) after cycling through all
        XCTAssertEqual(mockClient.lastFocusedWindowId, 10)
    }

    // MARK: - Sorting Tests

    @MainActor
    func test_commit_recordsWindowInTracker() async {
        let mockClient = MockAeroSpaceClient()
        let tracker = WindowOrderTracker()
        let window = WindowInfo(windowId: 42, appName: "Safari", windowTitle: nil)
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _, _) = makeSUT(client: mockClient, windowOrderTracker: tracker)

        await sut.activate(scope: .currentWorkspace)
        await sut.commit()

        // Window should be recorded in tracker
        XCTAssertEqual(tracker.orderRank(for: 42), 0)
    }

    @MainActor
    func test_commit_multipleWindows_recordsMostRecentlyFocused() async {
        let mockClient = MockAeroSpaceClient()
        let tracker = WindowOrderTracker()
        let window1 = WindowInfo(windowId: 100, appName: "Safari", windowTitle: nil)
        let window2 = WindowInfo(windowId: 200, appName: "Chrome", windowTitle: nil)
        mockClient.listWindowsInWorkspaceResult = .success([window1, window2])
        let (sut, _, _) = makeSUT(client: mockClient, windowOrderTracker: tracker)

        // First commit - window2 is selected (activate selects second)
        await sut.activate(scope: .currentWorkspace)
        await sut.commit()
        XCTAssertEqual(tracker.orderRank(for: 200), 0)

        // Second commit - window1 is now selected
        mockClient.listWindowsInWorkspaceResult = .success([window1, window2])
        await sut.activate(scope: .currentWorkspace)
        await sut.commit()

        // Window1 should now be most recent
        XCTAssertEqual(tracker.orderRank(for: 100), 0)
        XCTAssertEqual(tracker.orderRank(for: 200), 1)
    }

    @MainActor
    func test_activate_sortsByLastUsed_whenSettingEnabled() async {
        let mockClient = MockAeroSpaceClient()
        let tracker = WindowOrderTracker()

        // Pre-populate tracker with order: 300, 100, 200
        tracker.recordWindowFocused(200)
        tracker.recordWindowFocused(100)
        tracker.recordWindowFocused(300)

        // Set sort order to lastUsed
        Settings.shared.sortOrder = .lastUsed

        let window1 = WindowInfo(windowId: 100, appName: "App A", windowTitle: nil)
        let window2 = WindowInfo(windowId: 200, appName: "App B", windowTitle: nil)
        let window3 = WindowInfo(windowId: 300, appName: "App C", windowTitle: nil)
        mockClient.listWindowsInWorkspaceResult = .success([window1, window2, window3])

        let (sut, _, _) = makeSUT(client: mockClient, windowOrderTracker: tracker)

        await sut.activate(scope: .currentWorkspace)
        // With lastUsed sorting: order should be [300, 100, 200]
        // After activate selects second item, that would be window 100
        await sut.commit()

        XCTAssertEqual(mockClient.lastFocusedWindowId, 100)
        sut.cancel()

        // Reset settings
        Settings.shared.sortOrder = .lastUsed
    }

    @MainActor
    func test_activate_sortsAlphabetically_whenSettingEnabled() async {
        let mockClient = MockAeroSpaceClient()
        let tracker = WindowOrderTracker()

        // Set sort order to alphabetical
        Settings.shared.sortOrder = .alphabetical

        // Windows in non-alphabetical order
        let windowZ = WindowInfo(windowId: 100, appName: "Zed", windowTitle: nil)
        let windowA = WindowInfo(windowId: 200, appName: "Alfred", windowTitle: nil)
        let windowM = WindowInfo(windowId: 300, appName: "Mail", windowTitle: nil)
        mockClient.listWindowsInWorkspaceResult = .success([windowZ, windowA, windowM])

        let (sut, _, _) = makeSUT(client: mockClient, windowOrderTracker: tracker)

        await sut.activate(scope: .currentWorkspace)
        // With alphabetical sorting: order should be [Alfred, Mail, Zed]
        // After activate selects second item, that would be Mail (300)
        await sut.commit()

        XCTAssertEqual(mockClient.lastFocusedWindowId, 300)  // Mail
        sut.cancel()

        // Reset settings
        Settings.shared.sortOrder = .lastUsed
    }

    @MainActor
    func test_alphabeticalSort_sameAppName_sortsByWindowTitle() async {
        let mockClient = MockAeroSpaceClient()
        let tracker = WindowOrderTracker()

        Settings.shared.sortOrder = .alphabetical

        // Same app, different titles
        let window1 = WindowInfo(windowId: 100, appName: "Chrome", windowTitle: "Zzz Tab")
        let window2 = WindowInfo(windowId: 200, appName: "Chrome", windowTitle: "Aaa Tab")
        let window3 = WindowInfo(windowId: 300, appName: "Chrome", windowTitle: "Mmm Tab")
        mockClient.listWindowsInWorkspaceResult = .success([window1, window2, window3])

        let (sut, _, _) = makeSUT(client: mockClient, windowOrderTracker: tracker)

        await sut.activate(scope: .currentWorkspace)
        // Alphabetical by title: [Aaa(200), Mmm(300), Zzz(100)]
        // After activate selects second, that would be Mmm (300)
        await sut.commit()

        XCTAssertEqual(mockClient.lastFocusedWindowId, 300)  // Mmm Tab
        sut.cancel()

        // Reset settings
        Settings.shared.sortOrder = .lastUsed
    }

    @MainActor
    func test_activate_allWorkspacesPrunesStaleWindows() async {
        let mockClient = MockAeroSpaceClient()
        let tracker = WindowOrderTracker()

        // Pre-populate with windows including one that no longer exists
        tracker.recordWindowFocused(100)
        tracker.recordWindowFocused(999)  // This one won't be in the window list
        tracker.recordWindowFocused(200)

        let window1 = WindowInfo(windowId: 100, appName: "App A", windowTitle: nil)
        let window2 = WindowInfo(windowId: 200, appName: "App B", windowTitle: nil)
        mockClient.listWindowsResult = .success([window1, window2])

        let (sut, _, _) = makeSUT(client: mockClient, windowOrderTracker: tracker)

        await sut.activate(scope: .allWorkspaces)
        sut.cancel()

        // Window 999 should have been pruned
        XCTAssertNil(tracker.orderRank(for: 999))
        // Active windows should still be tracked
        XCTAssertNotNil(tracker.orderRank(for: 100))
        XCTAssertNotNil(tracker.orderRank(for: 200))
    }

    @MainActor
    func test_workspaceSwitchPreservesHistoryFromOtherWorkspaces() async {
        let mockClient = MockAeroSpaceClient()
        let tracker = WindowOrderTracker()
        let first = WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil)
        let second = WindowInfo(windowId: 2, appName: "Terminal", windowTitle: nil)
        tracker.recordWindowFocused(second.windowId)
        mockClient.listWindowsInWorkspaceResult = .success([first])
        mockClient.listWindowsResult = .success([first, second])
        let (sut, _, _) = makeSUT(client: mockClient, windowOrderTracker: tracker)

        await sut.activate(scope: .currentWorkspace)
        sut.cancel()
        await sut.activate(scope: .allWorkspaces)

        XCTAssertEqual(tracker.orderRank(for: second.windowId), 0)
        sut.cancel()
    }

    @MainActor
    func test_numberSelectionIgnoresPositionsOutsideSearchResults() async {
        let (sut, mockClient, _) = makeSUT()
        mockClient.listWindowsResult = .success([
            WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil),
            WindowInfo(windowId: 2, appName: "Terminal", windowTitle: nil),
        ])
        await sut.activate(scope: .allWorkspaces)
        sut.handleCharacterInput("Terminal")

        await sut.selectAndCommit(index: 1)

        XCTAssertEqual(sut.currentState, .active)
        XCTAssertEqual(mockClient.focusWindowCallCount, 0)

        await sut.selectAndCommit(index: 0)

        XCTAssertEqual(sut.currentState, .idle)
        XCTAssertEqual(mockClient.lastFocusedWindowId, 2)
        await sut.commit()
        XCTAssertEqual(mockClient.focusWindowCallCount, 1)
    }

    @MainActor
    func test_hotkeyEvents_commitAfterAReleaseDuringFetch() async {
        let input = AppSwitcherController.HotkeyInput()
        let (started, signalStarted) = AsyncStream<Void>.makeStream()
        let (finishFetch, allowFetch) = AsyncStream<Void>.makeStream()
        let mockClient = MockAeroSpaceClient()
        mockClient.listWindowsResult = .success([
            WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil),
            WindowInfo(windowId: 2, appName: "Terminal", windowTitle: nil),
            WindowInfo(windowId: 3, appName: "Zed", windowTitle: nil),
        ])
        mockClient.beforeListWindows = {
            signalStarted.finish()
            var pending = finishFetch.makeAsyncIterator()
            _ = await pending.next()
        }
        let sut = AppSwitcherController(
            aerospaceClient: mockClient,
            windowOrderTracker: WindowOrderTracker(),
            waitForPanel: { _ in XCTFail("The modifier was released before the list was ready") },
            showPanel: { _ in XCTFail("A released shortcut must keep the panel hidden") }
        )
        let eventTask = Task { await sut.handleHotkeyEvents(input) }

        input.yield(.activate(scope: .allWorkspaces, backwards: true))
        var waitForStart = started.makeAsyncIterator()
        _ = await waitForStart.next()
        input.yield(.modifierReleased)
        input.finish()
        allowFetch.finish()
        await eventTask.value

        XCTAssertEqual(mockClient.listWindowsCallCount, 1)
        XCTAssertEqual(mockClient.focusWindowCallCount, 1)
        XCTAssertEqual(mockClient.lastFocusedWindowId, 3)
        XCTAssertEqual(sut.currentState, .idle)
    }

    @MainActor
    func test_hotkeyEvents_disableDuringFetchDiscardsQueuedRelease() async {
        let input = AppSwitcherController.HotkeyInput()
        let (started, signalStarted) = AsyncStream<Void>.makeStream()
        let (finishFetch, allowFetch) = AsyncStream<Void>.makeStream()
        let mockClient = MockAeroSpaceClient()
        mockClient.listWindowsResult = .success([
            WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil)
        ])
        mockClient.beforeListWindows = {
            signalStarted.finish()
            var pending = finishFetch.makeAsyncIterator()
            _ = await pending.next()
        }
        let (sut, _, _) = makeSUT(client: mockClient)
        let eventTask = Task { await sut.handleHotkeyEvents(input) }

        input.yield(.activate(scope: .allWorkspaces, backwards: false))
        var waitForStart = started.makeAsyncIterator()
        _ = await waitForStart.next()
        input.yield(.modifierReleased)
        eventTask.cancel()
        sut.cancel()
        input.finish()
        allowFetch.finish()
        await eventTask.value

        XCTAssertEqual(mockClient.listWindowsCallCount, 1)
        XCTAssertEqual(mockClient.focusWindowCallCount, 0)
        XCTAssertEqual(sut.currentState, .idle)
    }

    @MainActor
    func test_hotkeyEvents_quickReleaseSwitchesWithPanelHiddenInBothScopes() async {
        for scope in [WorkspaceScope.allWorkspaces, .currentWorkspace] {
            let input = AppSwitcherController.HotkeyInput()
            let delay = PanelDelay()
            let mockClient = MockAeroSpaceClient()
            let windows = [
                WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil),
                WindowInfo(windowId: 2, appName: "Terminal", windowTitle: nil),
            ]
            mockClient.listWindowsResult = .success(windows)
            mockClient.listWindowsInWorkspaceResult = .success(windows)
            let sut = AppSwitcherController(
                aerospaceClient: mockClient,
                windowOrderTracker: WindowOrderTracker(),
                waitForPanel: delay.wait,
                showPanel: { _ in XCTFail("A quick release must keep the panel hidden") }
            )
            let eventTask = Task { await sut.handleHotkeyEvents(input) }

            input.yield(.activate(scope: scope, backwards: false))
            let result = await XCTWaiter.fulfillment(of: [delay.started], timeout: 2)
            XCTAssertEqual(result, .completed)
            input.yield(.modifierReleased)
            delay.allowPanel()
            input.finish()
            await eventTask.value

            XCTAssertEqual(mockClient.focusWindowCallCount, 1)
            XCTAssertEqual(mockClient.lastFocusedWindowId, 2)
            XCTAssertEqual(sut.currentState, .idle)
        }
    }

    @MainActor
    func test_hotkeyEvents_numberSelectionUsesSearchDuringPanelDelay() async {
        let input = AppSwitcherController.HotkeyInput()
        let delay = PanelDelay()
        let mockClient = MockAeroSpaceClient()
        mockClient.listWindowsResult = .success([
            WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil),
            WindowInfo(windowId: 2, appName: "Terminal", windowTitle: nil),
        ])
        let sut = AppSwitcherController(
            aerospaceClient: mockClient,
            windowOrderTracker: WindowOrderTracker(),
            waitForPanel: delay.wait,
            showPanel: { _ in XCTFail("Search and number selection must respect the panel delay") }
        )
        let eventTask = Task { await sut.handleHotkeyEvents(input) }

        input.yield(.activate(scope: .allWorkspaces, backwards: false))
        let result = await XCTWaiter.fulfillment(of: [delay.started], timeout: 2)
        XCTAssertEqual(result, .completed)
        input.yield(.characterTyped("s"))
        input.yield(.numberPressed(1))
        input.finish()
        await eventTask.value
        delay.allowPanel()

        XCTAssertEqual(mockClient.focusWindowCallCount, 1)
        XCTAssertEqual(mockClient.lastFocusedWindowId, 1)
        XCTAssertEqual(sut.currentState, .idle)
    }

    @MainActor
    func test_hotkeyEvents_holdShowsOnlyTheCurrentPressAfterItsDelay() async {
        let input = AppSwitcherController.HotkeyInput()
        let firstDelay = PanelDelay()
        let secondDelay = PanelDelay()
        let shown = XCTestExpectation(description: "Panel shown")
        shown.assertForOverFulfill = true
        var delays = [firstDelay, secondDelay].makeIterator()
        var shownWindowID: Int?
        let mockClient = MockAeroSpaceClient()
        mockClient.listWindowsResult = .success([
            WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil),
            WindowInfo(windowId: 2, appName: "Terminal", windowTitle: nil),
            WindowInfo(windowId: 3, appName: "Zed", windowTitle: nil),
        ])
        let sut = AppSwitcherController(
            aerospaceClient: mockClient,
            windowOrderTracker: WindowOrderTracker(),
            waitForPanel: { deadline in
                guard let delay = delays.next() else {
                    XCTFail("Unexpected panel delay")
                    return
                }
                try await delay.wait(until: deadline)
            },
            showPanel: { panel in
                shownWindowID = panel.selectedWindow?.windowId
                shown.fulfill()
            }
        )
        let eventTask = Task { await sut.handleHotkeyEvents(input) }

        input.yield(.activate(scope: .allWorkspaces, backwards: false))
        let firstResult = await XCTWaiter.fulfillment(of: [firstDelay.started], timeout: 2)
        XCTAssertEqual(firstResult, .completed)
        input.yield(.escapePressed)
        let beforeActivation = ContinuousClock.now
        input.yield(.activate(scope: .allWorkspaces, backwards: false))
        let afterActivation = ContinuousClock.now
        input.yield(.cycle(backwards: true))
        firstDelay.allowPanel()

        let secondResult = await XCTWaiter.fulfillment(of: [secondDelay.started], timeout: 2)
        XCTAssertEqual(secondResult, .completed)
        if let deadline = secondDelay.deadline {
            XCTAssertGreaterThanOrEqual(deadline, beforeActivation + .milliseconds(50))
            XCTAssertLessThanOrEqual(deadline, afterActivation + .milliseconds(50))
        }
        XCTAssertNil(shownWindowID)
        secondDelay.allowPanel()
        let shownResult = await XCTWaiter.fulfillment(of: [shown], timeout: 2)
        XCTAssertEqual(shownResult, .completed)
        XCTAssertEqual(shownWindowID, 1)
        XCTAssertEqual(mockClient.focusWindowCallCount, 0)

        input.yield(.modifierReleased)
        input.finish()
        await eventTask.value

        XCTAssertEqual(mockClient.focusWindowCallCount, 1)
        XCTAssertEqual(mockClient.lastFocusedWindowId, 1)
        XCTAssertEqual(sut.currentState, .idle)
    }
}
