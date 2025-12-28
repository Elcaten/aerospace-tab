import AppKit
import Carbon.HIToolbox

/// Errors that can occur when setting up hotkey interception
public enum HotkeyInterceptorError: Error, Equatable {
    case accessibilityPermissionDenied
    case eventTapCreationFailed
    case runLoopSourceCreationFailed
}

/// Intercepts global hotkeys (Cmd+Tab) by installing a CGEvent tap.
/// Requires Accessibility permissions to function.
public final class HotkeyInterceptor {

    public typealias HotkeyHandler = () -> Void

    private var eventTap: CFMachPort?
    private var runLoopSource: CFRunLoopSource?
    private var hotkeyHandler: HotkeyHandler?

    public init() {}

    deinit {
        stop()
    }

    /// Starts intercepting Cmd+Tab hotkey events.
    /// - Parameter handler: Closure called when Cmd+Tab is pressed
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
        let eventMask: CGEventMask = (1 << CGEventType.keyDown.rawValue) | (1 << CGEventType.keyUp.rawValue)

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

        guard type == .keyDown else {
            return Unmanaged.passRetained(event)
        }

        let keyCode = event.getIntegerValueField(.keyboardEventKeycode)
        let flags = event.flags

        // Check for Cmd+Tab (keycode 48 is Tab)
        if keyCode == kVK_Tab && flags.contains(.maskCommand) && !flags.contains(.maskShift) {
            hotkeyHandler?()
            // Return nil to consume the event (prevent default Cmd+Tab behavior)
            return nil
        }

        // Check for Cmd+Shift+Tab (reverse direction)
        if keyCode == kVK_Tab && flags.contains(.maskCommand) && flags.contains(.maskShift) {
            hotkeyHandler?()
            return nil
        }

        return Unmanaged.passRetained(event)
    }
}
