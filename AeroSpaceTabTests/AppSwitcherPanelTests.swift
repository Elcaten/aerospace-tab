import AppKit
import XCTest
import AeroSpaceTabCore
import AeroSpaceTabFeatures

final class AppSwitcherPanelTests: XCTestCase {
    @MainActor
    func testHorizontalPanelUsesIconRelativeDimensions() throws {
        let panel = AppSwitcherPanel()
        let windows = (1...4).map { WindowInfo(windowId: $0, appName: "App \($0)", windowTitle: nil) }
        let expectedWidths: [CGFloat] = [104, 188, 272, 356]

        for (index, expectedWidth) in expectedWidths.enumerated() {
            let count = index + 1
            panel.setWindows(Array(windows.prefix(count)), renderStyle: .horizontal)
            panel.layoutIfNeeded()

            XCTAssertEqual(panel.frame.width, expectedWidth, "\(count) items")
            XCTAssertEqual(panel.frame.height, 116)

            let panelContent = try XCTUnwrap(panel.contentView)
            let contentBox = try XCTUnwrap(panelContent.subviews.first as? NSBox)
            XCTAssertEqual(contentBox.cornerRadius, 19.2, accuracy: 0.001)
            let boxContent = try XCTUnwrap(contentBox.contentView)
            let items = boxContent.subviews.filter { $0.subviews.first is NSBox }
            XCTAssertEqual(items.count, count)
            var nextHighlightX: CGFloat = 10
            for (item, window) in zip(items, windows) {
                let iconView = try XCTUnwrap(item.subviews.first { $0 is NSImageView })
                XCTAssertEqual(iconView.frame.size, NSSize(width: 64, height: 64))

                let highlight = try XCTUnwrap(item.subviews.first as? NSBox)
                XCTAssertEqual(highlight.cornerRadius, 7.68, accuracy: 0.001)
                let highlightFrame = highlight.convert(highlight.bounds, to: panelContent)
                XCTAssertEqual(highlightFrame.size, NSSize(width: 84, height: 84))
                XCTAssertEqual(highlight.frame.midX, iconView.frame.midX)
                XCTAssertEqual(highlight.frame.midY, iconView.frame.midY)
                XCTAssertEqual(highlightFrame.minX, nextHighlightX)
                XCTAssertEqual(panelContent.bounds.maxY - highlightFrame.maxY, 16)
                nextHighlightX = highlightFrame.maxX

                let label = try XCTUnwrap(item.subviews.compactMap { $0 as? NSTextField }.first {
                    $0.stringValue == window.appName
                })
                let labelFrame = label.convert(label.bounds, to: panelContent)
                XCTAssertEqual(labelFrame.height, 16)
                XCTAssertEqual(labelFrame.minY, 0)
                XCTAssertEqual(labelFrame.maxY, highlightFrame.minY)
            }
            XCTAssertEqual(panelContent.bounds.maxX - nextHighlightX, 10)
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
        XCTAssertEqual(panel.frame.height, 148)

        panel.clearSearch()

        XCTAssertEqual(panel.frame.width, 188)
        XCTAssertEqual(panel.frame.height, 116)
    }

    @MainActor
    func testBadgeTextIsCenteredInBothStyles() throws {
        let panel = AppSwitcherPanel()
        let windows = [
            WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil, workspace: "A"),
            WindowInfo(windowId: 2, appName: "Terminal", windowTitle: nil, workspace: "Dev")
        ]

        for style in RenderStyle.allCases {
            panel.setWindows(windows, renderStyle: style)
            panel.layoutIfNeeded()

            let contentBox = try XCTUnwrap(panel.contentView?.subviews.first as? NSBox)
            let contentView = try XCTUnwrap(contentBox.contentView)
            let items = contentView.subviews.filter { $0.subviews.first is NSBox }
            XCTAssertEqual(items.count, 2)

            for (item, expectedTexts) in zip(items, [["1", "A"], ["2", "Dev"]]) {
                let badgeLabels = item.subviews.compactMap { view in
                    (view as? NSTextField) ?? (view.subviews.first as? NSTextField)
                }
                for text in expectedTexts {
                    let label = try XCTUnwrap(badgeLabels.first { $0.stringValue == text })
                    let badge = try XCTUnwrap(label.superview === item ? label : label.superview)
                    let labelFrame = label.convert(label.bounds, to: badge)
                    let message = "\(style), badge \(text)"

                    XCTAssertEqual(label.alignment, .center, message)
                    XCTAssertEqual(labelFrame.width, badge.bounds.width, message)
                    XCTAssertEqual(labelFrame.height, label.intrinsicContentSize.height, message)
                    XCTAssertEqual(labelFrame.midY, badge.bounds.midY, message)
                }
            }
        }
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
            if style == .list {
                XCTAssertEqual(contentBox.cornerRadius, 12)
                XCTAssertEqual(panel.frame.size, NSSize(width: 400, height: 116))
            }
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
