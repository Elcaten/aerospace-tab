import AppKit
import XCTest
import AeroSpaceTabCore
import AeroSpaceTabFeatures

final class AppSwitcherPanelTests: XCTestCase {
    @MainActor
    func testHorizontalPanelWidthFitsItems() {
        let panel = AppSwitcherPanel()
        let windows = (1...4).map { WindowInfo(windowId: $0, appName: "App \($0)", windowTitle: nil) }
        let expectedWidths: [CGFloat] = [96, 172, 248, 324]

        for (index, expectedWidth) in expectedWidths.enumerated() {
            let count = index + 1
            panel.setWindows(Array(windows.prefix(count)), renderStyle: .horizontal)

            XCTAssertEqual(panel.frame.width, expectedWidth, "\(count) items")
        }
    }

    @MainActor
    func testHorizontalPanelWidthFitsSearchResults() {
        let panel = AppSwitcherPanel()
        panel.setWindows([
            WindowInfo(windowId: 1, appName: "Safari", windowTitle: "Start Page"),
            WindowInfo(windowId: 2, appName: "Terminal", windowTitle: "Shell")
        ], renderStyle: .horizontal)

        panel.filterWindows(with: "Safari")

        XCTAssertEqual(panel.frame.width, 96)

        panel.clearSearch()

        XCTAssertEqual(panel.frame.width, 172)
    }

    @MainActor
    func testSelectionMovesBorderlessHighlightInBothStyles() throws {
        let panel = AppSwitcherPanel()
        let windows = [
            WindowInfo(windowId: 1, appName: "Safari", windowTitle: "Start Page"),
            WindowInfo(windowId: 2, appName: "Terminal", windowTitle: "Shell")
        ]

        for style in RenderStyle.allCases {
            panel.setWindows(windows, renderStyle: style)

            let contentBox = try XCTUnwrap(panel.contentView?.subviews.first as? NSBox)
            let contentView = try XCTUnwrap(contentBox.contentView)
            let selectionBoxes = contentView.subviews.compactMap { item in
                item.subviews.first as? NSBox
            }

            XCTAssertEqual(selectionBoxes.map(\.borderWidth), [0, 0], "\(style)")
            XCTAssertEqual(selectionBoxes.map(\.isHidden), [false, true], "\(style)")

            panel.selectNext()

            XCTAssertEqual(selectionBoxes.map(\.isHidden), [true, false], "\(style)")
        }
    }
}
