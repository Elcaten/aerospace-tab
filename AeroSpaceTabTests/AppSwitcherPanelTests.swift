import AppKit
import XCTest
import AeroSpaceTabCore
@testable import AeroSpaceTabFeatures

final class AppSwitcherPanelTests: XCTestCase {
    private let iconSize = HorizontalLayout.iconSize
    private var screenMargin: CGFloat { iconSize * 0.15 }
    private var sidePadding: CGFloat { screenMargin.rounded() }
    private var slotWidth: CGFloat { iconSize + 2 * HorizontalLayout.highlightPadding }

    @MainActor
    func testPanelShadowFollowsLayoutChanges() {
        let panel = AppSwitcherPanel(screenVisibleFrame: { nil })
        let windows = [WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil)]

        XCTAssertFalse(panel.hasShadow)

        panel.setWindows(windows, renderStyle: .horizontal)
        XCTAssertFalse(panel.hasShadow)

        panel.setWindows(windows, renderStyle: .list)
        XCTAssertTrue(panel.hasShadow)

        panel.setWindows(windows, renderStyle: .horizontal)
        XCTAssertFalse(panel.hasShadow)
    }

    @MainActor
    func testBackgroundMaskFollowsBothLayoutsAndSearchResizes() throws {
        let panel = AppSwitcherPanel(screenVisibleFrame: { nil })
        let background = try XCTUnwrap(panel.contentView as? NSVisualEffectView)
        let contentBox = try switcherContentBox(in: panel)
        let windows = [
            WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil),
            WindowInfo(windowId: 2, appName: "Terminal", windowTitle: nil)
        ]

        XCTAssertEqual(background.material, .hudWindow)
        XCTAssertEqual(background.blendingMode, .behindWindow)
        XCTAssertEqual(background.state, .active)
        XCTAssertEqual(contentBox.fillColor, .clear)

        for style in RenderStyle.allCases {
            panel.setWindows(windows, renderStyle: style)
            let originalSize = panel.frame.size
            XCTAssertEqual(background.maskImage?.size, originalSize)

            panel.filterWindows(with: "no match")
            XCTAssertNotEqual(panel.frame.size, originalSize)
            XCTAssertEqual(background.maskImage?.size, panel.frame.size)

            panel.clearSearch()
            XCTAssertEqual(background.maskImage?.size, originalSize)
        }
    }

    @MainActor
    func testHorizontalPanelUsesIconRelativeDimensions() throws {
        let panel = AppSwitcherPanel(screenVisibleFrame: { nil })
        let windows = (1...4).map { WindowInfo(windowId: $0, appName: "App \($0)", windowTitle: nil) }
        let topPadding = HorizontalLayout.topPadding

        for count in 1...windows.count {
            let expectedWidth = ceil(slotWidth * CGFloat(count) + 2 * sidePadding)
            panel.setWindows(Array(windows.prefix(count)), renderStyle: .horizontal)
            panel.layoutIfNeeded()

            XCTAssertEqual(panel.frame.width, expectedWidth, "\(count) items")
            XCTAssertEqual(panel.frame.height, ceil(slotWidth + HorizontalLayout.titleHeight + topPadding))

            let panelContent = try XCTUnwrap(panel.contentView)
            let contentBox = try switcherContentBox(in: panel)
            XCTAssertEqual(
                contentBox.cornerRadius, HorizontalLayout.panelCornerRadius, accuracy: 0.001)
            let boxContent = try XCTUnwrap(contentBox.contentView)
            let items = horizontalItems(in: boxContent)
            XCTAssertEqual(items.count, count)
            var nextItemX = sidePadding
            for item in items {
                let iconView = try XCTUnwrap(item.subviews.first { $0 is NSImageView })
                XCTAssertEqual(iconView.frame.size, NSSize(width: iconSize, height: iconSize))

                let itemFrame = item.convert(item.bounds, to: panelContent)
                XCTAssertEqual(itemFrame.size, NSSize(width: slotWidth, height: slotWidth))
                XCTAssertEqual(item.bounds.midX, iconView.frame.midX)
                XCTAssertEqual(item.bounds.midY, iconView.frame.midY)
                XCTAssertEqual(itemFrame.minX, nextItemX)
                XCTAssertEqual(panelContent.bounds.maxY - itemFrame.maxY,
                               ceil(slotWidth + topPadding) - slotWidth)
                nextItemX = itemFrame.maxX

                XCTAssertFalse(item.subviews.contains { $0 is NSTextField })
            }
            XCTAssertEqual(panelContent.bounds.maxX - nextItemX,
                           expectedWidth - slotWidth * CGFloat(count) - sidePadding)

            let labels = boxContent.subviews.compactMap { $0 as? NSTextField }
            XCTAssertEqual(labels.map(\.stringValue), ["App 1"])
            let label = try XCTUnwrap(labels.first)
            let titleRowHeight = try XCTUnwrap(items.first).frame.minY
            let textHeight = ceil(try XCTUnwrap(label.cell).cellSize.height)
            XCTAssertEqual(titleRowHeight, HorizontalLayout.titleHeight)
            XCTAssertEqual(label.frame.height, min(textHeight, titleRowHeight))
            XCTAssertEqual(label.frame.midY, titleRowHeight / 2)
        }
    }

    @MainActor
    func testHorizontalRowKeepsScreenMarginsWhenItShrinks() throws {
        let preferredWidth = 4 * slotWidth + 2 * sidePadding
        let displayWidth = floor(preferredWidth + slotWidth / 2) + 2 * ceil(screenMargin)
        var display = NSRect(x: -1470.25, y: -80, width: displayWidth + 0.25, height: 900)
        let availableWidth = floor(display.maxX - screenMargin) - ceil(display.minX + screenMargin)
        let panel = AppSwitcherPanel(screenVisibleFrame: { display })
        let windows = (1...8).map { WindowInfo(windowId: $0, appName: "App \($0)", windowTitle: nil) }

        for (count, fittedWidth) in [(4, preferredWidth), (5, availableWidth), (8, availableWidth)] {
            panel.setWindows(Array(windows.prefix(count)))
            panel.layoutIfNeeded()

            XCTAssertEqual(panel.frame.width, ceil(fittedWidth))
            XCTAssertGreaterThanOrEqual(panel.frame.minX - display.minX, screenMargin)
            XCTAssertGreaterThanOrEqual(display.maxX - panel.frame.maxX, screenMargin)
            let content = try switcherContent(in: panel)
            let items = horizontalItems(in: content)
            XCTAssertEqual(items.count, count)
            let fittedSlotWidth = (fittedWidth - 2 * sidePadding) / CGFloat(count)
            let iconWidth = iconSize * fittedSlotWidth / slotWidth
            for (index, item) in items.enumerated() {
                let icon = try XCTUnwrap(item.subviews.compactMap { $0 as? NSImageView }.first)
                XCTAssertEqual(item.frame.minX, sidePadding + fittedSlotWidth * CGFloat(index), accuracy: 0.001)
                XCTAssertTrue(content.bounds.contains(item.frame))
                XCTAssertEqual(icon.frame.width, iconWidth, accuracy: 0.001)
                XCTAssertEqual(icon.frame.height, iconWidth, accuracy: 0.001)
                XCTAssertEqual(icon.frame.midX, item.bounds.midX, accuracy: 0.001)
            }
        }

        let widePreferredWidth = CGFloat(windows.count) * slotWidth + 2 * sidePadding
        display = NSRect(x: 0, y: 0, width: widePreferredWidth + 2 * ceil(screenMargin) + 100, height: 1440)
        panel.setWindows(windows)
        XCTAssertEqual(panel.frame.width, ceil(widePreferredWidth))
        XCTAssertTrue(display.contains(panel.frame))
    }

    @MainActor
    func testHorizontalPanelRefitsAsSearchChanges() throws {
        let singleWindowWidth = slotWidth + 2 * sidePadding
        let cappedWidth = ceil(singleWindowWidth + 30)
        let displayWidth = cappedWidth + 2 * ceil(screenMargin)
        let panel = AppSwitcherPanel(screenVisibleFrame: { NSRect(x: 0, y: 0, width: displayWidth, height: 600) })
        let safari = WindowInfo(windowId: 1, appName: "Safari", windowTitle: "Start Page")
        let windows = [safari] + (2...5).map { WindowInfo(windowId: $0, appName: "App \($0)", windowTitle: nil) }
        let fittedIconWidth = iconSize * (cappedWidth - 2 * sidePadding) / (CGFloat(windows.count) * slotWidth)
        panel.setWindows(windows)
        panel.layoutIfNeeded()

        let content = try switcherContent(in: panel)
        let title = try XCTUnwrap(content.subviews.compactMap { $0 as? NSTextField }.first)
        let firstIconWidth = {
            let item = self.horizontalItems(in: content).first
            return item?.subviews.compactMap { $0 as? NSImageView }.first?.frame.width
        }
        XCTAssertEqual(panel.frame.width, cappedWidth)
        XCTAssertEqual(try XCTUnwrap(firstIconWidth()), fittedIconWidth, accuracy: 0.001)

        panel.handleCharacterInput("Safari")
        panel.layoutIfNeeded()

        XCTAssertEqual(panel.windows, [safari])
        XCTAssertEqual(panel.frame.width, ceil(singleWindowWidth))
        let expectedHeight = ceil(
            slotWidth + HorizontalLayout.titleHeight + HorizontalLayout.topPadding + 32)
        XCTAssertEqual(panel.frame.height, expectedHeight)
        XCTAssertEqual(firstIconWidth(), iconSize)
        XCTAssertEqual(title.stringValue, "Start Page")

        panel.handleCharacterInput("xyz")

        XCTAssertTrue(panel.windows.isEmpty)
        XCTAssertTrue(title.isHidden)
        XCTAssertEqual(panel.frame.width, min(300, cappedWidth))

        panel.clearSearch()
        panel.layoutIfNeeded()

        XCTAssertEqual(panel.windows, windows)
        XCTAssertEqual(panel.frame.width, cappedWidth)
        XCTAssertEqual(try XCTUnwrap(firstIconWidth()), fittedIconWidth, accuracy: 0.001)
        XCTAssertFalse(title.isHidden)
    }

    @MainActor
    func testSelectedTitleMovesAndStaysInsideThePanel() throws {
        let panel = AppSwitcherPanel(screenVisibleFrame: { nil })
        let longTitle = String(repeating: "Long window title ", count: 20)
        let windows = [
            WindowInfo(windowId: 1, appName: "Safari", windowTitle: "A descriptive first window title for the active document"),
            WindowInfo(windowId: 2, appName: "Bear", windowTitle: nil),
            WindowInfo(windowId: 3, appName: "Mail", windowTitle: longTitle),
            WindowInfo(windowId: 4, appName: "Notes", windowTitle: "A descriptive last window title for the active document")
        ]
        panel.setWindows(windows)
        panel.layoutIfNeeded()

        let panelFrame = panel.frame
        let content = try switcherContent(in: panel)
        let title = try XCTUnwrap(content.subviews.compactMap { $0 as? NSTextField }.first)
        XCTAssertEqual(title.stringValue, windows[0].windowTitle)
        XCTAssertEqual(title.frame.minX, 4)
        XCTAssertGreaterThan(title.frame.width, slotWidth)

        panel.selectNext()

        XCTAssertEqual(title.stringValue, "Bear")
        XCTAssertGreaterThanOrEqual(title.frame.width, try XCTUnwrap(title.cell).cellSize.width)
        XCTAssertEqual(title.frame.midX, sidePadding + 1.5 * slotWidth)

        XCTAssertTrue(panel.selectIndex(2))
        XCTAssertEqual(title.stringValue, longTitle)
        XCTAssertEqual(title.lineBreakMode, .byTruncatingTail)
        XCTAssertEqual(title.frame.width, panelFrame.width - 8)
        XCTAssertLessThan(title.frame.width, title.intrinsicContentSize.width)

        panel.selectPrevious()
        XCTAssertEqual(title.stringValue, "Bear")
        XCTAssertTrue(panel.selectIndex(3))
        XCTAssertEqual(title.stringValue, windows[3].windowTitle)
        XCTAssertEqual(title.frame.maxX, panelFrame.width - 4)
        XCTAssertEqual(panel.frame, panelFrame)

        panel.setWindows(windows, renderStyle: .list)
        XCTAssertTrue(title.isHidden)
    }

    @MainActor
    func testCrowdedRowFitsBadgesWithoutOverlap() throws {
        let displayWidth = 180 + 2 * (sidePadding + ceil(screenMargin))
        let panel = AppSwitcherPanel(screenVisibleFrame: { NSRect(x: 0, y: 0, width: displayWidth, height: 600) })
        let workspaceName = "A long workspace name"
        let windows = (1...10).map {
            WindowInfo(windowId: $0, appName: "App \($0)", windowTitle: nil, workspace: workspaceName)
        }

        for (count, showsNumber, showsWorkspace) in [(3, true, true), (6, true, false), (10, false, false)] {
            panel.setWindows(Array(windows.prefix(count)))
            panel.layoutIfNeeded()

            let content = try switcherContent(in: panel)
            let item = try XCTUnwrap(horizontalItems(in: content).first)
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
    func testWorkspaceBadgesFollowTheSwitcherScopeInBothStyles() async throws {
        let windows = [
            WindowInfo(windowId: 1, appName: "Safari", windowTitle: "Start Page", workspace: "Dev"),
            WindowInfo(windowId: 2, appName: "Terminal", windowTitle: "Shell", workspace: "Dev")
        ]
        let client = MockAeroSpaceClient()
        client.getFocusedWorkspaceResult = .success("Dev")
        client.listWindowsInWorkspaceResult = .success(windows)
        client.listWindowsResult = .success(windows)
        var shownPanel: AppSwitcherPanel?
        let controller = AppSwitcherController(
            aerospaceClient: client,
            windowOrderTracker: WindowOrderTracker(),
            waitForPanel: { _ in },
            showPanel: { shownPanel = $0 }
        )
        let previousStyle = Settings.shared.renderStyle
        defer {
            controller.cancel()
            Settings.shared.renderStyle = previousStyle
        }

        for style in RenderStyle.allCases {
            Settings.shared.renderStyle = style
            await controller.activate(scope: .currentWorkspace)
            let panel = try XCTUnwrap(shownPanel)
            XCTAssertEqual(try visibleBadgeTexts(in: panel, style: style), [["1"], ["2"]])
            XCTAssertEqual(panel.windows.map(\.workspace), ["Dev", "Dev"])

            controller.handleCharacterInput("Terminal")
            XCTAssertEqual(try visibleBadgeTexts(in: panel, style: style), [["1"]])
            panel.clearSearch()
            XCTAssertEqual(try visibleBadgeTexts(in: panel, style: style), [["1"], ["2"]])
            controller.cancel()

            shownPanel = nil
            await controller.activate(scope: .allWorkspaces)
            XCTAssertTrue(shownPanel === panel)
            XCTAssertEqual(
                try visibleBadgeTexts(in: panel, style: style), [["1", "Dev"], ["2", "Dev"]])
            controller.handleCharacterInput("Terminal")
            XCTAssertEqual(try visibleBadgeTexts(in: panel, style: style), [["1", "Dev"]])
            controller.cancel()
        }
    }

    @MainActor
    private func visibleBadgeTexts(
        in panel: AppSwitcherPanel, style: RenderStyle
    ) throws -> [[String]] {
        panel.layoutIfNeeded()
        let content = try switcherContent(in: panel)
        let items = style == .horizontal
            ? horizontalItems(in: content)
            : content.subviews.filter { $0.subviews.first is NSBox }
        return items.map { item in
            item.subviews.filter { !$0.isHidden }.compactMap { view in
                (view.subviews.first as? NSTextField)?.stringValue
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

            let contentView = try switcherContent(in: panel)
            let items = style == .horizontal
                ? horizontalItems(in: contentView)
                : contentView.subviews.filter { $0.subviews.first is NSBox }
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
    func testBadgeBackgroundsAreFullyRounded() throws {
        let windows = [WindowInfo(windowId: 1, appName: "Safari", windowTitle: nil, workspace: "Dev")]
        let narrowScreen = NSRect(x: 0, y: 0, width: 150, height: 600)
        let layouts: [(RenderStyle, NSRect?, [String])] = [
            (.horizontal, nil, ["1", "Dev"]),
            (.horizontal, narrowScreen, ["1", "Dev"]),
            (.list, nil, ["Dev"])
        ]

        for (style, screen, expectedBadges) in layouts {
            let panel = AppSwitcherPanel(screenVisibleFrame: { screen })
            panel.setWindows(windows, renderStyle: style)
            panel.layoutIfNeeded()

            let content = try switcherContent(in: panel)
            let items = style == .horizontal
                ? horizontalItems(in: content)
                : content.subviews.filter { $0.subviews.first is NSBox }
            let item = try XCTUnwrap(items.first)
            for text in expectedBadges {
                let badge = try XCTUnwrap(item.subviews.first {
                    ($0.subviews.first as? NSTextField)?.stringValue == text
                })
                XCTAssertFalse(badge.isHidden)
                if screen != nil && text == "1" {
                    XCTAssertLessThan(badge.bounds.width, (iconSize / 5).rounded())
                }
                try assertFullyRoundedBackground(of: badge, message: "\(style), \(text), \(badge.bounds.size)")
            }
        }
    }

    @MainActor
    private func assertFullyRoundedBackground(of badge: NSView, message: String) throws {
        let scale = 8
        let bounds = badge.bounds
        let width = Int(ceil(bounds.width * CGFloat(scale)))
        let height = Int(ceil(bounds.height * CGFloat(scale)))
        let bitmap = try XCTUnwrap(NSBitmapImageRep(
            bitmapDataPlanes: nil, pixelsWide: width, pixelsHigh: height,
            bitsPerSample: 8, samplesPerPixel: 4, hasAlpha: true, isPlanar: false,
            colorSpaceName: .deviceRGB, bytesPerRow: 0, bitsPerPixel: 0
        ))
        let context = try XCTUnwrap(NSGraphicsContext(bitmapImageRep: bitmap))
        NSGraphicsContext.saveGraphicsState()
        defer { NSGraphicsContext.restoreGraphicsState() }
        NSGraphicsContext.current = context
        context.cgContext.clear(CGRect(x: 0, y: 0, width: width, height: height))
        context.cgContext.scaleBy(x: CGFloat(scale), y: CGFloat(scale))
        badge.draw(bounds)

        // The circular arc crosses the corner diagonal at about 29% of its radius.
        let radius = min(width, height) / 2
        let outside = Int(0.27 * Double(radius))
        let inside = Int(0.35 * Double(radius))
        XCTAssertLessThan(try XCTUnwrap(bitmap.colorAt(x: outside, y: outside)).alphaComponent, 0.1, message)
        XCTAssertGreaterThan(try XCTUnwrap(bitmap.colorAt(x: inside, y: inside)).alphaComponent, 0.5, message)
    }

    @MainActor
    func testHorizontalHighlightFollowsSelectionAndSearch() throws {
        let panel = AppSwitcherPanel(screenVisibleFrame: { NSRect(x: 0, y: 0, width: 270, height: 600) })
        let windows = [
            WindowInfo(windowId: 1, appName: "Safari", windowTitle: "Start Page"),
            WindowInfo(windowId: 2, appName: "Terminal", windowTitle: "Shell")
        ]
        panel.setWindows(windows)

        let background = try XCTUnwrap(panel.contentView)
        let contentBox = try switcherContentBox(in: panel)
        let content = try switcherContent(in: panel)
        let highlights = Array(background.subviews.prefix { $0 !== contentBox })
        XCTAssertEqual(highlights.count, 2)

        func checkHighlight(at index: Int, file: StaticString = #filePath, line: UInt = #line) throws {
            let items = horizontalItems(in: content)
            let item = try XCTUnwrap(items.indices.contains(index) ? items[index] : nil, file: file, line: line)
            let expectedFrame = item.convert(item.bounds, to: background)
            let expectedRadius = HorizontalLayout.highlightCornerRadius * expectedFrame.width / slotWidth
            for highlight in highlights {
                let layer = try XCTUnwrap(highlight.layer, file: file, line: line)
                XCTAssertFalse(highlight.isHidden, file: file, line: line)
                XCTAssertEqual(highlight.frame, expectedFrame, file: file, line: line)
                XCTAssertEqual(layer.cornerRadius, expectedRadius, accuracy: 0.001, file: file, line: line)
                XCTAssertEqual(layer.borderWidth, 0, file: file, line: line)
            }
        }

        try checkHighlight(at: 0)
        let fittedWidth = try XCTUnwrap(highlights.first).frame.width
        panel.selectNext()
        try checkHighlight(at: 1)

        panel.filterWindows(with: "Terminal")
        try checkHighlight(at: 0)
        XCTAssertGreaterThan(try XCTUnwrap(highlights.first).frame.width, fittedWidth)

        panel.filterWindows(with: "No match")
        XCTAssertEqual(highlights.map(\.isHidden), [true, true])

        panel.clearSearch()
        try checkHighlight(at: 0)

        panel.setWindows(windows, renderStyle: .list)
        XCTAssertEqual(highlights.map(\.isHidden), [true, true])
    }

    @MainActor
    func testListSelectionMovesBorderlessHighlight() throws {
        let panel = AppSwitcherPanel()
        let windows = [
            WindowInfo(windowId: 1, appName: "Safari", windowTitle: "Start Page"),
            WindowInfo(windowId: 2, appName: "Terminal", windowTitle: "Shell")
        ]
        panel.setWindows(windows, renderStyle: .list)

        let contentBox = try switcherContentBox(in: panel)
        XCTAssertEqual(contentBox.cornerRadius, 12)
        XCTAssertEqual(panel.frame.size, NSSize(width: 400, height: 116))
        let contentView = try switcherContent(in: panel)
        let selectionBoxes = contentView.subviews.compactMap { $0.subviews.first as? NSBox }
        XCTAssertEqual(selectionBoxes.map(\.borderWidth), [0, 0])
        XCTAssertEqual(selectionBoxes.map(\.isHidden), [false, true])

        panel.selectNext()
        XCTAssertEqual(selectionBoxes.map(\.isHidden), [true, false])
    }

    @MainActor
    private func switcherContentBox(in panel: AppSwitcherPanel) throws -> NSBox {
        try XCTUnwrap(panel.contentView?.subviews.compactMap { $0 as? NSBox }.first)
    }

    @MainActor
    private func switcherContent(in panel: AppSwitcherPanel) throws -> NSView {
        let contentBox = try switcherContentBox(in: panel)
        return try XCTUnwrap(contentBox.contentView)
    }

    @MainActor
    private func horizontalItems(in content: NSView) -> [NSView] {
        content.subviews.filter { item in
            item.subviews.first is NSImageView && !item.subviews.contains { $0 is NSTextField }
        }
    }
}
