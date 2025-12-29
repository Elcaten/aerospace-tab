import XCTest
@testable import AeroSpaceTabCore

final class SettingsTests: XCTestCase {

    var sut: Settings!
    var testDefaults: UserDefaults!

    override func setUp() {
        super.setUp()
        // Use a separate UserDefaults suite for testing
        testDefaults = UserDefaults(suiteName: "com.aerospacelab.aerospaceTab.tests")!
        testDefaults.removePersistentDomain(forName: "com.aerospacelab.aerospaceTab.tests")
        sut = Settings(defaults: testDefaults)
    }

    override func tearDown() {
        testDefaults.removePersistentDomain(forName: "com.aerospacelab.aerospaceTab.tests")
        testDefaults = nil
        sut = nil
        super.tearDown()
    }

    // MARK: - Default Values Tests

    func test_isEnabled_defaultsToFalse() {
        XCTAssertFalse(sut.isEnabled)
    }

    func test_renderStyle_defaultsToHorizontal() {
        XCTAssertEqual(sut.renderStyle, .horizontal)
    }

    func test_sortOrder_defaultsToLastUsed() {
        XCTAssertEqual(sut.sortOrder, .lastUsed)
    }

    func test_workspaceScope_defaultsToCurrentWorkspace() {
        XCTAssertEqual(sut.workspaceScope, .currentWorkspace)
    }

    func test_hotkeyModifier_defaultsToCommand() {
        XCTAssertEqual(sut.hotkeyModifier, .command)
    }

    // MARK: - isEnabled Tests

    func test_isEnabled_setTrue_persistsValue() {
        sut.isEnabled = true

        XCTAssertTrue(sut.isEnabled)
        XCTAssertTrue(testDefaults.bool(forKey: "isEnabled"))
    }

    func test_isEnabled_setFalse_persistsValue() {
        sut.isEnabled = true
        sut.isEnabled = false

        XCTAssertFalse(sut.isEnabled)
        XCTAssertFalse(testDefaults.bool(forKey: "isEnabled"))
    }

    func test_isEnabled_toggleMultipleTimes() {
        sut.isEnabled = true
        XCTAssertTrue(sut.isEnabled)

        sut.isEnabled = false
        XCTAssertFalse(sut.isEnabled)

        sut.isEnabled = true
        XCTAssertTrue(sut.isEnabled)
    }

    // MARK: - renderStyle Tests

    func test_renderStyle_setHorizontal_persistsValue() {
        sut.renderStyle = .horizontal

        XCTAssertEqual(sut.renderStyle, .horizontal)
        XCTAssertEqual(testDefaults.string(forKey: "renderStyle"), "horizontal")
    }

    func test_renderStyle_setList_persistsValue() {
        sut.renderStyle = .list

        XCTAssertEqual(sut.renderStyle, .list)
        XCTAssertEqual(testDefaults.string(forKey: "renderStyle"), "list")
    }

    func test_renderStyle_withInvalidStoredValue_returnsHorizontal() {
        testDefaults.set("invalid_value", forKey: "renderStyle")

        XCTAssertEqual(sut.renderStyle, .horizontal)
    }

    // MARK: - sortOrder Tests

    func test_sortOrder_setLastUsed_persistsValue() {
        sut.sortOrder = .lastUsed

        XCTAssertEqual(sut.sortOrder, .lastUsed)
        XCTAssertEqual(testDefaults.string(forKey: "sortOrder"), "lastUsed")
    }

    func test_sortOrder_setAlphabetical_persistsValue() {
        sut.sortOrder = .alphabetical

        XCTAssertEqual(sut.sortOrder, .alphabetical)
        XCTAssertEqual(testDefaults.string(forKey: "sortOrder"), "alphabetical")
    }

    func test_sortOrder_withInvalidStoredValue_returnsLastUsed() {
        testDefaults.set("invalid_value", forKey: "sortOrder")

        XCTAssertEqual(sut.sortOrder, .lastUsed)
    }

    func test_sortOrder_toggleBetweenOptions() {
        sut.sortOrder = .lastUsed
        XCTAssertEqual(sut.sortOrder, .lastUsed)

        sut.sortOrder = .alphabetical
        XCTAssertEqual(sut.sortOrder, .alphabetical)

        sut.sortOrder = .lastUsed
        XCTAssertEqual(sut.sortOrder, .lastUsed)
    }

    // MARK: - workspaceScope Tests

    func test_workspaceScope_setCurrentWorkspace_persistsValue() {
        sut.workspaceScope = .currentWorkspace

        XCTAssertEqual(sut.workspaceScope, .currentWorkspace)
        XCTAssertEqual(testDefaults.string(forKey: "workspaceScope"), "currentWorkspace")
    }

    func test_workspaceScope_setAllWorkspaces_persistsValue() {
        sut.workspaceScope = .allWorkspaces

        XCTAssertEqual(sut.workspaceScope, .allWorkspaces)
        XCTAssertEqual(testDefaults.string(forKey: "workspaceScope"), "allWorkspaces")
    }

    func test_workspaceScope_withInvalidStoredValue_returnsCurrentWorkspace() {
        testDefaults.set("invalid_value", forKey: "workspaceScope")

        XCTAssertEqual(sut.workspaceScope, .currentWorkspace)
    }

    // MARK: - hotkeyModifier Tests

    func test_hotkeyModifier_setCommand_persistsValue() {
        sut.hotkeyModifier = .command

        XCTAssertEqual(sut.hotkeyModifier, .command)
        XCTAssertEqual(testDefaults.string(forKey: "hotkeyModifier"), "command")
    }

    func test_hotkeyModifier_setOption_persistsValue() {
        sut.hotkeyModifier = .option

        XCTAssertEqual(sut.hotkeyModifier, .option)
        XCTAssertEqual(testDefaults.string(forKey: "hotkeyModifier"), "option")
    }

    func test_hotkeyModifier_setControl_persistsValue() {
        sut.hotkeyModifier = .control

        XCTAssertEqual(sut.hotkeyModifier, .control)
        XCTAssertEqual(testDefaults.string(forKey: "hotkeyModifier"), "control")
    }

    func test_hotkeyModifier_withInvalidStoredValue_returnsCommand() {
        testDefaults.set("invalid_value", forKey: "hotkeyModifier")

        XCTAssertEqual(sut.hotkeyModifier, .command)
    }

    // MARK: - Notification Tests

    func test_isEnabled_change_postsNotification() {
        let expectation = expectation(forNotification: Settings.didChangeNotification, object: sut)

        sut.isEnabled = true

        wait(for: [expectation], timeout: 1.0)
    }

    func test_renderStyle_change_postsNotification() {
        let expectation = expectation(forNotification: Settings.didChangeNotification, object: sut)

        sut.renderStyle = .list

        wait(for: [expectation], timeout: 1.0)
    }

    func test_sortOrder_change_postsNotification() {
        let expectation = expectation(forNotification: Settings.didChangeNotification, object: sut)

        sut.sortOrder = .alphabetical

        wait(for: [expectation], timeout: 1.0)
    }

    func test_workspaceScope_change_postsNotification() {
        let expectation = expectation(forNotification: Settings.didChangeNotification, object: sut)

        sut.workspaceScope = .allWorkspaces

        wait(for: [expectation], timeout: 1.0)
    }

    func test_hotkeyModifier_change_postsNotification() {
        let expectation = expectation(forNotification: Settings.didChangeNotification, object: sut)

        sut.hotkeyModifier = .option

        wait(for: [expectation], timeout: 1.0)
    }

    // MARK: - RenderStyle Tests

    func test_renderStyle_horizontal_displayName() {
        XCTAssertEqual(RenderStyle.horizontal.displayName, "Horizontal")
    }

    func test_renderStyle_list_displayName() {
        XCTAssertEqual(RenderStyle.list.displayName, "List")
    }

    func test_renderStyle_allCases_containsBothStyles() {
        XCTAssertEqual(RenderStyle.allCases.count, 2)
        XCTAssertTrue(RenderStyle.allCases.contains(.horizontal))
        XCTAssertTrue(RenderStyle.allCases.contains(.list))
    }

    func test_renderStyle_rawValues() {
        XCTAssertEqual(RenderStyle.horizontal.rawValue, "horizontal")
        XCTAssertEqual(RenderStyle.list.rawValue, "list")
    }

    func test_renderStyle_initFromRawValue() {
        XCTAssertEqual(RenderStyle(rawValue: "horizontal"), .horizontal)
        XCTAssertEqual(RenderStyle(rawValue: "list"), .list)
        XCTAssertNil(RenderStyle(rawValue: "invalid"))
    }

    // MARK: - SortOrder Tests

    func test_sortOrder_lastUsed_displayName() {
        XCTAssertEqual(SortOrder.lastUsed.displayName, "Last Used")
    }

    func test_sortOrder_alphabetical_displayName() {
        XCTAssertEqual(SortOrder.alphabetical.displayName, "Alphabetical")
    }

    func test_sortOrder_allCases_containsBothOrders() {
        XCTAssertEqual(SortOrder.allCases.count, 2)
        XCTAssertTrue(SortOrder.allCases.contains(.lastUsed))
        XCTAssertTrue(SortOrder.allCases.contains(.alphabetical))
    }

    func test_sortOrder_rawValues() {
        XCTAssertEqual(SortOrder.lastUsed.rawValue, "lastUsed")
        XCTAssertEqual(SortOrder.alphabetical.rawValue, "alphabetical")
    }

    func test_sortOrder_initFromRawValue() {
        XCTAssertEqual(SortOrder(rawValue: "lastUsed"), .lastUsed)
        XCTAssertEqual(SortOrder(rawValue: "alphabetical"), .alphabetical)
        XCTAssertNil(SortOrder(rawValue: "invalid"))
    }

    // MARK: - WorkspaceScope Tests

    func test_workspaceScope_currentWorkspace_displayName() {
        XCTAssertEqual(WorkspaceScope.currentWorkspace.displayName, "Current Workspace")
    }

    func test_workspaceScope_allWorkspaces_displayName() {
        XCTAssertEqual(WorkspaceScope.allWorkspaces.displayName, "All Workspaces")
    }

    func test_workspaceScope_allCases_containsBothScopes() {
        XCTAssertEqual(WorkspaceScope.allCases.count, 2)
        XCTAssertTrue(WorkspaceScope.allCases.contains(.currentWorkspace))
        XCTAssertTrue(WorkspaceScope.allCases.contains(.allWorkspaces))
    }

    func test_workspaceScope_rawValues() {
        XCTAssertEqual(WorkspaceScope.currentWorkspace.rawValue, "currentWorkspace")
        XCTAssertEqual(WorkspaceScope.allWorkspaces.rawValue, "allWorkspaces")
    }

    func test_workspaceScope_initFromRawValue() {
        XCTAssertEqual(WorkspaceScope(rawValue: "currentWorkspace"), .currentWorkspace)
        XCTAssertEqual(WorkspaceScope(rawValue: "allWorkspaces"), .allWorkspaces)
        XCTAssertNil(WorkspaceScope(rawValue: "invalid"))
    }

    // MARK: - HotkeyModifier Tests

    func test_hotkeyModifier_command_displayName() {
        XCTAssertEqual(HotkeyModifier.command.displayName, "⌘ Command")
    }

    func test_hotkeyModifier_option_displayName() {
        XCTAssertEqual(HotkeyModifier.option.displayName, "⌥ Option")
    }

    func test_hotkeyModifier_control_displayName() {
        XCTAssertEqual(HotkeyModifier.control.displayName, "⌃ Control")
    }

    func test_hotkeyModifier_allCases_containsAllModifiers() {
        XCTAssertEqual(HotkeyModifier.allCases.count, 3)
        XCTAssertTrue(HotkeyModifier.allCases.contains(.command))
        XCTAssertTrue(HotkeyModifier.allCases.contains(.option))
        XCTAssertTrue(HotkeyModifier.allCases.contains(.control))
    }

    func test_hotkeyModifier_rawValues() {
        XCTAssertEqual(HotkeyModifier.command.rawValue, "command")
        XCTAssertEqual(HotkeyModifier.option.rawValue, "option")
        XCTAssertEqual(HotkeyModifier.control.rawValue, "control")
    }

    func test_hotkeyModifier_initFromRawValue() {
        XCTAssertEqual(HotkeyModifier(rawValue: "command"), .command)
        XCTAssertEqual(HotkeyModifier(rawValue: "option"), .option)
        XCTAssertEqual(HotkeyModifier(rawValue: "control"), .control)
        XCTAssertNil(HotkeyModifier(rawValue: "invalid"))
    }

    // MARK: - Persistence Across Instances Tests

    func test_settings_persistAcrossInstances() {
        sut.isEnabled = true
        sut.renderStyle = .list
        sut.sortOrder = .alphabetical
        sut.workspaceScope = .allWorkspaces
        sut.hotkeyModifier = .option

        // Create a new Settings instance with same defaults
        let newSettings = Settings(defaults: testDefaults)

        XCTAssertTrue(newSettings.isEnabled)
        XCTAssertEqual(newSettings.renderStyle, .list)
        XCTAssertEqual(newSettings.sortOrder, .alphabetical)
        XCTAssertEqual(newSettings.workspaceScope, .allWorkspaces)
        XCTAssertEqual(newSettings.hotkeyModifier, .option)
    }

    func test_settings_allPropertiesPersistIndependently() {
        // Set each property separately and verify they don't affect each other
        sut.isEnabled = true
        XCTAssertEqual(sut.renderStyle, .horizontal) // Should still be default
        XCTAssertEqual(sut.sortOrder, .lastUsed) // Should still be default

        sut.renderStyle = .list
        XCTAssertTrue(sut.isEnabled) // Should still be true
        XCTAssertEqual(sut.sortOrder, .lastUsed) // Should still be default

        sut.sortOrder = .alphabetical
        XCTAssertTrue(sut.isEnabled) // Should still be true
        XCTAssertEqual(sut.renderStyle, .list) // Should still be list
    }

    // MARK: - Shared Instance Tests

    func test_shared_returnsSameInstance() {
        let instance1 = Settings.shared
        let instance2 = Settings.shared

        XCTAssertTrue(instance1 === instance2)
    }
}
