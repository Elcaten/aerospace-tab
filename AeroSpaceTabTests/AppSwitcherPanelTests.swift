import AppKit
import XCTest
import AeroSpaceTabCore
@testable import AeroSpaceTabFeatures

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
            for item in items {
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

                XCTAssertFalse(item.subviews.contains { $0 is NSTextField })
            }
            XCTAssertEqual(panelContent.bounds.maxX - nextHighlightX, 10)

            let labels = boxContent.subviews.compactMap { $0 as? NSTextField }
            XCTAssertEqual(labels.map(\.stringValue), ["App 1"])
            let label = try XCTUnwrap(labels.first)
            XCTAssertEqual(label.frame.height, 16)
            XCTAssertEqual(label.frame.minY, 0)
            XCTAssertEqual(label.frame.maxY, items.first?.frame.minY)
        }
    }

    @MainActor
    func testHorizontalRowShrinksToFitTheDisplay() throws {
        var display = NSRect(x: -1470.25, y: -80, width: 1440.75, height: 900)
        let panel = AppSwitcherPanel(screenVisibleFrame: { display })
        let windows = (1...24).map { WindowInfo(windowId: $0, appName: "App \($0)", windowTitle: nil) }

        for (count, expectedWidth) in [(16, CGFloat(1364)), (17, 1440), (24, 1440)] {
            panel.setWindows(Array(windows.prefix(count)))
            panel.layoutIfNeeded()

            XCTAssertEqual(panel.frame.width, expectedWidth)
            XCTAssertTrue(display.contains(panel.frame))
            let content = try switcherContent(in: panel)
            let items = content.subviews.filter { $0.subviews.first is NSBox }
            XCTAssertEqual(items.count, count)
            let slotWidth = (expectedWidth - 20) / CGFloat(count)
            let iconWidth = 64 * slotWidth / 84
            for (index, item) in items.enumerated() {
                let icon = try XCTUnwrap(item.subviews.compactMap { $0 as? NSImageView }.first)
                XCTAssertEqual(item.frame.minX, 10 + slotWidth * CGFloat(index), accuracy: 0.001)
                XCTAssertTrue(content.bounds.contains(item.frame))
                XCTAssertEqual(icon.frame.width, iconWidth, accuracy: 0.001)
                XCTAssertEqual(icon.frame.height, iconWidth, accuracy: 0.001)
                XCTAssertEqual(icon.frame.midX, item.bounds.midX, accuracy: 0.001)
            }
        }

        display = NSRect(x: 0, y: 0, width: 2560, height: 1440)
        panel.setWindows(windows)
        XCTAssertEqual(panel.frame.width, 2036)
        XCTAssertTrue(display.contains(panel.frame))
    }

    @MainActor
    func testHorizontalPanelRefitsAsSearchChanges() throws {
        let panel = AppSwitcherPanel(screenVisibleFrame: { NSRect(x: 0, y: 0, width: 220, height: 600) })
        let safari = WindowInfo(windowId: 1, appName: "Safari", windowTitle: "Start Page")
        let windows = [safari] + (2...5).map { WindowInfo(windowId: $0, appName: "App \($0)", windowTitle: nil) }
        panel.setWindows(windows)
        panel.layoutIfNeeded()

        let content = try switcherContent(in: panel)
        let title = try XCTUnwrap(content.subviews.compactMap { $0 as? NSTextField }.first)
        let firstIconWidth = {
            let item = content.subviews.first { $0.subviews.first is NSBox }
            return item?.subviews.compactMap { $0 as? NSImageView }.first?.frame.width
        }
        XCTAssertEqual(panel.frame.width, 220)
        XCTAssertEqual(try XCTUnwrap(firstIconWidth()), 64 * 40 / 84, accuracy: 0.001)

        panel.handleCharacterInput("Safari")
        panel.layoutIfNeeded()

        XCTAssertEqual(panel.windows, [safari])
        XCTAssertEqual(panel.frame.width, 104)
        XCTAssertEqual(panel.frame.height, 148)
        XCTAssertEqual(firstIconWidth(), 64)
        XCTAssertEqual(title.stringValue, "Start Page")

        panel.handleCharacterInput("xyz")

        XCTAssertTrue(panel.windows.isEmpty)
        XCTAssertTrue(title.isHidden)
        XCTAssertEqual(panel.frame.width, 220)

        panel.clearSearch()
        panel.layoutIfNeeded()

        XCTAssertEqual(panel.windows, windows)
        XCTAssertEqual(panel.frame.width, 220)
        XCTAssertEqual(try XCTUnwrap(firstIconWidth()), 64 * 40 / 84, accuracy: 0.001)
        XCTAssertFalse(title.isHidden)
    }

    @MainActor
    func testSelectedTitleMovesAndStaysInsideThePanel() throws {
        let panel = AppSwitcherPanel(screenVisibleFrame: { nil })
        let longTitle = String(repeating: "Long window title ", count: 10)
        let windows = [
            WindowInfo(windowId: 1, appName: "Safari", windowTitle: "A descriptive first window title"),
            WindowInfo(windowId: 2, appName: "Terminal", windowTitle: nil),
            WindowInfo(windowId: 3, appName: "Mail", windowTitle: longTitle),
            WindowInfo(windowId: 4, appName: "Notes", windowTitle: "A descriptive last window title")
        ]
        panel.setWindows(windows)
        panel.layoutIfNeeded()

        let panelFrame = panel.frame
        let content = try switcherContent(in: panel)
        let title = try XCTUnwrap(content.subviews.compactMap { $0 as? NSTextField }.first)
        XCTAssertEqual(title.stringValue, windows[0].windowTitle)
        XCTAssertEqual(title.frame.minX, 4)
        XCTAssertGreaterThan(title.frame.width, 84)

        panel.selectNext()

        XCTAssertEqual(title.stringValue, "Terminal")
        XCTAssertEqual(title.frame.midX, 136)

        XCTAssertTrue(panel.selectIndex(2))
        XCTAssertEqual(title.stringValue, longTitle)
        XCTAssertEqual(title.lineBreakMode, .byTruncatingTail)
        XCTAssertEqual(title.frame.width, panelFrame.width - 8)
        XCTAssertLessThan(title.frame.width, title.intrinsicContentSize.width)

        panel.selectPrevious()
        XCTAssertEqual(title.stringValue, "Terminal")
        XCTAssertTrue(panel.selectIndex(3))
        XCTAssertEqual(title.stringValue, windows[3].windowTitle)
        XCTAssertEqual(title.frame.maxX, panelFrame.width - 4)
        XCTAssertEqual(panel.frame, panelFrame)

        panel.setWindows(windows, renderStyle: .list)
        XCTAssertTrue(title.isHidden)
    }

    @MainActor
    func testCrowdedRowFitsBadgesWithoutOverlap() throws {
        let panel = AppSwitcherPanel(screenVisibleFrame: { NSRect(x: 0, y: 0, width: 200, height: 600) })
        let workspaceName = "A long workspace name"
        let windows = (1...10).map {
            WindowInfo(windowId: $0, appName: "App \($0)", windowTitle: nil, workspace: workspaceName)
        }

        for (count, showsNumber, showsWorkspace) in [(3, true, true), (6, true, false), (10, false, false)] {
            panel.setWindows(Array(windows.prefix(count)))
            panel.layoutIfNeeded()

            let content = try switcherContent(in: panel)
            let item = try XCTUnwrap(content.subviews.first { $0.subviews.first is NSBox })
            let labels = item.subviews.compactMap { $0.subviews.first as? NSTextField }
            let number = try XCTUnwrap(labels.first { $0.stringValue == "1" }?.superview)
            let workspaceLabel = try XCTUnwrap(labels.first { $0.stringValue == workspaceName })
            let workspace = try XCTUnwrap(workspaceLabel.superview)
            XCTAssertEqual(number.isHidden, !showsNumber)
            XCTAssertEqual(workspace.isHidden, !showsWorkspace)

            if showsNumber {
                XCTAssertTrue(item.bounds.contains(number.frame))
            }
            if showsWorkspace {
                XCTAssertTrue(item.bounds.contains(workspace.frame))
                XCTAssertLessThan(workspace.frame.maxX, number.frame.minX)
                XCTAssertLessThan(workspace.frame.width, workspaceLabel.intrinsicContentSize.width)
                XCTAssertEqual(workspaceLabel.lineBreakMode, .byTruncatingTail)
            }
        }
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

    @MainActor
    private func switcherContent(in panel: AppSwitcherPanel) throws -> NSView {
        let contentBox = try XCTUnwrap(panel.contentView?.subviews.first as? NSBox)
        return try XCTUnwrap(contentBox.contentView)
    }
}
