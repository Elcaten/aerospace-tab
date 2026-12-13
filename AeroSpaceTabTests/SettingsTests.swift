import AppKit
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

    func test_hotkeyBindings_defaultToCommandAndOption() {
        XCTAssertEqual(sut.hotkeyBindings.allWindows, .command)
        XCTAssertEqual(sut.hotkeyBindings.currentWorkspace, .option)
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

    // MARK: - Hotkey Binding Tests

    func test_hotkeyBindings_canUseAnUnassignedModifier() {
        sut.setHotkeyModifier(.control, for: .currentWorkspace)

        XCTAssertEqual(sut.hotkeyBindings.allWindows, .command)
        XCTAssertEqual(sut.hotkeyBindings.currentWorkspace, .control)
    }

    func test_hotkeyBindings_swapWhenAllWindowsSelectsTheWorkspaceModifier() {
        sut.setHotkeyModifier(.option, for: .allWorkspaces)

        let reloaded = Settings(defaults: testDefaults)
        XCTAssertEqual(reloaded.hotkeyBindings.allWindows, .option)
        XCTAssertEqual(reloaded.hotkeyBindings.currentWorkspace, .command)
    }

    func test_hotkeyBindings_swapWhenWorkspaceSelectsTheAllWindowsModifier() {
        sut.setHotkeyModifier(.command, for: .currentWorkspace)

        XCTAssertEqual(sut.hotkeyBindings.allWindows, .option)
        XCTAssertEqual(sut.hotkeyBindings.currentWorkspace, .command)
    }

    func test_hotkeyBindings_bothShortcutsCanBeDisabledAndReloaded() {
        sut.setHotkeyModifier(.none, for: .allWorkspaces)
        sut.setHotkeyModifier(.none, for: .currentWorkspace)

        let reloaded = Settings(defaults: testDefaults)
        XCTAssertEqual(reloaded.hotkeyBindings, HotkeyBindings(allWindows: .none, currentWorkspace: .none))

        reloaded.setHotkeyModifier(.command, for: .allWorkspaces)
        XCTAssertEqual(reloaded.hotkeyBindings, HotkeyBindings(allWindows: .command, currentWorkspace: .none))
    }

    func test_hotkeyBindings_invalidPairUsesDefaults() {
        testDefaults.set(["allWorkspaces": "control", "currentWorkspace": "control"], forKey: "hotkeyBindings")

        XCTAssertEqual(sut.hotkeyBindings.allWindows, .command)
        XCTAssertEqual(sut.hotkeyBindings.currentWorkspace, .option)
    }

    @MainActor
    func test_settingsWindowShowsSwapsAndDisablesBothHotkeys() throws {
        _ = NSApplication.shared
        let controller = SettingsWindowController(settings: sut)
        let content = try XCTUnwrap(controller.window?.contentView)
        content.layoutSubtreeIfNeeded()

        func popups(in view: NSView) -> [NSPopUpButton] {
            if let popup = view as? NSPopUpButton { return [popup] }
            return view.subviews.flatMap { popups(in: $0) }
        }

        let settingsPopups = popups(in: content)
        XCTAssertEqual(settingsPopups.count, 4)
        let allWindows = try XCTUnwrap(settingsPopups.first {
            $0.accessibilityLabel() == "Switch All Windows Hotkey"
        })
        let workspace = try XCTUnwrap(settingsPopups.first {
            $0.accessibilityLabel() == "Switch Workspace Windows Hotkey"
        })
        XCTAssertEqual(allWindows.titleOfSelectedItem, "⌘ Command+Tab")
        XCTAssertEqual(workspace.titleOfSelectedItem, "⌥ Option+Tab")

        allWindows.selectItem(withTitle: "⌥ Option+Tab")
        XCTAssertTrue(allWindows.sendAction(allWindows.action, to: allWindows.target))

        XCTAssertEqual(allWindows.titleOfSelectedItem, "⌥ Option+Tab")
        XCTAssertEqual(workspace.titleOfSelectedItem, "⌘ Command+Tab")
        XCTAssertEqual(sut.hotkeyBindings.currentWorkspace, .command)

        allWindows.selectItem(withTitle: "None")
        XCTAssertTrue(allWindows.sendAction(allWindows.action, to: allWindows.target))
        XCTAssertEqual(allWindows.titleOfSelectedItem, "None")
        XCTAssertEqual(workspace.titleOfSelectedItem, "⌘ Command+Tab")

        workspace.selectItem(withTitle: "None")
        XCTAssertTrue(workspace.sendAction(workspace.action, to: workspace.target))
        XCTAssertEqual(allWindows.titleOfSelectedItem, "None")
        XCTAssertEqual(workspace.titleOfSelectedItem, "None")
        XCTAssertEqual(sut.hotkeyBindings, HotkeyBindings(allWindows: .none, currentWorkspace: .none))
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

    func test_hotkeyBindings_swap_postsNotification() {
        let expectation = expectation(forNotification: Settings.didChangeNotification, object: sut)

        sut.setHotkeyModifier(.option, for: .allWorkspaces)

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
        XCTAssertEqual(HotkeyModifier.allCases.count, 4)
        XCTAssertTrue(HotkeyModifier.allCases.contains(.command))
        XCTAssertTrue(HotkeyModifier.allCases.contains(.option))
        XCTAssertTrue(HotkeyModifier.allCases.contains(.control))
        XCTAssertTrue(HotkeyModifier.allCases.contains(.none))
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
        sut.setHotkeyModifier(.control, for: .allWorkspaces)

        // Create a new Settings instance with same defaults
        let newSettings = Settings(defaults: testDefaults)

        XCTAssertTrue(newSettings.isEnabled)
        XCTAssertEqual(newSettings.renderStyle, .list)
        XCTAssertEqual(newSettings.sortOrder, .alphabetical)
        XCTAssertEqual(newSettings.hotkeyBindings.allWindows, .control)
        XCTAssertEqual(newSettings.hotkeyBindings.currentWorkspace, .option)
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
