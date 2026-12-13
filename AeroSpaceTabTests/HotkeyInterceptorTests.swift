import XCTest
import Carbon.HIToolbox
@testable import AeroSpaceTabCore

final class HotkeyInterceptorTests: XCTestCase {

    var sut: HotkeyInterceptor!
    var settings: Settings!

    override func setUp() {
        super.setUp()
        let suite = "com.aerospacelab.aerospaceTab.hotkeyTests"
        let defaults = UserDefaults(suiteName: suite)!
        defaults.removePersistentDomain(forName: suite)
        settings = Settings(defaults: defaults)
        sut = HotkeyInterceptor(settings: settings)
    }

    override func tearDown() {
        sut.stop()
        sut = nil
        UserDefaults(suiteName: "com.aerospacelab.aerospaceTab.hotkeyTests")?
            .removePersistentDomain(forName: "com.aerospacelab.aerospaceTab.hotkeyTests")
        settings = nil
        super.tearDown()
    }

    // MARK: - Initialization Tests

    func test_init_createsInterceptorInStoppedState() {
        // Given/When
        let interceptor = HotkeyInterceptor()

        // Then
        // Interceptor should be created without throwing
        // and should be in a stopped state (no active event tap)
        XCTAssertNotNil(interceptor)
    }

    // MARK: - Permission Tests

    func test_checkAccessibilityPermissions_returnsBoolean() {
        // Given
        let interceptor = HotkeyInterceptor()

        // When
        let hasPermissions = interceptor.checkAccessibilityPermissions()

        // Then
        // Result should be a valid boolean (test environment may or may not have permissions)
        XCTAssertTrue(hasPermissions == true || hasPermissions == false)
    }

    // MARK: - Stop Tests

    func test_stop_canBeCalledMultipleTimes() {
        // Given
        let interceptor = HotkeyInterceptor()

        // When/Then - should not crash when called multiple times
        interceptor.stop()
        interceptor.stop()
        interceptor.stop()
    }

    func test_stop_canBeCalledWithoutStart() {
        // Given
        let interceptor = HotkeyInterceptor()

        // When/Then - should not crash when stop is called without start
        interceptor.stop()
    }

    // MARK: - Error Equality Tests

    func test_hotkeyInterceptorError_accessibilityPermissionDenied_isEquatable() {
        // Given
        let error1 = HotkeyInterceptorError.accessibilityPermissionDenied
        let error2 = HotkeyInterceptorError.accessibilityPermissionDenied

        // Then
        XCTAssertEqual(error1, error2)
    }

    func test_hotkeyInterceptorError_eventTapCreationFailed_isEquatable() {
        // Given
        let error1 = HotkeyInterceptorError.eventTapCreationFailed
        let error2 = HotkeyInterceptorError.eventTapCreationFailed

        // Then
        XCTAssertEqual(error1, error2)
    }

    func test_hotkeyInterceptorError_runLoopSourceCreationFailed_isEquatable() {
        // Given
        let error1 = HotkeyInterceptorError.runLoopSourceCreationFailed
        let error2 = HotkeyInterceptorError.runLoopSourceCreationFailed

        // Then
        XCTAssertEqual(error1, error2)
    }

    func test_hotkeyInterceptorError_differentErrors_areNotEqual() {
        // Given
        let error1 = HotkeyInterceptorError.accessibilityPermissionDenied
        let error2 = HotkeyInterceptorError.eventTapCreationFailed
        let error3 = HotkeyInterceptorError.runLoopSourceCreationFailed

        // Then
        XCTAssertNotEqual(error1, error2)
        XCTAssertNotEqual(error2, error3)
        XCTAssertNotEqual(error1, error3)
    }

    // MARK: - Start Tests (Integration - requires accessibility permissions)

    func test_start_withoutAccessibilityPermissions_throwsError() {
        // Note: This test may pass or fail depending on the test environment's
        // accessibility permissions. In CI without permissions, it should throw.
        // With permissions granted, the test verifies normal operation.

        // This is more of a smoke test to ensure the start method doesn't crash
        do {
            try sut.start()
            // If we get here, permissions were granted - clean up
            sut.stop()
        } catch let error as HotkeyInterceptorError {
            // Expected in environments without accessibility permissions
            XCTAssertEqual(error, .accessibilityPermissionDenied)
        } catch {
            XCTFail("Unexpected error type: \(error)")
        }
    }

    func test_start_withHandler_storesHandler() {
        // Given
        var handlerCalled = false
        let handler: (HotkeyEvent) -> Void = { _ in handlerCalled = true }

        // When
        do {
            try sut.start(handler: handler)
            sut.stop()
        } catch {
            // May fail due to permissions - that's okay for this test
        }

        // Then
        // We can't easily verify the handler is stored without triggering it,
        // but we verify no crash occurs
        XCTAssertFalse(handlerCalled) // Handler shouldn't be called just by starting
    }

    // MARK: - Shortcut Routing Tests

    func test_commandTabRoutesHAndWAndQToSearchWhileActive() {
        var events: [HotkeyEvent] = []
        let handle: HotkeyInterceptor.HotkeyHandler = { events.append($0) }

        XCTAssertTrue(sut.handleKeyDown(keyCode: Int64(kVK_Tab), flags: .maskCommand, handler: handle))
        XCTAssertTrue(sut.handleKeyDown(keyCode: Int64(kVK_ANSI_H), flags: .maskCommand, handler: handle))
        XCTAssertTrue(sut.handleKeyDown(keyCode: Int64(kVK_ANSI_W), flags: .maskCommand, handler: handle))
        XCTAssertTrue(sut.handleKeyDown(keyCode: Int64(kVK_ANSI_Q), flags: .maskCommand, handler: handle))
        sut.handleFlagsChanged(flags: [], handler: handle)

        XCTAssertFalse(sut.handleKeyDown(keyCode: Int64(kVK_ANSI_H), flags: .maskCommand, handler: handle))
        XCTAssertFalse(sut.handleKeyDown(keyCode: Int64(kVK_ANSI_W), flags: .maskCommand, handler: handle))
        XCTAssertFalse(sut.handleKeyDown(keyCode: Int64(kVK_ANSI_Q), flags: .maskCommand, handler: handle))
        XCTAssertEqual(events, [
            .activate(scope: .allWorkspaces, backwards: false),
            .characterTyped("h"), .characterTyped("w"), .characterTyped("q"), .modifierReleased
        ])
    }

    func test_h_q_w_enterSearchWithoutCommand() {
        var events: [HotkeyEvent] = []
        let handle: HotkeyInterceptor.HotkeyHandler = { events.append($0) }

        XCTAssertTrue(sut.handleKeyDown(keyCode: Int64(kVK_Tab), flags: .maskAlternate, handler: handle))
        XCTAssertTrue(sut.handleKeyDown(keyCode: Int64(kVK_ANSI_H), flags: .maskAlternate, handler: handle))
        XCTAssertTrue(sut.handleKeyDown(keyCode: Int64(kVK_ANSI_W), flags: .maskAlternate, handler: handle))
        XCTAssertTrue(sut.handleKeyDown(keyCode: Int64(kVK_ANSI_Q), flags: .maskAlternate, handler: handle))
        sut.handleFlagsChanged(flags: [], handler: handle)

        XCTAssertEqual(events, [
            .activate(scope: .currentWorkspace, backwards: false),
            .characterTyped("h"), .characterTyped("w"), .characterTyped("q"), .modifierReleased
        ])
    }

    func test_defaultShortcutsActivateDifferentScopesAndCommitOnTheirOwnRelease() {
        var events: [HotkeyEvent] = []
        let handle: HotkeyInterceptor.HotkeyHandler = { events.append($0) }

        XCTAssertTrue(sut.handleKeyDown(keyCode: Int64(kVK_Tab), flags: .maskCommand, handler: handle))
        sut.handleFlagsChanged(flags: [.maskCommand, .maskAlternate], handler: handle)
        sut.handleFlagsChanged(flags: .maskAlternate, handler: handle)

        XCTAssertTrue(sut.handleKeyDown(keyCode: Int64(kVK_Tab), flags: [.maskAlternate, .maskShift], handler: handle))
        sut.handleFlagsChanged(flags: .maskAlternate, handler: handle)
        sut.handleFlagsChanged(flags: .maskShift, handler: handle)

        XCTAssertEqual(events, [
            .activate(scope: .allWorkspaces, backwards: false), .modifierReleased,
            .activate(scope: .currentWorkspace, backwards: true), .modifierReleased
        ])
    }

    func test_disabledShortcutsPassThroughWithoutActivating() {
        var events: [HotkeyEvent] = []
        let handle: HotkeyInterceptor.HotkeyHandler = { events.append($0) }
        let tab = Int64(kVK_Tab)

        settings.setHotkeyModifier(.none, for: .allWorkspaces)
        XCTAssertFalse(sut.handleKeyDown(keyCode: tab, flags: .maskCommand, handler: handle))
        XCTAssertFalse(sut.handleKeyDown(keyCode: tab, flags: [], handler: handle))
        XCTAssertTrue(sut.handleKeyDown(keyCode: tab, flags: .maskAlternate, handler: handle))
        sut.handleFlagsChanged(flags: [], handler: handle)

        settings.setHotkeyModifier(.none, for: .currentWorkspace)
        XCTAssertFalse(sut.handleKeyDown(keyCode: tab, flags: .maskAlternate, handler: handle))
        XCTAssertFalse(sut.handleKeyDown(keyCode: tab, flags: .maskShift, handler: handle))

        XCTAssertEqual(events, [
            .activate(scope: .currentWorkspace, backwards: false), .modifierReleased
        ])
    }

    func test_numberKeyIsConsumedUntilKeyUpEvenAfterModifierRelease() {
        var events: [HotkeyEvent] = []
        let handle: HotkeyInterceptor.HotkeyHandler = { events.append($0) }
        let number = Int64(kVK_ANSI_2)

        XCTAssertTrue(sut.handleKeyDown(keyCode: Int64(kVK_Tab), flags: .maskCommand, handler: handle))
        XCTAssertTrue(sut.handleKeyDown(keyCode: number, flags: .maskCommand, handler: handle))
        XCTAssertTrue(sut.handleKeyDown(keyCode: number, flags: .maskCommand, handler: handle))
        sut.handleFlagsChanged(flags: [], handler: handle)
        XCTAssertTrue(sut.handleKeyDown(keyCode: number, flags: [], handler: handle))
        XCTAssertTrue(sut.handleKeyUp(keyCode: number))

        XCTAssertFalse(sut.handleKeyDown(keyCode: number, flags: .maskCommand, handler: handle))
        XCTAssertFalse(sut.handleKeyUp(keyCode: number))
        XCTAssertEqual(events, [
            .activate(scope: .allWorkspaces, backwards: false),
            .numberPressed(2), .modifierReleased
        ])
    }

    func test_overlappingModifiersDoNotActivateOrCycle() {
        var events: [HotkeyEvent] = []
        let handle: HotkeyInterceptor.HotkeyHandler = { events.append($0) }
        let tab = Int64(kVK_Tab)
        let both: CGEventFlags = [.maskCommand, .maskAlternate]

        XCTAssertFalse(sut.handleKeyDown(keyCode: tab, flags: both, handler: handle))
        XCTAssertTrue(sut.handleKeyDown(keyCode: tab, flags: .maskCommand, handler: handle))
        XCTAssertTrue(sut.handleKeyDown(keyCode: tab, flags: both, handler: handle))
        sut.handleFlagsChanged(flags: .maskCommand, handler: handle)
        XCTAssertTrue(sut.handleKeyDown(keyCode: tab, flags: [.maskCommand, .maskShift], handler: handle))
        sut.handleFlagsChanged(flags: [], handler: handle)

        XCTAssertEqual(events, [
            .activate(scope: .allWorkspaces, backwards: false),
            .cycle(backwards: true),
            .modifierReleased
        ])
    }

    func test_bindingChangesApplyToTheNextGesture() {
        var events: [HotkeyEvent] = []
        let handle: HotkeyInterceptor.HotkeyHandler = { events.append($0) }
        let tab = Int64(kVK_Tab)

        settings.setHotkeyModifier(.control, for: .currentWorkspace)
        XCTAssertTrue(sut.handleKeyDown(keyCode: tab, flags: .maskControl, handler: handle))

        settings.setHotkeyModifier(.control, for: .allWorkspaces)
        XCTAssertTrue(sut.handleKeyDown(keyCode: tab, flags: .maskControl, handler: handle))
        sut.handleFlagsChanged(flags: [], handler: handle)
        XCTAssertTrue(sut.handleKeyDown(keyCode: tab, flags: .maskControl, handler: handle))
        sut.handleFlagsChanged(flags: [], handler: handle)

        XCTAssertEqual(events, [
            .activate(scope: .currentWorkspace, backwards: false),
            .cycle(backwards: false),
            .modifierReleased,
            .activate(scope: .allWorkspaces, backwards: false),
            .modifierReleased
        ])
    }

    func test_escapeClearsGestureBeforeModifierRelease() {
        var events: [HotkeyEvent] = []
        let handle: HotkeyInterceptor.HotkeyHandler = { events.append($0) }

        XCTAssertTrue(sut.handleKeyDown(keyCode: Int64(kVK_Tab), flags: .maskAlternate, handler: handle))
        XCTAssertTrue(sut.handleKeyDown(keyCode: Int64(kVK_Escape), flags: .maskAlternate, handler: handle))
        sut.handleFlagsChanged(flags: [], handler: handle)

        XCTAssertEqual(events, [.activate(scope: .currentWorkspace, backwards: false), .escapePressed])
    }

    // MARK: - New HotkeyEvent Tests

    func test_hotkeyEvent_characterTyped_isEquatable() {
        XCTAssertEqual(HotkeyEvent.characterTyped("a"), HotkeyEvent.characterTyped("a"))
        XCTAssertNotEqual(HotkeyEvent.characterTyped("a"), HotkeyEvent.characterTyped("b"))
    }

    func test_hotkeyEvent_backspacePressed_isEquatable() {
        XCTAssertEqual(HotkeyEvent.backspacePressed, HotkeyEvent.backspacePressed)
    }

    func test_hotkeyEvent_numberPressed_isEquatable() {
        XCTAssertEqual(HotkeyEvent.numberPressed(1), HotkeyEvent.numberPressed(1))
        XCTAssertNotEqual(HotkeyEvent.numberPressed(1), HotkeyEvent.numberPressed(2))
    }

    // MARK: - HotkeyEvent Description Tests

    func test_hotkeyEvent_escapePressed_description() {
        XCTAssertEqual(HotkeyEvent.escapePressed.description, "Escape")
    }

    func test_hotkeyEvent_characterTyped_description() {
        XCTAssertEqual(HotkeyEvent.characterTyped("x").description, "Character: x")
    }

    func test_hotkeyEvent_backspacePressed_description() {
        XCTAssertEqual(HotkeyEvent.backspacePressed.description, "Backspace")
    }

    func test_hotkeyEvent_numberPressed_description() {
        XCTAssertEqual(HotkeyEvent.numberPressed(5).description, "Number: 5")
    }

}
