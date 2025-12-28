import XCTest
@testable import AeroSpaceTabCore
@testable import AeroSpaceTabFeatures

/// Mock AeroSpace client for testing
final class MockAeroSpaceClient: AeroSpaceClientProtocol, @unchecked Sendable {
    var listWindowsResult: Result<[WindowInfo], Error> = .success([])
    var listWindowsInWorkspaceResult: Result<[WindowInfo], Error> = .success([])
    var getFocusedWorkspaceResult: Result<String, Error> = .success("1")
    var focusWindowResult: Result<Void, Error> = .success(())

    var listWindowsCallCount = 0
    var listWindowsInWorkspaceCallCount = 0
    var getFocusedWorkspaceCallCount = 0
    var focusWindowCallCount = 0
    var lastFocusedWindowId: Int?
    var lastRequestedWorkspace: String?

    func listWindows() async throws -> [WindowInfo] {
        listWindowsCallCount += 1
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
}

final class AppSwitcherControllerTests: XCTestCase {

    // MARK: - Helper

    @MainActor
    private func makeSUT(client: MockAeroSpaceClient = MockAeroSpaceClient()) -> (AppSwitcherController, MockAeroSpaceClient) {
        let controller = AppSwitcherController(aerospaceClient: client)
        return (controller, client)
    }

    // MARK: - Initial State Tests

    @MainActor
    func test_initialState_isIdle() {
        let (sut, _) = makeSUT()
        XCTAssertEqual(sut.currentState, .idle)
        sut.cancel()
    }

    // MARK: - Activate Tests

    @MainActor
    func test_activate_queriesFocusedWorkspace() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", appBundleId: "com.apple.Safari", windowTitle: nil, workspace: "1")
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _) = makeSUT(client: mockClient)

        await sut.activate()

        XCTAssertEqual(mockClient.getFocusedWorkspaceCallCount, 1)
        sut.cancel()
    }

    @MainActor
    func test_activate_queriesWindowsInFocusedWorkspace() async {
        let mockClient = MockAeroSpaceClient()
        mockClient.getFocusedWorkspaceResult = .success("3")
        let window = WindowInfo(windowId: 1, appName: "Safari", appBundleId: "com.apple.Safari", windowTitle: nil, workspace: "3")
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _) = makeSUT(client: mockClient)

        await sut.activate()

        XCTAssertEqual(mockClient.listWindowsInWorkspaceCallCount, 1)
        XCTAssertEqual(mockClient.lastRequestedWorkspace, "3")
        sut.cancel()
    }

    @MainActor
    func test_activate_changesStateToActive() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", appBundleId: "com.apple.Safari", windowTitle: nil, workspace: "1")
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _) = makeSUT(client: mockClient)

        await sut.activate()

        XCTAssertEqual(sut.currentState, .active)
        sut.cancel()
    }

    @MainActor
    func test_activate_withNoWindows_staysIdle() async {
        let mockClient = MockAeroSpaceClient()
        mockClient.listWindowsInWorkspaceResult = .success([])
        let (sut, _) = makeSUT(client: mockClient)

        await sut.activate()

        XCTAssertEqual(sut.currentState, .idle)
    }

    @MainActor
    func test_activate_whenAlreadyActive_selectsNext() async {
        let mockClient = MockAeroSpaceClient()
        let window1 = WindowInfo(windowId: 1, appName: "Safari", appBundleId: "com.apple.Safari", windowTitle: nil, workspace: "1")
        let window2 = WindowInfo(windowId: 2, appName: "Terminal", appBundleId: "com.apple.Terminal", windowTitle: nil, workspace: "1")
        mockClient.listWindowsInWorkspaceResult = .success([window1, window2])
        let (sut, _) = makeSUT(client: mockClient)

        await sut.activate()
        XCTAssertEqual(sut.currentState, .active)

        // Activate again
        await sut.activate()

        // Should still be active (selectNext called internally)
        XCTAssertEqual(sut.currentState, .active)
        // Should not query workspace again
        XCTAssertEqual(mockClient.getFocusedWorkspaceCallCount, 1)
        sut.cancel()
    }

    @MainActor
    func test_activate_withError_staysIdle() async {
        let mockClient = MockAeroSpaceClient()
        mockClient.getFocusedWorkspaceResult = .failure(AeroSpaceClientError.aerospaceNotInstalled)
        let (sut, _) = makeSUT(client: mockClient)

        await sut.activate()

        XCTAssertEqual(sut.currentState, .idle)
    }

    // MARK: - SelectNext Tests

    @MainActor
    func test_selectNext_whenIdle_doesNothing() {
        let (sut, _) = makeSUT()

        sut.selectNext()

        XCTAssertEqual(sut.currentState, .idle)
    }

    @MainActor
    func test_selectNext_whenActive_doesNotChangeState() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", appBundleId: "com.apple.Safari", windowTitle: nil, workspace: "1")
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _) = makeSUT(client: mockClient)
        await sut.activate()

        sut.selectNext()

        XCTAssertEqual(sut.currentState, .active)
        sut.cancel()
    }

    // MARK: - SelectPrevious Tests

    @MainActor
    func test_selectPrevious_whenIdle_doesNothing() {
        let (sut, _) = makeSUT()

        sut.selectPrevious()

        XCTAssertEqual(sut.currentState, .idle)
    }

    @MainActor
    func test_selectPrevious_whenActive_doesNotChangeState() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", appBundleId: "com.apple.Safari", windowTitle: nil, workspace: "1")
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _) = makeSUT(client: mockClient)
        await sut.activate()

        sut.selectPrevious()

        XCTAssertEqual(sut.currentState, .active)
        sut.cancel()
    }

    // MARK: - Commit Tests

    @MainActor
    func test_commit_whenIdle_doesNothing() async {
        let mockClient = MockAeroSpaceClient()
        let (sut, _) = makeSUT(client: mockClient)

        await sut.commit()

        XCTAssertEqual(mockClient.focusWindowCallCount, 0)
        XCTAssertEqual(sut.currentState, .idle)
    }

    @MainActor
    func test_commit_whenActive_focusesSelectedWindow() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 42, appName: "Safari", appBundleId: "com.apple.Safari", windowTitle: nil, workspace: "1")
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _) = makeSUT(client: mockClient)
        await sut.activate()

        await sut.commit()

        XCTAssertEqual(mockClient.focusWindowCallCount, 1)
        XCTAssertEqual(mockClient.lastFocusedWindowId, 42)
    }

    @MainActor
    func test_commit_changesStateToIdle() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", appBundleId: "com.apple.Safari", windowTitle: nil, workspace: "1")
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _) = makeSUT(client: mockClient)
        await sut.activate()
        XCTAssertEqual(sut.currentState, .active)

        await sut.commit()

        XCTAssertEqual(sut.currentState, .idle)
    }

    @MainActor
    func test_commit_withFocusError_stillChangesStateToIdle() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", appBundleId: "com.apple.Safari", windowTitle: nil, workspace: "1")
        mockClient.listWindowsInWorkspaceResult = .success([window])
        mockClient.focusWindowResult = .failure(AeroSpaceClientError.commandFailed("focus failed"))
        let (sut, _) = makeSUT(client: mockClient)
        await sut.activate()

        await sut.commit()

        XCTAssertEqual(sut.currentState, .idle)
    }

    // MARK: - Cancel Tests

    @MainActor
    func test_cancel_whenIdle_doesNothing() {
        let (sut, _) = makeSUT()

        sut.cancel()

        XCTAssertEqual(sut.currentState, .idle)
    }

    @MainActor
    func test_cancel_whenActive_changesStateToIdle() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", appBundleId: "com.apple.Safari", windowTitle: nil, workspace: "1")
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _) = makeSUT(client: mockClient)
        await sut.activate()
        XCTAssertEqual(sut.currentState, .active)

        sut.cancel()

        XCTAssertEqual(sut.currentState, .idle)
    }

    @MainActor
    func test_cancel_doesNotFocusWindow() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", appBundleId: "com.apple.Safari", windowTitle: nil, workspace: "1")
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _) = makeSUT(client: mockClient)
        await sut.activate()

        sut.cancel()

        XCTAssertEqual(mockClient.focusWindowCallCount, 0)
    }

    // MARK: - State Enum Tests

    func test_state_isEquatable() {
        XCTAssertEqual(AppSwitcherController.State.idle, AppSwitcherController.State.idle)
        XCTAssertEqual(AppSwitcherController.State.active, AppSwitcherController.State.active)
        XCTAssertNotEqual(AppSwitcherController.State.idle, AppSwitcherController.State.active)
    }

    // MARK: - Full Workflow Tests

    @MainActor
    func test_fullWorkflow_activateSelectCommit() async {
        let mockClient = MockAeroSpaceClient()
        let window1 = WindowInfo(windowId: 1, appName: "Safari", appBundleId: "com.apple.Safari", windowTitle: nil, workspace: "1")
        let window2 = WindowInfo(windowId: 2, appName: "Terminal", appBundleId: "com.apple.Terminal", windowTitle: nil, workspace: "1")
        mockClient.listWindowsInWorkspaceResult = .success([window1, window2])
        let (sut, _) = makeSUT(client: mockClient)

        await sut.activate()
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
        let window = WindowInfo(windowId: 1, appName: "Safari", appBundleId: "com.apple.Safari", windowTitle: nil, workspace: "1")
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _) = makeSUT(client: mockClient)

        await sut.activate()
        XCTAssertEqual(sut.currentState, .active)

        sut.cancel()

        XCTAssertEqual(sut.currentState, .idle)
        XCTAssertEqual(mockClient.focusWindowCallCount, 0)
    }

    @MainActor
    func test_multipleActivateCycles() async {
        let mockClient = MockAeroSpaceClient()
        let window = WindowInfo(windowId: 1, appName: "Safari", appBundleId: "com.apple.Safari", windowTitle: nil, workspace: "1")
        mockClient.listWindowsInWorkspaceResult = .success([window])
        let (sut, _) = makeSUT(client: mockClient)

        // First cycle
        await sut.activate()
        await sut.commit()
        XCTAssertEqual(sut.currentState, .idle)

        // Second cycle
        await sut.activate()
        sut.cancel()
        XCTAssertEqual(sut.currentState, .idle)

        // Third cycle
        await sut.activate()
        await sut.commit()
        XCTAssertEqual(sut.currentState, .idle)

        XCTAssertEqual(mockClient.getFocusedWorkspaceCallCount, 3)
        XCTAssertEqual(mockClient.focusWindowCallCount, 2) // Only commit calls focus
    }
}
