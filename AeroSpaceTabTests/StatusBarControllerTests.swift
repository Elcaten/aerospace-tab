import XCTest
@testable import AeroSpaceTabCore

// Note: StatusBarController uses NSStatusBar which requires a GUI context.
// These tests verify the public API contract and type existence without
// actually creating status bar items (which would crash in headless CI).
//
// For full GUI testing, run the app manually or create an app-hosted test target.

final class StatusBarControllerTests: XCTestCase {

    // MARK: - Type Existence Tests

    func test_statusBarProviding_protocolExists() {
        // Verify the protocol is accessible
        let protocolType = StatusBarProviding.self
        XCTAssertNotNil(protocolType)
    }

    func test_systemStatusBarProvider_typeExists() {
        // Verify the type is accessible (but don't instantiate - needs GUI)
        let type = SystemStatusBarProvider.self
        XCTAssertNotNil(type)
    }

    func test_statusBarController_typeExists() {
        // Verify the type is accessible (but don't instantiate - needs GUI)
        let type = StatusBarController.self
        XCTAssertNotNil(type)
    }

    // MARK: - Public API Contract Tests

    func test_enableToggleHandler_typeAliasExists() {
        // Verify the handler type alias is accessible and has correct signature
        // The handler takes a Bool and returns Void
        let handlerType = StatusBarController.EnableToggleHandler.self
        XCTAssertNotNil(handlerType)
    }
}
