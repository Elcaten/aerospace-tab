import AppKit
import XCTest
import AeroSpaceTabCore
import AeroSpaceTabFeatures

final class AppSwitcherPanelTests: XCTestCase {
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
