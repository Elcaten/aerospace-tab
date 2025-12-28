import AppKit
import Carbon.HIToolbox

/// Errors that can occur when setting up hotkey interception
public enum HotkeyInterceptorError: Error, Equatable {
    case accessibilityPermissionDenied
    case eventTapCreationFailed
    case runLoopSourceCreationFailed
}

/// Events that can occur during app switching
public enum HotkeyEvent: Equatable, Sendable {
    case tabPressed          // Cmd+Tab pressed
    case shiftTabPressed     // Cmd+Shift+Tab pressed
    case commandReleased     // Cmd key released (commit selection)
    case escapePressed       // Escape pressed (cancel)
}

/// Intercepts global hotkeys (Cmd+Tab) by installing a CGEvent tap.
/// Requires Accessibility permissions to function.
public final class HotkeyInterceptor {

    public typealias HotkeyHandler = (HotkeyEvent) -> Void

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var hotkeyHandler: HotkeyHandler?
    private var isCommandHeld: Bool = false

    public init() {}

    deinit {
        stop()
    }

    /// Starts intercepting Cmd+Tab hotkey events.
    /// - Parameter handler: Closure called with hotkey events
    /// - Throws: `HotkeyInterceptorError` if setup fails
    public func start(handler: HotkeyHandler? = nil) throws {
        self.hotkeyHandler = handler

        guard checkAccessibilityPermissions() else {
            throw HotkeyInterceptorError.accessibilityPermissionDenied
        }

        try installEventTap()
    }

    /// Stops intercepting hotkey events and cleans up resources.
    public func stop() {
        if let runLoopSource = runLoopSource {
            CFRunLoopRemoveSource(CFRunLoopGetCurrent(), runLoopSource, .commonModes)
            self.runLoopSource = nil
        }

        if let eventTap = eventTap {
            CGEvent.tapEnable(tap: eventTap, enable: false)
            self.eventTap = nil
        }

        hotkeyHandler = nil
        isCommandHeld = false
    }

    /// Checks if the app has accessibility permissions.
    /// - Returns: `true` if permissions are granted
    public func checkAccessibilityPermissions() -> Bool {
        // Using string literal to avoid Swift 6 concurrency issues with kAXTrustedCheckOptionPrompt
        let options = ["AXTrustedCheckOptionPrompt": true] as CFDictionary
        return AXIsProcessTrustedWithOptions(options)
    }

    // MARK: - Private

    private func installEventTap() throws {
        // Listen for key down, key up, and flags changed (modifier keys)
        let eventMask: CGEventMask = (1 << CGEventType.keyDown.rawValue)
            | (1 << CGEventType.keyUp.rawValue)
            | (1 << CGEventType.flagsChanged.rawValue)

        // Store self in a pointer to pass to the callback
        let userInfo = Unmanaged.passUnretained(self).toOpaque()

        guard let tap = CGEvent.tapCreate(
            tap: .cgSessionEventTap,
            place: .headInsertEventTap,
            options: .defaultTap,
            eventsOfInterest: eventMask,
            callback: Self.eventTapCallback,
            userInfo: userInfo
        ) else {
            throw HotkeyInterceptorError.eventTapCreationFailed
        }

        self.eventTap = tap

        guard let source = CFMachPortCreateRunLoopSource(kCFAllocatorDefault, tap, 0) else {
            throw HotkeyInterceptorError.runLoopSourceCreationFailed
        }

        self.runLoopSource = source
        CFRunLoopAddSource(CFRunLoopGetCurrent(), source, .commonModes)
        CGEvent.tapEnable(tap: tap, enable: true)
    }

    private static let eventTapCallback: CGEventTapCallBack = { proxy, type, event, userInfo in
        guard let userInfo = userInfo else {
            return Unmanaged.passRetained(event)
        }

        let interceptor = Unmanaged<HotkeyInterceptor>.fromOpaque(userInfo).takeUnretainedValue()
        return interceptor.handleEvent(proxy: proxy, type: type, event: event)
    }

    private func handleEvent(proxy: CGEventTapProxy, type: CGEventType, event: CGEvent) -> Unmanaged<CGEvent>? {
        // Handle tap disabled events (system can disable taps if they're too slow)
        if type == .tapDisabledByTimeout || type == .tapDisabledByUserInput {
            if let eventTap = eventTap {
                CGEvent.tapEnable(tap: eventTap, enable: true)
            }
            return Unmanaged.passRetained(event)
        }

        let flags = event.flags
        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)

        // Handle flags changed (modifier key press/release)
        if type == .flagsChanged {
            return handleFlagsChanged(flags: flags, event: event)
        }

        // Handle key down
        if type == .keyDown {
            return handleKeyDown(keyCode: keyCode, flags: flags, event: event)
        }

        return Unmanaged.passRetained(event)
    }

    private func handleFlagsChanged(flags: CGEventFlags, event: CGEvent) -> Unmanaged<CGEvent>? {
        let commandHeld = flags.contains(.maskCommand)

        // Detect Cmd release while we were tracking a Cmd+Tab sequence
        if isCommandHeld && !commandHeld {
            isCommandHeld = false
            hotkeyHandler?(.commandReleased)
        }

        return Unmanaged.passRetained(event)
    }

    private func handleKeyDown(keyCode: Int64, flags: CGEventFlags, event: CGEvent) -> Unmanaged<CGEvent>? {
        // Check for Escape to cancel
        if keyCode == kVK_Escape && isCommandHeld {
            hotkeyHandler?(.escapePressed)
            return nil // Consume the event
        }

        // Check for Cmd+Tab
        if keyCode == kVK_Tab && flags.contains(.maskCommand) {
            isCommandHeld = true

            if flags.contains(.maskShift) {
                hotkeyHandler?(.shiftTabPressed)
            } else {
                hotkeyHandler?(.tabPressed)
            }

            // Return nil to consume the event (prevent default Cmd+Tab behavior)
            return nil
        }

        return Unmanaged.passRetained(event)
    }
}
