import AppKit
import XCTest
import AeroSpaceTabCore
import AeroSpaceTabFeatures

final class AppSwitcherPanelTests: XCTestCase {
    @MainActor
    func testHorizontalPanelWidthFitsItemsWithEqualPadding() throws {
        let panel = AppSwitcherPanel()
        let windows = (1...4).map { WindowInfo(windowId: $0, appName: "App \($0)", windowTitle: nil) }
        let expectedWidths: [CGFloat] = [104, 188, 272, 356]

        for (index, expectedWidth) in expectedWidths.enumerated() {
            let count = index + 1
            panel.setWindows(Array(windows.prefix(count)), renderStyle: .horizontal)
            panel.layoutIfNeeded()

            XCTAssertEqual(panel.frame.width, expectedWidth, "\(count) items")

            let panelContent = try XCTUnwrap(panel.contentView)
            let contentBox = try XCTUnwrap(panelContent.subviews.first as? NSBox)
            let boxContent = try XCTUnwrap(contentBox.contentView)
            let items = boxContent.subviews.filter { $0.subviews.first is NSBox }
            for item in items {
                let iconView = try XCTUnwrap(item.subviews.first { $0 is NSImageView })
                XCTAssertEqual(iconView.frame.size, NSSize(width: 64, height: 64))
            }
            let firstItem = try XCTUnwrap(items.first)
            let lastItem = try XCTUnwrap(items.last)
            let firstFrame = firstItem.convert(firstItem.bounds, to: panelContent)
            let lastFrame = lastItem.convert(lastItem.bounds, to: panelContent)

            XCTAssertEqual(firstFrame.minX, 16, "Left padding for \(count) items")
            XCTAssertEqual(
                panelContent.bounds.maxX - lastFrame.maxX,
                16,
                "Right padding for \(count) items"
            )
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

        XCTAssertEqual(panel.frame.width, 104)

        panel.clearSearch()

        XCTAssertEqual(panel.frame.width, 188)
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
