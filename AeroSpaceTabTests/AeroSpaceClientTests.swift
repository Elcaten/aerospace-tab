import XCTest
@testable import AeroSpaceTabCore

final class AeroSpaceClientTests: XCTestCase {

    // MARK: - WindowInfo Tests

    func test_windowInfo_decodesFromJSON() throws {
        // Given
        let json = """
        {
            "window-id": 123,
            "app-name": "Safari",
            "app-bundle-id": "com.apple.Safari",
            "window-title": "Apple",
            "workspace": "1"
        }
        """
        let data = json.data(using: .utf8)!

        // When
        let window = try JSONDecoder().decode(WindowInfo.self, from: data)

        // Then
        XCTAssertEqual(window.windowId, 123)
        XCTAssertEqual(window.appName, "Safari")
        XCTAssertEqual(window.appBundleId, "com.apple.Safari")
        XCTAssertEqual(window.windowTitle, "Apple")
        XCTAssertEqual(window.workspace, "1")
    }

    func test_windowInfo_decodesWithNullOptionals() throws {
        // Given
        let json = """
        {
            "window-id": 456,
            "app-name": "Unknown App",
            "app-bundle-id": null,
            "window-title": null,
            "workspace": "2"
        }
        """
        let data = json.data(using: .utf8)!

        // When
        let window = try JSONDecoder().decode(WindowInfo.self, from: data)

        // Then
        XCTAssertEqual(window.windowId, 456)
        XCTAssertEqual(window.appName, "Unknown App")
        XCTAssertNil(window.appBundleId)
        XCTAssertNil(window.windowTitle)
        XCTAssertEqual(window.workspace, "2")
    }

    func test_windowInfo_id_returnsWindowId() {
        // Given
        let window = WindowInfo(
            windowId: 789,
            appName: "Test",
            appBundleId: nil,
            windowTitle: nil,
            workspace: "1"
        )

        // Then
        XCTAssertEqual(window.id, 789)
    }

    func test_windowInfo_isEquatable() {
        // Given
        let window1 = WindowInfo(
            windowId: 100,
            appName: "App",
            appBundleId: "com.test.app",
            windowTitle: "Title",
            workspace: "1"
        )
        let window2 = WindowInfo(
            windowId: 100,
            appName: "App",
            appBundleId: "com.test.app",
            windowTitle: "Title",
            workspace: "1"
        )
        let window3 = WindowInfo(
            windowId: 200,
            appName: "App",
            appBundleId: "com.test.app",
            windowTitle: "Title",
            workspace: "1"
        )

        // Then
        XCTAssertEqual(window1, window2)
        XCTAssertNotEqual(window1, window3)
    }

    // MARK: - AppGroup Tests

    func test_appGroup_id_returnsBundleIdWhenPresent() {
        // Given
        let window = WindowInfo(
            windowId: 1,
            appName: "Safari",
            appBundleId: "com.apple.Safari",
            windowTitle: nil,
            workspace: "1"
        )
        let group = AppGroup(
            appName: "Safari",
            bundleId: "com.apple.Safari",
            windows: [window]
        )

        // Then
        XCTAssertEqual(group.id, "com.apple.Safari")
    }

    func test_appGroup_id_returnsAppNameWhenNoBundleId() {
        // Given
        let window = WindowInfo(
            windowId: 1,
            appName: "Unknown App",
            appBundleId: nil,
            windowTitle: nil,
            workspace: "1"
        )
        let group = AppGroup(
            appName: "Unknown App",
            bundleId: nil,
            windows: [window]
        )

        // Then
        XCTAssertEqual(group.id, "Unknown App")
    }

    func test_appGroup_primaryWindow_returnsFirstWindow() {
        // Given
        let window1 = WindowInfo(windowId: 1, appName: "App", appBundleId: nil, windowTitle: "First", workspace: "1")
        let window2 = WindowInfo(windowId: 2, appName: "App", appBundleId: nil, windowTitle: "Second", workspace: "1")
        let group = AppGroup(appName: "App", bundleId: nil, windows: [window1, window2])

        // Then
        XCTAssertEqual(group.primaryWindow?.windowId, 1)
    }

    func test_appGroup_primaryWindow_returnsNilWhenEmpty() {
        // Given
        let group = AppGroup(appName: "App", bundleId: nil, windows: [])

        // Then
        XCTAssertNil(group.primaryWindow)
    }

    func test_appGroup_isEquatable() {
        // Given
        let window = WindowInfo(windowId: 1, appName: "App", appBundleId: "com.test", windowTitle: nil, workspace: "1")
        let group1 = AppGroup(appName: "App", bundleId: "com.test", windows: [window])
        let group2 = AppGroup(appName: "App", bundleId: "com.test", windows: [window])
        let group3 = AppGroup(appName: "Other", bundleId: "com.other", windows: [])

        // Then
        XCTAssertEqual(group1, group2)
        XCTAssertNotEqual(group1, group3)
    }

    // MARK: - groupWindowsByApp Tests

    func test_groupWindowsByApp_groupsWindowsByBundleId() {
        // Given
        let safariWindow1 = WindowInfo(windowId: 1, appName: "Safari", appBundleId: "com.apple.Safari", windowTitle: "Tab 1", workspace: "1")
        let safariWindow2 = WindowInfo(windowId: 2, appName: "Safari", appBundleId: "com.apple.Safari", windowTitle: "Tab 2", workspace: "1")
        let terminalWindow = WindowInfo(windowId: 3, appName: "Terminal", appBundleId: "com.apple.Terminal", windowTitle: "bash", workspace: "1")

        // When
        let groups = groupWindowsByApp([safariWindow1, safariWindow2, terminalWindow])

        // Then
        XCTAssertEqual(groups.count, 2)

        let safariGroup = groups.first { $0.bundleId == "com.apple.Safari" }
        XCTAssertNotNil(safariGroup)
        XCTAssertEqual(safariGroup?.windows.count, 2)

        let terminalGroup = groups.first { $0.bundleId == "com.apple.Terminal" }
        XCTAssertNotNil(terminalGroup)
        XCTAssertEqual(terminalGroup?.windows.count, 1)
    }

    func test_groupWindowsByApp_groupsByAppNameWhenNoBundleId() {
        // Given
        let window1 = WindowInfo(windowId: 1, appName: "Custom App", appBundleId: nil, windowTitle: "Window 1", workspace: "1")
        let window2 = WindowInfo(windowId: 2, appName: "Custom App", appBundleId: nil, windowTitle: "Window 2", workspace: "1")

        // When
        let groups = groupWindowsByApp([window1, window2])

        // Then
        XCTAssertEqual(groups.count, 1)
        XCTAssertEqual(groups.first?.windows.count, 2)
    }

    func test_groupWindowsByApp_returnsEmptyArrayForEmptyInput() {
        // When
        let groups = groupWindowsByApp([])

        // Then
        XCTAssertTrue(groups.isEmpty)
    }

    func test_groupWindowsByApp_sortsByAppName() {
        // Given
        let zedWindow = WindowInfo(windowId: 1, appName: "Zed", appBundleId: "dev.zed.Zed", windowTitle: nil, workspace: "1")
        let alfredWindow = WindowInfo(windowId: 2, appName: "Alfred", appBundleId: "com.alfredapp.Alfred", windowTitle: nil, workspace: "1")
        let mailWindow = WindowInfo(windowId: 3, appName: "Mail", appBundleId: "com.apple.Mail", windowTitle: nil, workspace: "1")

        // When
        let groups = groupWindowsByApp([zedWindow, alfredWindow, mailWindow])

        // Then
        XCTAssertEqual(groups.count, 3)
        XCTAssertEqual(groups[0].appName, "Alfred")
        XCTAssertEqual(groups[1].appName, "Mail")
        XCTAssertEqual(groups[2].appName, "Zed")
    }

    // MARK: - AeroSpaceClientError Tests

    func test_aerospaceClientError_isEquatable() {
        XCTAssertEqual(
            AeroSpaceClientError.aerospaceNotInstalled,
            AeroSpaceClientError.aerospaceNotInstalled
        )
        XCTAssertEqual(
            AeroSpaceClientError.commandFailed("error"),
            AeroSpaceClientError.commandFailed("error")
        )
        XCTAssertNotEqual(
            AeroSpaceClientError.commandFailed("error1"),
            AeroSpaceClientError.commandFailed("error2")
        )
        XCTAssertEqual(
            AeroSpaceClientError.parseError("error"),
            AeroSpaceClientError.parseError("error")
        )
    }

    func test_aerospaceClientError_differentTypes_areNotEqual() {
        XCTAssertNotEqual(
            AeroSpaceClientError.aerospaceNotInstalled,
            AeroSpaceClientError.commandFailed("error")
        )
        XCTAssertNotEqual(
            AeroSpaceClientError.commandFailed("error"),
            AeroSpaceClientError.parseError("error")
        )
    }

    // MARK: - AeroSpaceClient Type Tests

    func test_aerospaceClient_typeExists() {
        let type = AeroSpaceClient.self
        XCTAssertNotNil(type)
    }

    func test_aerospaceClientProtocol_typeExists() {
        let type = AeroSpaceClientProtocol.self
        XCTAssertNotNil(type)
    }
}
