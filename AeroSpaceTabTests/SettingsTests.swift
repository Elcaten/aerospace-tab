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

    // MARK: - Persistence Across Instances Tests

    func test_settings_persistAcrossInstances() {
        sut.isEnabled = true
        sut.renderStyle = .list

        // Create a new Settings instance with same defaults
        let newSettings = Settings(defaults: testDefaults)

        XCTAssertTrue(newSettings.isEnabled)
        XCTAssertEqual(newSettings.renderStyle, .list)
    }

    // MARK: - Shared Instance Tests

    func test_shared_returnsSameInstance() {
        let instance1 = Settings.shared
        let instance2 = Settings.shared

        XCTAssertTrue(instance1 === instance2)
    }
}
