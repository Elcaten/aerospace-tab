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
            "window-title": "Apple"
        }
        """
        let data = json.data(using: .utf8)!

        // When
        let window = try JSONDecoder().decode(WindowInfo.self, from: data)

        // Then
        XCTAssertEqual(window.windowId, 123)
        XCTAssertEqual(window.appName, "Safari")
        XCTAssertEqual(window.windowTitle, "Apple")
    }

    func test_windowInfo_decodesWithNullTitle() throws {
        // Given
        let json = """
        {
            "window-id": 456,
            "app-name": "Unknown App",
            "window-title": null
        }
        """
        let data = json.data(using: .utf8)!

        // When
        let window = try JSONDecoder().decode(WindowInfo.self, from: data)

        // Then
        XCTAssertEqual(window.windowId, 456)
        XCTAssertEqual(window.appName, "Unknown App")
        XCTAssertNil(window.windowTitle)
    }

    func test_windowInfo_decodesArrayFromJSON() throws {
        // Given - actual AeroSpace output format
        let json = """
        [
          {
            "app-name" : "Zed",
            "window-id" : 957,
            "window-title" : "aerospace-tab"
          },
          {
            "app-name" : "iTerm2",
            "window-id" : 238,
            "window-title" : "-zsh"
          }
        ]
        """
        let data = json.data(using: .utf8)!

        // When
        let windows = try JSONDecoder().decode([WindowInfo].self, from: data)

        // Then
        XCTAssertEqual(windows.count, 2)
        XCTAssertEqual(windows[0].appName, "Zed")
        XCTAssertEqual(windows[0].windowId, 957)
        XCTAssertEqual(windows[1].appName, "iTerm2")
        XCTAssertEqual(windows[1].windowId, 238)
    }

    func test_windowInfo_id_returnsWindowId() {
        // Given
        let window = WindowInfo(
            windowId: 789,
            appName: "Test",
            windowTitle: nil
        )

        // Then
        XCTAssertEqual(window.id, 789)
    }

    func test_windowInfo_isEquatable() {
        // Given
        let window1 = WindowInfo(
            windowId: 100,
            appName: "App",
            windowTitle: "Title"
        )
        let window2 = WindowInfo(
            windowId: 100,
            appName: "App",
            windowTitle: "Title"
        )
        let window3 = WindowInfo(
            windowId: 200,
            appName: "App",
            windowTitle: "Title"
        )

        // Then
        XCTAssertEqual(window1, window2)
        XCTAssertNotEqual(window1, window3)
    }

    // MARK: - AppGroup Tests

    func test_appGroup_id_returnsAppName() {
        // Given
        let window = WindowInfo(
            windowId: 1,
            appName: "Safari",
            windowTitle: nil
        )
        let group = AppGroup(
            appName: "Safari",
            windows: [window]
        )

        // Then
        XCTAssertEqual(group.id, "Safari")
    }

    func test_appGroup_primaryWindow_returnsFirstWindow() {
        // Given
        let window1 = WindowInfo(windowId: 1, appName: "App", windowTitle: "First")
        let window2 = WindowInfo(windowId: 2, appName: "App", windowTitle: "Second")
        let group = AppGroup(appName: "App", windows: [window1, window2])

        // Then
        XCTAssertEqual(group.primaryWindow?.windowId, 1)
    }

    func test_appGroup_primaryWindow_returnsNilWhenEmpty() {
        // Given
        let group = AppGroup(appName: "App", windows: [])

        // Then
        XCTAssertNil(group.primaryWindow)
    }

    func test_appGroup_isEquatable() {
        // Given
        let window = WindowInfo(windowId: 1, appName: "App", windowTitle: nil)
        let group1 = AppGroup(appName: "App", windows: [window])
        let group2 = AppGroup(appName: "App", windows: [window])
        let group3 = AppGroup(appName: "Other", windows: [])

        // Then
        XCTAssertEqual(group1, group2)
        XCTAssertNotEqual(group1, group3)
    }

    // MARK: - groupWindowsByApp Tests

    func test_groupWindowsByApp_groupsWindowsByAppName() {
        // Given
        let safariWindow1 = WindowInfo(windowId: 1, appName: "Safari", windowTitle: "Tab 1")
        let safariWindow2 = WindowInfo(windowId: 2, appName: "Safari", windowTitle: "Tab 2")
        let terminalWindow = WindowInfo(windowId: 3, appName: "Terminal", windowTitle: "bash")

        // When
        let groups = groupWindowsByApp([safariWindow1, safariWindow2, terminalWindow])

        // Then
        XCTAssertEqual(groups.count, 2)

        let safariGroup = groups.first { $0.appName == "Safari" }
        XCTAssertNotNil(safariGroup)
        XCTAssertEqual(safariGroup?.windows.count, 2)

        let terminalGroup = groups.first { $0.appName == "Terminal" }
        XCTAssertNotNil(terminalGroup)
        XCTAssertEqual(terminalGroup?.windows.count, 1)
    }

    func test_groupWindowsByApp_returnsEmptyArrayForEmptyInput() {
        // When
        let groups = groupWindowsByApp([])

        // Then
        XCTAssertTrue(groups.isEmpty)
    }

    func test_groupWindowsByApp_sortsByAppName() {
        // Given
        let zedWindow = WindowInfo(windowId: 1, appName: "Zed", windowTitle: nil)
        let alfredWindow = WindowInfo(windowId: 2, appName: "Alfred", windowTitle: nil)
        let mailWindow = WindowInfo(windowId: 3, appName: "Mail", windowTitle: nil)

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
